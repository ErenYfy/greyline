--!strict
-- What is seen when a raid ends badly. First through your own eyes: the knees
-- give way, you tip over and lie there. Then where the camera stands: behind the body and a little
-- above it, looking the way the shot came from. The left side of the screen
-- belongs to the words, so both are right of its middle.
local Fallen = {}

Fallen.FIELD = 58

local FAR, NEAR = 9.5, 7.6 -- studs from the body, at first and at last
local UP = 4.3
local ACROSS = 0.68 -- where on the screen the shot came from
local TIP = math.rad(-11)
local LEAST = 5 -- studs of room it needs behind the body
local TRY = { 0, 25, -25, 50, -50, 80, -80, 120, -120, 180 } -- degrees around the body

Fallen.LANDS = 0.62 -- seconds until the head is on the ground
local HANG = 0.08 -- seconds before the knees give way
local LOW = 0.55 -- studs above the ground, lying
local ASIDE, BACK = 1.7, 1.1 -- studs the head moves while it falls
local ROLL, LOOK_UP = math.rad(72), math.rad(9)
local BOUNCE = 0.16 -- studs, once

-- Your own eyes `passed` seconds after the last hit. `high` is how far above the
-- ground they were, `side` 1 or -1 where you tip over, `push` the way the shot
-- went. `room` is how much space there is that way, 0 to 1.
function Fallen.drop(
	eye: CFrame,
	passed: number,
	high: number,
	side: number,
	push: Vector3,
	room: number
): CFrame
	local share = math.clamp((passed - HANG) / (Fallen.LANDS - HANG), 0, 1)
	local down = share * share -- as things fall
	local after = math.max(0, passed - Fallen.LANDS)
	local hop = if after < 0.2 then math.sin(after / 0.2 * math.pi) * BOUNCE else 0
	local _, yaw = eye:ToOrientation()
	local level = CFrame.Angles(0, yaw, 0)
	local pitch = math.asin(math.clamp(eye.LookVector.Y, -1, 1))
	local tip = share * share * (3 - 2 * share)
	local at = eye.Position
		+ (level.RightVector * ASIDE * side + push * BACK) * down * room
		- Vector3.new(0, math.max(0, high - LOW) * down - hop, 0)
	-- The head rolls on a little after it lands.
	local roll = ROLL * down + math.rad(6) * (1 - math.exp(-after * 5))
	return CFrame.new(at)
		* level
		* CFrame.Angles(pitch * (1 - tip) + LOOK_UP * tip, 0, 0)
		* CFrame.Angles(0, 0, -roll * side)
end

-- Nobody came back for you: over the roofs, slowly higher. `top` is the height
-- of what is above you.
function Fallen.rise(eye: CFrame, top: number, seconds: number): CFrame
	local _, yaw = eye:ToOrientation()
	local high = math.max(eye.Position.Y + 9, top + 6) + 7 * (1 - math.exp(-seconds / 9))
	return CFrame.new(eye.Position.X, high, eye.Position.Z)
		* CFrame.Angles(0, yaw + math.rad(seconds * 0.5), 0)
		* CFrame.Angles(math.rad(-13), 0, 0)
end

-- `room` says how far one gets from a point along a way. Returns the way it
-- looks across the body, and how far away from it the camera can be.
function Fallen.choose(
	body: Vector3,
	way: Vector3,
	room: (from: Vector3, to: Vector3) -> number
): (Vector3, number)
	local from = body + Vector3.new(0, 1.5, 0)
	local best, most = way, -1
	for _, turn in TRY do
		local turned = CFrame.Angles(0, math.rad(turn), 0) * way
		local back = Vector3.new(0, UP - 1.5, 0) - turned * FAR
		local free = room(from, back) / back.Magnitude * FAR
		if free >= FAR * 0.98 then
			return turned, FAR
		elseif free > most then
			best, most = turned, free
		end
	end
	return best, math.max(1.5, most - 0.6)
end

-- `share` goes from 0 to 1 while the camera comes closer.
function Fallen.camera(body: Vector3, way: Vector3, free: number, share: number, aspect: number): CFrame
	local away = math.min(free, FAR + (NEAR - FAR) * share)
	-- With little room it looks down more steeply.
	local tip = TIP - math.rad(38) * math.clamp(1 - free / LEAST, 0, 1)
	local eye = body - way * away + Vector3.new(0, UP * math.min(1, away / NEAR), 0)
	local wide = math.tan(math.rad(Fallen.FIELD / 2)) * aspect
	local turn = math.atan((2 * ACROSS - 1) * wide)
	return CFrame.lookAlong(eye, way) * CFrame.Angles(0, turn, 0) * CFrame.Angles(tip, 0, 0)
end

-- The same direction without up and down; `other` when nothing is left of it.
function Fallen.flat(way: Vector3, other: Vector3): Vector3
	local flat = way * Vector3.new(1, 0, 1)
	if flat.Magnitude < 0.5 then
		flat = other * Vector3.new(1, 0, 1)
	end
	return if flat.Magnitude < 0.01 then Vector3.new(0, 0, -1) else flat.Unit
end

return Fallen
