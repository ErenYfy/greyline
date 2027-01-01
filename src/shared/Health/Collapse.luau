--!strict
-- How somebody goes down when they die. A body doesn't fall like a plank: what
-- was hit gives way first, whoever ran keeps going, and the back holds a moment
-- longer than the knees. This says which joints go loose when and how fast each
-- part sets off; the physics (server/Health/Bodies) does the rest.
local Ease = require("../Core/Ease")
local Zones = require("./Zones")

type Zone = Zones.Zone

export type Given = {
	zone: Zone?,
	push: Vector3, -- the way the last hit went, as long as it was hard; zero for a wound that bled
	velocity: Vector3, -- studs a second; both seen from the body
	crouched: boolean,
	prone: boolean,
	lean: number, -- -1 to 1
	roll: number, -- 0 to 1, by chance
}

export type Fall = {
	name: string,
	stiff: { [string]: number }, -- seconds a joint still holds; the others go at once
	speed: Vector3, -- of the whole body
	spin: Vector3, -- radians a second, of everything above the knees around the hips
	fold: { Left: number, Right: number }, -- radians a second each knee bends
	guide: Vector3?, -- studs a second faster every second, for head and chest: past what is in the way
	curl: number, -- degrees the thighs come up at most, or they end as a kneeling heap
}

-- How far each joint of a limp body goes. `middle` is halfway through what it can
-- bend, in degrees forward; `cone` is how far it goes from there to every side
-- and `twist` around itself. So knees fold back and elbows fold forward only.
export type Limits = { middle: number, cone: number, twist: number, up: boolean? }

local Collapse = {}

Collapse.LIMITS = {
	Waist = { middle = -10, cone = 25, twist = 45, up = true },
	Neck = { middle = -5, cone = 35, twist = 50, up = true },
	Shoulder = { middle = 50, cone = 85, twist = 45 },
	Elbow = { middle = 65, cone = 65, twist = 25 },
	Wrist = { middle = 0, cone = 20, twist = 15 },
	Hip = { middle = 40, cone = 55, twist = 25 },
	Knee = { middle = -62, cone = 62, twist = 12 },
	Ankle = { middle = 0, cone = 30, twist = 12 },
} :: { [string]: Limits }

-- Roblox pulls things down about six times as hard as the world does at this
-- size, and a body would be on the floor before anyone saw it fall. So it only
-- feels this share of it, and everything below that depends on it goes with it.
Collapse.PULL = 0.36
local PACE = math.sqrt(Collapse.PULL)

Collapse.STIFF = 14 -- a body isn't a rope
Collapse.RESTS = 1.7 -- seconds until it lies there, with its whole weight,
Collapse.HEAVY = 220 -- and then nothing twitches any more

-- Whoever leans at a wall like a board after this long slides down it: smooth as
-- ice for a while, and only then heavy.
Collapse.LOOKS, Collapse.SLID = 0.9, 2.6 -- seconds
Collapse.STEEP, Collapse.SLICK = 0.5, 0.05 -- of the back's way up, and the friction

local RUNS = 10 -- studs a second that carry a body over its own feet
local PUSH = 3.2 -- studs a second a rifle round gives a body
local MOST = 1.5
local HARD = 0.9 -- from this push on it goes the way of the bullet
local SINK = 5 -- studs a second down when the legs are gone

-- Degrees a thigh comes up: from a crouch, lying in the end, and back at most.
local CURLED, LYING, STRETCHED = 95, 22, -15
local SQUATS, BENT, LAID = 124, 95, 55 -- and a knee folds
local OPENS = 0.45 -- seconds until they start to stretch out
Collapse.OPEN = 1.3 -- and until they have

local function side(value: number, roll: number): number
	return if math.abs(value) > 0.15 then math.sign(value) elseif roll < 0.5 then -1 else 1
end

-- How hard a hit throws a body: 1 is a rifle round.
function Collapse.force(damage: number): number
	return math.clamp(damage / 50, 0.35, MOST)
end

