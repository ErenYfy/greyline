--!strict
-- Greybox layout of Halvard, taken from the approved top-down plan
-- (docs/halvard-map-plan.png). Plan coordinates: 0..2000 studs, x to the east,
-- y to the south. Greybox.luau converts them to world space (centre at origin).
-- The Phase 5 art pass replaces the greybox but keeps these positions.

export type Rect = { x0: number, y0: number, x1: number, y1: number }

export type Building = {
	x0: number,
	y0: number,
	x1: number,
	y1: number,
	name: string,
	height: number,
	loot: "crate" | "lab" | "loose",
	crates: number,
}

export type Extract = {
	name: string,
	x: number,
	y: number,
	radius: number,
	rule: "always" | "random" | "key" | "payment" | "radio",
}

export type Layout = {
	size: number,
	buildings: { Building },
	roads: { { width: number, points: { Vector2 } } },
	rail: { Vector2 },
	canal: { width: number, points: { Vector2 } },
	forests: { { Vector2 } },
	fences: { Rect },
	landmarks: { { name: string, x: number, y: number, height: number, radius: number } },
	spawns: { Vector2 },
	extracts: { Extract },
}

local function B(
	name: string,
	x0: number,
	y0: number,
	x1: number,
	y1: number,
	height: number,
	loot: "crate" | "lab" | "loose",
	crates: number
): Building
	return { name = name, x0 = x0, y0 = y0, x1 = x1, y1 = y1, height = height, loot = loot, crates = crates }
end

local V = Vector2.new

local layout: Layout = {
	size = 2000,
	buildings = {
		-- Chemical factory (boss area in Phase 3)
		B("Factory main hall", 770, 200, 1060, 420, 34, "lab", 4),
		B("Factory lab block", 1090, 180, 1270, 330, 22, "lab", 3),
		B("Factory process hall", 1090, 360, 1270, 560, 26, "crate", 3),
		B("Factory stores", 780, 460, 960, 570, 16, "crate", 2),
		B("Factory office", 990, 450, 1060, 570, 16, "loose", 1),
		-- Rail and warehouse yard
		B("Warehouse A", 1450, 560, 1650, 680, 22, "crate", 3),
		B("Warehouse B", 1700, 560, 1900, 680, 22, "crate", 3),
		B("Depot office", 1450, 800, 1620, 990, 16, "crate", 2),
		B("Warehouse C", 1660, 800, 1900, 900, 20, "crate", 2),
		B("Warehouse D", 1660, 930, 1900, 1020, 20, "crate", 2),
		-- Town centre
		B("Pharmacy", 860, 960, 970, 1040, 14, "loose", 2),
		B("Corner shop", 860, 1060, 970, 1120, 14, "loose", 1),
		B("Town hall", 1030, 960, 1150, 1050, 18, "crate", 2),
		B("Garage", 1030, 1190, 1140, 1260, 14, "crate", 1),
		B("Bar", 860, 1190, 970, 1290, 14, "loose", 1),
		B("Hardware store", 1030, 1280, 1160, 1360, 14, "crate", 2),
		B("Post office", 860, 1310, 970, 1380, 14, "loose", 1),
		-- Apartment blocks
		B("Block 1", 380, 1200, 620, 1260, 28, "loose", 2),
		B("Block 2", 380, 1300, 620, 1360, 28, "loose", 2),
		B("Block 3", 380, 1410, 620, 1470, 28, "loose", 2),
		B("Block 4", 660, 1210, 720, 1460, 28, "loose", 2),
		B("Block 5", 470, 1530, 700, 1590, 20, "loose", 1),
		-- Gas station, sawmill, docks, checkpoint
		B("Gas station shop", 1300, 1380, 1400, 1420, 12, "loose", 1),
		B("Sawmill", 330, 330, 500, 420, 20, "crate", 2),
		B("Sawmill shed", 520, 350, 580, 450, 14, "crate", 1),
		B("Dock warehouse", 540, 1600, 780, 1650, 16, "crate", 2),
		B("Checkpoint hut", 1840, 1800, 1900, 1840, 10, "loose", 1),
	},
	roads = {
		{ width = 34, points = { V(1000, 580), V(1000, 1760), V(1000, 2000) } },
		{
			width = 34,
			points = { V(1000, 1450), V(1500, 1450), V(1750, 1600), V(1880, 1850), V(1950, 2000) },
		},
		{ width = 28, points = { V(300, 1150), V(1000, 1150), V(1450, 1100), V(2000, 1080) } },
		{ width = 20, points = { V(1000, 820), V(700, 800), V(450, 560), V(250, 250), V(110, 60) } },
		{ width = 16, points = { V(300, 1150), V(200, 1000) } },
	},
	rail = { V(250, 720), V(900, 700), V(1400, 740), V(2000, 760) },
	canal = { width = 70, points = { V(0, 1730), V(500, 1700), V(1000, 1720), V(1500, 1690), V(2000, 1710) } },
	forests = {
		{ V(0, 0), V(700, 0), V(680, 180), V(620, 620), V(300, 700), V(0, 720) },
		{ V(0, 720), V(300, 700), V(280, 900), V(330, 1150), V(250, 1450), V(0, 1500) },
		{ V(0, 1800), V(2000, 1820), V(2000, 2000), V(0, 2000) },
		{ V(1500, 0), V(2000, 0), V(2000, 420), V(1700, 430), V(1450, 200) },
	},
	fences = {
		{ x0 = 720, y0 = 130, x1 = 1320, y1 = 610 }, -- factory perimeter
	},
	landmarks = {
		{ name = "Smokestack", x = 840, y = 170, height = 140, radius = 8 },
		{ name = "Smokestack", x = 900, y = 170, height = 150, radius = 8 },
		{ name = "Smokestack", x = 960, y = 170, height = 140, radius = 8 },
		{ name = "Water tower", x = 1190, y = 920, height = 70, radius = 14 },
		{ name = "Radio mast", x = 170, y = 1000, height = 160, radius = 3 },
	},
	spawns = {
		V(60, 480),
		V(60, 1450),
		V(450, 1960),
		V(1350, 1960),
		V(1950, 1300),
		V(1950, 450),
		V(1450, 60),
		V(640, 60),
	},
	extracts = {
		{ name = "Rail Tunnel", x = 1975, y = 760, radius = 18, rule = "always" },
		{ name = "Logging Road", x = 110, y = 60, radius = 18, rule = "always" },
		{ name = "Canal Barge", x = 650, y = 1780, radius = 16, rule = "random" },
		{ name = "Freight Gate", x = 1000, y = 110, radius = 14, rule = "key" },
		{ name = "South Checkpoint", x = 1890, y = 1880, radius = 14, rule = "payment" },
		{ name = "Radio Mast", x = 170, y = 1000, radius = 16, rule = "radio" },
	},
}

return layout
