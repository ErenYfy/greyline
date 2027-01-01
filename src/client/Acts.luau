--!strict
-- Moves the bodies of everybody else: walking, lying down, aiming, loading,
-- throwing, treating wounds. The server only says what is going on, in the
-- character's attributes; the motion itself is made on each screen, on top of
-- the pose the server gave the body to be hit in (Server/Carry).
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local ActPose = require(ReplicatedStorage.Shared.View.ActPose)
local Bipods = require(ReplicatedStorage.Shared.Guns.Bipods)
local BodyMotion = require(ReplicatedStorage.Shared.View.BodyMotion)
local BodyPose = require(ReplicatedStorage.Shared.View.BodyPose)
local Cues = require(ReplicatedStorage.Shared.Cues)
local Climb = require(ReplicatedStorage.Shared.Climb)
local ClimbPose = require(ReplicatedStorage.Shared.View.ClimbPose)
local Grenades = require(ReplicatedStorage.Shared.Grenades)
local GunParts = require(ReplicatedStorage.Shared.View.GunParts)
local GunSoundList = require(ReplicatedStorage.Shared.Guns.Sounds)
local Guns = require(ReplicatedStorage.Shared.Guns)
local Gunsmith = require(ReplicatedStorage.Shared.Gunsmith)
local HandPose = require(ReplicatedStorage.Shared.View.HandPose)
local HandSounds = require(ReplicatedStorage.Shared.HandSounds)
local ItemView = require("./ItemView")
local Items = require(ReplicatedStorage.Shared.Items)
local KickPose = require(ReplicatedStorage.Shared.View.KickPose)
local Melee = require(ReplicatedStorage.Shared.Melee)
local Movement = require(ReplicatedStorage.Shared.Movement)
local Net = require(ReplicatedStorage.Shared.Net)
local Posture = require(ReplicatedStorage.Shared.View.Posture)
local Reflex = require(ReplicatedStorage.Shared.View.Reflex)
local Reloads = require(ReplicatedStorage.Shared.View.Reloads)
local Senses = require(ReplicatedStorage.Shared.Ai.Senses)
local Sfx = require("./Sfx")
local Size = require(ReplicatedStorage.Shared.Guns.Size)
local Sounds = require(ReplicatedStorage.Shared.Sounds)
local Speed = require(ReplicatedStorage.Shared.Speed)
local Using = require(ReplicatedStorage.Shared.Health.Using)
local Written = require(ReplicatedStorage.Shared.Gunsmith.Written)

local Acts = {}

local FAR = 450 -- studs; beyond this a body stands the way the server put it
local AGAIN = 0.5 -- seconds between looks for bodies that weren't complete
local WIDER = math.rad(12) -- a body can stick into the picture from beside it
-- Studs each of these is heard over.
local LOADING = Senses.carries(Senses.LOUDNESS.reload)
local TREATS = Senses.carries(Senses.LOUDNESS.treat)
local SEARCH = Senses.carries(Senses.LOUDNESS.search)
local MOVES = Senses.carries(Senses.LOUDNESS.gear)
local RUMMAGE, RUMMAGES = 0.4, 1.7 -- volume of hands in a bag, and seconds from one time to the next
local PALM = Vector3.new(0, -0.15, 0) -- of a hand, from its middle
local WALL, WALLS = 2.8, 0.4 -- studs a hand finds a wall in, and seconds between two looks for it
local STRUCK = 3.2 -- studs from the middle of a body a hit on it can be
local SMALL, UNSEEN = 90, 190 -- studs at which small moves begin to fade, and are gone
local RING_OFF = HandPose.RING_OFF * ActPose.PULL -- seconds

-- What a leader's hand does while calling something (`Voice` says what).
local SIGNALS: { [string]: ActPose.Signal } = {
	charge = "wave",
	go = "wave",
	bomb = "wave",
	ready = "knock",
	lost = "knock",
	clear = "knock",
	here = "wave",
	call = "radio",
	there = "point",
}

