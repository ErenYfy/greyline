--!strict
-- Halvard's layout, read off docs/halvard-map-plan.png (approved 2026-12-19).
-- Studs from the middle of the map: +X east, +Z south.

export type Path = { width: number, points: { { number } } }
export type Pad = { x0: number, z0: number, x1: number, z1: number, surface: string }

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
	{ width = 14, points = { { -700, 150 }, { -797, 2 } } },
} :: { Path }

Plan.canal = {
	width = 70,
	points = { { -1000, 728 }, { -500, 698 }, { 0, 716 }, { 520, 690 }, { 1000, 708 } },
} :: Path

-- Flat ground under buildings and yards.
Plan.pads = {
	{ x0 = 268, z0 = 284, x1 = 444, z1 = 434, surface = "gravel" }, -- gas station
} :: { Pad }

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
	{ id = "south_checkpoint", x = 889, z = 880 },
	{ id = "radio_mast", x = -831, z = 0 },
}

return Plan
