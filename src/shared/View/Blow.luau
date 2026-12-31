--!strict
-- Which side a hit came from, for the one who was hit: the edge of the picture
-- on that side goes dark and the view is knocked the other way.
local Blow = {}

export type Sides = { left: number, right: number, top: number, bottom: number }

local EVEN = 0.45 -- what every edge gets, wherever it came from
local MORE = 1.1 -- on top of that for the side it came from

-- `way` is where the bullet was going. Shares of the darkness for each edge; from
-- behind it's the bottom one.
function Blow.sides(camera: CFrame, way: Vector3?): Sides
	if way == nil or way.Magnitude < 0.1 then
		return { left = 1, right = 1, top = 1, bottom = 1 }
	end
	local seen = camera:VectorToObjectSpace(way.Unit)
	local function edge(from: number): number
		return EVEN + MORE * math.max(0, from)
	end
	return { left = edge(seen.X), right = edge(-seen.X), top = edge(seen.Z), bottom = edge(-seen.Z) }
end

-- How far up and to the left the view goes, each -1 to 1.
function Blow.knock(camera: CFrame, way: Vector3?, random: () -> number): (number, number)
	if way == nil or way.Magnitude < 0.1 then
		return 1, (if random() < 0.5 then -1 else 1) * (0.4 + random() * 0.6)
	end
	local seen = camera:VectorToObjectSpace(way.Unit)
	local up = if seen.Z > -0.3 then 0.5 + 0.5 * math.max(0, seen.Z) else -0.8
	return up, math.clamp(-seen.X * 1.3 + (random() - 0.5) * 0.4, -1, 1)
end

return Blow
