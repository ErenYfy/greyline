--!strict
-- One living enemy: looks around, lets its Mind decide, and carries the orders
-- out with a real body, a real gun and real magazines, or a real blade.
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Beam = require(ReplicatedStorage.Shared.Ai.Beam)
local Beams = require("./Beams")
local Bodies = require("./Bodies")
local Body = require("./Body")
local Carry = require("../Carry")
local Containers = require("../Containers")
local Cover = require(ReplicatedStorage.Shared.Ai.Cover)
local Alarm = require("./Alarm")
local Drifters = require("../Drifters")
local Ease = require(ReplicatedStorage.Shared.Core.Ease)
local Eyes = require("./Eyes")
local Flash = require(ReplicatedStorage.Shared.Grenades.Flash)
local GrenadeKinds = require(ReplicatedStorage.Shared.Grenades)
local Glow = require("./Glow")
local Grenades = require("../Grenades")
local GunLoad = require(ReplicatedStorage.Shared.Inventory.GunLoad)
local GunServer = require("../GunServer")
local GunState = require(ReplicatedStorage.Shared.Guns.GunState)
local GunWear = require(ReplicatedStorage.Shared.Guns.Wear)
local Gunner = require(ReplicatedStorage.Shared.Ai.Gunner)
local Guns = require(ReplicatedStorage.Shared.Guns)
local Gunsmith = require(ReplicatedStorage.Shared.Gunsmith)
local HeadLight = require(ReplicatedStorage.Shared.Wear.HeadLight)
local Haunts = require("./Haunts")
local Health = require("../Health")
local Hearing = require(ReplicatedStorage.Shared.Hearing)
local Inventory = require(ReplicatedStorage.Shared.Inventory)
local Items = require(ReplicatedStorage.Shared.Items)
local Kinds = require(ReplicatedStorage.Shared.Ai.Kinds)
local Kit = require(ReplicatedStorage.Shared.Ai.Kit)
local Builds = require(ReplicatedStorage.Shared.Ai.Builds)
local Lamps = require(ReplicatedStorage.Shared.Guns.Lamps)
local Melee = require(ReplicatedStorage.Shared.Melee)
local Memory = require(ReplicatedStorage.Shared.Ai.Memory)
local Mind = require(ReplicatedStorage.Shared.Ai.Mind)
local Mood = require(ReplicatedStorage.Shared.Ai.Mood)
local MeleeServer = require("../Melee")
local Net = require(ReplicatedStorage.Shared.Net)
local Places = require(ReplicatedStorage.Shared.Ai.Places)
local Routes = require(ReplicatedStorage.Shared.Ai.Routes)
local Senses = require(ReplicatedStorage.Shared.Ai.Senses)
local Stalk = require(ReplicatedStorage.Shared.Ai.Stalk)
local Squad = require(ReplicatedStorage.Shared.Ai.Squad)
local Sweep = require(ReplicatedStorage.Shared.Ai.Sweep)
local Throws = require(ReplicatedStorage.Shared.Ai.Throws)
local Walker = require("./Walker")
local Wear = require("../Wear")
local Weather = require("../Weather")
local Worn = require(ReplicatedStorage.Shared.Wear.Worn)

-- The gun in its hands. Someone with only a blade has none.
type Arms = { item: Items.Item, gun: Guns.Gun, state: GunState.State, refills: number }
type Throwing = { kind: GrenadeKinds.Grenade, at: Vector3, letGoAt: number, plan: Throws.Throw }

type Onward = { at: Vector3, to: number?, done: boolean }

export type Enemy = {
	model: Model,
	humanoid: Humanoid,
	root: BasePart,
	head: BasePart,
	kind: Kinds.Kind,
	skill: Kinds.Skill,
	zone: string,
	mind: Mind.Mind,
	squad: Squad.Squad,
	walker: Walker.Walker,
	gunner: Gunner.Gunner,
	route: Routes.Route,
	onward: Onward?, -- looks which way to go on from there
	turn: AlignOrientation,
	person: Items.Item,
	arms: Arms?,
	light: boolean, -- has one on its gun
	glimpseAt: number, -- when it looks for lights again
	careless: boolean, -- has it on by day too; the night shift always does
	shines: boolean, -- walks its round at night with it on, for all to see
	lamp: string?, -- on its hat, for work
	blade: Melee.Weapon?,
	swingTill: number,
	swungAt: number,
	steps: boolean, -- on a step straight to somebody it fights with a blade
	meal: string?, -- eats this right now
	laid: number, -- how far it is in a bed, 0 to 1
	raps: boolean, -- has the hammer for the iron in its hands
	lootTill: number?, -- when it's done searching a body
	opened: Vector3?, -- the last cupboard it went through
	heals: number,
	healTill: number?,
	throwing: Throwing?, -- a live grenade in the hand
	words: number, -- shouted so far
	joltTill: number, -- a door that flew open beside it put it off
	busyTill: number, -- hands still on their way back to the gun
	blindTill: number,
	deafTill: number,
	order: Mind.Order?,
	thinkAt: number,
	thoughtAt: number,
	far: boolean,
	pace: number, -- studs a second right now
	fighting: boolean?,
	reelTill: number, -- thrown off its stride by a hit
	jammedAt: number?, -- since when the barrel is in a wall while it wants to shoot
	out: { to: Vector3, till: number }?, -- on its way out of there
	outs: number, -- how often it tried
	shutAt: number?, -- since when it sees someone, but the barrel doesn't
}

