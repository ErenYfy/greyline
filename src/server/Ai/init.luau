--!strict
-- The enemies of a raid. Runs every living one, passes on noises, and leaves
-- their belongings on the body when they die.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Bodies = require("@self/Bodies")
local Director = require("@self/Director")
local Enemy = require("@self/Enemy")
local Eyes = require("@self/Eyes")
local Climb = require(ReplicatedStorage.Shared.Climb)
local Containers = require("./Containers")
local DoorPlan = require(ReplicatedStorage.Shared.Map.Doors)
local Doors = require("./Doors")
local Drifters = require("./Drifters")
local Alarm = require("@self/Alarm")
local Haunts = require("@self/Haunts")
local Flash = require(ReplicatedStorage.Shared.Grenades.Flash)
local Grenades = require("./Grenades")
local GunServer = require("./GunServer")
local Weather = require("./Weather")
local Guns = require(ReplicatedStorage.Shared.Guns)
local GunSounds = require(ReplicatedStorage.Shared.Guns.Sounds)
local Health = require("./Health")
local InventoryServer = require("./InventoryServer")
local Kinds = require(ReplicatedStorage.Shared.Ai.Kinds)
local Kit = require(ReplicatedStorage.Shared.Ai.Kit)
local Loot = require("./Loot")
local Mind = require(ReplicatedStorage.Shared.Ai.Mind)
local Marks = require(ReplicatedStorage.Shared.Map.Marks)
local Waves = require(ReplicatedStorage.Shared.Ai.Waves)
local Senses = require(ReplicatedStorage.Shared.Ai.Senses)
local Squad = require(ReplicatedStorage.Shared.Ai.Squad)

local Ai = {}

local THINK = 0.2 -- seconds between thoughts near players
local THINK_FAR = 1
local FAR = 480 -- studs from every player: nobody can see it closely
local RAYS = 220 -- per frame, for all of them together
local STEPS = 0.5
local RISES = 0.05 -- seconds between looks at who gets over something
local BULLET = 1500 -- studs a passing shot is followed
local FEW = 6 -- foes looked at in one thought
local DEAFENS = 45 -- studs at which a flash still rings in the ears
local DRAWN = 90 -- studs from which others come to a fight that isn't theirs; the rest only listen
local STRAY = 120 -- studs from which a bullet of theirs still bothers anybody
local FOES = 200 -- studs at which the two sides start on each other
local NEWS = 8 * 60 -- seconds a death is still worth a walk
local CRACK = 9 -- studs from the ear at which a passing bullet is noticed
local STARTLED = 0.6 -- seconds between two times someone ducks
local DOORS: { [Doors.How]: number } = {
	hand = Senses.LOUDNESS.door,
	eased = Senses.LOUDNESS.doorEased,
	kick = Senses.LOUDNESS.doorKick,
	burst = Senses.LOUDNESS.doorBurst,
	key = Senses.LOUDNESS.key,
}
local KNOWN = 0.15 -- of a shot is what friends still go and look at
local PALE = 0.65 -- of what a flare or light stick is noticed by is lost in daylight

local folder: Folder
local alive: { Enemy.Enemy } = {}
Enemy.all = alive
local byModel: { [Model]: Enemy.Enemy } = {}
local divided = false -- people of both sides are out there
local lastDeath: { at: Vector3, when: number }? = nil

local function prey(): { Enemy.Prey }
	local list = {}
	local models = Health.sleepers()
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(models, player.Character)
		end
	end
	for _, model in models do
		if Health.alive(model) and not Health.sheltered(model) then
			local head = model:FindFirstChild("Head") :: BasePart?
			local chest = model:FindFirstChild("UpperTorso") :: BasePart?
			local root = model:FindFirstChild("HumanoidRootPart") :: BasePart?
			if head and chest and root then
				table.insert(list, { model = model, head = head, chest = chest, root = root })
			end
		end
	end
	return list
end

