--!strict
-- Owns everybody's health, players and enemies alike: hits, armor, bleeding,
-- falls, using medical items and food, and death.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Armor = require(ReplicatedStorage.Shared.Health.Armor)
local Blast = require(ReplicatedStorage.Shared.Grenades.Blast)
local Bodies = require("@self/Bodies")
local Ballistics = require(ReplicatedStorage.Shared.Guns.Ballistics)
local Body = require(ReplicatedStorage.Shared.Health.Body)
local Characters = require("./Characters")
local Collapse = require(ReplicatedStorage.Shared.Health.Collapse)
local Fall = require(ReplicatedStorage.Shared.Health.Fall)
local Grenades = require(ReplicatedStorage.Shared.Grenades)
local GunServer = require("./GunServer")
local Hands = require("./Hands")
local Home = require("./Home")
local Inventory = require(ReplicatedStorage.Shared.Inventory)
local InventoryServer = require("./InventoryServer")
local Items = require(ReplicatedStorage.Shared.Items)
local Near = require("./Near")
local Net = require(ReplicatedStorage.Shared.Net)
local RateLimiter = require(ReplicatedStorage.Shared.Core.RateLimiter)
local Shown = require(ReplicatedStorage.Shared.Health.Shown)
local Story = require(ReplicatedStorage.Shared.Raid.Story)
local Treat = require(ReplicatedStorage.Shared.Health.Treat)
local Validate = require(ReplicatedStorage.Shared.Core.Validate)
local WearRules = require(ReplicatedStorage.Shared.Wear.Rules)
local Zones = require(ReplicatedStorage.Shared.Health.Zones)

type Zone = Items.Zone
type Item = Items.Item

-- The first three are the same as in an ammo item.
export type Shot = {
	damage: number,
	penetration: number,
	armorDamage: number,
	by: Model?, -- whose bullet it was
	weapon: string?, -- name shown to whoever dies from it
	bleed: number?, -- 1 for a bullet; blades cut more, fragments too
	cause: ("shot" | "melee" | "blast" | "train")?, -- a shot when left out
}

export type Death = {
	player: Player?, -- who died, nil for enemies
	sleeper: number?, -- the user id, when their connection was gone
	by: Model?, -- who gets the kill, also when the wound killed later
	weapon: string?,
	zone: Zone?,
	cause: "shot" | "melee" | "blast" | "train" | "fall" | "other" | Body.Cause,
}

type Using = { uid: string, zone: Zone?, endsAt: number }

type Patient = {
	character: Model,
	humanoid: Humanoid,
	player: Player?,
	sleeper: number?, -- whose soldier it is while their connection is gone
	sheltered: boolean?, -- their player sees nothing yet: no hit counts
	held: boolean?, -- their player is back, in a moment in a new body: nothing happens to it
	body: Body.Body,
	needs: Body.Needs?, -- enemies never eat
	worn: { Armor.Piece }, -- enemies only; for players it's in their inventory
	fall: Fall.Track,
	using: Using?,
	-- The last one to hurt them, for wounds that kill later.
	by: Model?,
	weapon: string?,
	changed: boolean,
	blow: number?, -- while many hits land at once: their damage so far, told in one go
	wornOut: boolean, -- armor changed during those hits
	leaving: boolean,
}

local Health = {}

local TICK = 0.5 -- seconds between bleeding, hunger and thirst
local LOW = 20 -- energy or water below which breath comes back slowly
local HEARD = 160 -- studs a blow on someone can be heard

local patients: { [Model]: Patient } = {}
local hurtListeners: { (character: Model, by: Model?, zone: Zone) -> () } = {}
local deathListeners: { (character: Model, death: Death) -> () } = {}
local treatedListeners: { (player: Player) -> () } = {}
local limit = RateLimiter.new(5, 5)
local random = Random.new()
local blows = Story.new() -- who hit whom, for whoever dies of it

local function roll(): number
	return random:NextNumber()
end

function Health.onHurt(listener: (character: Model, by: Model?, zone: Zone) -> ())
	table.insert(hurtListeners, listener)
end