-- Somebody it could see: a living player.
export type Prey = { model: Model, head: BasePart, chest: BasePart, root: BasePart }

export type Spec = {
	kind: string,
	danger: number,
	zone: string,
	at: Vector3,
	squad: Squad.Squad,
	patrol: { Vector3 },
	parent: Instance,
	to: Vector3?, -- where it was called to
	green: boolean?, -- no great shot
}

local Enemy = {}

local SPEED: { [string]: number } = { walk = 7.5, jog = 12, run = 16.5 }
local CROUCH_SPEED = 5
local GAIN, LOSE = 15, 32 -- studs a second they get faster and slower in a second
local SLOWEST = 3 -- with less a body doesn't get going at all
-- How fast the body turns: at ease, and with somebody to fight.
local EASE, FIGHT = math.rad(170), math.rad(420)
local UP = "yield" -- hands in the air
local HEAL_TIME = 4
local HEALS = 0.45 -- share of its health one patch gives back
local REFILLS = 0
local PITCH_STEP = 2
local REEL, FOOTING = 0.4, 1.3 -- seconds a hit stops someone, and until the next one can
local JOLT = 0.7 -- seconds one doesn't shoot after a door hit it
local REELS = 1.2 -- toughness up to which it does
local JAMMED, OUT_TIME = 1.2, 0.8 -- seconds with the barrel in a wall, and to step out of there
local TURN_STEP = 0.9998 -- cosine of about a degree: every change is sent to everybody
local WILD = 3 -- degrees a throw is off at most
local OUT = 1.2 -- studs in front of the head where a grenade leaves the hand
local ARM = 20 -- studs at which it notices a grenade without seeing it
local READY = "ready" -- a blade held up, between swings
local SWING_PAUSE = 0.35
local SEARCH = 5 -- seconds bent over a body
local BESIDE, SHOULDER = 9, Vector3.new(0, 0.9, 0) -- studs, and from the head down to the gun
local CARELESS = 0.2 -- how many use their light by day
local SHUT = 1.3 -- seconds it sees someone past the barrel before it shoots all the same
local NOSE = 4 -- studs in front of the barrel that have to be free for that
local BEYOND = 120 -- studs behind the target where a miss could still hit a friend

local dice = Random.new()

function Enemy.random(): number
	return dice:NextNumber()
end

local function newUid(): string
	return HttpService:GenerateGUID(false)
end

local function attribute(e: Enemy, name: string, fallback: number): number
	local value = e.model:GetAttribute(name)
	return if type(value) == "number" then value else fallback
end

local function armed(person: Items.Item, item: Items.Item): Arms
	local def = assert(Items.get(item.id), "a gun that isn't an item")
	local gun = assert(Gunsmith.gun(item) or def.gun and Guns.get(def.gun), `{def.id} is no gun`)
	local state = GunLoad.state(gun, person, item, nil)
	GunWear.roll(state.wear, Enemy.random(), Enemy.random())
	state.mode = table.find(gun.modes, "auto" :: Guns.FireMode) or state.mode
	return { item = item, gun = gun, state = state, refills = REFILLS }
end

local SHINES = 0.85 -- of those with a light

function Enemy.new(spec: Spec): Enemy
	local kind = Kinds.get(spec.kind)
	local sort = spec.squad.sort or Enemy.random()
	spec.squad.sort = sort
	local person, gunItem, uniform, head =
		Kit.make(kind, spec.danger, Enemy.random, newUid, workspace:GetAttribute("Dark") == true, sort)
	local parts: { [string]: Items.Item } = person.parts or {}
	local bladeItem = parts.melee :: Items.Item?
	local character = Kinds.character(kind, uniform)
	local bladeDef = if bladeItem then Items.get(bladeItem.id) else nil
	local body = Body.make(spec.kind, spec.at, spec.parent, Enemy.random)
	body.model:SetAttribute("Stance", Kinds.stance(kind, uniform))

	local anchor = Instance.new("Attachment")
	anchor.Name = "Facing"
	anchor.Parent = body.root
	local turn = Instance.new("AlignOrientation")
	turn.Mode = Enum.OrientationAlignmentMode.OneAttachment
	turn.Attachment0 = anchor
	turn.Responsiveness = 20
	turn.MaxAngularVelocity = EASE
	turn.MaxTorque = 1e6
	turn.CFrame = body.root.CFrame.Rotation
	turn.Enabled = false
	turn.Parent = body.root

	local arms = if gunItem then armed(person, gunItem) else nil
	local skill = Kinds.tuned(
		if spec.green then Kinds.drafted() else Kinds.skill(kind, spec.danger, Enemy.random),
		character
	)
	local plain = if arms then Guns.get(arms.gun.id) else nil
	local e: Enemy = {
		model = body.model,
		humanoid = body.humanoid,
		root = body.root,
		head = body.head,
		kind = kind,
		skill = if arms and plain then Builds.used(skill, arms.gun, plain) else skill,
		zone = spec.zone,
		mind = Mind.new(kind, spec.at, spec.squad, character),
		squad = spec.squad,
		walker = Walker.new(body.humanoid, body.root),
		gunner = Gunner.new(body.root.CFrame.LookVector, dice:NextNumber(0, 1000)),
		route = Routes.new(spec.patrol),
		turn = turn,
		person = person,
		arms = arms,
		light = arms ~= nil and #Lamps.of(arms.item, arms.gun) > 0,
		glimpseAt = 0,
		shines = dice:NextNumber() < SHINES,
		careless = kind.nature == "shift" or kind.ward ~= nil or dice:NextNumber() < CARELESS,
		lamp = nil,
		blade = if bladeDef and bladeDef.melee then Melee.get(bladeDef.melee) else nil,
		swingTill = 0,
		swungAt = 0,
		steps = false,
		meal = nil,
		laid = 0,
		raps = false,
		lootTill = nil,
		heals = kind.heals,
		healTill = nil,
		throwing = nil,
		words = 0,
		joltTill = 0,
		busyTill = 0,
		blindTill = 0,
		deafTill = 0,
		order = nil,
		thinkAt = os.clock() + Enemy.random(),
		thoughtAt = os.clock(),
		far = false,
		pace = 0,
		reelTill = 0,
		jammedAt = nil,
		shutAt = nil,
		out = nil,
		outs = 0,
	}
	local worn: { Items.Item } = {}
	for _, item in parts do
		table.insert(worn, item)
	end
	Health.add(body.model, kind.tough)
	Health.setArmor(body.model, worn)
	Carry.add(body.model)
	body.model:SetAttribute("Head", head)
	Wear.follow(body.model, person, uniform)
	body.model:SetAttribute("Low", true)
	local light = HeadLight.of(Worn.list(person))
	if light and HeadLight.kinds[light].work then
		e.lamp = light
		body.model:SetAttribute("HeadLight", light)
	end
	if gunItem then
		Carry.arm(body.model, gunItem)
		body.model:SetAttribute("Holding", gunItem.id)
	end
	e.lamp = body.model:GetAttribute("HeadLight") :: string?
	if spec.to then
		Mind.sent(e.mind, Enemy.world(e), spec.to)
	end
	return e
