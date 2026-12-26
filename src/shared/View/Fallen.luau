--!strict
-- Where the camera stands after somebody died: behind the body and a little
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