type Joint = { motor: Motor6D, rest: CFrame }
type Held = {
	mount: BasePart,
	gun: Guns.Gun, -- as big as it is drawn (Guns/Size)
	pieces: { { weld: Weld, part: BasePart, rest: CFrame } },
	legs: { { weld: Weld, part: BasePart, rest: CFrame, size: Vector3, name: string } }, -- of a bipod
	down: number?, -- 0 to 1, how far those are out
	moved: boolean,
}
type Actor = {
	character: Model,
	root: BasePart,
	chest: BasePart,
	joints: { [string]: Joint },
	turns: { [Motor6D]: CFrame }, -- as they were set last
	motion: BodyMotion.Motion,
	reflex: Reflex.Reflex,
	solved: BodyPose.Output?, -- how they stood last
	near: number, -- 1 close by to 0 far away
	last: CFrame,
	waited: number,
	still: boolean, -- out of sight, so just as the server put it
	held: Held?,
	verb: string?,
	id: string,
	since: number,
	signal: ActPose.Signal?,
	beats: { number }, -- of a signal that is knocked
	signalAt: number,
	item: ItemView.ItemView?,
	reloadAt: number,
	reloadKind: string?,
	climb: Climb.Told?, -- getting over a wall, since then
	climbAt: number,
	kickedAt: number, -- a leg went for a door
	quiet: (() -> ())?,
	rummage: number, -- counts the times they began or stopped searching
	wall: number?, -- studs to the one a hand lies on
	walledAt: number, -- when that was looked up
	toldAt: number, -- when it last told the others that it sees somebody
	connections: { RBXScriptConnection },
}

local waiting: { [Model]: boolean } = {}
local actors: { [Model]: Actor } = {}

local function putAway(a: Actor)
	if a.item then
		a.item:destroy()
		a.item = nil
	end
	if a.quiet then
		a.quiet()
		a.quiet = nil
	end
end

local function begin(a: Actor)
	local act = a.character:GetAttribute("Act")
	local words = if type(act) == "string" then string.split(act, " ") else {}
	local verb, id = words[1], words[2]
	local at = a.chest.Position
	a.since = os.clock()
	if verb == "throw" or verb == "toss" then
		a.verb = verb -- the grenade is still in the hand
		Sfx.at(HandSounds.swing_light, at, 0.3, MOVES)
		return
	end
	putAway(a)
	a.verb = verb
	if id == nil then
		return
	end
	a.id = id
	a.item = ItemView.world(id)
	if verb == "treat" or verb == "place" then
		a.quiet = Sfx.at((HandSounds :: any)[Using.get(id, verb == "place").sound], at, 0.6, TREATS)
	elseif verb == "swing" then
		Sfx.at(HandSounds.swing_light, at, 0.5, MOVES)
	elseif verb == "heavy" or verb == "rap" then
		Sfx.at(HandSounds.swing_heavy, at, 0.6, MOVES)
	elseif verb == "pull" then
		task.delay(RING_OFF, function()
			local thing = Grenades.get(a.id)
			if a.verb == "pull" and not (thing and thing.light) and actors[a.character] == a then
				Sfx.at(HandSounds.pin, a.chest.Position, 0.6, MOVES)
			end
		end)
	end
end

-- Hands in a bag or on a body, for as long as they are in there.
local function rummages(a: Actor)
	a.rummage += 1
	local now = a.rummage
	local function again()
		if a.rummage ~= now or actors[a.character] ~= a or not a.character:GetAttribute("Searching") then
			return
		end
		Sfx.at(Sounds.takes("loot/search"), a.chest.Position, RUMMAGE, SEARCH)
		task.delay(RUMMAGES, again)
	end
	again()
end

