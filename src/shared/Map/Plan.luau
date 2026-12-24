--!strict
-- Halvard's layout, read off docs/halvard-map-plan.png (approved 2026-12-19).
-- Studs from the middle of the map: +X east, +Z south.

export type Path = { width: number, points: { { number } } } -- x, z and, if not 0, height
-- Whose background sound is heard there (AreaSounds).
export type Sound = "sawmill" | "docks" | "factory" | "rails" | "town" | "radio"
export type Pad = {
	x0: number,
	z0: number,
	x1: number,
	z1: number,
	surface: string,
	y: number?,
	sound: Sound?,
}
export type Mound = { x: number, z: number, reach: number, high: number }

local Plan = {}

Plan.HALF = 1000 -- the map runs from -1000 to 1000 both ways
Plan.OUTER = 1120 -- the ground goes on this far; what waits there is in `border`
Plan.border =
	{ north = "mines", west = "mines", south = "snipers", east = "snipers" } :: { [string]: "mines" | "snipers" }

Plan.roads = {
	{ width = 33, points = { { 0, -420 }, { 0, 1000 } } },
	{ width = 27, points = { { -700, 150 }, { 0, 150 }, { 450, 100 }, { 1000, 80 } } },
	{ width = 33, points = { { 0, 450 }, { 503, 450 }, { 751, 600 }, { 875, 820 }, { 950, 1000 } } },
	{ width = 20, points = { { -890, -941 }, { -741, -762 }, { -549, -446 }, { -301, -202 }, { 0, -182 } } },
	{ width = 14, points = { { -700, 150 }, { -785, 20, 30 }, { -797, 2, 30 } } },
} :: { Path }

-- The rail line, from its end in the forest to the tunnel.
Plan.rails = {
	{
		width = 14,
		points = {
			{ -750, -281 },
			{ -390, -292 },
			{ -102, -300 },
			{ 50, -292 },
			{ 421, -259 },
			{ 1000, -242 },
		},
	},
} :: { Path }

Plan.canal = {
	width = 70,
	points = { { -1000, 728 }, { -500, 698 }, { 0, 716 }, { 520, 690 }, { 1000, 708 } },
} :: Path

-- Flat ground under buildings and yards.
Plan.pads = {
	{ x0 = 268, z0 = 284, x1 = 444, z1 = 434, surface = "gravel" }, -- gas station
	{ x0 = -292, z0 = -884, x1 = 332, z1 = -378, surface = "gravel", sound = "factory" }, -- factory
	{ x0 = 430, z0 = -462, x1 = 922, z1 = 62, surface = "gravel", sound = "rails" }, -- rail yard
	{ x0 = -168, z0 = -120, x1 = 240, z1 = 136, surface = "turf", sound = "town" }, -- town, north half
	{ x0 = -168, z0 = 136, x1 = 204, z1 = 402, surface = "turf", sound = "town" }, -- town, south half
	{ x0 = -644, z0 = 180, x1 = -262, z1 = 484, surface = "turf", sound = "town" }, -- apartment blocks
	{ x0 = -550, z0 = 512, x1 = -200, z1 = 648, surface = "gravel", sound = "docks" }, -- docks
	{ x0 = -392, z0 = 758, x1 = -306, z1 = 806, surface = "soil", sound = "docks" }, -- barge landing
	{ x0 = -640, z0 = -692, x1 = -376, z1 = -478, surface = "soil", sound = "sawmill" }, -- sawmill
	{ x0 = -872, z0 = -42, x1 = -790, z1 = 40, surface = "gravel", y = 30, sound = "radio" }, -- radio hill
	{ x0 = 812, z0 = 778, x1 = 940, z1 = 896, surface = "gravel" }, -- south checkpoint
	{ x0 = -994, z0 = 658, x1 = -946, z1 = 674, surface = "gravel" }, -- canal weir, north bank
	{ x0 = -990, z0 = 778, x1 = -954, z1 = 794, surface = "soil" }, -- and south bank
} :: { Pad }

