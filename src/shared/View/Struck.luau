--!strict
-- What being hit does to the one who was hit, by where it landed and whether
-- armor stopped it. A helmet rings and the head snaps round; a round in the
-- chest knocks the wind out; an arm drops the gun; a leg gives way. It is over
-- in under a second, so they can fight back; what stays is in Effects/Strain.
-- Pure numbers: the client and the preview films go by the same steps.
local Spring = require("../Core/Spring")
local Types = require("../Items/Types")

export type Hit = {
	damage: number,
	zone: Types.Zone?, -- nil for a blast, a fall or hunger
	stopped: boolean?, -- by armor
	up: number, -- which way the head goes, from Blow.knock, -1 to 1
	left: number,
}

export type Struck = {
	snap: Spring.Spring<Vector3>, -- the view: up, left, roll to the left, in radians
	sink: Spring.Spring<number>, -- studs the eyes are lower
	gun: Spring.Spring<Vector3>, -- where the hands let it go to, in studs
	tilt: Spring.Spring<Vector3>, -- and how it hangs: up, left, roll
}

export type Frame = {
	look: Vector3, -- radians: up, left, roll to the left
	drop: number, -- studs down
}

type Feel = {
	snap: number, -- how far the head goes, next to a rifle round in the chest
	roll: number,
	dip: number, -- of the head, down; negative throws it back
	sink: number, -- studs
	gun: Vector3, -- studs, at `side` 1 for the right
	tilt: Vector3, -- degrees
	limp: number, -- how much longer the hands take to bring it back
	ring: number, -- of the ears, 0 to 1
}

local Struck = {}

-- Per blow of 30. The numbers are where it gets to at most, not how fast.
local FEEL: { [string]: Feel } = {
	head = {
		snap = 2.7,
		roll = 4.2,
		dip = 0,
		sink = 0.05,
		gun = Vector3.new(0.02, -0.03, 0.05),
		tilt = Vector3.new(-1.5, 0, 2),
		limp = 0.1,
		ring = 0.75,
	},
	thorax = {
		snap = 1,
		roll = 0.9,
		dip = 1.6,
		sink = 0.16,
		gun = Vector3.new(0, -0.09, 0.13),
		tilt = Vector3.new(-5, 0, 2),
		limp = 0.2,
		ring = 0,
	},
	stomach = {
		snap = 0.6,
		roll = 0.7,
		dip = 3,
		sink = 0.3,
		gun = Vector3.new(0, -0.13, 0.1),
		tilt = Vector3.new(-7, 0, 1),
		limp = 0.25,
		ring = 0,
	},
	arm = {
		snap = 0.45,
		roll = 0.8,
		dip = 0.2,
		sink = 0.03,
		gun = Vector3.new(0.1, -0.17, 0.05),
		tilt = Vector3.new(-9, -7, -9),
		limp = 0.45,
		ring = 0,
	},
	leg = {
		snap = 0.4,
		roll = 2.6,
		dip = 1,
		sink = 0.5,
		gun = Vector3.new(0.05, -0.07, 0),
		tilt = Vector3.new(-3, 0, -5),
		limp = 0.15,
		ring = 0,
	},
	-- Not at one place: what every hit did before.
	all = {
		snap = 1,
		roll = 0.6,
		dip = 0.4,
		sink = 0.06,
		gun = Vector3.new(0, -0.05, 0.06),
		tilt = Vector3.new(-3, 0, 2),
		limp = 0.1,
		ring = 0,
	},
}
local KIND: { [string]: string } = {
	head = "head",
	thorax = "thorax",
	stomach = "stomach",
	leftArm = "arm",
	rightArm = "arm",
	leftLeg = "leg",
	rightLeg = "leg",
}

local SNAP = 1.1 -- degrees the head is thrown for a blow of 30
local PLATE = 0.95 -- a plate that held still hits like a hammer, however little it hurts
local HARDEST = 1.6
local ROLL_MOST, SINK_MOST = math.rad(6), 0.75 -- more makes people sick
-- How far a push of 1 carries a spring that starts at rest is 1 / (speed * e^x);
-- this turns "gets to" into a push.
local function push(speed: number, damping: number): number
	local z = damping
	local x = if z < 1 then z / math.sqrt(1 - z * z) * math.acos(z) else 1
	return speed * math.exp(x)
