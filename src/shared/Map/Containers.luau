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
Containers.BACK = "Back" -- after a leaf's name: the attribute that says since when it's pushed back
Containers.LOOK = 0.35 -- seconds to see what a space holds, or that it's empty

local SPREAD = 2 -- times its own cells a thing may take when nothing is beside it
local CROWDED = 1.2 -- times its share when something is: soft things touch

local kinds = Furniture
Containers.kinds = kinds

function Containers.get(id: unknown): Kind?
	return if type(id) == "string" then kinds[id] else nil
end

-- Whether a container in the inventory is the inside of furniture.
function Containers.holds(root: string): boolean
	for _, kind in kinds do
		if kind.root == root then
			return true
		end
	end
	return false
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

-- How far open it is so many seconds after it was opened, and after somebody
-- pushed it back again. Nil for what hasn't happened.
function Containers.openness(leaf: Leaf, opened: number?, pushed: number?): number
	if opened == nil then
		return 0
	end
	local open = Containers.ease(leaf, opened / leaf.time)
	if pushed and leaf.back then
		local s = math.clamp(pushed / leaf.time, 0, 1)
		open += (leaf.back - open) * s * s * (3 - 2 * s)
	end
	return open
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

-- Where a thing is in its grid.
export type Cells = { x: number, y: number, w: number, h: number }

-- How a thing of this size lies in the grid's room, in metres: where its middle
-- stands and how much smaller it has to be. A vest in a chest is folded, and
-- nothing looks through the boards. It takes the empty cells around it, up to
-- the `others`. It lies along the longer way and turned by `turn` radians, less
-- when that would press it.
function Containers.fit(
	kind: Kind,
	grid: number,
	cols: number,
	cells: Cells,
	others: { Cells },
	size: Vector3,
	turn: number
): (CFrame, number)
	local space, rows = kind.spaces[grid], kind.spaces[grid].rows
	local x, y, w, h = cells.x, cells.y, cells.w, cells.h
	local at = Containers.spot(kind, grid, cols, x, y, w, h)
	-- Rows of the same height share the depth, shelves have all of it.
	local function level(of: Cells): number
		return rows[math.clamp(of.y + of.h, 1, #rows)].y
	end
	local beside, own = 0, 0
	for i, row in rows do
		if row.y == level(cells) then
			beside += 1
			own += if i > y and i <= y + h then 1 else 0
		end
	end
	local left, right, behind = 0, cols, false
	for _, other in others do
		if level(other) ~= level(cells) then
			continue
		elseif other.x >= x + w then
			right = math.min(right, (other.x + x + w) / 2)
		elseif other.x + other.w <= x then
			left = math.max(left, (other.x + other.w + x) / 2)
		else
			behind = true
		end
	end
	local wide = math.min(cols, w * SPREAD, (right - left) * CROWDED) / cols * (space.to - space.from)
	local deep = math.min(1, math.max(own, 1) / beside * (if behind then CROWDED else SPREAD))
		* (space.front - space.back)
	local function across(angle: number): (number, number)
		local c, s = math.abs(math.cos(angle)), math.abs(math.sin(angle))
		return c * size.X + s * size.Z, s * size.X + c * size.Z
	end
	local function room(angle: number): number
		local ax, az = across(angle)
		return math.min(1, wide / ax, deep / az, space.tall / size.Y)
	end
	local along = if room(math.pi / 2) > room(0) * 1.1 then math.pi / 2 else 0
	local best = room(along)
	local angle = along
	for i = 4, 1, -1 do
		if room(along + turn * i / 4) >= best * 0.96 then
			angle = along + turn * i / 4
			break
		end
	end
	local scale = room(angle)
	local ax, az = across(angle)
	ax, az = ax * scale / 2, az * scale / 2
	local spot = Vector3.new(
		math.clamp(at.X, space.from + ax, math.max(space.from + ax, space.to - ax)),
		at.Y,
		math.clamp(at.Z, space.back + az, math.max(space.back + az, space.front - az))
	)
	return CFrame.new(spot) * CFrame.Angles(0, angle, 0), scale
end

return Containers
