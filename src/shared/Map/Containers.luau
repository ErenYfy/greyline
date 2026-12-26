--!strict
-- Furniture with things in it: how its parts move and where in it a thing lies.
-- What there is and what of it opens is in Map/Furniture. The map has a model for each, tagged "Container",
-- with the attributes Kind, Scale (studs to a metre) and Light (0 to 1, how much
-- daylight gets there). Its parts stand as they are when everything is shut.
--
-- server/Containers decides what is open and what is in it, client/Containers
-- moves the parts. Each space is one grid of the container (Inventory/Roots), so
-- where a thing lies on the screen is where it lies in the furniture.
--
-- Lengths are metres from the middle of its foot: x to the right, y up and z to
-- the front, as one sees it standing before it.
local Furniture = require("./Furniture")

local Containers = {}

export type Leaf = Furniture.Leaf
export type Space = Furniture.Space
export type Kind = Furniture.Kind

Containers.TAG = "Container"
Containers.LOOK = 0.35 -- seconds to see what a space holds, or that it's empty

local kinds = Furniture
Containers.kinds = kinds

function Containers.get(id: unknown): Kind?
	return if type(id) == "string" then kinds[id] else nil
end

-- How far open a leaf is after this share of its time. It starts against its own
-- weight, and a door swings a little too far and comes back.
function Containers.ease(leaf: Leaf, share: number): number
	if share <= 0 then
		return 0
	elseif share >= Containers.over(leaf) then
		return 1
	elseif share < 1 then
		-- Slow at first, fastest just before the middle.
		local s = share ^ 0.85
		return s * s * (3 - 2 * s) * (if leaf.hinge then 1.035 else 1)
	end
	local after = share - 1
	if leaf.hinge then
		return 1 + 0.035 * math.cos(after * 9) * math.exp(-after * 5)
	end
	-- A drawer bumps against its stop.
	return 1 - 0.03 * math.sin(math.min(1, after * 5) * math.pi)
end

-- The share of its time after which nothing of a leaf moves any more.
function Containers.over(leaf: Leaf): number
	return if leaf.hinge then 1.9 else 1.2
end

-- What a leaf's parts are moved by when it is this far open, in metres.
function Containers.moved(leaf: Leaf, open: number): CFrame
	local hinge = leaf.hinge
	if hinge then
		local turned = CFrame.fromAxisAngle(leaf.axis or Vector3.yAxis, math.rad((leaf.turn or 0) * open))
		return CFrame.new(hinge + Vector3.new(0, (leaf.rise or 0) * open, 0)) * turned * CFrame.new(-hinge)
	end
	return CFrame.new(0, 0, (leaf.slide or 0) * open)
end

-- What a thing of one grid stands on, in metres. In a drawer that is while it's
-- shut, in a half of a suitcase while it lies open. `cols` is how wide the grid is.
function Containers.spot(
	kind: Kind,
	grid: number,
	cols: number,
	x: number,
	y: number,
	w: number,
	h: number
): Vector3
	local space = kind.spaces[grid]
	local row = space.rows[math.clamp(y + h, 1, #space.rows)] -- what is two rows high stands on the lower one
	local at = space.from + (space.to - space.from) * (x + w / 2) / cols
	-- Nobody puts things down in a straight line.
	local askew = math.sin(x * 12.9 + y * 78.2 + grid * 37.7)
	return Vector3.new(at + askew * 0.012, row.y, row.z + math.cos(askew * 40) * 0.015)
end

return Containers
