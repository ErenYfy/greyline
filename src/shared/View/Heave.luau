--!strict
-- What a heavy body does to the eyes and the gun: knees that give in on the way
-- down, a hand on the ground before the chest, pulling along on the elbows, a
-- run that pitches forward when it stops, and a bag that catches up a moment
-- later. Tread has the single steps, this has everything slower than a step.
local Ease = require("../Core/Ease")
local KickPose = require("./KickPose")
local Movement = require("../Movement")
local Spring = require("../Core/Spring")

-- One moment of a move. `down` is the share of the way the eyes have gone,
-- `gun` how far the hands have let the gun sink, both 0 to 1.
type Key = { at: number, down: number, pitch: number, roll: number, side: number, gun: number }
type Name = "sink" | "rise" | "lie" | "up"
type Move = { name: Name, from: number, to: number, time: number, done: number, share: number }
type Pose = { pitch: number, roll: number, side: number, gun: number }

export type Heave = {
	height: number, -- of the eyes, 0 upright
	pose: Pose, -- of the running move, degrees and studs
	left: Pose, -- of one that was broken off; it fades
	move: Move?,
	tilt: Spring.Spring<Vector3>, -- degrees: pitch, unused, roll
	pack: Spring.Spring<Vector3>, -- how far the load hangs behind the body, about -1 to 1
	over: Spring.Spring<number>, -- the lean, as the head and the gun follow it
	leans: number,
	knees: number, -- 1 right after a fall that takes them to the ground, then less
	hard: number, -- how bad that one was, 0 to 1
	crawl: number, -- 0 lying still, 1 on the way
	pulls: number, -- one for each pull of an arm
	last: Vector3,
	running: number, -- 0 to 1, how much of a run it was a moment ago
	load: number,
	kicked: number?, -- seconds since a leg went for a door
}

export type Going = {
	velocity: Vector3, -- seen from the body: x right, z backwards
	grounded: boolean,
	stance: Movement.Stance,
	sprinting: boolean,
	lean: number, -- -1 to 1
	load: number, -- 0 to 1
	turn: number?, -- radians a second, to the left
}

export type Head = { offset: Vector3, pitch: number, roll: number } -- studs, radians

local Heave = {}

local function key(at: number, down: number, pitch: number, roll: number, side: number, gun: number): Key
	return { at = at, down = down, pitch = pitch, roll = roll, side = side, gun = gun }
end

local MOVES: { [Name]: { time: number, keys: { Key } } } = {
	-- The knees go first and give a little further than they stay.
	sink = {
		time = 0.42,
		keys = {
			key(0, 0, 0, 0, 0, 0),
			key(0.32, 0.4, -1.8, -0.7, -0.03, 0.3),
			key(0.74, 1.07, -2.6, 0.5, 0.02, 0.45),
			key(1, 1, 0, 0, 0, 0),
		},
	},
	-- Weight forward over the feet, then up.
	rise = {
		time = 0.52,
		keys = {
			key(0, 0, 0, 0, 0, 0),
			key(0.24, 0.07, -3.2, 0.9, 0.05, 0.35),
			key(0.68, 0.84, -1.4, 0.4, 0.02, 0.3),
			key(0.88, 1.03, 0.5, -0.2, 0, 0.06),
			key(1, 1, 0, 0, 0, 0),
		},
	},
	-- A knee, the left hand on the ground, the chest, and the gun comes up last.
	lie = {
		time = 1.05,
		keys = {
			key(0, 0, 0, 0, 0, 0),
			key(0.2, 0.26, -5, 1.2, 0.04, 0.4),
			key(0.42, 0.52, -13, 4.5, 0.2, 1),
			key(0.66, 0.9, -8, -3, -0.06, 1),
			key(0.76, 1.03, -4.5, -2, -0.05, 0.9),
			key(1, 1, 0, 0, 0, 0),
		},
	},
	-- Pushes off, a knee under the body, and up from there.
	up = {
		time = 1.15,
		keys = {
			key(0, 0, 0, 0, 0, 0),
			key(0.2, 0.12, -7, -2.2, -0.08, 0.85),
			key(0.44, 0.42, -11, -4.5, -0.2, 1),
			key(0.7, 0.76, -4.5, 2, 0.05, 0.7),
			key(0.9, 1.02, 0.4, 0.4, 0, 0.12),
			key(1, 1, 0, 0, 0, 0),
		},
	},
}