-- `who` is known by the noise: where it comes from is where they are.
local function noise(position: Vector3, loudness: number, maker: Enemy.Enemy?, who: Model?, shot: boolean?)
	local now = os.clock()
	local target = if shot and maker and maker.order then maker.order.target else nil
	-- Also the last rounds of a burst, when he is dead already.
	local brawl = target ~= nil and (target.who :: Model):GetAttribute("Enemy") ~= nil
	for _, e in alive do
		if e == maker or (maker and maker.squad == e.squad) or now < e.deafTill then
			continue
		end
		-- Friends may make noise. Shots they go and look at, knowing nobody's name.
		local whom = who
		if who and Drifters.friend(who, e.kind.id) then
			if loudness < Senses.LOUDNESS.shot * KNOWN then
				continue
			end
			whom = nil
		end
		local ear = e.head.Position
		local distance = (ear - position).Magnitude
		if brawl and distance > DRAWN then
			-- Otherwise one shot between them empties the whole town.
			Mind.listens(e.mind, now)
			continue
		end
		if distance >= loudness * e.kind.eyes.ears then
			continue
		end
		local from = position + Vector3.new(0, 2, 0)
		local walls = Eyes.walls(ear, from)
		local strength = Senses.heard(e.kind.eyes, loudness * Weather.hearing(), distance, walls)
		if strength > 0 then
			local angle = Enemy.random() * 2 * math.pi
			local off = Senses.doubt(strength, distance) * math.sqrt(Enemy.random())
			local guess = position + Vector3.new(math.cos(angle), 0, math.sin(angle)) * off
			local most = if Marks.small() then Waves.SMALL.pull else nil
			Mind.hear(e.mind, Enemy.world(e), whom, guess, strength, e.root.Position, most)
			if whom and shot and workspace:GetAttribute("Dark") == true and Eyes.clear(from, ear) then
				Mind.flash(e.mind, now, whom, position, ear, e.gunner.direction, loudness)
			end
		end
	end
end

-- A noise at `position` that carries `loudness` studs in the open. `by` is the
-- character that made it, if any. Senses.LOUDNESS has the usual values.
function Ai.hear(position: Vector3, loudness: number, by: Model?, shot: boolean?)
	local maker = if by then byModel[by] else nil
	noise(position, loudness, maker, if maker then nil else by, shot)
end

-- Somebody else struck the rail that only the Foreman strikes. The others take it
-- for him and keep away.
function Ai.iron(position: Vector3)
	for _, e in alive do
		if os.clock() >= e.deafTill then
			Mind.struck(e.mind, Enemy.world(e), e.root.Position, position)
		end
	end
end

-- Everyone hears it, some are blinded. Nobody knows who threw it.
local function onBang(kind: string, position: Vector3, by: Model?)
	local maker = if by then byModel[by] else nil
	local loud = (Senses.LOUDNESS :: { [string]: number })[kind]
	if kind == "flare" or kind == "stick" then
		loud *= 1 - PALE * Weather.light()
	end
	noise(position, loud, maker, nil)
	if kind == "frag" then
		for _, e in alive do
			Mind.bang(e.mind, position)
		end
	end
	if kind ~= "flash" then
		return
	end
	local now = os.clock()
	for _, e in alive do
		local eye = e.head.Position
		if not Eyes.sees(eye, position + Vector3.new(0, 0.4, 0)) then
			continue
		end
		-- Friends of whoever threw it knew it was coming.
		local ready = if maker and maker.squad == e.squad then 0.25 else 1
		Enemy.dazzle(
			e,
			Flash.exposure(eye, e.gunner.direction, position) * ready,
			Flash.deafness((eye - position).Magnitude, DEAFENS) * ready,
			now
		)
	end
end

-- A shot past the right ear, or below 0 the left one. Every screen makes them
-- duck (View/Reflex); not again before they are up.
local function startle(e: Enemy.Enemy, origin: Vector3, direction: Vector3, now: number)
	local last = e.model:GetAttribute("Startled")
	if type(last) == "number" and now - math.abs(last) < STARTLED then
		return
	end
	local ear = e.root.CFrame:PointToObjectSpace(e.head.Position)
	local from = e.root.CFrame:PointToObjectSpace(origin)
	local past = from + e.root.CFrame:VectorToObjectSpace(direction) * (ear - from).Magnitude
	e.model:SetAttribute("Startled", if past.X < ear.X then -now else now)
end

local function onShot(by: Model, gun: Guns.Gun, origin: Vector3, direction: Vector3, loud: number)
	local _, _, carries = GunSounds.fired(gun.sounds, loud)
	Ai.hear(origin, Senses.shot(carries), by, true)
	local shooter = byModel[by]
	if shooter == nil then
		Alarm.mark(by, os.clock())
	end
	if shooter and not divided then
		return
	end
	local stop = Eyes.stop(origin, origin + direction * BULLET)
	local reach = if stop then (stop - origin).Magnitude else BULLET
	for _, e in alive do
		-- A round that went astray between others doesn't bring somebody from two streets away.
		local theirs = shooter ~= nil
			and (not Kinds.rivals(shooter.kind, e.kind) or (e.root.Position - origin).Magnitude > STRAY)
		if theirs then
			continue
		end
		local miss = Senses.passing(origin, direction, reach, e.head.Position)
		if miss and miss < CRACK and not Drifters.friend(by, e.kind.id) then
			Mind.nearMiss(e.mind, Enemy.world(e), by, origin, e.root.Position)
			startle(e, origin, direction, os.clock())
		end
	end
