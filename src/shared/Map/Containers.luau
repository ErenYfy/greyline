--!strict
-- Furniture with things in it: what opens, how far and in which order, and
-- where in it a thing lies. The map has a model for each, tagged "Container",
-- with the attributes Kind, Scale (studs to a metre) and Light (0 to 1, how much
-- daylight gets there). Its parts stand as they are when everything is shut.
--
-- server/Containers decides what is open and what is in it, client/Containers
-- moves the parts. Each space is one grid of the container (Inventory/Roots), so
-- where a thing lies on the screen is where it lies in the furniture.
--
-- Lengths are metres from the middle of its foot: x to the right, y up and z to
-- the front, as one sees it standing before it.
local Containers = {}

export type Leaf = {
	name: string, -- its part, and the attribute that says since when it's open
	with: { string }, -- parts that move with it
	hinge: Vector3?, -- a door turns around this
	turn: number?, -- degrees
	slide: number?, -- a drawer comes out this far
	time: number, -- seconds
	sound: string,
	handle: Vector3,
}

-- A row is a place in depth or height: where the things of one row stand.
export type Space = { leaf: string, from: number, to: number, rows: { { y: number, z: number } } }

export type Kind = {
	root: string, -- in Inventory/Roots
	open: string, -- what the key does while it's shut
	middle: Vector3, -- where one looks and reaches
	leaves: { [string]: Leaf },
	first: { { leaf: string, after: number } }, -- what a hand opens first, and when it gets there
	ready: number, -- seconds until one can look in
	spaces: { Space }, -- by grid
	order: { number }, -- grids, as they get searched
	loot: { string }, -- by grid: what LootRoll puts there
}

Containers.TAG = "Container"
Containers.LOOK = 0.35 -- seconds to see what a space holds, or that it's empty

local kinds: { [string]: Kind } = {
	-- The kitchen cupboard of number 9. Its right door leaves less room: a pot stands there.
	cupboard = {
		root = "@cupboard",
		open = "Open the cupboard",
		middle = Vector3.new(0, 0.62, 0.2),
		leaves = {
			Door1 = {
				name = "Door1",
				with = {},
				hinge = Vector3.new(-0.568, 0, 0.211),
				turn = -103,
				time = 0.75,
				sound = "furniture/cupboard_open",
				handle = Vector3.new(-0.04, 0.52, 0.25),
			},
			Door2 = {
				name = "Door2",
				with = {},
				hinge = Vector3.new(0.568, 0, 0.211),
				turn = 108,
				time = 0.75,
				sound = "furniture/cupboard_open",
				handle = Vector3.new(0.045, 0.513, 0.29),
			},
			Drawer1 = {
				name = "Drawer1",
				with = { "Board", "Cutlery" },
				slide = 0.25,
				time = 0.55,
				sound = "furniture/cutlery_open",
				handle = Vector3.new(-0.28, 1.06, 0.29),
			},
			Drawer2 = {
				name = "Drawer2",
				with = { "Cloth" },
				slide = 0.21,
				time = 0.55,
				sound = "furniture/drawer_open",
				handle = Vector3.new(0.277, 1.06, 0.29),
			},
		},
		first = { { leaf = "Door1", after = 0.2 }, { leaf = "Door2", after = 0.62 } },
		ready = 1.25,
		spaces = {
			{ leaf = "Drawer1", from = -0.35, to = -0.055, rows = { { y = 0.918, z = 0.1 } } },
			{ leaf = "Drawer2", from = 0.055, to = 0.5, rows = { { y = 0.918, z = 0.13 } } },
			{
				leaf = "Door1",
				from = -0.525,
				to = -0.02,
				rows = { { y = 0.522, z = 0.045 }, { y = 0.169, z = -0.09 }, { y = 0.169, z = 0.1 } },
			},
			{
				leaf = "Door2",
				from = 0.02,
				to = 0.525,
				rows = { { y = 0.522, z = 0.045 }, { y = 0.169, z = 0.1 } },
			},
		},
		order = { 3, 4, 1, 2 },
		loot = { "drawer", "drawer", "pantry", "pantry" },
	},
}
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
		return CFrame.new(hinge) * CFrame.Angles(0, math.rad((leaf.turn or 0) * open), 0) * CFrame.new(-hinge)
	end
	return CFrame.new(0, 0, (leaf.slide or 0) * open)
end

-- What a thing of one grid stands on, in metres, while its leaf is shut. `cols`
-- is how wide the grid is.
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
