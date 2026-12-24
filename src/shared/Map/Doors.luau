--!strict
-- Doors that open. Areas place them with Sketch:door, server/Doors runs them
-- and client/Doors swings what you see.
--
-- A door's origin is its hinge, the leaf goes along +X when it's shut.
local Props = require("./Props")

export type Material = "wood" | "metal" | "glass"

local Doors = {}

Doors.REACH = 8 -- studs from someone's middle to the middle of the leaf
Doors.WIDE = 94 -- degrees a door swings open
Doors.TIME = 0.55 -- seconds that takes

local MATERIALS: { [string]: Material } = {
	front_door = "wood",
	glass_door = "glass",
	house_door = "wood",
	inner_door = "wood",
	steel_door = "metal",
}

function Doors.material(prop: string): Material
	return MATERIALS[prop] or "metal"
end

export type Leaf = { size: { number }, middle: { number } }

function Doors.leaf(prop: string): Leaf?
	local box = Props[prop]
	if box == nil then
		return nil
	end
	local size, middle = {}, {}
	for i = 1, 3 do
		size[i] = box.high[i] - box.low[i]
		middle[i] = (box.high[i] + box.low[i]) / 2
	end
	size[3] = math.min(size[3], 0.3) -- without its handles, so nobody gets caught on them
	return { size = size, middle = middle }
end

-- Which way it opens for someone at this place: away from them.
function Doors.away(hinge: CFrame, from: Vector3): number
	return if hinge:PointToObjectSpace(from).Z > 0 then 1 else -1
end

-- Where a door stands that is turned this many degrees from shut.
function Doors.at(hinge: CFrame, turn: number): CFrame
	return hinge * CFrame.Angles(0, math.rad(turn), 0)
end

return Doors
