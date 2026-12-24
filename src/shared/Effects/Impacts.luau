--!strict
-- What a bullet does to the surface it hits: which puff, which mark, how big.
local Make = require("../Guns/Make")

export type Impact = { recipe: string, mark: string?, size: number } -- of the mark, studs

local Impacts = {}

local STONE: Impact = { recipe = "hit_stone", mark = "hole_stone", size = 0.42 }
local WOOD: Impact = { recipe = "hit_wood", mark = "hole_wood", size = 0.3 }
local METAL: Impact = { recipe = "hit_metal", mark = "hole_metal", size = 0.24 }
local SOIL: Impact = { recipe = "hit_soil", mark = "hole_soil", size = 0.5 }
local CLOTH: Impact = { recipe = "hit_cloth", mark = "hole_cloth", size = 0.16 }
local TILE: Impact = { recipe = "hit_tile", mark = "hole_tile", size = 0.5 }
local PLASTIC: Impact = { recipe = "hit_plastic", mark = "hole_cloth", size = 0.18 }

-- By the name of the Roblox material. Anything else is stone.
local BY_MATERIAL: { [string]: Impact } = {
	Brick = { recipe = "hit_brick", mark = "hole_brick", size = 0.44 },
	ClayRoofTiles = { recipe = "hit_brick", mark = "hole_brick", size = 0.44 },
	Plaster = { recipe = "hit_plaster", mark = "hole_plaster", size = 0.5 },
	CeramicTiles = TILE,
	Wood = WOOD,
	WoodPlanks = WOOD,
	Metal = METAL,
	DiamondPlate = METAL,
	CorrodedMetal = METAL,
	Foil = METAL,
	Ground = SOIL,
	Sand = SOIL,
	Mud = SOIL,
	Pebble = SOIL,
	Limestone = SOIL, -- the gravel of the map
	Snow = SOIL,
	Grass = { recipe = "hit_turf", mark = nil, size = 0 }, -- the blades would stick through it
	LeafyGrass = { recipe = "hit_turf", mark = nil, size = 0 },
	Fabric = CLOTH,
	Carpet = CLOTH,
	Cardboard = CLOTH,
	Rubber = CLOTH,
	RoofShingles = CLOTH,
	Plastic = PLASTIC,
	SmoothPlastic = METAL, -- painted steel: cars, pumps, cupboards
	Neon = TILE,
	Glass = TILE,
	Water = { recipe = "hit_water", mark = nil, size = 0 },
}

function Impacts.of(material: string): Impact
	return BY_MATERIAL[material] or STONE
end

local USUAL = 4 * 880 ^ 2 -- the usual service rifle: grams times speed squared

-- How big a hit is next to the usual one, from the energy left. `speed` is in
-- metres per second, a shotgun splits its load over the pellets.
function Impacts.scale(caliber: string, speed: number, pellets: number): number
	local round = Make.rounds[caliber]
	local energy = round.bullet / pellets * speed ^ 2
	return math.clamp((energy / USUAL) ^ (1 / 3), 0.35, 2)
end

return Impacts