-- Runs while the body is still in the world. It stays there, so loot can be put on it.
-- Runs when a player finished treating a wound.
function Health.onTreated(listener: (player: Player) -> ())
	table.insert(treatedListeners, listener)
end

function Health.onDeath(listener: (character: Model, death: Death) -> ())
	table.insert(deathListeners, listener)
end

local function isSlow(body: Body.Body): boolean
	return body.energy < LOW or body.water < LOW
end

-- Everyone else reads these attributes: movement, sway and the enemies' aim.
local function showEffects(patient: Patient)
	local effects, looks = Body.effects(patient.body), Shown.of(patient.body)
	patient.character:SetAttribute("Hurt", if looks.hurt > 0 then looks.hurt else nil)
	patient.character:SetAttribute("Limp", if looks.limp ~= 0 then looks.limp else nil)
	patient.character:SetAttribute("BadArm", if looks.arm ~= 0 then looks.arm else nil)
	patient.character:SetAttribute("Wound", looks.wound)
	patient.character:SetAttribute("HurtSpeed", effects.speed)
	patient.character:SetAttribute("HurtNoSprint", not effects.sprint)
	patient.character:SetAttribute("HurtShake", effects.shake)
	-- Read by the legs: hungry or thirsty people get their breath back slowly.
	patient.character:SetAttribute("HurtSlow", isSlow(patient.body))
end

-- `hit` is how much a blow just took, so the screen can flinch, and
-- `way` which way it went, so they know where it came from. `zone` is where it
-- landed, and `stopped` that armor held it.
local function tell(patient: Patient, hit: number?, way: Vector3?, zone: Zone?, stopped: boolean?)
	patient.changed = false
	showEffects(patient)
	if patient.player then
		Net.event("HealthState"):FireClient(patient.player, patient.body, hit, way, zone, stopped)
	end
end

local function stopUsing(patient: Patient)
	if patient.using == nil then
		return
	end
	patient.using = nil
	if patient.player then
		Hands.free(patient.player, "health")
		Net.event("HealthUse"):FireClient(patient.player, nil)
	end
end

local levelOf: (player: Player) -> number? = function(_player)
	return nil
end

-- Who knows how far a player is, for whoever they kill.
function Health.setLevel(callback: (player: Player) -> number?)
	levelOf = callback
end

-- Only what a player did or got: nobody asks about the others.
local function remember(patient: Patient, death: Death)
	local by, root = death.by, patient.humanoid.RootPart
	local from = by and by.PrimaryPart
	local striker = by and Players:GetPlayerFromCharacter(by)
	if by == nil or from == nil or root == nil or not (striker or patient.player) then
		return
	end
	Story.note(blows, patient.character, by, death.zone or "thorax", {
		name = if striker then Story.player(striker) else Story.enemy(by:GetAttribute("Enemy")),
		level = if striker then levelOf(striker) else nil,
		weapon = death.weapon,
		from = from.Position,
		at = root.Position,
		facing = root.CFrame.LookVector,
	}, os.clock())
end

local function die(patient: Patient, death: Death, struck: BasePart?, direction: Vector3?)
	patients[patient.character] = nil
	patient.body.dead = true
	death.sleeper = patient.sleeper
	stopUsing(patient)
	if patient.player then
		Net.event("HealthState"):FireClient(patient.player, patient.body)
		local tale = if death.by then Story.tell(blows, patient.character, death.by) else nil
		Net.event("HealthDied"):FireClient(patient.player, death.cause, death.zone, death.weapon, tale)
	end
	patient.humanoid.Health = 0
	Bodies.drop(
		patient.character,
		patient.player,
		patient.player == nil or patient.leaving,
		struck,
		direction
	)
	for _, listener in deathListeners do
		task.spawn(listener, patient.character, death)
	end
end