end

local HEAD, HEAD_DAMP = 17, 0.5
local BODY, BODY_DAMP = 8.5, 0.72
local ARMS, ARMS_DAMP = 10, 0.8
local BRACED = 0.6 -- share of it a gun at the shoulder doesn't do

function Struck.new(): Struck
	return {
		snap = Spring.new(Vector3.zero, HEAD, HEAD_DAMP),
		sink = Spring.new(0, BODY, BODY_DAMP),
		gun = Spring.new(Vector3.zero, ARMS, ARMS_DAMP),
		tilt = Spring.new(Vector3.zero, ARMS, ARMS_DAMP),
	}
end

function Struck.strength(damage: number, stopped: boolean?): number
	return math.clamp(damage / 30, if stopped then PLATE else 0.3, HARDEST)
end

-- `view` is how much of it the view shows, from the settings. What is left out
-- there goes into the gun, or turning it down would steady their aim. Returns how
-- badly the ears ring, 0 to 1.
function Struck.hit(self: Struck, hit: Hit, view: number): number
	local feel = FEEL[if hit.zone then KIND[hit.zone] or "all" else "all"]
	local strong = Struck.strength(hit.damage, hit.stopped)
	local side = if hit.zone == "leftArm" or hit.zone == "leftLeg" then -1 else 1
	local limb = hit.zone ~= nil and side == -1 or hit.zone == "rightArm" or hit.zone == "rightLeg"
	-- A limb tips them to its own side, anything else away from the shot.
	local roll = if limb then -side else hit.left
	local head = push(HEAD, HEAD_DAMP)
	local snap = Vector3.new(
		math.rad(hit.up * SNAP * feel.snap - feel.dip),
		math.rad(hit.left * SNAP * feel.snap),
		math.rad(roll * feel.roll)
	) * strong
	self.snap:push(snap * head * view)
	self.sink:push(feel.sink * strong * push(BODY, BODY_DAMP) * view)
	-- A hurt arm brings it back slowly.
	local speed = ARMS / (1 + 2 * feel.limp)
	self.gun.speed, self.tilt.speed = speed, speed
	local drop = Vector3.new(feel.gun.X * side, feel.gun.Y, feel.gun.Z)
	-- One hit after the other doesn't add up: the gun hangs as far as one leaves it,
	-- not lower with each. Otherwise whoever is hit first never shoots back.
	local room = math.clamp(1 - self.gun.position.Magnitude / (drop.Magnitude * strong), 0, 1)
	local arms = push(speed, ARMS_DAMP) * room
	self.gun:push(drop * strong * arms)
	local missing = Vector3.new(snap.X, snap.Y, 0) * (1 - view)
	local hangs =
		Vector3.new(math.rad(feel.tilt.X), math.rad(feel.tilt.Y) * side, math.rad(feel.tilt.Z) * side)
	self.tilt:push((hangs * strong + missing) * arms)
	return if hit.zone == "head" then math.min(1, feel.ring * strong) else 0
end

function Struck.step(self: Struck, dt: number): Frame
	self.gun:step(dt)
	self.tilt:step(dt)
	local snap = self.snap:step(dt)
	local drop = math.clamp(self.sink:step(dt), -0.1, SINK_MOST)
	return {
		look = Vector3.new(snap.X, snap.Y, math.clamp(snap.Z, -ROLL_MOST, ROLL_MOST)),
		drop = drop,
	}
end

-- What the hands do with the gun meanwhile, in front of its sway. `aim` is how
-- far the sights are up.
function Struck.arms(self: Struck, aim: number): CFrame
	local held = 1 - BRACED * aim
	local at, tilt = self.gun.position * held, self.tilt.position * held
	return CFrame.new(at) * CFrame.Angles(tilt.X, tilt.Y, tilt.Z)
end

return Struck