function Collapse.plan(given: Given): Fall
	local push, roll = given.push, given.roll
	if push.Magnitude > MOST then
		push = push.Unit * MOST
	end
	local flat = Vector3.new(given.velocity.X, 0, given.velocity.Z)
	local fall: Fall = {
		name = "slump",
		stiff = {},
		speed = flat * 0.8 + Vector3.new(push.X, 0, push.Z) * PUSH + Vector3.new(0, -SINK, 0),
		spin = Vector3.zero,
		fold = { Left = 5, Right = 5 },
		curl = if given.crouched or given.prone then CURLED else 35,
	}
	-- Everything tips over the feet: ahead is a turn around -X, to the right one around -Z.
	local function over(way: Vector3, much: number)
		fall.spin += Vector3.new(way.Z, 0, -way.X) * much
	end
	local function back(seconds: number)
		fall.stiff.Waist, fall.stiff.Neck = seconds, seconds * 0.7
	end
	if given.prone then
		fall.name, fall.speed, fall.fold = "lie", push * 0.8, { Left = 0, Right = 0 }
		return fall
	end
	local zone = given.zone
	if flat.Magnitude > RUNS then
		-- The legs stay behind and the rest goes on.
		fall.name = "tumble"
		over(flat.Unit, 3.2)
		over(push, 0.6)
		back(0.3)
		local first = if zone == "leftLeg" then "Left" elseif zone == "rightLeg" then "Right" else nil
		first = first or if roll < 0.5 then "Left" else "Right"
		fall.fold = { Left = if first == "Left" then 9 else 3, Right = if first == "Right" then 9 else 3 }
		fall.spin += Vector3.new(0, 0, if first == "Left" then 0.9 else -0.9)
		return fall
	end
	if zone == "head" then
		-- Everything stops at once: straight down, where they stand.
		fall.name = "drop"
		fall.speed = flat * 0.5 + Vector3.new(push.X, 0, push.Z) * 1.2 + Vector3.new(0, -SINK * 1.4, 0)
		fall.fold = { Left = 7, Right = 7 }
		over(push, 0.5)
		-- On the face more often than on the back.
		local ahead = roll < 0.55
		over(Vector3.new(side(push.X, roll * 2 % 1) * 0.5, 0, if ahead then -2.2 else 0.8), 1)
		fall.speed += Vector3.new(0, 0, if ahead then -2.5 - push.Z else 0)
	elseif given.crouched then
		fall.name = "side"
		local to = side(push.X * 2 + given.lean, roll)
		over(Vector3.new(to, 0, 0), 2)
		over(push, 0.8)
		back(0.2)
		fall.fold = { Left = 1, Right = 1 }
	elseif zone == "leftLeg" or zone == "rightLeg" then
		fall.name = "leg"
		local left = zone == "leftLeg"
		fall.fold = { Left = if left then 10 else 1, Right = if left then 1 else 10 }
		-- The good leg holds a moment longer.
		local other = if left then "Right" else "Left"
		fall.stiff[`{other}Knee`], fall.stiff[`{other}Hip`] = 0.22, 0.22
		back(0.35)
		over(Vector3.new(if left then -1 else 1, 0, -0.7), 2.2)
		fall.speed += Vector3.new(0, 0, -2 - push.Z * PUSH * 0.8)
	elseif zone == "stomach" then
		fall.name = "fold"
		-- Around the belly, then on the face or the shoulder.
		over(Vector3.new(0.5 * side(push.X, roll), 0, -1), 4)
		fall.speed = flat * 0.8 + Vector3.new(push.X, -SINK, -3.5)
		fall.stiff.LeftHip, fall.stiff.RightHip = 0.12, 0.12
		fall.curl = 60
	elseif zone == "leftArm" or zone == "rightArm" then
		-- The shoulder goes first and takes the rest around with it.
		fall.name = "spin"
		local arm = if zone == "leftArm" then -1 else 1
		fall.spin += Vector3.new(0, -arm * push.Z * 3.5, 0)
		over(Vector3.new(arm * 0.7, 0, 0) + push, 1)
		back(0.25)
	elseif push.Magnitude >= HARD and (roll < 0.6 or push.Z < 0) then
		-- Off the feet, the way the bullet went.
		fall.name = "thrown"
		over(push, 2.4)
		back(0.3)
		fall.fold = { Left = 1, Right = 2.5 }
	else
		-- Onto the knees first, then over.
		fall.name = "knees"
		over(Vector3.new((roll - 0.5) * 2, 0, -1), 1.6)
		fall.speed = flat * 0.8 + Vector3.new(push.X, -SINK, -2)
		back(0.45)
		fall.stiff.LeftHip, fall.stiff.RightHip = 0.3, 0.3
		fall.fold = { Left = 8, Right = 7 }
	end
	if given.lean ~= 0 then
		over(Vector3.new(given.lean, 0, 0), 1) -- beside the wall they looked around
	end
	return fall
end

-- Studs of floor somebody needs to lie stretched out, and how much of that the
-- legs may take on the other side of where they stood.
local LONG, LEGS = 5.5, 1.2
local WAYS = 16
local GUIDE = 60
Collapse.GUIDED = 0.9 -- seconds of that
local SLIDE = 2.2 -- studs a second for every stud the body has to come away from a wall