local SHORTER = 0.75 -- of the time to lie down or get up, from and to a crouch
local FADES = 11 -- per second what is left of a move that was broken off
local HANDS = 0.5 -- from here on they have no grip to shoot or aim with

local BRAKES = 3.6 -- degrees the head goes forward when a run stops
local SETS_OFF = 1.7 -- and when it starts
local WALKS = 0.8 -- the same for a walk
local HARD = 34 -- studs per second squared that count as all of it
local TURNS, SWINGS = 9, 0.7 -- radians a second of turning that swing the bag this much
local RUNNING = 3 -- per second a run is forgotten

local FELT = 12 -- studs per second a landing starts to be felt at
local WORST = 48
local KNEES = 0.55 -- so bad, and they go down on one
local KNEEL = 1.25 -- studs
local BUCKLE = 0.8 -- of it when a leg gives way
local KNEEL_TIME = 0.8 -- seconds

local PULL = 1.3 -- seconds from one pull along the ground to the next
local SURGE = 0.5 -- how much faster and slower than on average they are during one

local STEPS = 0.55 -- degrees a full load rolls with each step, on top
local HANG = 0.05 -- studs it pushes them down with each

local NO_KICK: KickPose.Head = { ahead = 0, down = 0, pitch = 0, roll = 0 }
local NOTHING: Pose = { pitch = 0, roll = 0, side = 0, gun = 0 }

function Heave.new(): Heave
	return {
		height = 0,
		pose = NOTHING,
		left = NOTHING,
		move = nil,
		tilt = Spring.new(Vector3.zero, 9, 0.5),
		pack = Spring.new(Vector3.zero, 7, 0.32),
		over = Spring.new(0, 20, 0.62),
		leans = 0,
		knees = 0,
		hard = 0,
		crawl = 0,
		pulls = 0,
		last = Vector3.zero,
		running = 0,
		load = 0,
		kicked = nil,
	}
end

-- A leg goes up against a door.
function Heave.kick(self: Heave)
	self.kicked = 0
end

-- Something big hits them from this side, seen from the body.
function Heave.shove(self: Heave, way: Vector3, hard: number)
	self.tilt:push(Vector3.new(way.Z * 85, 0, -way.X * 70) * hard)
end

-- Through all keys without stopping at them.
local function through(keys: { Key }, t: number, read: (Key) -> number): number
	local i = 1
	while i < #keys - 1 and t > keys[i + 1].at do
		i += 1
	end
	local a, b = keys[i], keys[i + 1]
	local before, after = keys[i - 1], keys[i + 2]
	local span = b.at - a.at
	local leaves = if before then (read(b) - read(before)) / (b.at - before.at) * span else 0
	local comes = if after then (read(after) - read(a)) / (after.at - a.at) * span else 0
	local u = Ease.clamp01((t - a.at) / span)
	return Ease.hermite(
		Vector3.new(read(a)),
		Vector3.new(leaves),
		Vector3.new(read(b)),
		Vector3.new(comes),
		u
	).X
end

local function add(a: Pose, b: Pose, share: number): Pose
	return {
		pitch = a.pitch + b.pitch * share,
		roll = a.roll + b.roll * share,
		side = a.side + b.side * share,
		gun = math.min(1, a.gun + b.gun * share),
	}
end

-- From one stance to another. `slowness` is how much longer a load makes it.
function Heave.change(
	self: Heave,
	before: Movement.Stance,
	now: Movement.Stance,
	to: number,
	slowness: number
)
	local from = self.height
	local far = math.abs(to - from)
	self.left = add(self.pose, self.left, 1)
	if far < 0.01 then
		self.height, self.pose, self.move = to, NOTHING, nil
		return
	end
	local name: Name = if now == "prone"
		then "lie"
		elseif before == "prone" then "up"
		elseif to < from then "sink"
		else "rise"
	local time = MOVES[name].time
	local share = 1
	if name == "sink" or name == "rise" then
		-- A bit further down with the wheel is no more than a bend of the knees.
		share = math.min(1, far / -Movement.CROUCH_EYE)
		time *= 0.45 + 0.55 * share
	else
		local whole = Movement.STAND_EYE - Movement.PRONE_EYE
		time *= SHORTER + (1 - SHORTER) * Ease.clamp01((far / whole - 0.4) / 0.6)
	end
	self.move = { name = name, from = from, to = to, time = time * slowness, done = 0, share = share }
end

