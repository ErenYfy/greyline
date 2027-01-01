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
	hidden: boolean?, -- in a pocket: nobody sees what is in there from outside
	rows: { { y: number, z: number } },
}

export type Kind = {
	root: string, -- in Inventory/Roots
	open: string, -- what the key does while it's shut
	search: string?, -- hands going through it, by what it's made of; nil for cloth, like a bag
	front: boolean?, -- one looks in from the front, and kneels when it's low; nil from above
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
		search = "furniture/search_wood",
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
		search = "furniture/search_wood",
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
		search = "furniture/search_wood",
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
		search = "furniture/search_wood",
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
		front = true,
		search = "furniture/search_wood",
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
		front = true,
		search = "furniture/search_metal",
		middle = Vector3.new(0, 0.5, 0.2),
		leaves = {
			Door1 = {
				name = "Door1",
				with = {},
				hinge = Vector3.new(0, 0.357, 0.289),
				axis = Vector3.xAxis,
				turn = 86,
				back = 0.1, -- down it hides the one under it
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
	-- A long crate for weapons, its lid hinged at the back.
	gunbox = {
		root = "@gunbox",
		open = "Open the crate",
		search = "furniture/search_wood",
		middle = Vector3.new(0, 0.372, 0.125),
		leaves = {
			Lid = {
				name = "Lid",
				with = {},
				hinge = Vector3.new(0, 0.416, -0.231),
				axis = Vector3.xAxis,
				turn = -104,
				time = 1,
				sound = "furniture/chest_open",
				handle = Vector3.new(0, 0.42, 0.25),
			},
		},
		first = { { leaf = "Lid", after = 0.2 } },
		ready = 1.2,
		spaces = {
			{
				leaf = "Lid",
				from = -0.573,
				to = 0.573,
				back = -0.201,
				front = 0.201,
				tall = 0.3,
				rows = { { y = 0.088, z = -0.134 }, { y = 0.088, z = 0 }, { y = 0.088, z = 0.134 } },
			},
		},
		order = { 1 },
		loot = { "gunbox" },
	},
	-- The stowage box of a tank or carrier, torn off and lying beside it.
	stowage = {
		root = "@stowage",
		open = "Open the stowage box",
		search = "furniture/search_metal",
		middle = Vector3.new(0, 0.22, 0.05),
		leaves = {
			Lid = {
				name = "Lid",
				with = {},
				hinge = Vector3.new(0, 0.276, -0.243),
				axis = Vector3.xAxis,
				turn = -112,
				time = 0.9,
				sound = "furniture/stowage_open",
				handle = Vector3.new(0, 0.24, 0.26),
			},
		},
		first = { { leaf = "Lid", after = 0.3 } },
		ready = 1.35,
		spaces = {
			{
				leaf = "Lid",
				from = -0.46,
				to = 0.46,
				back = -0.135,
				front = 0.215,
				tall = 0.22,
				rows = { { y = 0.014, z = -0.08 }, { y = 0.014, z = 0.035 }, { y = 0.014, z = 0.15 } },
			},
		},
		order = { 1 },
		loot = { "stowage" },
	},
	-- An ammunition tin. Its lid turns up around the left end, where the hinge is.
	ammobox = {
		root = "@ammobox",
		open = "Open the ammo box",
		search = "furniture/search_metal",
		middle = Vector3.new(0, 0.184, 0.06),
		leaves = {
			Lid = {
				name = "Lid",
				with = {},
				hinge = Vector3.new(-0.165, 0.194, 0),
				axis = Vector3.zAxis,
				turn = 112,
				time = 0.7,
				sound = "furniture/metal_lid",
				handle = Vector3.new(0.16, 0.19, 0.02),
			},
		},
		first = { { leaf = "Lid", after = 0.2 } },
		ready = 0.95,
		spaces = {
			{
				leaf = "Lid",
				from = -0.142,
				to = 0.142,
				back = -0.056,
				front = 0.056,
				tall = 0.09,
				rows = { { y = 0.134, z = -0.028 }, { y = 0.134, z = 0.028 } },
			},
		},
		order = { 1 },
		loot = { "ammobox" },
	},
	-- A first aid tin.
	medbox = {
		root = "@medbox",
		open = "Open the first aid kit",
		search = "furniture/search_metal",
		middle = Vector3.new(0, 0.1, 0.085),
		leaves = {
			Lid = {
				name = "Lid",
				with = {},
				hinge = Vector3.new(0, 0.095, -0.163),
				axis = Vector3.xAxis,
				turn = -108,
				time = 0.7,
				sound = "furniture/metal_lid",
				handle = Vector3.new(0, 0.1, 0.17),
			},
		},
		first = { { leaf = "Lid", after = 0.2 } },
		ready = 0.95,
		spaces = {
			{
				leaf = "Lid",
				from = -0.233,
				to = 0.233,
				back = -0.144,
				front = 0.144,
				tall = 0.11,
				rows = { { y = 0.008, z = -0.072 }, { y = 0.008, z = 0.072 } },
			},
		},
		order = { 1 },
		loot = { "medbox" },
	},
	-- A tool box with brass catches.
	toolbox = {
		root = "@toolbox",
		open = "Open the toolbox",
		search = "furniture/search_metal",
		middle = Vector3.new(0, 0.15, 0.07),
		leaves = {
			Lid = {
				name = "Lid",
				with = {},
				hinge = Vector3.new(0, 0.144, -0.124),
				axis = Vector3.xAxis,
				turn = -100,
				time = 0.75,
				sound = "furniture/metal_lid",
				handle = Vector3.new(0, 0.15, 0.14),
			},
		},
		first = { { leaf = "Lid", after = 0.2 } },
		ready = 1,
		spaces = {
			{
				leaf = "Lid",
				from = -0.228,
				to = 0.228,
				back = -0.109,
				front = 0.109,
				tall = 0.107,
				rows = { { y = 0.007, z = -0.054 }, { y = 0.007, z = 0.054 } },
			},
		},
		order = { 1 },
		loot = { "toolbox" },
	},
	-- A mechanic's chest: three flat drawers under a lid that stays down.
	toolchest = {
		root = "@toolchest",
		open = "Open the drawer",
		search = "furniture/search_metal",
		middle = Vector3.new(0, 0.26, 0.09),
		leaves = {
			Drawer1 = {
				name = "Drawer1",
				with = {},
				slide = 0.28,
				back = 0.12,
				time = 0.55,
				sound = "furniture/tool_drawer",
				handle = Vector3.new(0, 0.26, 0.18),
			},
			Drawer2 = {
				name = "Drawer2",
				with = {},
				slide = 0.28,
				back = 0.12,
				time = 0.55,
				sound = "furniture/tool_drawer",
				handle = Vector3.new(0, 0.174, 0.18),
			},
			Drawer3 = {
				name = "Drawer3",
				with = {},
				slide = 0.28,
				time = 0.55,
				sound = "furniture/tool_drawer",
				handle = Vector3.new(0, 0.088, 0.18),
			},
		},
		first = { { leaf = "Drawer1", after = 0.2 } },
		ready = 0.8,
		spaces = {
			{
				leaf = "Drawer1",
				from = -0.32,
				to = 0.32,
				back = -0.082,
				front = 0.142,
				tall = 0.074,
				rows = { { y = 0.207, z = 0.03 } },
			},
			{
				leaf = "Drawer2",
				from = -0.32,
				to = 0.32,
				back = -0.082,
				front = 0.142,
				tall = 0.074,
				rows = { { y = 0.121, z = 0.03 } },
			},
			{
				leaf = "Drawer3",
				from = -0.32,
				to = 0.32,
				back = -0.082,
				front = 0.142,
				tall = 0.074,
				rows = { { y = 0.035, z = 0.03 } },
			},
		},
		order = { 1, 2, 3 },
		loot = { "toolbox", "toolbox", "toolbox" },
	},
	-- A steel office desk: the three drawers on the right open.
	desk = {
		root = "@desk",
		open = "Open the drawer",
		search = "furniture/search_metal",
		middle = Vector3.new(0.609, 0.61, 0.21),
		leaves = {
			Drawer1 = {
				name = "Drawer1",
				with = {},
				slide = 0.5,
				back = 0.2,
				time = 0.6,
				sound = "furniture/drawer_open",
				handle = Vector3.new(0.609, 0.61, 0.42),
			},
			Drawer2 = {
				name = "Drawer2",
				with = {},
				slide = 0.5,
				back = 0.2,
				time = 0.6,
				sound = "furniture/drawer_open",
				handle = Vector3.new(0.609, 0.452, 0.42),
			},
			Drawer3 = {
				name = "Drawer3",
				with = {},
				slide = 0.5,
				time = 0.6,
				sound = "furniture/drawer_open",
				handle = Vector3.new(0.609, 0.294, 0.42),
			},
		},
		first = { { leaf = "Drawer1", after = 0.2 } },
		ready = 0.85,
		spaces = {
			{
				leaf = "Drawer1",
				from = 0.451,
				to = 0.769,
				back = -0.079,
				front = 0.369,
				tall = 0.137,
				rows = { { y = 0.55, z = 0.033 }, { y = 0.55, z = 0.257 } },
			},
			{
				leaf = "Drawer2",
				from = 0.452,
				to = 0.77,
				back = -0.079,
				front = 0.368,
				tall = 0.137,
				rows = { { y = 0.391, z = 0.033 }, { y = 0.391, z = 0.256 } },
			},
			{
				leaf = "Drawer3",
				from = 0.452,
				to = 0.77,
				back = -0.079,
				front = 0.365,
				tall = 0.137,
				rows = { { y = 0.231, z = 0.032 }, { y = 0.231, z = 0.254 } },
			},
		},
		order = { 1, 2, 3 },
		loot = { "drawer", "office", "office" },
	},
	-- A nightstand: a drawer over an open shelf.
	nightstand = {
		root = "@nightstand",
		open = "Open the drawer",
		search = "furniture/search_wood",
		middle = Vector3.new(0, 0.56, 0.105),
		leaves = {
			Drawer = {
				name = "Drawer",
				with = {},
				slide = 0.29,
				time = 0.6,
				sound = "furniture/drawer_open",
				handle = Vector3.new(0, 0.566, 0.21),
			},
		},
		first = { { leaf = "Drawer", after = 0.2 } },
		ready = 0.85,
		spaces = {
			{
				leaf = "Drawer",
				from = -0.181,
				to = 0.181,
				back = -0.081,
				front = 0.149,
				tall = 0.171,
				rows = { { y = 0.486, z = -0.023 }, { y = 0.486, z = 0.092 } },
			},
		},
		order = { 1 },
		loot = { "bedside" },
	},
	-- An old cash register, its drawer springs open.
	register = {
		root = "@register",
		open = "Open the till",
		search = "furniture/search_metal",
		middle = Vector3.new(0, 0.075, 0.11),
		leaves = {
			Drawer = {
				name = "Drawer",
				with = {},
				slide = 0.25,
				time = 0.4,
				sound = "furniture/till_open",
				handle = Vector3.new(0, 0.075, 0.22),
			},
		},
		first = { { leaf = "Drawer", after = 0.25 } },
		ready = 0.7,
		spaces = {
			{
				leaf = "Drawer",
				from = -0.19,
				to = 0.188,
				back = -0.033,
				front = 0.11,
				tall = 0.078,
				rows = { { y = 0.045, z = 0.039 } },
			},
		},
		order = { 1 },
		loot = { "till" },
	},
	-- A dustbin. The lid comes off and leans against its side; what is worth taking lies on a
	-- full bag.
	bin = {
		root = "@bin",
		open = "Open the bin",
		search = "furniture/search_metal",
		middle = Vector3.new(0, 0.799, 0.06),
		leaves = {
			Lid = {
				name = "Lid",
				with = {},
				hinge = Vector3.new(1.518, -0.639, 0),
				axis = Vector3.zAxis,
				turn = 75.4,
				rise = 2,
				time = 0.8,
				sound = "furniture/bin_lid",
				handle = Vector3.new(0, 0.97, 0),
			},
		},
		first = { { leaf = "Lid", after = 0.2 } },
		ready = 1,
		spaces = {
			{
				leaf = "Lid",
				from = -0.175,
				to = 0.175,
				back = -0.14,
				front = 0.14,
				tall = 0.241,
				rows = { { y = 0.675, z = -0.07 }, { y = 0.675, z = 0.07 } },
			},
		},
		order = { 1 },
		loot = { "bin" },
	},
	-- A heavy old commode with three wide drawers.
	commode = {
		root = "@commode",
		open = "Open the drawer",
		middle = Vector3.new(0, 0.834, 0.125),
		leaves = {
			Drawer1 = {
				name = "Drawer1",
				with = {},
				slide = 0.33,
				back = 0.15,
				time = 0.6,
				sound = "furniture/drawer_open",
				handle = Vector3.new(0, 0.848, 0.25),
			},
			Drawer2 = {
				name = "Drawer2",
				with = {},
				slide = 0.33,
				back = 0.15,
				time = 0.6,
				sound = "furniture/drawer_open",
				handle = Vector3.new(0, 0.576, 0.25),
			},
			Drawer3 = {
				name = "Drawer3",
				with = {},
				slide = 0.33,
				time = 0.6,
				sound = "furniture/drawer_open",
				handle = Vector3.new(0, 0.304, 0.25),
			},
		},
		first = { { leaf = "Drawer1", after = 0.2 } },
		ready = 0.85,
		spaces = {
			{
				leaf = "Drawer1",
				from = -0.39,
				to = 0.387,
				back = -0.079,
				front = 0.166,
				tall = 0.18,
				rows = { { y = 0.774, z = -0.018 }, { y = 0.774, z = 0.105 } },
			},
			{
				leaf = "Drawer2",
				from = -0.39,
				to = 0.387,
				back = -0.079,
				front = 0.158,
				tall = 0.177,
				rows = { { y = 0.503, z = -0.02 }, { y = 0.503, z = 0.099 } },
			},
			{
				leaf = "Drawer3",
				from = -0.39,
				to = 0.387,
				back = -0.079,
				front = 0.157,
				tall = 0.178,
				rows = { { y = 0.235, z = -0.02 }, { y = 0.235, z = 0.098 } },
			},
		},
		order = { 1, 2, 3 },
		loot = { "drawer", "linen", "linen" },
	},
	-- An old steel house safe. The handle and the dial go along with the door: a part follows one leaf only.
	safe = {
		root = "@safe",
		open = "Open the safe",
		front = true,
		search = "furniture/search_metal",
		middle = Vector3.new(0, 0.32, 0.15),
		leaves = {
			Door = {
				name = "Door",
				with = { "Handle", "Dial" },
				hinge = Vector3.new(0.2355, 0, 0.2225),
				turn = 112,
				time = 1.1,
				sound = "furniture/safe_open",
				handle = Vector3.new(-0.095, 0.25, 0.3),
			},
		},
		first = { { leaf = "Door", after = 0.25 } },
		ready = 1.4,
		spaces = {
			{
				leaf = "Door",
				from = -0.195,
				to = 0.195,
				back = -0.18,
				front = 0.095,
				tall = 0.22,
				rows = { { y = 0.331, z = -0.11 }, { y = 0.331, z = 0.03 } },
			},
			{
				leaf = "Door",
				from = -0.195,
				to = 0.195,
				back = -0.18,
				front = 0.135,
				tall = 0.195,
				rows = { { y = 0.085, z = -0.1 }, { y = 0.085, z = 0.055 } },
			},
		},
		order = { 1, 2 },
		loot = { "safe", "safe" },
	},
	-- A medic's leather bag: the flap over its top and front opens to the back.
	medbag = {
		root = "@medbag",
		open = "Open the bag",
		middle = Vector3.new(0, 0.17, 0.05),
		leaves = {
			Flap = {
				name = "Flap",
				with = {},
				hinge = Vector3.new(0, 0.268, -0.0935),
				axis = Vector3.xAxis,
				turn = -118,
				time = 0.8,
				sound = "furniture/bag_open",
				handle = Vector3.new(0, 0.1, 0.12),
			},
		},
		first = { { leaf = "Flap", after = 0.3 } },
		ready = 1.15,
		spaces = {
			{
				leaf = "Flap",
				from = -0.19,
				to = 0.19,
				back = -0.07,
				front = 0.075,
				tall = 0.11,
				rows = { { y = 0.182, z = -0.035 }, { y = 0.182, z = 0.035 } },
			},
		},
		order = { 1 },
		loot = { "medbox" },
	},
	-- A hide in the ground under turf and leaves: a low mound with a boarded box, its hatch hinged at the back.
	stash = {
		root = "@stash_ground",
		open = "Open the stash",
		search = "furniture/search_wood",
		middle = Vector3.new(0, 0.15, 0.05),
		leaves = {
			Lid = {
				name = "Lid",
				with = {},
				hinge = Vector3.new(0, 0.1995, -0.304),
				axis = Vector3.xAxis,
				turn = -106,
				time = 1.1,
				sound = "furniture/stash_open",
				handle = Vector3.new(0, 0.16, 0.31),
			},
		},
		first = { { leaf = "Lid", after = 0.35 } },
		ready = 1.5,
		spaces = {
			{
				leaf = "Lid",
				from = -0.32,
				to = 0.32,
				back = -0.235,
				front = 0.235,
				tall = 0.12,
				rows = { { y = 0.0125, z = -0.15 }, { y = 0.0125, z = 0 }, { y = 0.0125, z = 0.15 } },
			},
		},
		order = { 1 },
		loot = { "stash" },
	},
	-- A worker's jacket on a wall hook, from its hem up. Its foot is at the wall, not in the middle.
	-- One front swings open. What is in the pockets stays hidden in the cloth.
	jacket = {
		root = "@jacket",
		open = "Search the jacket",
		front = true,
		middle = Vector3.new(0, 0.42, 0.12),
		leaves = {
			Front = {
				name = "Front",
				with = {},
				hinge = Vector3.new(0.1032, 0.7146, 0.1104),
				axis = Vector3.new(-0.0881, 0.9927, -0.082),
				turn = 35,
				time = 0.8,
				sound = "furniture/cloth_open",
				handle = Vector3.new(0, 0.36, 0.19),
			},
		},
		first = { { leaf = "Front", after = 0.25 } },
		ready = 1.1,
		spaces = {
			{
				leaf = "Front",
				from = -0.175,
				to = -0.145,
				back = 0.055,
				front = 0.085,
				tall = 0.025,
				hidden = true,
				rows = { { y = 0.14, z = 0.07 }, { y = 0.14, z = 0.07 } },
			},
			{
				leaf = "Front",
				from = -0.175,
				to = -0.145,
				back = 0.055,
				front = 0.085,
				tall = 0.025,
				hidden = true,
				rows = { { y = 0.2, z = 0.07 }, { y = 0.2, z = 0.07 } },
			},
			{
				leaf = "Front",
				from = -0.175,
				to = -0.145,
				back = 0.055,
				front = 0.085,
				tall = 0.025,
				hidden = true,
				rows = { { y = 0.34, z = 0.07 } },
			},
		},
		order = { 3, 1, 2 },
		loot = { "jacket", "jacket", "jacket" },
	},
}

-- The same cupboard once more upstairs, without the china: for cloth.
local linen = table.clone(kinds.cupboard)
linen.root = "@linen"
linen.search = nil
linen.loot = { "drawer", "linen", "linen", "linen" }
kinds.linen = linen

return kinds