end

-- Where a player died or killed someone, others come and have a look.
local function toll(model: Model, death: Health.Death)
	local killer = death.by and Players:GetPlayerFromCharacter(death.by)
	local root = model.PrimaryPart
	if root == nil or (death.player == nil and killer == nil) then
		return
	end
	lastDeath = { at = root.Position, when = os.clock() }
	for _, e in alive do
		if e.model ~= model then
			Mind.toll(e.mind, root.Position)
		end
	end
end

local function onDeath(model: Model, death: Health.Death)
	toll(model, death)
	local e = byModel[model]
	if e == nil then
		return
	end
	byModel[model] = nil
	table.remove(alive, table.find(alive, e))
	Enemy.finish(e)
	local held = e.throwing
	if held then
		-- The pin is out already.
		Grenades.throw(model, held.kind.id, e.root.Position, Vector3.zero)
	end
	local function at(): Vector3
		return e.root.Position
	end
	if death.by and byModel[death.by] then
		Kit.spent(e.person, Enemy.random)
	end
	InventoryServer.open(e.person, at)
	Loot.body(e.person, model, at)
	Bodies.add(e.person.uid, at)
end

-- What hands are at makes a noise for as long as they are at it.
local function busy(model: Model): number?
	local act = model:GetAttribute("Act")
	if model:GetAttribute("Reloading") then
		return Senses.LOUDNESS.reload
	elseif type(act) == "string" and (string.find(act, "^treat") or string.find(act, "^place")) then
		return Senses.LOUDNESS.treat
	elseif model:GetAttribute("Searching") then
		return Senses.LOUDNESS.search
	elseif type(act) == "string" and string.find(act, "^pull") then
		return Senses.LOUDNESS.gear
	end
	return nil
end

-- Kit that moves: another gun in the hands, lying down or getting up, goggles, a visor.
local KIT = { "Holding", "Prone", "NightVisionDown", "VisorDown" }
local kits: { [Model]: string } = setmetatable({}, { __mode = "k" }) :: any

local function shifts(model: Model): boolean
	local now = ""
	for _, name in KIT do
		now ..= `{model:GetAttribute(name)} `
	end
	local before = kits[model]
	kits[model] = now
	return before ~= nil and before ~= now
end

local function footsteps(list: { Enemy.Prey })
	for _, p in list do
		local speed = (p.root.AssemblyLinearVelocity * Vector3.new(1, 0, 1)).Magnitude
		local loudness = Senses.steps(
			speed,
			p.model:GetAttribute("Crouched") == true,
			p.model:GetAttribute("LoadShare") :: number?,
			if speed > 1 then Eyes.floor(p.root) else nil
		)
		if loudness then
			Ai.hear(p.root.Position, loudness, p.model)
		end
		local hands = busy(p.model)
		if shifts(p.model) then
			hands = math.max(hands or 0, Senses.LOUDNESS.gear)
		end
		if hands then
			Ai.hear(p.root.Position, hands, p.model)
		end
	end
end

local rises: { [Model]: { rise: Climb.Rise, at: Vector3 } } = {}

-- Getting over a wall is heard too, and coming down, by how fast the body really moves.
local function climbs(list: { Enemy.Prey }, dt: number)
	local before = rises
	rises = {}
	for _, p in list do
		local at = p.root.Position
		local last = before[p.model] or { rise = Climb.rise(), at = at }
		local way = at - last.at
		last.at = at
		rises[p.model] = last
		local loud = Climb.noise(last.rise, way.Y, (way * Vector3.new(1, 0, 1)).Magnitude, dt)
		if loud then
			Ai.hear(at, loud, p.model)
		end
		local fell = Climb.landed(last.rise, way.Y, dt)
		local load = p.model:GetAttribute("LoadShare") :: number?
		local lands = fell and Senses.landing(fell, load, Eyes.floor(p.root))
		if lands then
			Ai.hear(at, lands, p.model)
		end
	end
end

local function nearest(e: Enemy.Enemy, list: { Enemy.Prey }): number
	local best = math.huge
	for _, p in list do
		best = math.min(best, (p.root.Position - e.root.Position).Magnitude)
	end
	return best
end

-- The other side's people close by, for this one to shoot at.
local function foes(e: Enemy.Enemy): { Enemy.Prey }
	local list = {}
	for _, other in alive do
		if Kinds.rivals(e.kind, other.kind) then
			local away = (other.root.Position - e.root.Position).Magnitude
			local chest = other.model:FindFirstChild("UpperTorso")
			if away < FOES and chest and chest:IsA("BasePart") then
				table.insert(
					list,
					{ model = other.model, head = other.head, chest = chest, root = other.root }
				)
			end
		end
	end
	return list
