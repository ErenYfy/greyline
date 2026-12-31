--!strict
-- Doors that open. Areas place them with Sketch:door, server/Doors runs them
-- and client/Doors swings what you see.
--
-- A door's origin is its hinge, the leaf goes along +X when it's shut.
local Ease = require("../Core/Ease")
local Props = require("./Props")

export type Material = "wood" | "metal" | "glass"

local Doors = {}

Doors.REACH = 8 -- studs from someone's middle to the middle of the leaf
Doors.WIDE = 94 -- degrees a door swings open
Doors.TIME = 0.55 -- seconds that takes
Doors.SLOW = 42 -- degrees per second while someone eases it open or shut
Doors.ASIDE = 60 -- opened less than this, it's still in the way
Doors.PRESSED = 38 -- degrees a handle turns down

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

-- Degrees it stands at `since` seconds after somebody pushed it. It flies open
-- and swings a little at the end; shut, it falls into its frame and stops dead.
function Doors.swing(from: number, goal: number, since: number): number
	local share = if goal == 0
		then math.clamp(since / Doors.TIME, 0, 1) ^ 1.6
		else Ease.land(since, -0.12, Doors.TIME, 0.35)
	local start = if goal == 0 then 0 else Ease.land(0, -0.12, Doors.TIME, 0.35)
	return from + (goal - from) * (share - start) / (1 - start)
end

-- Where a door stands that is turned this many degrees from shut.
function Doors.at(hinge: CFrame, turn: number): CFrame
	return hinge * CFrame.Angles(0, math.rad(turn), 0)
end

return Doors