local function add(character: Model, player: Player?, tough: number?)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid == nil or patients[character] then
		return
	end
	-- The body below decides who dies, so the humanoid stays at full health until then.
	humanoid.BreakJointsOnDeath = false
	local patient: Patient = {
		character = character,
		humanoid = humanoid,
		player = player,
		body = Body.new(tough),
		needs = if player
			then { hunger = Home.help(player, "hunger"), thirst = Home.help(player, "thirst") }
			else nil,
		worn = {},
		fall = Fall.new(),
		using = nil,
		by = nil,
		weapon = nil,
		changed = false,
		blow = nil,
		wornOut = false,
		leaving = false,
	}
	patients[character] = patient
	-- Anything else that kills them, like resetting or falling out of the world.
	humanoid.Died:Once(function()
		if patients[character] == patient and not patient.held then
			die(
				patient,
				{ player = patient.player, by = patient.by, weapon = patient.weapon, cause = "other" }
			)
		end
	end)
	character.Destroying:Once(function()
		-- Giving up or getting out with a bandage in hand: their screen has to let go of it.
		if patient.player and patient.player.Parent then
			stopUsing(patient)
		end
		patients[character] = nil
	end)
	tell(patient)
end

-- For enemies: call once when the model is in the world. Players are added by themselves.
-- `tough` is how much more than a soldier they take.
function Health.add(character: Model, tough: number?)
	add(character, nil, tough)
end

-- Adds a piece and what is fitted to it: a plate protects as well, and a visor
-- when it is down.
local function addArmor(pieces: { Armor.Piece }, item: Item, visorDown: boolean)
	local def = Items.get(item.id)
	local armor = def and WearRules.armor(def, visorDown)
	if armor then
		table.insert(pieces, { armor = armor, item = item })
	end
	for _, part in item.parts or {} do
		addArmor(pieces, part, visorDown)
	end
end

-- What an enemy wears, helmet too. Hits lower the durability on these same
-- items. Players don't need this: what they wear is in their inventory.
function Health.setArmor(character: Model, items: { Item })
	local patient = patients[character]
	if patient == nil then
		return
	end
	patient.worn = {}
	for _, item in items do
		addArmor(patient.worn, item, true)
	end
end

local function worn(patient: Patient): { Armor.Piece }
	local person = patient.player and InventoryServer.person(patient.player)
	if person == nil then
		return patient.worn
	end
	local pieces: { Armor.Piece } = {}
	local visorDown = patient.character:GetAttribute("VisorDown") == true
	for _, item in person.parts or {} do
		addArmor(pieces, item, visorDown)
	end
	return pieces
end

-- Everybody who can still walk about, players and enemies.
function Health.living(): { Model }
	local list = {}
	for character in patients do
		table.insert(list, character)
	end
	return list
end

function Health.alive(character: Model): boolean
	return patients[character] ~= nil
end

-- Someone without items patches themselves up: stops the bleeding and gives back
-- up to `share` (0 to 1) of all their health. Lost limbs stay lost.
function Health.patch(character: Model, share: number)
	local patient = patients[character]
	if patient then
		Body.patch(patient.body, share)
		tell(patient)
	end
end

-- Someone who was hurt before they came here.
function Health.setBody(character: Model, body: Body.Body)
	local patient = patients[character]
	if patient then
		patient.body = body
		tell(patient)
	end
end

function Health.body(character: Model): Body.Body?
	local patient = patients[character]
	return patient and patient.body
end

-- The player is gone, the soldier stays: still hurt, still to be hit, wearing
-- what is in `person`.
function Health.sleep(character: Model, id: number, person: Item)
	local patient = patients[character]
	if patient then
		stopUsing(patient)
		patient.player, patient.needs, patient.sleeper = nil, nil, id
		local down = character:GetAttribute("VisorDown") == true
		patient.worn = {}
		for _, item in person.parts or {} do
			addArmor(patient.worn, item, down)
		end
	end
end

-- While `held` nothing can happen to this body.
function Health.hold(character: Model, held: boolean)
	local patient = patients[character]
	if patient then
		patient.held = held
	end
end

-- While `on` nobody can hurt them, and enemies don't see them.
function Health.shelter(character: Model, on: boolean)
	local patient = patients[character]
	if patient then
		patient.sheltered = on
	end
end

function Health.sheltered(character: Model): boolean
	local patient = patients[character]
	return patient ~= nil and patient.sheltered == true
end