-- Turns a fall to where there is floor to lie on. Against a wall, a bench or a
-- drum they would end up as a heap. `free` says how many studs are clear that
-- way for a whole body, seen from the body.
function Collapse.aim(fall: Fall, free: (way: Vector3) -> number)
	local spin, speed = fall.spin, fall.speed
	local tips, goes = Vector3.new(spin.X, 0, spin.Z), Vector3.new(speed.X, 0, speed.Z)
	local way = if tips.Magnitude > 0.3
		then Vector3.new(-tips.Z, 0, tips.X).Unit
		elseif goes.Magnitude > 0.3 then goes.Unit
		else Vector3.new(0, 0, -1)
	local known: { [number]: number } = {}
	local function turned(step: number): Vector3
		return (CFrame.Angles(0, step * 2 * math.pi / WAYS, 0):VectorToWorldSpace(way))
	end
	local function clear(step: number): number -- asked once for each
		local n = step % WAYS
		known[n] = known[n] or free(turned(n))
		return known[n]
	end
	if clear(0) >= LONG then
		if math.min(clear(1), clear(-1), clear(2), clear(-2)) < LONG then
			fall.guide = way * GUIDE -- a narrow gap: straight through it
		end
		return
	end
	-- The nearest way that has the room, or the one with the most.
	local best, most = 0, 0
	for i = 0, WAYS - 1 do
		local step = if i % 2 == 0 then -i / 2 else (i + 1) / 2
		local ahead = math.min(clear(step), LONG)
		local room = ahead + math.min(clear(step + WAYS / 2), LEGS)
		-- Falling right at a wall and sliding back is the last resort.
		room = math.min(room, LONG) - math.max(LONG - LEGS - ahead, 0) * 0.3
		if room > most + 0.1 then
			best, most = step, room
		end
	end
	local to = turned(best)
	local much, pace = math.max(tips.Magnitude, 2), math.max(goes.Magnitude, 3)
	-- With the wall close ahead the legs go out behind it instead.
	local back = math.max(LONG - clear(best), 0) * SLIDE
	fall.spin = Vector3.new(to.Z * much, spin.Y * 0.3, -to.X * much)
	fall.speed = Vector3.new(to.X * (pace - back), speed.Y, to.Z * (pace - back))
	fall.guide = to * GUIDE
end

-- How far a joint goes in this fall, by its name without the side, `age` seconds
-- after it began. Hips and knees open slowly once they are down, so everybody
-- ends up stretched out and nobody as a heap.
function Collapse.limits(fall: Fall, joint: string, age: number): Limits?
	local limits = Collapse.LIMITS[joint]
	local open = Ease.smooth(Ease.clamp01((age - OPENS) / (Collapse.OPEN - OPENS)))
	if limits and joint == "Hip" then
		local most = fall.curl + (LYING - fall.curl) * open
		return { middle = (most + STRETCHED) / 2, cone = (most - STRETCHED) / 2, twist = limits.twist }
	elseif limits and joint == "Knee" then
		local first = if fall.curl == CURLED then SQUATS else BENT
		local most = first + (LAID - first) * open
		return { middle = -most / 2, cone = most / 2, twist = limits.twist }
	end
	return limits
end

local function starts(fall: Fall, part: string, at: Vector3): (Vector3, Vector3)
	local speed, spin = fall.speed, fall.spin
	local left = string.find(part, "Left") ~= nil
	local bend = if left then fall.fold.Left else fall.fold.Right
	local hip = fall.stiff[if left then "LeftHip" else "RightHip"] ~= nil
	local knee = fall.stiff[if left then "LeftKnee" else "RightKnee"] ~= nil
	if hip and string.find(part, if knee then "Leg" else "UpperLeg") then
		return speed + spin:Cross(at), spin -- still one with the body
	elseif string.find(part, "UpperLeg") then
		-- The knee goes ahead while the foot stays.
		return speed * 0.6, Vector3.new(bend, 0, 0)
	elseif string.find(part, "LowerLeg") then
		return speed * 0.3 + Vector3.new(0, 0, -bend * 0.4), Vector3.new(-bend, 0, 0)
	elseif string.find(part, "Foot") then
		return speed * Vector3.new(0.2, 0, 0.2), Vector3.zero
	end
	return speed + spin:Cross(at), spin
end

-- How fast a part sets off, `at` seen from the hips.
function Collapse.starts(fall: Fall, part: string, at: Vector3): (Vector3, Vector3)
	local speed, spin = starts(fall, part, at)
	return speed * PACE, spin * PACE
end

return Collapse