-- The gun in their hands and its pieces, once the server has put it there.
local function gunOf(a: Actor): Held?
	local mount = a.character:FindFirstChild("HeldGun")
	local held = a.held
	if held and held.mount == mount then
		return held
	end
	a.held = nil
	if mount == nil or not mount:IsA("BasePart") or mount:FindFirstChild("GunMount") == nil then
		return nil
	end
	local id, build = a.character:GetAttribute("Holding"), mount:GetAttribute("Build")
	local def = if type(id) == "string" then Items.get(id) else nil
	local gun = if type(build) == "string" then Gunsmith.gun(Written.read(build)) else nil
	gun = gun or if def and def.gun then Guns.get(def.gun) else nil
	if gun == nil then
		return nil
	end
	local new: Held = { mount = mount, gun = Size.gun(gun), pieces = {}, legs = {}, moved = false }
	for _, part in mount:GetChildren() do
		local weld = part:FindFirstChildOfClass("Weld")
		if weld and part:IsA("BasePart") then
			local leg = part:GetAttribute("Leg")
			if type(leg) == "string" then
				table.insert(
					new.legs,
					{ weld = weld, part = part, rest = weld.C0, size = part.Size, name = leg }
				)
				continue
			end
			table.insert(new.pieces, { weld = weld, part = part, rest = weld.C0 })
		end
	end
	a.held = new
	return new
end

local function reloadTime(a: Actor): number?
	local seconds = a.character:GetAttribute("ReloadTime")
	return if type(seconds) == "number" then seconds else nil
end

-- What the friends of an enemy hear is heard by everybody.
local function tells(a: Actor, word: string)
	local now = os.clock()
	local sees = word == "contact" or word == "there"
	local known = sees and now - a.toldAt < Cues.AGAIN
	if sees then
		a.toldAt = now
	elseif word == "clear" then
		a.toldAt = -math.huge
	end
	if known then
		return
	end
	local held = gunOf(a)
	for _, cue in Cues.words[word] or {} do
		task.delay(cue.after, function()
			if actors[a.character] ~= a then
				return
			end
			local takes = Cues.takes(cue, if held then held.gun.sounds else nil)
			Sfx.at(takes, a.chest.Position, cue.volume, cue.reach, false, nil, cue.pitch)
		end)
	end
end

local function reloads(a: Actor)
	local kind = a.character:GetAttribute("Reloading") :: Guns.ReloadKind?
	local now = os.clock()
	-- One that turns into a fast one goes on, and only what is still to come is heard.
	local from = if kind == "fast" and a.reloadKind == "loaded" then now - a.reloadAt else 0
	a.reloadAt, a.reloadKind = now, kind
	local held = gunOf(a)
	local timeline = if kind and held then Reloads[held.gun.reload][kind] else nil
	if kind == nil or held == nil or timeline == nil then
		return
	end
	local gun = held.gun
	local length = reloadTime(a) or gun.reloadTime[kind] or 1
	local drops = Cues.DROPS[kind]
	if drops then
		task.delay(drops * length, function()
			if a.reloadAt == now and actors[a.character] == a then
				Sfx.at(
					Sounds.takes("loot/metal"),
					a.root.Position - Vector3.new(0, 2.8, 0),
					0.6,
					LOADING,
					false,
					nil,
					0.9
				)
			end
		end)
	end
	local function round()
		-- Not when it was cut short, or they fell.
		if a.reloadAt ~= now or actors[a.character] ~= a then
			return
		end
		for _, sound in timeline.sounds do
			local starts = GunSoundList.starts(gun.sounds, sound, length) - from
			if starts < 0 then
				continue
			end
			task.delay(starts, function()
				if a.reloadAt == now and actors[a.character] == a then
					local takes = GunSoundList.part(gun.sounds, sound.name :: any)
					Sfx.at(takes, a.chest.Position, 0.5, LOADING)
				end
			end)
		end
		if kind == "round" then
			task.delay(length, round) -- the next one goes in the same way
		end
	end
	round()
end

