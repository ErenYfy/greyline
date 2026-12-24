--!strict
-- Every surface used on the map. `base` is the built-in Roblox material a part
-- falls back to; our own tiling pictures (tools/map/textures.py) go on top once
-- they are uploaded. `tile` is how many studs one picture covers.

export type Surface = {
	base: string, -- Enum.Material name
	tile: number,
	metal: boolean?,
	terrain: string?, -- Enum.Material name when the ground uses it
	picture: boolean?, -- a picture laid on the model by hand, not tiled
}

local Surfaces: { [string]: Surface } = {
	asphalt = { base = "Asphalt", tile = 11 },
	bark = { base = "Wood", tile = 5 },
	birch = { base = "Wood", tile = 5 },
	brick = { base = "Brick", tile = 6 },
	card = { base = "Cardboard", tile = 6 },
	ceiling = { base = "Plaster", tile = 8 },
	cloth = { base = "Fabric", tile = 3 },
	cobble = { base = "Cobblestone", tile = 10 },
	concrete = { base = "Concrete", tile = 16 },
	flame = { base = "Neon", tile = 8 }, -- glows without power too
	floor = { base = "CeramicTiles", tile = 8 },
	glass = { base = "Glass", tile = 8 },
	glaze = { base = "SmoothPlastic", tile = 8 },
	glow = { base = "Neon", tile = 8 },
	gravel = { base = "Pebble", tile = 10, terrain = "Limestone" },
	labels = { base = "SmoothPlastic", tile = 1, picture = true },
	leaf_birch = { base = "SmoothPlastic", tile = 1, picture = true },
	leaf_grass = { base = "SmoothPlastic", tile = 1, picture = true },
	leaf_shrub = { base = "SmoothPlastic", tile = 1, picture = true },
	leaf_spruce = { base = "SmoothPlastic", tile = 1, picture = true },
	leaf_weed = { base = "SmoothPlastic", tile = 1, picture = true },
	netting = { base = "SmoothPlastic", tile = 1, picture = true },
	notices = { base = "SmoothPlastic", tile = 1, picture = true },
	paint = { base = "SmoothPlastic", tile = 10 },
	panels = { base = "SmoothPlastic", tile = 1, picture = true },
	planks = { base = "WoodPlanks", tile = 5 },
	plaster = { base = "Plaster", tile = 14 },
	plastic = { base = "Plastic", tile = 8 },
	prints = { base = "SmoothPlastic", tile = 1, picture = true },
	ribbed = { base = "Metal", tile = 8 },
	rooftile = { base = "ClayRoofTiles", tile = 12 },
	roofing = { base = "RoofShingles", tile = 14 },
	rubber = { base = "Rubber", tile = 6 },
	rust = { base = "CorrodedMetal", tile = 8 },
	signs = { base = "SmoothPlastic", tile = 1, picture = true },
	screed = { base = "Concrete", tile = 24 },
	slabs = { base = "Pavement", tile = 12 },
	soil = { base = "Ground", tile = 14, terrain = "Ground" },
	steel = { base = "Metal", tile = 6, metal = true },
	stories = { base = "SmoothPlastic", tile = 1, picture = true },
	tiles = { base = "CeramicTiles", tile = 5.6 },
	turf = { base = "Grass", tile = 14, terrain = "Grass" },
}

return Surfaces
