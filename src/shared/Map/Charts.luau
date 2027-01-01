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

-- A map that somebody drew of it by hand, for whoever carries the item. Its picture is
-- cut in four: `picture`_1 and _2 above, _3 and _4 below.
export type Drawing = {
	item: string,
	picture: string,
	from: { x: number, z: number }, -- what the whole sheet covers
	to: { x: number, z: number },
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
	words: {
		{
			x: number,
			z: number,
			text: string,
			wide: number,
			small: boolean?,
			bare: boolean?,
			turn: number?,
		}
	}, -- on the ground itself
	outside: { Rect }?, -- where nobody gets
	shut: { { x: number, z: number, text: string } }, -- where nobody gets through
	ways: { { name: string, x: number, z: number } }, -- out, for looking at home
	drawing: Drawing?,
}

local Charts = {}

local all: { [string]: Chart } = {
	station_street = {
		name = "Lower Town",
		sheet = "Town of Halvard, sheets 6 to 8",
		drawing = {
			item = "town_map",
			picture = "town_map_sheet",
			from = { x = -160.2, z = -152.2 },
			to = { x = 442.1, z = 464.2 },
		},
		from = { x = -222, z = -124 },
		to = { x = 420, z = 440 },
		roads = { { 0, 60, 34, 430 }, { -54, 20, 392, 46 } },
		paths = {
			{ -26, 356, -40, 356, -58, 346 },
			{ 98, 14, 98, -18 },
			{ 209, 14, 209, -21 },
			{ 151, 14, 151, -20 },
			{ 309, 20, 309, 0 },
			{ 309, -34, 309, -60, 340, -84 },
			{ 16, 20, 16, -18 },
			{ -42, -58, -42, -97 },
		},
		green = {
			{ -84, 70, -27, 222 },
			{ 59, 70, 72, 222 },
			{ -75, 326, -5, 385 },
			{ 142, -42, 228, 13 },
			{ 229, -108, 391, 19 },
			{ 76, -20, 140, 13 },
		},
		woods = {
			{ -64, 428, 10 },
			{ -88, 272, 15 },
			{ -52, 244, 13 },
			{ 270, -88, 14 },
			{ 330, -96, 13 },
			{ 378, -66, 12 },
			{ 246, -62, 12 },
			{ 96, 266, 15 },
			{ 86, 428, 9 },
			{ 140, 120, 20 },
			{ 176, 142, 16 },
			{ 236, 96, 18 },
			{ 262, 122, 20 },
			{ 330, 104, 17 },
			{ 150, 300, 22 },
			{ 184, 322, 18 },
			{ 246, 238, 24 },
			{ 286, 262, 20 },
			{ 352, 300, 22 },
			{ 322, 322, 17 },
			{ 380, 190, 19 },
			{ 230, 392, 20 },
			{ -150, 120, 18 },
			{ -142, 190, 21 },
			{ -150, 330, 20 },
			{ -160, 20, 15 },
		},
		fences = {
			-- the rails, with their sleepers
			{ -84, -66, 104, -66 },
			{ -84, -80, 118, -80, 154, -88, 200, -102, 226, -106 },
			{ -84, -93, 226, -93 },
			-- and real ones
			{ -84, 14, -84, 222, -26, 222 },
			{ 72, 60, 72, 222, 34, 222 },
			{ 200, -42, 200, 13 },
			{ 170, -40, 170, 13 },
			{ -75, 326, -75, 385, -5, 385 },
		},
		houses = {
			{ at = { -26, -47, 58, -18 }, name = "Railway Station", open = true },
			{ at = { 80, -44, 122, -20 }, name = nil, open = true },
			{ at = { -64, -59, -53, -46 }, name = nil, open = true },
			{ at = { -75, 14, -61, 34 }, name = nil, open = true },
			{ at = { 147, -31, 156, -21 }, name = nil, open = true },
			{ at = { 204, -30, 214, -21 }, name = nil, open = true },
			{ at = { 78, 3, 87, 12 }, name = nil, open = true },
			{ at = { -62, -26, -53, -17 }, name = nil, open = true },
			{ at = { -83, -52, -73, -42 }, name = nil },
			{ at = { 60, -109, 73, -98 }, name = nil, open = true },
			{ at = { -21, -8, -10, 1 }, name = nil, open = true },
			{ at = { 125, 46, 148, 57 }, name = nil, open = true },
			{ at = { 250, -34, 290, 0 }, name = nil },
			{ at = { 290, -34, 330, 0 }, name = "Miners' Flats", open = true },
			{ at = { 330, -34, 371, 0 }, name = nil },
			{ at = { -26, 48, -1, 64 }, name = nil },
			{ at = { -27, 72, -1, 100 }, name = nil, open = true },
			{ at = { -25, 108, -1, 146 }, name = nil, open = true },
			{ at = { -26, 152, -1, 177 }, name = nil },
			{ at = { -26, 184, -1, 219 }, name = nil },
			{ at = { 34, 48, 54, 62 }, name = nil },
			{ at = { 34, 70, 58, 100 }, name = nil, open = true },
			{ at = { 34, 112, 59, 146 }, name = nil },
			{ at = { 34, 153, 58, 177 }, name = nil },
			{ at = { 34, 184, 58, 219 }, name = nil },
			{ at = { -23, 256, -1, 282 }, name = nil, open = true },
			{ at = { -29, 287, -1, 323 }, name = nil, open = true },
			{ at = { -32, 335, 0, 373 }, name = nil, open = true },
			{ at = { -28, 387, -1, 423 }, name = nil },
			{ at = { 34, 293, 62, 327 }, name = nil, open = true },
			{ at = { 34, 339, 68, 369 }, name = nil },
			{ at = { 34, 383, 64, 423 }, name = nil },
		},
		words = {
			{ x = 17, z = 285, text = "Station Street", wide = 60, turn = 90 },
			{ x = 17, z = 135, text = "Upper Street", wide = 60, turn = 90 },
			{ x = 38, z = 4, text = "Station Square", wide = 60 },
			{ x = 180, z = 33, text = "Road to the flats", wide = 60 },
			{ x = 117, z = -9, text = "Goods Yard", wide = 60 },
			{ x = 182, z = 2, text = "Allotments", wide = 60 },
			{ x = 310, z = -48, text = "Yard", wide = 60 },
			{ x = -56, z = 127, text = "Post Office", wide = 60 },
			{ x = -56, z = 86, text = "Shelled House", wide = 60 },
			{ x = 97, z = 85, text = "Photographer", wide = 60 },
			{ x = -46, z = 269, text = "Garage", wide = 60 },
			{ x = -71, z = 305, text = "Dagmar's Market", wide = 60 },
			{ x = -51, z = 375, text = "Number 9", wide = 60 },
			{ x = 97, z = 310, text = "Burnt House", wide = 60 },
			{ x = 99, z = 354, text = "Number 10", wide = 60 },
			{ x = 96, z = 397, text = "Miners' Hall", wide = 60 },
			{ x = -64, z = 405, text = "Miners' Homes", wide = 60 },
			{ x = -43, z = -39, text = "Signal Box", wide = 60, small = true },
			{ x = -57, z = -10, text = "Coal Man's Hut", wide = 60, small = true },
			{ x = -124, z = -53, text = "Water Tower", wide = 60, small = true },
			{ x = 52, z = -66, text = "Night Train", wide = 60, small = true },
			{ x = -8, z = -73, text = "Footbridge", wide = 60, small = true },
			{ x = 114, z = -104, text = "Hut across the Line", wide = 60, small = true },
			{ x = -17, z = 10, text = "Kiosk", wide = 60, small = true },
			{ x = 120, z = 7, text = "Weighbridge Hut", wide = 60, small = true },
			{ x = 172, z = 54, text = "Road House", wide = 60, small = true },
			{ x = -99, z = 24, text = "Toilets", wide = 60, small = true },
			{ x = 101, z = -37, text = "Goods", wide = 40, small = true, bare = true },
			{ x = 101, z = -27, text = "Shed", wide = 40, small = true, bare = true },
		},
		-- where nobody gets
		outside = {
			{ -222, -124, -84, 440 },
			{ 151, -124, 420, -108 },
			{ 72, 60, 420, 440 },
			{ 229, 46, 420, 60 },
			{ 392, -108, 420, 46 },
			{ -84, 223, -1, 245 },
			{ 35, 223, 72, 245 },
			{ 67, 245, 72, 440 },
		},
		shut = {},
		ways = {
			{ name = "Cut Fence", x = -78, z = -93 },
			{ name = "Freight Gate", x = -79, z = -43 },
			{ name = "Roadblock", x = 16, z = 421 },
			{ name = "Bus Stop", x = 357, z = 14 },
			{ name = "Smuggler's Tunnel", x = -61, z = 337 },
		},
	},
}

function Charts.get(id: unknown): Chart?
	return if type(id) == "string" then all[id] else nil
end

return Charts