-- The pose for right now, and nil once there is nothing to do.
local function poseOf(a: Actor, now: number): ActPose.Pose?
	local since, verb = now - a.since, a.verb
	if verb == "pull" then
		if since > RING_OFF and a.item then
			a.item:hide("Item_Ring")
			a.item:hide("Item_Clip")
			a.item:hide("Item_Cap")
		end
		return ActPose.pull(since)
	elseif verb == "throw" or verb == "toss" then
		return if since < ActPose.THROW then ActPose.throw(since, verb == "toss") else nil
	elseif verb == "swing" or verb == "heavy" then
		local weapon = Melee.get(a.id)
		if weapon == nil then
			return nil
		end
		local attack = if verb == "heavy" then weapon.heavy else weapon.quick
		return if since < attack.time
			then ActPose.swing(attack.move, since / attack.time, if weapon.twoHands then 0.5 else nil)
			else nil
	elseif verb == "rap" then
		local weapon = Melee.get(a.id)
		local time = if weapon then weapon.heavy.time else 1
		return ActPose.swing("rap", math.min(1, since / time), 0.5)
	elseif verb == "ready" then
		local weapon = Melee.get(a.id)
		return if weapon
			then ActPose.swing(weapon.quick.move, 0, if weapon.twoHands then 0.5 else nil)
			else nil
	elseif verb == "treat" or verb == "place" then
		return ActPose.use(Using.get(a.id, verb == "place").move, since)
	elseif verb == "yield" then
		return ActPose.yield(since)
	end
	return nil
end

-- Puts the item into the real hand, so it can't come loose from it.
local function carry(a: Actor, item: ItemView.ItemView, pose: ActPose.Pose, solved: BodyPose.Output)
	local turn = pose.item
	if turn == nil then
		item:place(CFrame.new(0, -5000, 0))
		return
	end
	local parts = BodyPose.parts(solved)
	local hand = a.root.CFrame * (if pose.bag then parts.LeftHand else parts.RightHand)
	local look = a.root.CFrame * parts.UpperTorso * solved.look
	local size = item:size()
	local weapon, grenade = Melee.get(a.id), Grenades.get(a.id)
	local held = Vector3.new(0, size.Y / 2, 0)
	if weapon then
		held = weapon.points.grip
	elseif grenade then
		held = Vector3.new(0, grenade.middle, 0)
	elseif pose.bag then
		held = Vector3.zero
	end
	item:place(CFrame.new(hand * PALM) * look.Rotation * turn * CFrame.new(-held))
end

-- The magazine goes with the hand, and the bolt goes back and forth.
local function pieces(held: Held, solved: BodyPose.Output, sinceShot: number)
	local moves = solved.held
	if moves == nil and sinceShot > 0.2 and not held.moved then
		return
	end
	held.moved = moves ~= nil or sinceShot <= 0.2
	local gun = held.gun
	local moved = GunParts.solve(gun, {
		sinceShot = sinceShot,
		boltOpen = false,
		trigger = 0,
		mode = gun.modes[1],
		boltCatch = if moves then moves.boltCatch else 0,
		charge = if moves then moves.charge else 0,
		lift = if moves then moves.lift else 0,
		open = if moves then moves.open else 0,
	})
	local magazine: CFrame? = CFrame.new()
	if moves then
		local at = moves.magazine
		magazine = if at then moves.gun:Inverse() * at * CFrame.new(-gun.rig.pivots.Magazine) else nil
	end
	for _, piece in held.pieces do
		if piece.part.Name == "Magazine" then
			piece.part.LocalTransparencyModifier = if magazine then 0 else 1
			piece.weld.C0 = (magazine or CFrame.new()) * piece.rest
		elseif moved[piece.part.Name] then
			piece.weld.C0 = moved[piece.part.Name] * piece.rest
		end
	end
end

-- The bipod is out only while they lie behind it.
local function legs(held: Held, prone: boolean, dt: number)
	local before, want = held.down, if prone then 1 else 0
	if #held.legs == 0 or before == want then
		return
	end
	local most = dt / Bipods.TIME
	local down = if before then before + math.clamp(want - before, -most, most) else want
	held.down = down
	for _, leg in held.legs do
		leg.weld.C0, leg.part.Size =
			Bipods.at(leg.name, leg.rest, leg.size, held.gun.rig.points.Muzzle.Z, down)
	end
end