-- There at once: something else has carried the body over.
function Heave.place(self: Heave, height: number)
	self.height, self.move, self.pose = height, nil, NOTHING
end

-- Down on the ground after a fall, at so many studs per second.
function Heave.land(self: Heave, fell: number, load: number)
	local hard = Ease.clamp01((fell - FELT) / (WORST - FELT)) * (1 + 0.35 * load)
	if hard <= 0 then
		return
	end
	hard = math.min(1.2, hard)
	-- Never on both feet at once.
	local side = if math.floor(self.pulls * 7 + fell * 13) % 2 == 0 then 1 else -1
	self.tilt:push(Vector3.new(-62 * hard, 0, 26 * hard * side))
	self.pack:push(Vector3.new(0, -9 * hard, 0))
	if hard > KNEES then
		self.knees, self.hard = 1, math.min(1, hard)
	end
end

-- A leg gives way: down on that knee and up again. `way` is 1 for the right one.
function Heave.buckle(self: Heave, way: number)
	self.knees, self.hard = 1, math.max(self.hard, BUCKLE)
	self.tilt:push(Vector3.new(-26, 0, -34 * way))
	self.pack:push(Vector3.new(0, -5, 0))
end

-- How much of the usual speed there is right now while crawling: an arm pulls,
-- then the other one goes ahead. Over a whole pull it comes to 1.
function Heave.surge(self: Heave): number
	return 1 + SURGE * math.sin(self.pulls * 2 * math.pi)
end

function Heave.step(
	self: Heave,
	dt: number,
	going: Going,
	step: { weight: number, side: number, pace: number }
)
	dt = math.clamp(dt, 1e-4, 0.1)
	self.load = math.clamp(going.load, 0, 1)
	local kicked = self.kicked
	if kicked then
		self.kicked = if kicked + dt < KickPose.TIME then kicked + dt else nil
	end
	local fade = math.exp(-FADES * dt)
	self.left = add(NOTHING, self.left, fade)
	local move = self.move
	if move then
		move.done = math.min(1, move.done + dt / move.time)
		local keys, t, share = MOVES[move.name].keys, move.done, move.share
		self.height = move.from + (move.to - move.from) * through(keys, t, function(k)
			return k.down
		end)
		self.pose = {
			pitch = share * through(keys, t, function(k)
				return k.pitch
			end),
			roll = share * through(keys, t, function(k)
				return k.roll
			end),
			side = share * through(keys, t, function(k)
				return k.side
			end),
			gun = Ease.clamp01(share * through(keys, t, function(k)
				return k.gun
			end)),
		}
		if move.done >= 1 then
			self.height, self.pose, self.move = move.to, NOTHING, nil
		end
	end

	local flat = going.velocity * Vector3.new(1, 0, 1)
	local gain = (flat - self.last) / dt
	self.last = flat
	local fast = Ease.clamp01((flat.Magnitude - Movement.WALK) / (Movement.SPRINT - Movement.WALK))
	self.running = math.max(fast, self.running - RUNNING * dt)
	local z = math.clamp(gain.Z / HARD, -1, 1)
	if not going.grounded then
		z = 0
	end
	-- Stopping, the head goes on; setting off, it leans into it.
	local forward = if z > 0
		then z * (WALKS + (BRAKES - WALKS) * self.running)
		else -z * (if going.sprinting then SETS_OFF * 2 else WALKS)
	self.tilt.target = Vector3.new(-forward * (1 + 0.65 * self.load), 0, 0)
	self.tilt:step(dt)
	-- The bag wants to stay where it is, and swings.
	self.pack.target = Vector3.new(
		math.clamp(-gain.X / HARD, -1, 1) + math.clamp((going.turn or 0) / TURNS, -1, 1) * SWINGS,
		-step.weight * step.pace,
		if going.grounded then math.clamp(-gain.Z / HARD, -1, 1) else 0
	)
	self.pack:step(dt)

	self.leans = going.lean
	self.over.target = going.lean
	self.over:step(dt)
	self.knees = math.max(0, self.knees - dt / (KNEEL_TIME * (1 + 0.4 * self.load)))

	local crawls = going.stance == "prone" and self.move == nil and flat.Magnitude > 0.5
	self.crawl = Ease.approach(self.crawl, if crawls then 1 else 0, dt / 0.3)
	if crawls then
		self.pulls += dt / PULL
	elseif self.crawl == 0 then
		self.pulls = math.ceil(self.pulls - 0.01) -- the next one starts with the other arm
	end
