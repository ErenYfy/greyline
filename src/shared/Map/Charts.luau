--!strict
-- Paper maps: what somebody in Halvard would have drawn of a place. The Map tab
-- of the inventory shows the one named by workspace's `Chart` attribute; without
-- one there is no tab. In studs, x to the east and z to the south.
export type Rect = { number } -- from x, z to x, z

export type House = {
	at: Rect,
	name: string?,
	open: boolean?, -- one can go in
}

export type Chart = {
	name: string,
	sheet: string, -- the small print in the corner
	from: { x: number, z: number },
	to: { x: number, z: number },
	roads: { Rect },
	paths: { { number } }, -- x, z, x, z and so on
	green: { Rect }, -- gardens and yards
	woods: { { number } }, -- x, z, radius
	fences: { { number } }, -- like paths
	houses: { House },
	words: { { x: number, z: number, text: string, wide: number } }, -- on the ground itself
	shut: { { x: number, z: number, text: string } }, -- where nobody gets through
	ways: { { name: string, x: number, z: number } }, -- out, for looking at home
}

local Charts = {}

local all: { [string]: Chart } = {
	station_street = {
		name = "Station Street",
		sheet = "Town of Halvard, sheet 7",
		from = { x = -84, z = -90 },
		to = { x = 156, z = 70 },
		roads = { { -84, 6, 156, 27 } },
		paths = {
			{ 17, -35, 17.5, -42, 21, -49, 27, -54, 33, -56 },
			{ 17, -36, 6, -37, -3, -35, -6, -20, -6, -2 },
		},
		green = { { -14, -82, 56, -33 }, { -60, 33, 110, 69 } },
		woods = {
			{ -40, -66, 13 },
			{ -62, -76, 12 },
			{ -26, -78, 10 },
			{ 76, -58, 14 },
			{ 98, -70, 15 },
			{ 122, -52, 13 },
			{ 124, -76, 11 },
			{ -70, 47, 11 },
			{ 97, 55, 11 },
			{ 137, 47, 13 },
		},
		fences = { { -14, -34, -14, -82, 56, -82, 56, -31 }, { 120, -4, 120, -40 } },
		houses = {
			{ at = { 0, -32, 38, 0 }, name = "Number 9", open = true },
			{ at = { -50, -28, -14, -1 }, name = "Miners' homes" },
			{ at = { 50, -29, 86, -1 }, name = "Dagmar's Market", open = true },
			{ at = { 91, -23, 117, -1 }, name = "Garage", open = true },
			{ at = { 4, 34, 34, 68 }, name = "Number 10" },
			{ at = { 46, 34, 80, 62 }, name = "Burnt house", open = true },
			{ at = { -50, 34, -10, 64 }, name = "Miners' hall" },
			{ at = { 28, -68, 44, -55 }, name = nil, open = true },
			{ at = { 98, 33, 110, 37 }, name = nil, open = true },
		},
		words = {
			{ x = 33, z = 16.5, text = "Station Street", wide = 80 },
			{ x = 4, z = -60, text = "Yard", wide = 30 },
		},
		shut = { { x = -74, z = 16.5, text = "Army roadblock" }, { x = 127, z = 16.5, text = "Barriers" } },
		ways = { { name = "Bus Stop", x = 104, z = 30 } },
	},
}

function Charts.get(id: unknown): Chart?
	return if type(id) == "string" then all[id] else nil
end

return Charts