-- Small places in between, by their middle, with a level pad under each. `y` is
-- how high it lies, so it sits in the hills round it. Built in Areas/Places.luau.
Plan.places = {
	wreck = { x = -690, z = -655, w = 48, d = 40, surface = "soil" },
	stand = { x = -820, z = -470, w = 36, d = 36, surface = "soil", y = 5 },
	hunters = { x = -540, z = -850, w = 52, d = 44, surface = "soil", y = -3 },
	barn = { x = -470, z = -190, w = 64, d = 52, surface = "soil", y = 4 },
	halt = { x = -44, z = -270, w = 68, d = 34, surface = "gravel" },
	camp = { x = 720, z = -800, w = 48, d = 44, surface = "soil" },
	drums = { x = 600, z = -680, w = 48, d = 44, surface = "soil", y = -1 },
	farm = { x = 690, z = 330, w = 76, d = 60, surface = "soil", y = 3 },
	queue = { x = 590, z = 532, w = 60, d = 34, surface = "gravel" },
	graves = { x = -790, z = 300, w = 76, d = 64, surface = "turf", y = 2 },
	fishers = { x = -735, z = 628, w = 52, d = 40, surface = "soil", y = 6 },
	reception = { x = -440, z = 900, w = 84, d = 60, surface = "soil", y = 3 },
	cache = { x = 220, z = 890, w = 44, d = 40, surface = "soil", y = -3 },
	line = { x = 620, z = 890, w = 72, d = 48, surface = "soil", y = -2 },
	siren = { x = -245, z = 108, w = 36, d = 28, surface = "turf" },
	gardens = { x = 900, z = 410, w = 68, d = 52, surface = "turf", y = 5 },
} :: { [string]: { x: number, z: number, w: number, d: number, surface: string, y: number? } }

for _, p in Plan.places do
	table.insert(Plan.pads, {
		x0 = p.x - p.w / 2,
		z0 = p.z - p.d / 2,
		x1 = p.x + p.w / 2,
		z1 = p.z + p.d / 2,
		surface = p.surface,
		y = p.y,
	})
end

-- Hills that belong to the layout. Roads, rails and yards stay level in them.
Plan.mounds = {
	{ x = -831, z = 0, reach = 230, high = 34 }, -- radio hill
	{ x = 1000, z = -330, reach = 170, high = 40 }, -- both sides of the rail tunnel
	{ x = 1000, z = -152, reach = 170, high = 40 },
} :: { Mound }

-- Forests, as corners going round. The rest of the map is fields with clumps.
Plan.woods = {
	{
		{ -1000, -1000 },
		{ -300, -1000 },
		{ -380, -370 },
		{ -640, -300 },
		{ -703, -274 },
		{ -720, -100 },
		{ -672, 146 },
		{ -748, 455 },
		{ -1000, 500 },
	},
	{ { 500, -1000 }, { 448, -800 }, { 699, -571 }, { 1000, -579 }, { 1000, -1000 } },
	{ { -1000, 800 }, { 1000, 820 }, { 1000, 1000 }, { -1000, 1000 } },
} :: { { { number } } }

Plan.spawns = {
	{ -360, -943 },
	{ 450, -943 },
	{ 951, -553 },
	{ -940, -523 },
	{ -940, 448 },
	{ 951, 297 },
	{ -550, 957 },
	{ 349, 957 },
}

Plan.extracts = {
	{ id = "rail_tunnel", x = 980, z = -241 },
	{ id = "logging_road", x = -890, z = -941 },
	{ id = "canal_barge", x = -351, z = 778 },
	{ id = "freight_gate", x = 0, z = -890 },
	{ id = "canal_weir", x = -972, z = 676 }, -- for whole squads
	{ id = "south_checkpoint", x = 889, z = 880 },
	{ id = "radio_mast", x = -831, z = 0 },
}

return Plan