end

-- 0 at the start and the end of a fall on the knees, 1 at the bottom.
local function kneels(self: Heave): number
	local t = 1 - self.knees
	return if self.knees == 0 then 0 else self.hard * Ease.window(t, 0, 0.14, 0.34, 1)
end

-- The arm that pulls: 1 the right one, -1 the left one, and how hard.
local function pulling(self: Heave): (number, number)
	local which = math.sin(self.pulls * math.pi)
	return which * self.crawl, (0.5 - 0.5 * math.cos(self.pulls * 2 * math.pi)) * self.crawl
end

-- What the eyes do, on top of the steps. `share` is how much of it the player
-- wants to see; how high the eyes are isn't up to that. `aim` 0 to 1.
function Heave.head(
	self: Heave,
	aim: number,
	share: number?,
	step: { weight: number, side: number, pace: number }
): Head
	local seen = share or 1
	local steady = (1 - 0.6 * aim) * seen
	local pose = add(self.pose, self.left, 1)
	local tilt, pack, load = self.tilt.position, self.pack.position, self.load
	local which, pull = pulling(self)
	local knee = kneels(self)
	local pace = step.pace * load
	local kick = if self.kicked then KickPose.head(self.kicked) else NO_KICK
	return {
		offset = Vector3.new(
			pose.side * seen + which * 0.1 * steady + pack.X * 0.07 * load * steady,
			self.height
				- knee * KNEEL * (if self.height < -0.5 then 0.3 else 1)
				+ pull * 0.09 * steady
				- step.weight * HANG * pace * steady
				+ math.clamp(pack.Y, -1.5, 1.5) * 0.09 * load * steady
				- kick.down * seen,
			-kick.ahead * seen
		),
		pitch = math.rad(
			pose.pitch * seen
				+ tilt.X * steady
				- knee * 7 * seen
				- pull * 1.6 * steady
				+ pack.Z * 2.4 * load * steady
		) + kick.pitch * seen,
		roll = math.rad(
			pose.roll * seen
				+ tilt.Z * steady
				- which * 2.6 * steady
				- step.side * STEPS * pace * steady
				- pack.X * 2 * load * steady
		) + kick.roll * seen,
	}
end

-- The lean of the view, -1 to 1 and a little over: the head comes after the hips.
function Heave.over(self: Heave): number
	return self.over.position
end

-- The gun in front of the eyes. It hangs in the arms, so it's late for all of it.
function Heave.gun(self: Heave, aim: number): CFrame
	local pose = add(self.pose, self.left, 1)
	local free = 1 - 0.75 * aim
	local which, pull = pulling(self)
	local tilt, knee = self.tilt.position, kneels(self)
	local kick = if self.kicked then KickPose.gun(self.kicked) else 0
	local down = math.min(1, pose.gun + knee * 0.55 + kick * 0.35)
	local late = self.over.position - self.leans
	return CFrame.new(
		-0.12 * down + which * 0.07 * free + 0.5 * kick, -- out of the way of the leg
		-0.62 * down - 0.14 * kick - 0.16 * self.crawl * free - pull * 0.05 * free + tilt.X * 0.012 * free,
		0.12 * down - tilt.X * 0.012 * free
	) * CFrame.Angles(
		math.rad(-9 * down + tilt.X * 0.7 * free - 2 * pull * free),
		math.rad(16 * down + 5 * which * free),
		math.rad(24 * down + 9 * self.crawl * free * which + tilt.Z * 0.4 * free + late * 16 * free)
	)
end

-- How many studs ahead of the shoulders the left hand is on the ground right now,
-- or nil when it isn't: getting down, getting up, and for every other pull.
function Heave.plants(self: Heave): number?
	local move = self.move
	if move then
		local done = move.done
		return if move.name == "lie"
				and done > 0.2
				and done < 0.74
			then 3
			elseif move.name == "up" and done > 0.03 and done < 0.5 then 1.4
			else nil
	end
	local within = self.pulls % 2 -- the left arm has the second half of it
	return if self.crawl > 0.5 and within > 1 and within < 1.75 then 4 else nil
end

-- Whether the hands have the gun firm enough to shoot, aim and load.
function Heave.firm(self: Heave): boolean
	return self.pose.gun < HANDS and (self.kicked == nil or self.kicked > KickPose.TIME - 0.15)
end

return Heave
