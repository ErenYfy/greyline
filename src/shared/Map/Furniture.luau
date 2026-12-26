--!strict
-- The furniture that can be searched, as data for Map/Containers: a new kind is
-- a block here, its grids in Inventory/Roots, its sorts of loot in LootRoll and a
-- model in the map.
--
-- Lengths are metres from the middle of its foot: x to the right, y up and z to
-- the front, as one sees it standing before it.

export type Leaf = {
	name: string, -- its part, and the attribute that says since when it's open
	with: { string }, -- parts that move with it
	hinge: Vector3?, -- a door turns around this
	axis: Vector3?, -- which way the hinge runs; nil is upright, like a door's
	turn: number?, -- degrees
	rise: number?, -- how far it's lifted by turning, like a suitcase over its edge
	slide: number?, -- a drawer comes out this far
	back: number?, -- how far open it stays once it's searched, where it would hide what is under it
	carries: boolean?, -- things lie in it once it's open, and turn with it
	time: number, -- seconds
	sound: string,
	handle: Vector3,
}

-- A row is a place in depth or height: where the things of one row stand. They
-- have room from `from` to `to`, from `back` to `front` and up to `tall` over it.
export type Space = {
	leaf: string,
	from: number,
	to: number,
	back: number,
	front: number,
	tall: number,
	rows: { { y: number, z: number } },
}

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
				back = 0.25,
				time = 0.55,
				sound = "furniture/cutlery_open",
				handle = Vector3.new(-0.28, 1.06, 0.29),
			},
			Drawer2 = {
				name = "Drawer2",
				with = { "Cloth" },
				slide = 0.21,
				back = 0.25,
				time = 0.55,
				sound = "furniture/drawer_open",
				handle = Vector3.new(0.277, 1.06, 0.29),
			},
		},
		first = { { leaf = "Door1", after = 0.2 }, { leaf = "Door2", after = 0.62 } },
		ready = 1.25,
		spaces = {
			{
				leaf = "Drawer1",
				from = -0.35,
				to = -0.055,
				back = -0.1,
				front = 0.2,
				tall = 0.15,
				rows = { { y = 0.918, z = 0.1 } },
			},
			{
				leaf = "Drawer2",
				from = 0.055,
				to = 0.5,
				back = 0.04,
				front = 0.2,
				tall = 0.15,
				rows = { { y = 0.918, z = 0.13 } },
			},
			{
				leaf = "Door1",
				from = -0.525,
				to = -0.02,
				back = -0.22,
				front = 0.19,
				tall = 0.31,
				rows = { { y = 0.522, z = 0.045 }, { y = 0.169, z = -0.09 }, { y = 0.169, z = 0.1 } },
			},
			{
				leaf = "Door2",
				from = 0.02,
				to = 0.525,
				back = -0.02,
				front = 0.19,
				tall = 0.31,
				rows = { { y = 0.522, z = 0.045 }, { y = 0.169, z = 0.1 } },
			},
		},
		order = { 3, 4, 1, 2 },
		loot = { "drawer", "drawer", "pantry", "pantry" },
	},
	-- The chest of drawers: the upper three open, what lies on
	-- the floor is in the way of the others.
	dresser = {
		root = "@dresser",
		open = "Open the drawer",
		middle = Vector3.new(0, 0.6, 0.3),
		leaves = {
			Drawer1 = {
				name = "Drawer1",
				with = {},
				slide = 0.42,
				time = 0.6,
				sound = "furniture/drawer_open",
				handle = Vector3.new(-0.553, 0.78, 0.46),
			},
			Drawer2 = {
				name = "Drawer2",
				with = { "Drawer2Folds" },
				slide = 0.36,
				time = 0.6,
				sound = "furniture/drawer_open",
				handle = Vector3.new(0, 0.78, 0.46),
			},
			Drawer3 = {
				name = "Drawer3",
				with = { "Drawer3Folds" },
				slide = 0.4,
				time = 0.6,
				sound = "furniture/drawer_open",
				handle = Vector3.new(0.552, 0.78, 0.46),
			},
		},
		first = { { leaf = "Drawer1", after = 0.2 } },
		ready = 0.85,
		spaces = {
			{
				leaf = "Drawer1",
				from = -0.753,
				to = -0.353,
				back = -0.1,
				front = 0.32,
				tall = 0.19,
				rows = { { y = 0.594, z = 0 }, { y = 0.594, z = 0.18 } },
			},
			{
				leaf = "Drawer2",
				from = -0.2,
				to = 0.2,
				back = -0.1,
				front = 0.32,
				tall = 0.19,
				rows = { { y = 0.594, z = 0 }, { y = 0.594, z = 0.18 } },
			},
			{
				leaf = "Drawer3",
				from = 0.352,
				to = 0.752,
				back = -0.1,
				front = 0.32,
				tall = 0.19,
				rows = { { y = 0.594, z = 0 }, { y = 0.594, z = 0.18 } },
			},
		},
		order = { 1, 2, 3 },
		loot = { "drawer", "linen", "drawer" },
	},
	-- A small wooden chest, its lid hinged at the back.
	chest = {
		root = "@chest",
		open = "Open the chest",
		middle = Vector3.new(0, 0.2, 0.1),
		leaves = {
			Lid = {
				name = "Lid",
				with = {},
				hinge = Vector3.new(0, 0.3, -0.19),
				axis = Vector3.xAxis,
				turn = -104,
				time = 0.85,
				sound = "furniture/chest_open",
				handle = Vector3.new(0, 0.3, 0.22),
			},
		},
		first = { { leaf = "Lid", after = 0.2 } },
		ready = 1.05,
		spaces = {
			{
				leaf = "Lid",
				from = -0.31,
				to = 0.31,
				back = -0.165,
				front = 0.165,
				tall = 0.26,
				rows = { { y = 0.024, z = -0.11 }, { y = 0.024, z = -0.02 }, { y = 0.024, z = 0.07 } },
			},
		},
		order = { 1 },
		loot = { "tools_chest" },
	},
	-- A long chest with rope at its ends.
	longbox = {
		root = "@longbox",
		open = "Open the chest",
		middle = Vector3.new(0, 0.25, 0.1),
		leaves = {
			Lid = {
				name = "Lid",
				with = {},
				hinge = Vector3.new(0, 0.437, -0.235),
				axis = Vector3.xAxis,
				turn = -102,
				time = 1,
				sound = "furniture/chest_open",
				handle = Vector3.new(0, 0.43, 0.25),
			},
		},
		first = { { leaf = "Lid", after = 0.2 } },
		ready = 1.2,
		spaces = {
			{
				leaf = "Lid",
				from = -0.46,
				to = 0.46,
				back = -0.205,
				front = 0.205,
				tall = 0.22,
				rows = { { y = 0.2, z = -0.16 }, { y = 0.2, z = -0.06 }, { y = 0.2, z = 0.04 } },
			},
		},
		order = { 1 },
		loot = { "trunk" },
	},
	-- The tall kitchen cupboard: a drawer over one door. The shelves above stand open.
	larder = {
		root = "@larder",
		open = "Open the cupboard",
		middle = Vector3.new(0, 0.65, 0.2),
		leaves = {
			Door = {
				name = "Door",
				with = {},
				hinge = Vector3.new(0.285, 0, 0.327),
				turn = 106,
				time = 0.75,
				sound = "furniture/cupboard_open",
				handle = Vector3.new(-0.24, 0.5, 0.36),
			},
			Drawer = {
				name = "Drawer",
				with = {},
				slide = 0.27,
				back = 0.25,
				time = 0.6,
				sound = "furniture/drawer_open",
				handle = Vector3.new(0, 1.02, 0.35),
			},
		},
		first = { { leaf = "Door", after = 0.2 } },
		ready = 0.95,
		spaces = {
			{
				leaf = "Drawer",
				from = -0.4,
				to = 0.4,
				back = -0.15,
				front = 0.24,
				tall = 0.17,
				rows = { { y = 0.921, z = 0.02 } },
			},
			{
				leaf = "Door",
				from = -0.24,
				to = 0.24,
				back = -0.2,
				front = 0.26,
				tall = 0.37,
				rows = { { y = 0.479, z = 0.12 }, { y = 0.028, z = 0.14 } },
			},
		},
		order = { 2, 1 },
		loot = { "drawer", "pantry" },
	},
	-- The living room cabinet: four doors under the glass, but a sofa
	-- stands before the right ones.
	cabinet = {
		root = "@cabinet",
		open = "Open the cabinet",
		middle = Vector3.new(0, 0.55, 0.2),
		leaves = {
			Door1 = {
				name = "Door1",
				with = {},
				hinge = Vector3.new(-0.885, 0, 0.344),
				turn = -104,
				time = 0.75,
				sound = "furniture/cupboard_open",
				handle = Vector3.new(-0.53, 0.5, 0.39),
			},
			Door2 = {
				name = "Door2",
				with = {},
				hinge = Vector3.new(-0.45, 0, 0.344),
				turn = -98,
				time = 0.75,
				sound = "furniture/cupboard_open",
				handle = Vector3.new(-0.07, 0.5, 0.39),
			},
		},
		first = { { leaf = "Door1", after = 0.2 }, { leaf = "Door2", after = 0.6 } },
		ready = 1.25,
		spaces = {
			{
				leaf = "Door1",
				from = -0.86,
				to = -0.48,
				back = -0.12,
				front = 0.3,
				tall = 0.22,
				rows = { { y = 0.634, z = 0.12 }, { y = 0.368, z = 0.14 }, { y = 0.103, z = 0.16 } },
			},
			{
				leaf = "Door2",
				from = -0.43,
				to = -0.03,
				back = -0.12,
				front = 0.3,
				tall = 0.22,
				rows = { { y = 0.634, z = 0.12 }, { y = 0.368, z = 0.14 }, { y = 0.103, z = 0.16 } },
			},
		},
		order = { 1, 2 },
		loot = { "parlour", "parlour" },
	},
	-- The electric stove: the oven with its rack, and the flap under it.
	stove = {
		root = "@stove",
		open = "Open the oven",
		middle = Vector3.new(0, 0.5, 0.2),
		leaves = {
			Door1 = {
				name = "Door1",
				with = {},
				hinge = Vector3.new(0, 0.357, 0.289),
				axis = Vector3.xAxis,
				turn = 86,
				time = 0.8,
				sound = "furniture/oven_open",
				handle = Vector3.new(0, 0.69, 0.35),
			},
			Door2 = {
				name = "Door2",
				with = {},
				hinge = Vector3.new(0, 0.1, 0.288),
				axis = Vector3.xAxis,
				turn = 84,
				time = 0.7,
				sound = "furniture/oven_open",
				handle = Vector3.new(0, 0.31, 0.35),
			},
		},
		first = { { leaf = "Door1", after = 0.2 } },
		ready = 1,
		spaces = {
			{
				leaf = "Door1",
				from = -0.21,
				to = 0.21,
				back = -0.13,
				front = 0.24,
				tall = 0.15,
				rows = { { y = 0.54, z = 0.09 }, { y = 0.369, z = 0.12 } },
			},
			{
				leaf = "Door2",
				from = -0.21,
				to = 0.21,
				back = -0.13,
				front = 0.24,
				tall = 0.095,
				rows = { { y = 0.228, z = 0.09 } },
			},
		},
		order = { 1, 2 },
		loot = { "oven", "oven" },
	},
	-- A suitcase standing in the street. It tips over and falls open to both sides.
	suitcase = {
		root = "@suitcase",
		open = "Open the suitcase",
		middle = Vector3.new(0, 0.3, 0),
		leaves = {
			Top = {
				name = "Top",
				with = { "TopFolds" },
				hinge = Vector3.new(0, 0.014, 0.006),
				axis = Vector3.xAxis,
				turn = 90,
				rise = 0.105,
				carries = true,
				time = 0.7,
				sound = "furniture/suitcase_open",
				handle = Vector3.new(0, 0.54, 0.06),
			},
			Bottom = {
				name = "Bottom",
				with = { "BottomFolds" },
				hinge = Vector3.new(0, 0.014, 0.006),
				axis = Vector3.xAxis,
				turn = -90,
				rise = 0.115,
				carries = true,
				time = 0.75,
				sound = "furniture/suitcase_fall",
				handle = Vector3.new(0, 0.54, -0.02),
			},
		},
		first = { { leaf = "Top", after = 0.3 }, { leaf = "Bottom", after = 0.36 } },
		ready = 1.25,
		spaces = {
			{
				leaf = "Bottom",
				from = -0.29,
				to = 0.29,
				back = -0.48,
				front = -0.04,
				tall = 0.3,
				rows = { { y = 0.05, z = -0.4 }, { y = 0.05, z = -0.17 } },
			},
			{
				leaf = "Top",
				from = -0.29,
				to = 0.29,
				back = 0.04,
				front = 0.48,
				tall = 0.3,
				rows = { { y = 0.05, z = 0.17 }, { y = 0.05, z = 0.4 } },
			},
		},
		order = { 2, 1 },
		loot = { "luggage", "luggage" },
	},
	-- One that already lies flat: only its upper half opens, like a lid.
	flatcase = {
		root = "@flatcase",
		open = "Open the suitcase",
		middle = Vector3.new(0, 0.2, 0),
		leaves = {
			Bottom = {
				name = "Bottom",
				with = {},
				hinge = Vector3.new(0, 0.104, -0.256),
				axis = Vector3.xAxis,
				turn = -108,
				time = 0.75,
				sound = "furniture/suitcase_open",
				handle = Vector3.new(0, 0.12, 0.3),
			},
		},
		first = { { leaf = "Bottom", after = 0.3 } },
		ready = 1.15,
		spaces = {
			{
				leaf = "Bottom",
				from = -0.29,
				to = 0.29,
				back = -0.22,
				front = 0.23,
				tall = 0.3,
				rows = { { y = 0.05, z = -0.11 }, { y = 0.05, z = 0.11 } },
			},
		},
		order = { 1 },
		loot = { "luggage" },
	},
}

-- The same cupboard once more upstairs, without the china: for cloth.
local linen = table.clone(kinds.cupboard)
linen.root = "@linen"
linen.loot = { "drawer", "linen", "linen", "linen" }
kinds.linen = linen

return kinds