-- Puts a body back to how the server has it.
local function leave(a: Actor)
	if a.still then
		return
	end
	a.still = true
	for motor in a.turns do
		motor.Transform = CFrame.new()
	end
	table.clear(a.turns)
	local held = a.held
	if held and held.moved then
		held.moved = false
		for _, piece in held.pieces do
			piece.part.LocalTransparencyModifier = 0
			piece.weld.C0 = piece.rest
		end
	end
end

local function turn(a: Actor, motor: Motor6D, to: CFrame)
	a.turns[motor] = to
	motor.Transform = to
end

local function number(a: Actor, name: string): number
	local value = a.character:GetAttribute(name)
	return if type(value) == "number" then value else 0
end

local function limping(a: Actor): number
	return number(a, "Limp")
end

-- Where they are in getting over something, or nil.
local function climbing(a: Actor, now: number): ClimbPose.Climbing?
	local told, since = a.climb, now - a.climbAt
	if told == nil or since >= told.time then
		a.climb = nil
		return nil
	end
	local up, over = ClimbPose.shares(since, told.up, told.time)
	return { kind = told.kind, edge = a.root.CFrame:PointToObjectSpace(told.edge), up = up, over = over }
end

-- Whoever was struck there gives way a little.
local function struck(position: Vector3, way: Vector3?)
	if way == nil or way.Magnitude < 0.1 then
		return
	end
	local nearest: Actor?, least = nil, STRUCK
	for _, a in actors do
		local far = (a.root.Position - position).Magnitude
		if far < least and not a.still then
			nearest, least = a, far
		end
	end
	if nearest then
		local at, solved = nearest.root.CFrame, nearest.solved
		if solved then
			local point = at:PointToObjectSpace(position)
			local part = Reflex.part(solved, point)
			Reflex.hit(nearest.reflex, part, point, at:VectorToObjectSpace(way))
		end
	end
end

-- How far the wall on their left is, for the hand that lies on it.
local function wallOf(a: Actor): number?
	local now = os.clock()
	if now - a.walledAt > WALLS then
		a.walledAt = now
		local params = RaycastParams.new()
		params.CollisionGroup = "Debris" -- passes through people
		params.RespectCanCollide = true
		local at = a.root.CFrame
		local from = at * Vector3.new(0, 1, -0.95)
		local hit = workspace:Raycast(from, at.RightVector * -WALL, params)
		a.wall = if hit then (hit.Position - from).Magnitude else nil
	end
	return a.wall
end

-- What the body does by itself, on top of what they are doing.
local function reflexes(a: Actor, solved: BodyPose.Output, held: Held?, acting: boolean, dt: number)
	local character = a.character
	local handsBusy = character:GetAttribute("HandsBusy") ~= nil
	local doing, wound = character:GetAttribute("Doing"), character:GetAttribute("Wound")
	local idle = character:GetAttribute("Idle")
	local wall = if idle == "wall" then wallOf(a) else nil
	if idle == "wall" and wall == nil then
		idle = "look" -- out of reach after all
	end
	local laid, bed = Posture.bed(character, a.root.CFrame)
	Reflex.step(a.reflex, {
		speed = a.motion.velocity.Magnitude,
		phase = a.motion.phase,
		prone = a.motion.prone > 0,
		low = handsBusy or character:GetAttribute("Low") ~= nil,
		busy = acting or handsBusy or character:GetAttribute("Reloading") ~= nil,
		calm = type(doing) == "string" and Reflex.CALM[doing] == true,
		hurt = number(a, "Hurt"),
		wound = if type(wound) == "string" then wound else nil,
		glance = a.motion.glance,
		idle = if type(idle) == "string" then idle else nil,
		near = a.near,
		rig = held and held.gun.rig,
		wall = wall,
		laid = laid,
		bed = bed,
	}, solved, dt)
end

