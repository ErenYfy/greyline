--!strict
-- How a kind of people stands and carries a gun while nobody is around to shoot
-- at. From far off the outline says who it is: a miner has the gun over his
-- shoulder like a pickaxe, a soldier holds it upright in front of his chest.
-- Everything is seen from between the shoulders, facing ahead.
local Grip = require("./Grip")
local GunTypes = require("../Guns/Types")

export type Carry = {
	way: Vector3, -- where the muzzle points
	up: Vector3, -- about where the sights are
	grip: Vector3, -- the pistol grip
	hand: Vector3, -- the middle of the right hand from there, in the gun's own space
	left: Vector3?, -- the left hand. Left out: on the gun
	share: number?, -- and where there: 0 the front of the handguard, 1 the magazine well
	pistol: boolean?, -- one without a stock is carried like this too
}

export type Stance = {
	carry: Carry?, -- left out: in front of the belly in both hands (CarryPose)
	slouch: number, -- the back bent forward; below 0 straighter
	square: number, -- 1 the chest faces ahead while the gun is carried, 0 it is turned away
	wide: number, -- each foot further out
	sink: number, -- softer knees
	heavy: number, -- how far the weight goes from leg to leg
	ready: number, -- the muzzle of a carried gun further up
	swing: number, -- how far a free hand swings on a calm walk, in studs
	roll: number, -- how far the shoulders go from side to side then
	give: number, -- how far the arm with the gun swings
	restless: number, -- how much of the time the hands find something to do
}

local Stance = {}

-- Hanging from one hand beside the leg, as if it was nothing.
local HANG: Carry = {
	way = Vector3.new(-0.5, -0.72, -0.48),
	up = Vector3.new(-0.3, 0.6, -0.75),
	grip = Vector3.new(1.07, -0.96, -0.76),
	hand = Vector3.new(0.03, -0.2, 0.04),
	left = Vector3.new(-1.22, -1.42, -0.55),
	pistol = true,
}
-- Over the right shoulder, the way they carried their tools to work.
local SHOULDER: Carry = {
	way = Vector3.new(0.14, 0.92, 0.36),
	up = Vector3.new(0, -0.36, 0.92),
	grip = Vector3.new(1.05, -0.85, -1.4),
	hand = Vector3.new(0.05, 0.72, 0.15),
	left = Vector3.new(-1.18, -1.38, -0.62),
}
-- Upright in front of the chest, by the book.
local PORT: Carry = {
	way = Vector3.new(-0.62, 0.76, -0.12),
	up = Vector3.new(0.76, 0.62, -0.1),
	grip = Vector3.new(0.42, -1.12, -1.2),
	hand = Vector3.new(-0.24, -0.3, 0.12),
	share = 0.3,
}
-- The butt on the hip and the muzzle in the air. The other hand has nothing to do.
local HIP: Carry = {
	way = Vector3.new(0.52, 0.72, -0.46), -- away from the face
	up = Vector3.new(-0.3, 0.6, 0.74),
	grip = Vector3.new(1.22, -0.89, -0.73),
	hand = Vector3.new(0.05, -0.18, 0.16),
	left = Vector3.new(-0.72, -1.38, -0.72),
}
-- Kept close to the body, the other hand ahead of them, feeling the way as they
-- did in the dark.
local FEEL: Carry = {
	way = Vector3.new(-0.52, 0.08, -0.85),
	up = Vector3.new(-0.1, 0.98, -0.1),
	grip = Vector3.new(0.94, -1.17, -0.54),
	hand = Vector3.new(0.05, -0.2, 0.04),
	left = Vector3.new(-1.05, -0.45, -1.7),
}

local PLAIN: Stance = {
	slouch = 0.03,
	square = 0,
	wide = 0,
	sink = 0,
	heavy = 1,
	ready = 0,
	restless = 0.6,
	swing = 0.4,
	roll = 0.6,
	give = 0.03,
}

-- By name, as Ai/Kinds gives them out. Everybody else is plain.
local all: { [string]: Stance } = {
	loose = {
		carry = HANG,
		slouch = 0.12,
		square = 0.8,
		wide = 0.04,
		sink = 0.03,
		heavy = 1.4,
		ready = -0.08,
		restless = 0.65,
		swing = 0.5,
		roll = 1.2,
		give = 0.16,
	},
	worker = {
		carry = SHOULDER,
		slouch = 0.14,
		square = 0.8,
		wide = 0.14,
		sink = 0.05,
		heavy = 1.5,
		ready = -0.08,
		restless = 0.5,
		swing = 0.62,
		roll = 1.4,
		give = 0.05,
	},
	drilled = {
		carry = PORT,
		slouch = -0.04,
		square = 1,
		wide = -0.05,
		sink = 0,
		heavy = 0.4,
		ready = 0.16,
		restless = 0.2,
		swing = 0,
		roll = 0.3,
		give = 0.02,
	},
	bent = {
		carry = FEEL,
		slouch = 0.26, -- no more: the pose that is shot at stands upright
		square = 0.7,
		wide = 0.1,
		sink = 0.2,
		heavy = 0.2,
		ready = 0,
		restless = 0,
		swing = 0.12,
		roll = 0.2,
		give = 0.02,
	},
	guard = {
		slouch = 0.02,
		square = 0.6,
		wide = 0.15,
		sink = 0.05,
		heavy = 0.6,
		ready = 0,
		restless = 0.3,
		swing = 0,
		roll = 0.7,
		give = 0.03,
	},
	boss = {
		carry = HIP,
		slouch = -0.02,
		square = 0.8,
		wide = 0.12,
		sink = 0,
		heavy = 0.7,
		ready = 0,
		restless = 0.15,
		swing = 0.14,
		roll = 1,
		give = 0.04,
	},
}

Stance.all = all

function Stance.get(name: string?): Stance
	return name and all[name] or PLAIN
end

-- Without a stock there is nothing to lay over a shoulder.
function Stance.fits(carry: Carry, rig: GunTypes.Rig): boolean
	return carry.pistol == true or rig.max.Z - rig.points.PistolGrip.Z >= 0.4
end

local FLOOR = -2.95 -- the ground from between the shoulders, a bit above it

-- A long gun hangs flatter, or its muzzle would be in the ground.
local function clear(carry: Carry, long: number): Vector3
	local way = carry.way.Unit
	local most = math.min((FLOOR - carry.grip.Y) / long, 0)
	if way.Y >= most then
		return way
	end
	local flat = Vector3.new(way.X, 0, way.Z).Unit * math.sqrt(1 - most * most)
	return flat + Vector3.new(0, most, 0)
end

-- The gun and both hands, seen from `look`'s parent.
function Stance.place(carry: Carry, rig: GunTypes.Rig, look: CFrame): (CFrame, Vector3, Vector3)
	local grip = rig.points.PistolGrip
	local back = -clear(carry, math.max(grip.Z - rig.min.Z, 1))
	local right = carry.up:Cross(back).Unit
	local turn = CFrame.fromMatrix(carry.grip, right, back:Cross(right), back)
	local gun = look * turn * CFrame.new(-grip)
	local left = carry.left
	if left then
		return gun, gun * (grip + carry.hand), look * left
	end
	local line = rig.grips.under
	local front, rear = line[1].Z, line[#line].Z
	local under = Grip.under(rig, front + (rear - front) * (carry.share or 0))
	return gun, gun * (grip + carry.hand), gun * (under + Vector3.new(-0.15, -0.35, 0))
end

return Stance