end

local PLACES, MOVED = 5, 6 -- places it looks at the way to, and studs after which that no longer counts

local function feet(e: Enemy): Vector3
	return e.root.Position - Vector3.new(0, e.humanoid.HipHeight + e.root.Size.Y / 2, 0)
end

Enemy.all = {} :: { Enemy } -- the living ones, set by Ai

-- Everybody else of its side around a place, and where they are going.
local function near(e: Enemy, at: Vector3, reach: number): { Cover.Other }
	local list = {}
	for _, other in Enemy.all do
		if other ~= e and not Kinds.rivals(e.kind, other.kind) then
			local stands = feet(other)
			local goal = if other.order then other.order.move else nil
			if (stands - at).Magnitude < reach or (goal and (goal - at).Magnitude < reach) then
				table.insert(list, { at = stands, goal = goal })
			end
		end
	end
	return list
end

-- Where its round leads next. Straight back is the last thing it does, and the real
-- way there tells, not where it lies: so this takes a moment, nil until then.
local function nextPlace(e: Enemy): Vector3?
	local at, route = feet(e), e.route
	local came = Squad.came(e.mind.squad, e.mind)
	if came == nil then
		return Routes.next(route, at, Enemy.random)
	end
	local onward = e.onward
	if onward == nil or (onward.done and (onward.at - at).Magnitude > MOVED) then
		local order = Routes.order(route, at, Enemy.random, came)
		local new: Onward = { at = at, to = order[1], done = false }
		e.onward, onward = new, new
		local goals = {}
		for i = 1, math.min(#order, PLACES) do
			goals[i] = route.points[order[i]]
		end
		task.spawn(function()
			local first = Walker.leads(e.root.Position, came, goals)
			new.to, new.done = if first then order[first] else new.to, true
		end)
	end
	if onward == nil or not onward.done then
		return nil
	end
	e.onward = nil
	return if onward.to then Routes.take(route, onward.to) else nil
end

function Enemy.world(e: Enemy): Mind.World
	return {
		now = os.clock(),
		random = Enemy.random,
		dark = workspace:GetAttribute("Dark") == true,
		clear = Eyes.clear,
		ground = Eyes.ground,
		others = function(at, reach)
			return near(e, at, reach)
		end,
		thin = Eyes.thin,
		patrol = function()
			return nextPlace(e)
		end,
		body = function()
			return Bodies.near(e.model, e.head.Position)
		end,
		places = Places.near,
		haunts = Haunts.near,
		sight = function(who)
			local model = who :: Model
			local root = model.PrimaryPart
			local lamp = model:GetAttribute("Lamps")
			return {
				look = if root then root.CFrame.LookVector else Vector3.zAxis,
				busy = model:GetAttribute("HandsBusy") ~= nil
					or model:GetAttribute("Reloading") ~= nil
					or model:GetAttribute("Searching") ~= nil,
				lamp = lamp == "light" or lamp == "both" or model:GetAttribute("HeadLight") ~= nil,
			}
		end,
	}
end

-- What it does with the light off. Seeing that light come on means it knows.
local CALM: { [string]: boolean } = { patrol = true, follow = true, post = true, loot = true }

-- A gun light gives you away in the dark, a laser a little.
local LIT: { [any]: number } = { light = 0.9, both = 0.9, laser = 0.35 }

local GLIMPSE = 90 -- studs to such a spot
local SPOT = 0.35 -- how much the spot of somebody's light counts, as a noise
local WANDERS = 9 -- studs from whoever carries it to where one would guess they are

-- At night the spot of a light on a wall says that somebody is there, even
-- before one sees who.
local function glimpse(e: Enemy, p: Prey, eye: Vector3, facing: Vector3, now: number)
	if now < e.glimpseAt or Mind.inFight(e.mind, now) or Drifters.friend(p.model, e.kind.id) then
		return
	end
	local spot = Beams.spot(p.model, p.head, p.root, now)
	if spot == nil then
		return
	end
	local offset = spot - eye
	local far = offset.Magnitude
	if
		far > GLIMPSE
		or math.deg(math.acos(math.clamp(facing:Dot(offset / far), -1, 1))) > e.kind.eyes.angle / 2
	then
		return
	end
	if Eyes.sees(eye, spot) then
		e.glimpseAt = now + 2
		local angle = Enemy.random() * 2 * math.pi
		local guess = p.root.Position + Vector3.new(math.cos(angle), 0, math.sin(angle)) * WANDERS
		Mind.hear(e.mind, Enemy.world(e), nil, guess, SPOT * (1 - far / GLIMPSE / 2), e.root.Position)
	end
end

local function look(e: Enemy, prey: { Prey }, dt: number, now: number)
	local memory = e.mind.memory
	local eye, facing = e.head.Position, e.gunner.direction
	local blind = now < e.blindTill
	local sharp = Mind.sharpness(e.mind, now)
	local there: { [any]: boolean } = {}
	local dark = workspace:GetAttribute("Dark") == true
	for _, p in prey do
		there[p.model] = true
		local rate = if blind or sharp <= 0
			then 0
			else Senses.notice(e.kind.eyes, eye, facing, {
				position = p.chest.Position,
				speed = p.root.AssemblyLinearVelocity.Magnitude,
				crouched = p.model:GetAttribute("Crouched") == true,
				light = math.max(
					Glow.on(p.model, p.chest.Position, now),
					if dark then Beams.on(p.chest.Position, now) else 0,
					LIT[p.model:GetAttribute("Lamps")] or 0,
					HeadLight.seen(p.model:GetAttribute("HeadLight"))
				),
				reach = Weather.reach(),
			}) * sharp
		if rate > 0 and (Eyes.sees(eye, p.head.Position) or Eyes.sees(eye, p.chest.Position)) then
			local feetAt = p.root.Position - Vector3.new(0, 3, 0)
			Memory.see(memory, p.model, feetAt, p.root.AssemblyLinearVelocity, rate, dt, now)
		else
			Memory.unseen(memory, p.model, dt, now)
			if dark and not blind then
				glimpse(e, p, eye, facing, now)
			end
		end
	end
	for _, live in Grenades.live() do
		local offset = live.position - eye
		if live.kind == "frag" and offset.Magnitude < e.kind.eyes.range then
			local near = offset.Magnitude < ARM
			local ahead = facing:Dot(offset.Unit) > math.cos(math.rad(e.kind.eyes.angle / 2))
			if near or (ahead and not blind and Eyes.sees(eye, live.position + Vector3.new(0, 0.3, 0))) then
				Mind.grenade(e.mind, Enemy.world(e), live.position, feet(e))
			end
		end
	end
	-- Dead or gone: nothing left to look for.
	for who in table.clone(memory.contacts) do
		if not there[who] then
			Memory.forget(memory, who)
		end
	end
end

local function showLoading(e: Enemy, arms: Arms)
	GunServer.showReload(e.model, arms.state.reload)
end

-- What others see its hands do: `act` is read by everyone's screen.
local function showHands(e: Enemy, now: number, act: string?)
	local busy = if e.healTill
		then "treat"
		elseif e.throwing or now < e.busyTill then "grenade"
		elseif now < e.swingTill then "melee"
		elseif act == UP then UP
		else nil
	e.model:SetAttribute("HandsBusy", busy)
	e.model:SetAttribute("Act", act)
end

-- Pulls the pin, if there is a way to get it there.
local function startThrow(e: Enemy, throw: Mind.Throw, now: number)
	local item = Kit.grenade(e.person, throw.sort)
	local def = item and Items.get(item.id)
	local kind = def and def.grenade and GrenadeKinds.get(def.grenade)
	if item == nil or kind == nil then
		return
	end
	local plan = Throws.plan(kind, e.head.Position, throw.at, Eyes.clear)
	Mind.threw(e.mind, Enemy.world(e), throw, if plan then plan.bang else nil)
	if plan then
		Inventory.remove(e.person, item.uid)
		local letGoAt = now + GrenadeKinds.PULL + GrenadeKinds.RELEASE
		e.throwing = { kind = kind, at = throw.at, letGoAt = letGoAt, plan = plan }
		showHands(e, now, `pull {item.id}`)
	end
end

local function letGo(e: Enemy, throwing: Throwing, now: number)
	e.throwing = nil
	e.busyTill = now + GrenadeKinds.AFTER
	local head = e.head.Position
	local plan = Throws.plan(throwing.kind, head, throwing.at, Eyes.clear) or throwing.plan
	local velocity = Throws.hand(throwing.kind, head, plan, WILD, Enemy.random, Eyes.clear)
	local out = head + velocity.Unit * OUT
	showHands(e, now, if plan.toss then "toss" else "throw")
	Grenades.throw(e.model, throwing.kind.id, if Eyes.clear(head, out) then out else head, velocity)
end

local function countRounds(e: Enemy, arms: Arms)
	arms.state = GunLoad.state(arms.gun, e.person, arms.item, arms.state)
	local state = arms.state
	if arms.gun.inside then
		-- Nothing left in the pockets: it fills up in one go from what it hides.
		if state.loose == 0 and #state.spares == 0 and arms.refills > 0 then
			state.loose = 1
		end
	elseif #state.spares == 0 and arms.refills > 0 then
		state.spares, state.hefts = { arms.gun.magSize }, { state.heft }
	end
end

-- Swings at whoever stands right in front of it.
local function swing(e: Enemy, now: number)
	local blade = e.blade
	if blade == nil or now < e.swingTill + SWING_PAUSE then
		return
	end
	local heavy = Enemy.random() < 0.3
	local attack = if heavy then blade.heavy else blade.quick
	e.swungAt = now
	e.swingTill = now + attack.time
	showHands(e, now, `{if heavy then "heavy" else "swing"} {blade.id}`)
	task.delay(attack.time * Melee.IMPACT, function()
		if Health.alive(e.model) then
			MeleeServer.strike(e.model, blade, attack, e.gunner.direction, 0)
		end
	end)
end

-- Hits the hanging rail with what it has for that.
local function strike(e: Enemy, at: Vector3, now: number, slow: boolean)
	local blade = e.blade
	local wait = 0
	if blade then
		local attack = if slow then blade.heavy else blade.quick
		e.swingTill = now + attack.time
		wait = attack.time * Melee.IMPACT
		showHands(e, now, `{if slow then "rap" else "swing"} {blade.id}`)
	end
	task.delay(wait, function()
		if Health.alive(e.model) then
			Net.event("IronStruck"):FireAllClients(at)
		end
	end)
end

-- Bent over a body: after a while the best things on it are its own.
local function search(e: Enemy, at: Vector3?, now: number)
	if at == nil then
		if e.lootTill then
			e.lootTill = nil
			Bodies.leave(e.model)
		end
	elseif e.lootTill == nil then
		e.lootTill = now + SEARCH
		if not Bodies.take(e.model, at) then
			e.lootTill = nil
			Mind.searched(e.mind, now)
		end
	elseif now >= e.lootTill then
		e.lootTill = nil
		Bodies.empty(e.model, e.person)
		Mind.searched(e.mind, now)
		if e.arms then
			countRounds(e, e.arms)
		end
	end
end

function Enemy.think(e: Enemy, prey: { Prey }, now: number)
	local dt = math.min(now - e.thoughtAt, 1)
	e.thoughtAt = now
	look(e, prey, dt, now)
	local condition = Health.condition(e.model)
	local arms = e.arms
	local order = Mind.think(e.mind, Enemy.world(e), {
		position = feet(e),
		look = e.gunner.direction,
		health = condition.health,
		bleeding = condition.bleeding,
		heals = if Kit.bandage(e.person) then e.heals else 0,
		rounds = if arms then GunState.rounds(arms.state) else 0,
		magSize = if arms then arms.gun.magSize else 0,
		spares = arms ~= nil and GunState.canReload(arms.gun, arms.state),
		reloading = arms ~= nil and arms.state.reload ~= nil,
		healing = e.healTill ~= nil,
		blind = now < e.blindTill,
		grenades = {
			frag = Kit.grenade(e.person, "frag") ~= nil,
			flash = Kit.grenade(e.person, "flash") ~= nil,
			smoke = Kit.grenade(e.person, "smoke") ~= nil,
		},
		stuck = e.walker.stuck,
		armed = arms ~= nil,
		swung = now - e.swungAt,
		shut = if e.shutAt then now - e.shutAt else nil,
		reach = if arms then Gunner.reach(arms.gun.caliber) else nil,
	})
	e.order = order
	e.model:SetAttribute("Doing", order.state)
	e.model:SetAttribute("Mood", Mood.of(order))
	if arms and CALM[order.state] and arms.refills <= 0 and GunState.rounds(arms.state) == 0 then
		if not GunState.canReload(arms.gun, arms.state) then
			arms.refills = 1 -- finds one more to load in a quiet moment
			countRounds(e, arms)
		end
	end
	if e.light then
		-- Going through a cupboard takes light too, and is seen from the street.
		local walks = e.shines
			and (
				order.state == "patrol"
				or order.state == "follow"
				or order.opens ~= nil
				or order.lights == true
			)
		local dark = workspace:GetAttribute("Dark") == true
		-- By day a light helps nobody but whoever shoots at it. Only a few forget that.
		local on = if dark then walks or not CALM[order.state] else e.careless and not CALM[order.state]
		e.model:SetAttribute("Lamps", if on then "light" else nil)
	end
	if e.lamp then
		e.model:SetAttribute("HeadLight", if order.dark then nil else e.lamp)
	end
	local cap = e.model:GetAttribute("HeadLight")
	local worn = if type(cap) == "string" then HeadLight.kinds[cap] else nil
	if e.model:GetAttribute("Lamps") == "light" then
		Beams.shine(e.model, Carry.muzzle(e.model) or e.head.Position, e.gunner.direction, Beam.GUN, now)
	elseif worn then
		Beams.shine(e.model, e.head.Position, e.gunner.direction, worn.angle, now)
	else
		Beams.out(e.model)
	end
	if e.throwing == nil then
		e.model:SetAttribute("Crouched", order.crouch) -- not up or down with the pin out
	end
	local lean = if order.lean then order.lean:Dot(e.gunner.direction:Cross(Vector3.yAxis)) else 0
	e.model:SetAttribute("Lean", if math.abs(lean) > 0.5 then math.sign(lean) else 0)
	if order.say then
		-- What it shouts, without a sound. The number makes every shout a new one.
		e.words += 1
		e.model:SetAttribute("Voice", `{order.say} {e.words}`)
	end
	e.model:SetAttribute("Idle", order.idle)
	if order.strikes then
		strike(e, order.strikes, now, not order.hurries)
	end
	if order.opens and order.opens ~= e.opened then
		e.opened = order.opens
		Containers.rummage(order.opens)
	end
	local calm = order.state == "patrol"
		or order.state == "follow"
		or order.state == "post"
		or Stalk.LOW[order.state]
	e.model:SetAttribute("Low", (calm or order.pace == "run" and order.move ~= nil) and order.target == nil)
	local busy = e.throwing ~= nil or now < e.busyTill
	local up = order.state == UP
	if e.healTill == nil and not busy and up ~= (e.model:GetAttribute("Act") == UP) then
		showHands(e, now, if up then UP else nil)
	end
	if order.throw and not busy and e.healTill == nil and not (arms and arms.state.reload) then
		startThrow(e, order.throw, now)
		busy = e.throwing ~= nil
	end
	if order.heal and e.healTill == nil and e.heals > 0 and not busy then
		e.healTill = now + HEAL_TIME
		showHands(e, now, `treat {Kit.BANDAGE}`)
	end
	if arms and (order.reload or arms.state.wear.jammed) and e.healTill == nil and not busy then
		GunState.startReload(arms.gun, arms.state, now)
		showLoading(e, arms)
	end
	search(e, if e.healTill == nil and not busy then order.loot else nil, now)
end

local function finishJobs(e: Enemy, now: number)
	if e.healTill and now >= e.healTill then
		e.healTill = nil
		e.heals -= 1
		local used = Kit.bandage(e.person)
		if used then
			Inventory.remove(e.person, used.uid)
		end
		Health.patch(e.model, HEALS)
		showHands(e, now, nil)
	end
	local throwing = e.throwing
	if throwing and now >= throwing.letGoAt then
		letGo(e, throwing, now)
	elseif throwing == nil and e.busyTill > 0 and now >= e.busyTill then
		e.busyTill = 0
		showHands(e, now, nil)
	end
	local order = e.order
	local raps = order ~= nil and order.idle == "strike"
	if e.raps and not raps then
		e.raps = false
		showHands(e, now, nil)
	end
	local meal = if order and e.arms and e.healTill == nil then order.eats else nil
	if meal ~= e.meal then
		e.meal = meal
		showHands(e, now, if meal then `treat {meal}` else nil)
	end
	if e.blade and (e.arms == nil or raps) and e.healTill == nil and now >= e.swingTill then
		-- No gun in the hands, so everybody sees the blade.
		e.raps = raps
		local shown = if order and order.state == UP then UP else `{READY} {e.blade.id}`
		if e.model:GetAttribute("Act") ~= shown then
			showHands(e, now, shown)
		end
	end
	local arms = e.arms
	if arms == nil then
		return
	end
	local done = GunState.finishReload(arms.gun, arms.state, now)
	if done then
		if GunWear.lost(done) then
			GunLoad.clear(arms.item, done)
			GunWear.roll(arms.state.wear, Enemy.random(), Enemy.random())
		elseif done == "open" or done == "close" or GunLoad.ready(done, e.person, arms.item) then
			GunLoad.finish(done, e.person, arms.item)
		else
			arms.refills -= 1
			Kit.refill(arms.item, e.kind)
		end
		countRounds(e, arms)
		showLoading(e, arms)
	end
end

local LIES, RISES = 3.4, 1.3 -- seconds into a bed, and out of one
local SQUARE = 0.96 -- as straight with the back to it as somebody sits down

local function aimAt(order: Mind.Order): Gunner.Target?
	local contact = order.target
	if contact == nil or not (contact.visible or order.blind) then
		return nil
	end
	local model = contact.who :: Model
	local chest = model:FindFirstChild("UpperTorso") :: BasePart?
	local head = model:FindFirstChild("Head") :: BasePart?
	if contact.visible and chest and head then
		return {
			who = model,
			point = chest.Position,
			head = head.Position,
			velocity = contact.velocity,
			visible = true,
		}
	end
	return {
		who = model,
		point = contact.position + Cover.CHEST,
		head = nil,
		velocity = Vector3.zero,
		visible = false,
	}
end

local function shoot(
	e: Enemy,
	arms: Arms,
	muzzle: Vector3,
	target: Gunner.Target,
	others: { Enemy },
	now: number
)
	local direction = e.gunner.direction
	local distance = (target.point - muzzle).Magnitude
	local friends = {}
	for _, other in others do
		if other ~= e and not Kinds.rivals(other.kind, e.kind) then
			table.insert(friends, other.root.Position)
		end
	end
	if Gunner.inTheWay(friends, muzzle, direction, distance + BEYOND) then
		return
	end
	if not Eyes.clear(e.head.Position, muzzle) then
		-- The barrel is through a wall. If it stays there, step away from it.
		e.jammedAt = e.jammedAt or now
		return
	end
	e.jammedAt, e.outs = nil, 0
	local shut = false
	if target.visible and not Eyes.clear(muzzle, target.point) then
		-- Only the head shows from here, or nothing does.
		if target.head == nil or not Eyes.clear(muzzle, target.head) then
			-- A sill or a table: has to find a better place (Fights). Doesn't it, it
			-- shoots at what is in front of them, unless that is right at the barrel.
			local since = e.shutAt or now
			e.shutAt = since
			e.gunner.aimHead, e.gunner.peeking = true, true
			if now - since < SHUT or not Eyes.clear(muzzle, muzzle + direction * NOSE) then
				return
			end
			shut = true
		elseif not e.gunner.aimHead then
			e.gunner.aimHead, e.gunner.peeking = true, true
			return -- the barrel has to come up first
		end
		e.gunner.peeking = true
	end
	if not shut then
		e.shutAt = nil
	end
	while Gunner.ready(e.gunner) and GunState.fire(arms.gun, arms.state, now) do
		local ammo = GunLoad.fire(arms.item)
		arms.item.durability = arms.state.wear.condition
		if ammo then
			GunServer.shoot(e.model, arms.gun, ammo.id, muzzle, direction)
		end
		e.mind.shotAt = now
		Alarm.mark(target.who :: Model, now)
		Gunner.fired(e.gunner, e.skill, distance, Enemy.random)
	end
end

-- Squeezed in so that the gun is in a wall: goes straight for a free place. A
-- path is no help, there is none from in between two things.
local function stepOut(e: Enemy, now: number)
	local out = e.out
	if out then
		if now < out.till and e.healTill == nil then
			return
		end
		e.out, e.jammedAt = nil, nil
		Walker.stop(e.walker)
	end
	local since = e.jammedAt
	if since == nil or now - since < JAMMED or e.healTill then
		return
	end
	local to = Cover.out({ clear = Eyes.clear, ground = Eyes.ground }, feet(e), e.gunner.direction, e.outs)
	e.outs += 1
	e.jammedAt = nil
	if to then
		Walker.stop(e.walker)
		e.out = { to = to, till = now + OUT_TIME }
		e.humanoid:MoveTo(to)
		e.humanoid.Jump = e.outs > 2 -- something low holds it
	end
end

-- In and out of bed. For the game the body stays where it sat down on the edge, held
-- there and in nobody's way; everything that can be seen and hit lies in the bed
-- (View/Posture). True as long as it isn't on its feet.
local function beds(e: Enemy, order: Mind.Order, dt: number): boolean
	local to = if e.healTill == nil then order.lies else nil
	if e.laid == 0 then
		local out = if to and order.look then (order.look - e.root.Position) * Vector3.new(1, 0, 1) else nil
		if out == nil or out.Magnitude < 1 or e.root.AssemblyLinearVelocity.Magnitude > 1 then
			return false
		elseif not e.far and e.root.CFrame.LookVector:Dot(out.Unit) < SQUARE then
			return false -- turns its back to the bed first
		end
		e.root.Anchored = true
		e.root.CFrame = CFrame.lookAt(e.root.Position, e.root.Position + out)
		e.root.CollisionGroup = "Debris"
		e.model:SetAttribute("Bed", to)
	end
	e.laid = math.clamp(e.laid + (if to then dt / LIES else -dt / RISES), 0, 1)
	local shown = math.ceil(e.laid * 8 - 1e-6) / 8
	if shown == 0 then
		e.laid = 0
		e.root.CollisionGroup = "Enemies"
		e.root.Anchored = false
		e.model:SetAttribute("Laid", nil)
		e.model:SetAttribute("Bed", nil)
		return false
	elseif attribute(e, "Laid", 0) ~= shown then
		e.model:SetAttribute("Laid", shown)
	end
	return true
end

-- Every frame: walk, turn, aim, shoot. `others` are all living enemies.
function Enemy.step(e: Enemy, others: { Enemy }, dt: number, now: number)
	local order = e.order
	if order == nil then
		return
	end
	finishJobs(e, now)
	if (e.laid > 0 or order.lies) and beds(e, order, dt) then
		Walker.stop(e.walker)
		e.pace = 0
		return
	end
	local pace = if order.crouch then CROUCH_SPEED else SPEED[order.pace]
	if e.model:GetAttribute("HurtNoSprint") then
		pace = math.min(pace, SPEED.jog)
	end
	pace *= attribute(e, "HurtSpeed", 1)
	if now < e.reelTill then
		pace = math.min(pace, SLOWEST)
	end
	local moves = (order.move ~= nil or e.out ~= nil) and e.healTill == nil
	local left = Walker.left(e.walker)
	if left and moves then
		pace = math.min(pace, math.sqrt(2 * LOSE * 0.6 * left)) -- no dead stop at the end
	end
	-- Nobody has their full speed at once.
	e.pace = Ease.approach(
		e.pace,
		if moves then pace else 0,
		(if moves and pace > e.pace then GAIN else LOSE) * dt
	)
	local speed = math.max(e.pace, SLOWEST)
	if math.abs(speed - e.humanoid.WalkSpeed) > 0.4 or speed == pace then
		e.humanoid.WalkSpeed = speed
	end
	stepOut(e, now)
	if e.out == nil then
		e.walker.storms = order.pace ~= "walk" and Mind.inFight(e.mind, now)
		-- With the pin out he stands still, or it goes somewhere else than he thought.
		local still = e.healTill ~= nil or e.throwing ~= nil and order.state ~= "dodge"
		local to = if still then nil else order.move
		if to and order.near then
			Walker.stop(e.walker)
			e.humanoid:MoveTo(to)
		else
			if e.steps then
				e.humanoid:MoveTo(e.root.Position) -- not on to where the last step went
			end
			Walker.step(e.walker, to, now)
		end
		e.steps = to ~= nil and order.near == true
	end
	if e.far then
		e.humanoid.AutoRotate, e.turn.Enabled = true, false
		return
	end

	local velocity = e.root.AssemblyLinearVelocity * Vector3.new(1, 0, 1)
	local arms = e.arms
	local busy = e.healTill ~= nil or e.throwing ~= nil or now < math.max(e.busyTill, e.joltTill)
	local target = if busy then nil else aimAt(order)
	if target == nil then
		e.jammedAt, e.shutAt = nil, nil
	end
	local muzzle = Carry.muzzle(e.model, if target then target.point else nil) or e.head.Position
	local toward = if e.throwing
		then e.throwing.at - e.head.Position
		elseif order.look then order.look - e.head.Position
		elseif velocity.Magnitude > 1 then velocity
		else e.gunner.direction * Vector3.new(1, 0.2, 1)
	if toward.Magnitude < 0.1 then
		toward = e.root.CFrame.LookVector
	end
	-- With somebody close to the barrel its end is no good to aim from: every turn
	-- of the body moves it past them.
	local near = target ~= nil and (target.point - e.head.Position).Magnitude < BESIDE
	local pull = Gunner.step(e.gunner, e.skill, {
		eye = if near then e.head.Position - SHOULDER else muzzle,
		look = toward,
		target = target,
		speed = velocity.Magnitude,
		shake = attribute(e, "HurtShake", 1) - 1,
		bulletSpeed = if arms then arms.gun.muzzleSpeed else 1000,
		fight = Mind.inFight(e.mind, now),
		unaware = target ~= nil and e.gunner.who ~= target.who and (order.warns or Alarm.unaware(
			target.who :: Model,
			e.head.Position,
			e.model:GetAttribute("Lamps") ~= nil or e.model:GetAttribute("HeadLight") ~= nil,
			now
		)),
		slow = if order.sweep then Sweep.SPEED else nil,
	}, dt, Enemy.random)

	-- The body turns with the gun.
	local fighting = target ~= nil or order.target ~= nil
	if fighting ~= e.fighting then
		e.fighting = fighting
		e.turn.MaxAngularVelocity = if fighting then FIGHT else EASE
	end
	local direction = e.gunner.direction
	local level = direction * Vector3.new(1, 0, 1)
	if level.Magnitude > 0.05 then
		e.humanoid.AutoRotate, e.turn.Enabled = false, true
		local facing = level.Unit
		if facing:Dot(e.turn.CFrame.LookVector) < TURN_STEP then
			e.turn.CFrame = CFrame.lookAt(Vector3.zero, facing)
		end
	end
	local pitch = math.deg(math.asin(math.clamp(direction.Y, -1, 1)))
	if math.abs(pitch - attribute(e, "Pitch", 0)) >= PITCH_STEP then
		e.model:SetAttribute("Pitch", pitch)
	end
	if arms and pull and target then
		shoot(e, arms, muzzle, target, others, now)
	elseif order.strike and not busy then
		swing(e, now)
	end
end

function Enemy.hurt(e: Enemy, by: Model?, now: number)
	if e.kind.tough <= REELS and now > e.reelTill + FOOTING then
		e.reelTill = now + REEL
	end
	Gunner.flinch(e.gunner, e.skill)
	local from = by and by.PrimaryPart
	Mind.hurt(e.mind, Enemy.world(e), by, if from then from.Position else nil, feet(e))
	e.thinkAt = math.min(e.thinkAt, now + 0.15) -- wakes up at once
end

-- A door flew open beside it: `hard` is 1 when it hit them, less when they only
-- jumped.
function Enemy.jolt(e: Enemy, hard: number, now: number)
	if e.kind.tough <= REELS and hard >= 1 then
		e.reelTill = math.max(e.reelTill, now + REEL)
	end
	Gunner.flinch(e.gunner, e.skill)
	e.joltTill = math.max(e.joltTill, now + JOLT * hard)
end

-- A flash went off: how badly it hits bare eyes and ears, each 0 to 1.
function Enemy.dazzle(e: Enemy, eyes: number, ears: number, now: number)
	eyes, ears = eyes * Flash.through(e.person), ears * Hearing.bangs(e.person)
	e.deafTill = math.max(e.deafTill, now + Flash.DEAF * ears)
	if eyes > 0.1 then
		e.blindTill = math.max(e.blindTill, now + Flash.BLIND * eyes)
		Gunner.flinch(e.gunner, e.skill)
		e.thinkAt = now
	end
end

-- Stops being an enemy. The body stays where it fell.
function Enemy.finish(e: Enemy)
	Mind.leave(e.mind)
	Walker.stop(e.walker)
	Bodies.leave(e.model)
	e.turn:Destroy()
	e.model:SetAttribute("Doing", nil)
	e.model:SetAttribute("Mood", nil)
	-- The lamp dies with him: from far off that is how it shows.
	e.model:SetAttribute("Lamps", nil)
	e.model:SetAttribute("HeadLight", nil)
	Beams.out(e.model)
end

return Enemy