local function step(a: Actor, now: number, dt: number)
	local at = a.root.CFrame
	if a.still then
		a.still, a.last = false, at
	end
	local held = gunOf(a)
	local pose = poseOf(a, now)
	local idle = a.character:GetAttribute("Idle")
	local free = type(idle) == "string" and Reflex.FREE[idle] == true
	local stow = pose ~= nil
	if pose == nil and a.item then
		putAway(a)
	end
	if pose == nil and a.signal then
		pose = ActPose.signal(a.signal, now - a.signalAt, a.beats)
	end
	local turned = a.last.LookVector:Cross(at.LookVector).Y
	local moved = at:VectorToObjectSpace(at.Position - a.last.Position) / dt
	a.last = at
	local motion, climb = a.motion, climbing(a, now)
	local solved = BodyMotion.step(motion, {
		velocity = moved,
		turned = math.asin(math.clamp(turned, -1, 1)),
		crouch = Movement.depth(a.character),
		prone = a.character:GetAttribute("Prone") == true,
		lean = number(a, "Lean"),
		aside = number(a, "Aside"),
		pitch = math.rad(number(a, "Pitch")),
		gun = held and held.gun,
		low = climb ~= nil
			or (a.character:GetAttribute("Low") or a.character:GetAttribute("HandsBusy")) ~= nil,
		reload = a.character:GetAttribute("Reloading") :: Guns.ReloadKind?,
		reloadTime = reloadTime(a),
		act = pose,
		-- A runner keeps the gun in the right hand.
		stow = stow or free or (climb ~= nil and climb.kind ~= "vault"),
		climb = climb,
		boot = if now - a.kickedAt < KickPose.TIME then now - a.kickedAt else nil,
		limp = limping(a),
		mood = a.character:GetAttribute("Mood") :: string?,
	}, dt)
	table.clear(a.turns)
	reflexes(a, solved, held, pose ~= nil, dt)
	a.solved = solved
	for name, by in solved.joints do
		-- On top of wherever the server's own pose is right now.
		local joint = a.joints[name]
		turn(a, joint.motor, joint.motor.C0:Inverse() * joint.rest * by)
	end
	if held and solved.gun then
		local mount = held.mount:FindFirstChild("GunMount") :: Motor6D?
		if mount then
			turn(a, mount, mount.C0:Inverse() * solved.gun)
		end
		pieces(held, solved, motion.now - motion.shotAt)
		legs(held, a.character:GetAttribute("Prone") == true, dt)
	end
	if a.item and pose and stow then
		carry(a, a.item, pose, solved)
	end
end

-- Footfalls so far of someone whose legs move here, and whether the last one was
-- the right foot's. Or nil.
function Acts.steps(character: Model): (number?, boolean?)
	local a = actors[character]
	if a and not a.still then
		return a.motion.steps, a.motion.rightFoot
	end
	return nil, nil
end

local function forget(character: Model)
	waiting[character] = nil
	local a = actors[character]
	if a then
		actors[character] = nil
		leave(a) -- the same body may come back later
		putAway(a)
		for _, connection in a.connections do
			connection:Disconnect()
		end
	end
end