-- Soldiers whose players lost the connection.
function Health.sleepers(): { Model }
	local list = {}
	for character, patient in patients do
		if patient.sleeper and not patient.held then
			table.insert(list, character)
		end
	end
	return list
end

-- `health` is 0 to 1.
function Health.condition(character: Model): { health: number, bleeding: boolean }
	local patient = patients[character]
	if patient == nil then
		return { health = 0, bleeding = false }
	end
	local hp, max = Body.total(patient.body)
	return { health = hp / max, bleeding = Body.bleeding(patient.body) }
end

local function injure(
	patient: Patient,
	zone: Zone,
	wound: Body.Wound,
	death: Death,
	struck: BasePart?,
	direction: Vector3?,
	stopped: boolean?
)
	remember(patient, death)
	local before = Body.total(patient.body)
	Body.hurt(patient.body, zone, wound, roll)
	local hit = before - Body.total(patient.body)
	if hit > 0 then
		for _, listener in hurtListeners do
			task.spawn(listener, patient.character, death.by, zone)
		end
	end
	if patient.body.dead then
		die(patient, death, struck, direction)
	elseif patient.blow then
		patient.blow += hit
	else
		tell(patient, hit, direction, zone, stopped)
	end
end

-- Lets everyone close by hear and see what a blow landed on.
-- Whoever did it always does, and hears it louder.
local function heard(
	position: Vector3,
	way: Vector3?,
	zone: Zone,
	armored: boolean,
	blade: boolean,
	by: Model?
)
	local what = if armored and zone == "head"
		then "helmet"
		elseif armored then "plate"
		elseif blade then "stab"
		else "flesh"
	for _, player in Players:GetPlayers() do
		local ear = if player.Character then Near.eye(player.Character) else nil
		local own = by ~= nil and player.Character == by
		if own or ear and (ear - position).Magnitude < HEARD then
			Net.event("HitHeard"):FireClient(player, what, position, way, own)
		end
	end
end