end

-- Everyone but the drifter players this one lets be.
local function strangers(e: Enemy.Enemy, list: { Enemy.Prey }): { Enemy.Prey }
	local left = {}
	for _, p in list do
		if not Drifters.friend(p.model, e.kind.id) then
			table.insert(left, p)
		end
	end
	return left
end

-- Those who waited longest think first, until this frame has done enough.
local function thinkAll(list: { Enemy.Prey }, now: number)
	local due = {}
	local friends = false
	local sides: { [string]: boolean } = {}
	for _, p in list do
		friends = friends or Drifters.friend(p.model, "drifter")
	end
	for _, e in alive do
		sides[e.kind.side] = true
		if now >= e.thinkAt then
			table.insert(due, e)
		end
	end
	divided = sides.cordon == true and sides.halvard == true
	table.sort(due, function(a: Enemy.Enemy, b: Enemy.Enemy): boolean
		return a.thinkAt < b.thinkAt
	end)
	for _, e in due do
		if Eyes.rays >= RAYS then
			return
		end
		e.far = nearest(e, list) > FAR
		e.thinkAt = now + (if e.far then THINK_FAR else THINK)
		local prey = if friends then strangers(e, list) else list
		if divided and not e.far then
			prey = table.clone(prey)
			table.move(foes(e), 1, FEW, #prey + 1, prey)
		end
		Enemy.think(e, prey, now)
		local order = e.order
		if order and order.say == "call" and order.look then
			Director.help(e, order.look)
		end
	end
end

-- The raid goes on after its server went down, see RaidFlow.
Ai.quiet = Director.quiet

-- A door flies open: whoever stands behind it gets it in the face, and the
-- others in that room lose a moment.
local function burstIn(hits: (at: Vector3) -> number, middle: Vector3, by: Model)
	local mine, now = byModel[by], os.clock()
	for _, e in alive do
		local at = e.root.Position
		if e == mine or (mine and mine.kind.side == e.kind.side) then
			continue
		elseif hits(at) > 0 then
			Enemy.jolt(e, 1, now)
		elseif (at - middle).Magnitude < DoorPlan.KICK.FLINCH and Eyes.clear(e.head.Position, middle) then
			Enemy.jolt(e, 0.45, now)
		end
	end
end

function Ai.start()
	folder = Instance.new("Folder")
	folder.Name = "Enemies"
	folder.Parent = workspace
	Eyes.ignore(folder)
	Haunts.start()
	GunServer.onShot(onShot)
	Health.onHurt(function(model, by)
		local e = byModel[model]
		if e then
			if by then
				Drifters.turn(by)
			end
			-- A friend's stray bullet doesn't make them an enemy.
			local shooter = if by then byModel[by] else nil
			local friend = shooter ~= nil and not Kinds.rivals(shooter.kind, e.kind)
			Enemy.hurt(e, if friend then nil else by, os.clock())
		end
	end)
	Health.onDeath(onDeath)
	Grenades.onBang(onBang)
	Doors.onUse(function(position, by, how)
		Ai.hear(position, DOORS[how], by)
	end)
	Doors.onBurst(burstIn)
	Containers.onOpen(function(position)
		Ai.hear(position, Senses.LOUDNESS.drawer)
	end)
	InventoryServer.onBody(function(body, _, at)
		Bodies.add(body.uid, at)
	end)

	task.spawn(function()
		while true do
			for _, e in Director.step(os.clock(), prey(), alive, folder) do
				table.insert(alive, e)
				byModel[e.model] = e
				local news = lastDeath
				if news and os.clock() - news.when < NEWS then
					Mind.toll(e.mind, news.at)
				end
			end
			for _, e in Director.left(os.clock(), prey(), alive) do
				table.remove(alive, table.find(alive, e))
				byModel[e.model] = nil
				Squad.leave(e.squad, e.mind) -- nobody looks for him
				Enemy.finish(e)
				e.model:Destroy()
			end
			task.wait(1)
		end
	end)
	local stepAt, risen = 0, 0
	RunService.Heartbeat:Connect(function(dt)
		local now = os.clock()
		Eyes.rays = 0
		local list = prey()
		if now >= stepAt then
			stepAt = now + STEPS
			footsteps(list)
		end
		risen += dt
		if risen >= RISES then
			climbs(list, risen)
			risen = 0
		end
		thinkAll(list, now)
		for _, e in alive do
			Enemy.step(e, alive, dt, now)
		end
	end)
end

return Ai