-- False while parts of the body are still on their way.
local function add(character: Model): boolean
	if character == Players.LocalPlayer.Character or actors[character] then
		return true
	end
	local chest = character:FindFirstChild("UpperTorso")
	local root = character:FindFirstChild("HumanoidRootPart")
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local body = Posture.measure(character)
	if not (chest and chest:IsA("BasePart") and root and root:IsA("BasePart") and humanoid and body) then
		return false
	end
	if humanoid.Health <= 0 then
		return true -- somebody who comes along later: the body lies there, nothing to act
	end
	local joints: { [string]: Joint } = {}
	for name, part in Posture.JOINTS do
		local holder = character:FindFirstChild(part)
		local motor = holder and holder:FindFirstChild(name)
		if motor == nil or not motor:IsA("Motor6D") then
			return false -- also the constraint of the same name, before server/Rig
		end
		joints[name] = { motor = motor, rest = body.rest[name] }
	end
	local seed, stance = math.random() * 100, character:GetAttribute("Stance")
	local a: Actor = {
		character = character,
		root = root,
		chest = chest,
		joints = joints,
		turns = {},
		motion = BodyMotion.new(),
		reflex = Reflex.new(seed, if type(stance) == "string" then stance else nil),
		solved = nil,
		near = 0,
		last = root.CFrame,
		waited = math.random() * 0.08, -- not all in the same frame
		still = true,
		held = nil,
		verb = nil,
		id = "",
		since = 0,
		signal = nil,
		beats = {},
		signalAt = 0,
		item = nil,
		reloadAt = 0,
		reloadKind = nil,
		climb = nil,
		climbAt = 0,
		kickedAt = -10,
		quiet = nil,
		rummage = 0,
		wall = nil,
		walledAt = 0,
		toldAt = -math.huge,
		connections = {},
	}
	a.motion.seed = seed
	actors[character] = a
	local function on(name: string, call: () -> ())
		table.insert(a.connections, character:GetAttributeChangedSignal(name):Connect(call))
	end
	on("Act", function()
		begin(a)
	end)
	on("Startled", function()
		Reflex.crack(a.reflex, number(a, "Startled"))
	end)
	on("Reloading", function()
		reloads(a)
	end)
	on("Searching", function()
		rummages(a)
	end)
	on("Climb", function()
		local told = Climb.read(character:GetAttribute("Climb"))
		if told then
			a.climb, a.climbAt = told, os.clock()
		end
	end)
	on("Kicks", function()
		a.kickedAt = os.clock()
	end)
	on("Voice", function()
		local words = character:GetAttribute("Voice")
		local word = if type(words) == "string" then string.split(words, " ")[1] else ""
		tells(a, word)
		local said = SIGNALS[word]
		if said then
			a.signal, a.signalAt, a.beats = said, os.clock(), Cues.knocks(word)
		end
	end)
	table.insert(
		a.connections,
		humanoid.Died:Connect(function()
			forget(character) -- the body falls by itself
		end)
	)
	begin(a)
	reloads(a)
	return true
end

function Acts.start()
	local function come(thing: Instance)
		if thing:IsA("Model") then
			waiting[thing] = true
		end
	end
	CollectionService:GetInstanceAddedSignal("Soldier"):Connect(come)
	-- Also when they walk out of what this player is sent.
	CollectionService:GetInstanceRemovedSignal("Soldier"):Connect(function(thing)
		forget(thing :: Model)
	end)
	for _, thing in CollectionService:GetTagged("Soldier") do
		come(thing)
	end
	Net.event("GunFire").OnClientEvent:Connect(function(by: Model)
		local a = actors[by]
		if a then
			BodyMotion.shot(a.motion)
		end
	end)
	Net.event("HitHeard").OnClientEvent:Connect(function(_: string, position: Vector3, way: Vector3?)
		struck(position, way)
	end)
	-- After Roblox's own animations, which would undo it.
	local waited = AGAIN
	RunService.PreSimulation:Connect(function(dt)
		waited += dt
		if waited >= AGAIN then
			waited = 0
			for character in waiting do
				if add(character) then
					waiting[character] = nil
				end
			end
		end
		local camera = workspace.CurrentCamera
		if camera == nil then
			return
		end
		local now, eye, look = os.clock(), camera.CFrame.Position, camera.CFrame.LookVector
		local screen = camera.ViewportSize
		-- From the middle of the picture to its corner.
		local corner = math.atan(
			math.tan(math.rad(camera.FieldOfView / 2)) * math.sqrt(1 + (screen.X / math.max(screen.Y, 1)) ^ 2)
		)
		local edge = math.cos(math.min(corner + WIDER, math.pi))
		for character, a in actors do
			if character == Players.LocalPlayer.Character then
				forget(character) -- it was tagged before it was theirs
				continue
			end
			local way = a.root.Position - eye
			local away = way.Magnitude
			local pace = Speed.pace(away, camera.FieldOfView, way:Dot(look) > away * edge)
			a.waited += dt
			if away > FAR then
				leave(a)
				a.waited = 0
			elseif a.waited >= pace then
				a.near = math.clamp((UNSEEN - away) / (UNSEEN - SMALL), 0, 1)
				step(a, now, a.waited)
				a.waited = 0
			else
				-- Roblox may have put the joints back to rest for this frame.
				for motor, to in a.turns do
					motor.Transform = to
				end
			end
		end
	end)
end

return Acts