local function strike(
	patient: Patient,
	zone: Zone,
	area: Items.Area?,
	shot: Shot,
	struck: BasePart?,
	direction: Vector3?,
	at: Vector3? -- where on it
)
	-- Whoever hurts others sees them.
	local attacker = if shot.by then patients[shot.by] else nil
	if attacker then
		attacker.sheltered = false
	end
	if patient.held or patient.sheltered then
		return
	end
	patient.by, patient.weapon = shot.by, shot.weapon
	-- From here on it is as long as the hit was hard.
	direction = if direction and direction.Magnitude > 0.01
		then direction.Unit * Collapse.force(shot.damage)
		else nil
	local round = {
		damage = shot.damage,
		penetration = shot.penetration,
		armorDamage = shot.armorDamage,
	}
	local result = Armor.resolve(round, zone, area, worn(patient), roll)
	if patient.player and #result.struck > 0 then
		if patient.blow then
			patient.wornOut = true
		else
			InventoryServer.touched(patient.player)
		end
	end
	if struck and patient.blow == nil then
		heard(at or struck.Position, direction, zone, #result.struck > 0, shot.cause == "melee", shot.by)
	end
	result.wound.light *= shot.bleed or 1
	result.wound.heavy *= shot.bleed or 1
	injure(patient, zone, result.wound, {
		player = patient.player,
		by = shot.by,
		weapon = shot.weapon,
		zone = zone,
		cause = shot.cause or "shot",
	}, struck, direction, result.stopped)
end

-- Everybody alive whose middle is in a box.
function Health.within(at: CFrame, size: Vector3): { Model }
	local list: { Model } = {}
	for character, patient in patients do
		local root = patient.humanoid.RootPart
		if root and not patient.body.dead then
			local p = at:PointToObjectSpace(root.Position)
			if
				math.abs(p.X) <= size.X / 2
				and math.abs(p.Y) <= size.Y / 2
				and math.abs(p.Z) <= size.Z / 2
			then
				table.insert(list, character)
			end
		end
	end
	return list
end

-- Hurts a zone of a character, through its armor. False if it has no health.
function Health.damage(character: Model, zone: Zone, shot: Shot): boolean
	local patient = patients[character]
	if patient == nil then
		return false
	end
	strike(patient, zone, nil, shot)
	return true
end

local function patientOf(instance: Instance): Patient?
	local model = instance:FindFirstAncestorOfClass("Model")
	while model do
		local patient = patients[model]
		if patient then
			return patient
		end
		model = model:FindFirstAncestorOfClass("Model")
	end
	return nil
end

-- The body part a bullet struck. Worn gear counts as the part closest behind it.
local function partAt(character: Model, instance: Instance, position: Vector3): BasePart?
	if instance.Parent == character and instance:IsA("BasePart") and Zones.of(instance.Name) then
		return instance
	end
	local nearest: BasePart?, best = nil, math.huge
	for _, part in character:GetChildren() do
		if part:IsA("BasePart") and part.Name ~= "HumanoidRootPart" and Zones.of(part.Name) then
			local point, half = part.CFrame:PointToObjectSpace(position), part.Size / 2
			local away = Vector3.new(
				math.max(0, math.abs(point.X) - half.X),
				math.max(0, math.abs(point.Y) - half.Y),
				math.max(0, math.abs(point.Z) - half.Z)
			).Magnitude
			if away < best then
				nearest, best = part, away
			end
		end
	end
	return nearest
end

-- A bullet struck something. False if that wasn't anyone alive.
function Health.hit(instance: Instance, position: Vector3, direction: Vector3, shot: Shot): boolean
	local patient = patientOf(instance)
	local part = patient and partAt(patient.character, instance, position)
	local zone = part and Zones.of(part.Name)
	if patient == nil or part == nil or zone == nil then
		return false
	end
	local area = Zones.area(zone, part.CFrame:PointToObjectSpace(position), part.Size)
	strike(patient, zone, area, shot, part, direction, position)
	return true
end

-- The part of the body a fragment meets first, or nil behind cover.
local function reached(patient: Patient, from: Vector3, part: BasePart): RaycastResult?
	local way = part.Position - from
	local result = workspace:Raycast(from, way * 1.05)
	return if result and patientOf(result.Instance) == patient then result else nil
end

local function blastOne(patient: Patient, from: Vector3, frag: Grenades.Frag, by: Model?, weapon: string)
	local alive = function(): boolean
		return patients[patient.character] == patient
	end
	patient.blow = 0
	for _, part in patient.character:GetChildren() do
		local zone = part:IsA("BasePart") and part.Name ~= "HumanoidRootPart" and Zones.of(part.Name)
		if not zone or not alive() then
			continue
		end
		local body = part :: BasePart
		local result = reached(patient, from, body)
		if result == nil then
			continue
		end
		local way = body.Position - from
		local distance = way.Magnitude
		local direction = if distance > 0.1 then way.Unit else Vector3.yAxis
		if zone == "thorax" or zone == "stomach" then
			local pressure = Blast.pressure(frag, distance)
			if pressure > 0 then
				patient.by, patient.weapon = by, weapon
				injure(patient, zone, { damage = pressure, light = 0, heavy = 0, broken = 0 }, {
					player = patient.player,
					by = by,
					weapon = weapon,
					zone = zone,
					cause = "blast",
				}, body, direction)
			end
		end
		local face = body.Size.Y * (body.Size.X + body.Size.Z) / 2
		local force = Blast.force(frag, distance)
		for _ = 1, Blast.hits(frag, face, distance, roll) do
			if alive() then
				local area = Zones.area(zone, body.CFrame:PointToObjectSpace(result.Position), body.Size)
				strike(patient, zone, area, {
					damage = frag.damage * force,
					penetration = frag.penetration * force,
					armorDamage = frag.armorDamage,
					bleed = 1.5,
					by = by,
					weapon = weapon,
					cause = "blast",
				}, body, direction)
			end
		end
	end
	local blow = patient.blow or 0
	patient.blow = nil
	if patient.wornOut then
		patient.wornOut = false
		if patient.player and alive() then
			InventoryServer.touched(patient.player)
		end
	end
	if blow > 0 and alive() then
		local root = patient.humanoid.RootPart
		tell(patient, blow, if root then root.Position - from else nil)
	end
end

-- Fragments and pressure on everyone the blast can see.
function Health.blast(position: Vector3, frag: Grenades.Frag, by: Model?, weapon: string)
	-- From a little above, or the ground it lies on would shield everybody.
	local from = position + Vector3.new(0, 0.4, 0)
	for _, patient in table.clone(patients) do
		local root = patient.humanoid.RootPart
		if root and (root.Position - from).Magnitude < frag.reach + 4 then
			blastOne(patient, from, frag, by, weapon)
		end
	end
end

local function carrying(player: Player): { Item }
	local list: { Item } = {}
	local person = InventoryServer.person(player)
	if person then
		Inventory.walk(person, function(item)
			table.insert(list, item)
			return false
		end)
	end
	return list
end

local function choices(player: Player): { Treat.Choice }
	local list: { Treat.Choice } = {}
	for _, item in carrying(player) do
		local def = Items.get(item.id)
		if def and def.medical then
			table.insert(list, { medical = def.medical, item = item })
		end
	end
	return list
end

local function carried(player: Player, uid: string): Item?
	local person = InventoryServer.person(player)
	local place = person and Inventory.find(person, uid)
	return place and place.item
end

-- Starts using a carried item. Without an id it picks what's needed most.
-- Returns false when there is nothing to use or it would be wasted.
function Health.use(player: Player, uid: string?, zone: Zone?): boolean
	local character = player.Character
	local patient = character and patients[character]
	if character == nil or patient == nil or patient.using or character:GetAttribute("HandsBusy") then
		return false
	end
	local item: Item?
	if uid then
		item = carried(player, uid)
	else
		local choice = Treat.pick(patient.body, choices(player))
		item = choice and choice.item
	end
	local def = item and Items.get(item.id)
	if item == nil or def == nil then
		return false
	end
	local time: number
	local at: Zone? = nil -- where it goes, for the hands
	if def.medical then
		local plan = Treat.plan(patient.body, def.medical, Treat.left(def.medical, item), zone)
		if plan == nil then
			return false
		end
		at = plan.zone
		time = def.medical.time * ((character:GetAttribute("SkillTreat") :: number?) or 1)
	elseif def.food then
		time = def.food.time
	else
		return false
	end
	if not Hands.take(player, "health", `treat {item.id}`) then
		return false
	end
	patient.using = { uid = item.uid, zone = zone, endsAt = os.clock() + time }
	Net.event("HealthUse"):FireClient(player, item.id, time, at)
	return true
end

-- Somebody ran for this long: a fresh wound may open again.
function Health.strain(character: Model, seconds: number)
	local patient = patients[character]
	if patient == nil then
		return
	elseif Body.limps(patient.body, seconds) then
		patient.changed = true
	end
	if Body.strain(patient.body, seconds, roll) then
		tell(patient)
	end
end

function Health.cancel(player: Player)
	local patient = player.Character and patients[player.Character]
	if patient then
		stopUsing(patient)
	end
end

local function finishUsing(patient: Patient, player: Player, using: Using)
	stopUsing(patient)
	-- It may have been dropped or handed over in the meantime.
	local item = carried(player, using.uid)
	local def = item and Items.get(item.id)
	local person = InventoryServer.person(player)
	if item == nil or def == nil or person == nil then
		return
	end
	local empty = true
	if def.medical then
		local left = Treat.left(def.medical, item)
		local plan = Treat.plan(patient.body, def.medical, left, using.zone)
		if plan == nil then
			return -- nothing left to treat, so nothing is used up
		end
		Treat.apply(patient.body, def.medical, plan)
		item.uses = left - plan.cost
		empty = left - plan.cost <= 0
		for _, listener in treatedListeners do
			task.spawn(listener, player)
		end
	elseif def.food then
		Body.eat(patient.body, def.food.energy, def.food.water)
	end
	-- The next one in a stack is a fresh one.
	local count = item.count or 1
	if empty and count > 1 then
		item.count = count - 1
		item.uses = nil
		empty = false
	end
	if empty then
		Inventory.remove(person, item.uid)
	end
	InventoryServer.touched(player)
	tell(patient)
end

local function onUse(player: Player, uid: unknown, zone: unknown)
	if not limit:allow(player, os.clock()) then
		return
	end
	if (uid ~= nil and not Validate.string(uid, 64)) or (zone ~= nil and not Zones.is(zone)) then
		return
	end
	Health.use(player, uid :: string?, zone :: Zone?)
end

local function onBullet(hit: GunServer.Hit)
	local ammo = hit.ammo.ammo
	if ammo == nil then
		return
	end
	-- Slower rounds hit softer and go through less.
	local speed = math.clamp(hit.speed / (hit.gun.muzzleSpeed * ammo.speed), 0, 1)
	Health.hit(hit.result.Instance, hit.result.Position, hit.direction, {
		damage = Ballistics.damage(ammo.damage, speed),
		penetration = ammo.penetration * speed,
		armorDamage = ammo.armorDamage,
		by = hit.by,
		weapon = hit.gun.name,
	})
end

local function stepFall(patient: Patient, dt: number)
	if patient.held then
		return
	end
	local root = patient.humanoid.RootPart
	local height = root and Fall.step(patient.fall, root.Position.Y, dt)
	local wound = height and Fall.wound(height)
	if wound == nil then
		return
	end
	for _, zone in { "leftLeg", "rightLeg" } :: { Zone } do
		if patients[patient.character] == patient then
			injure(patient, zone, wound, {
				player = patient.player,
				by = nil,
				weapon = nil,
				zone = zone,
				cause = "fall",
			})
		end
	end
end

local function stepBody(patient: Patient, dt: number)
	if patient.held then
		return
	end
	local body = patient.body
	local bled, hurt = Body.bleeding(body), Body.inPain(body)
	local cause = Body.tick(body, dt, patient.needs)
	if cause then
		local bleeding = cause == "bleeding"
		die(patient, {
			player = patient.player,
			by = if bleeding then patient.by else nil,
			weapon = if bleeding then patient.weapon else nil,
			zone = nil,
			cause = cause,
		})
	elseif
		bled
		or isSlow(body) ~= (patient.character:GetAttribute("HurtSlow") == true)
		or hurt ~= Body.inPain(body)
		or body.water <= 0
		or body.energy <= 0
	then
		patient.changed = true
	end
end

local function every(seconds: number, run: (dt: number) -> ())
	local waited = 0
	RunService.Heartbeat:Connect(function(dt)
		waited += dt
		if waited >= seconds then
			local passed = waited
			waited = 0
			run(passed)
		end
	end)
end

-- Quitting leaves a body behind. Someone who got out has no character by then.
function Health.leave(player: Player)
	local patient = player.Character and patients[player.Character]
	if patient then
		patient.leaving = true
		die(patient, { player = player, by = patient.by, weapon = patient.weapon, cause = "other" })
	end
end

function Health.start()
	GunServer.onHit(onBullet)
	Characters.onSpawn(function(player, character)
		add(character, player)
	end)
	Net.event("HealthUse").OnServerEvent:Connect(onUse)
	Net.event("HealthCancel").OnServerEvent:Connect(Health.cancel)
	Players.PlayerRemoving:Connect(function(player)
		limit:forget(player)
	end)
	RunService.Heartbeat:Connect(function()
		local now = os.clock()
		for _, patient in table.clone(patients) do
			if patient.using and patient.player and now >= patient.using.endsAt then
				finishUsing(patient, patient.player, patient.using)
			end
		end
	end)
	Characters.onPutBack(function(character)
		local patient = patients[character]
		if patient then
			patient.fall = Fall.new()
		end
	end)
	every(Fall.EVERY, function(dt)
		for _, patient in table.clone(patients) do
			stepFall(patient, dt)
		end
	end)
	local updates = 0
	every(TICK, function(dt)
		updates += 1
		for _, patient in table.clone(patients) do
			stepBody(patient, dt)
			-- Hunger and thirst move slowly: every ten seconds is plenty.
			if patients[patient.character] and (patient.changed or updates % 20 == 0) then
				tell(patient)
			end
		end
	end)
end

return Health
