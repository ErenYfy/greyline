--!strict
-- The look of every screen: a dark storeroom, warm black, one gold. Plain
-- numbers (0 to 255), so the offline previews use exactly the game's own.
-- Ready-made pieces (bars, tabs, item tiles, slots) are in Menu/Widgets.
local LootRoll = require("../Inventory/LootRoll")

export type Colour = { number }

local Style = {}

Style.back = { 12, 11, 9 } :: Colour
Style.backFade = 0.1 -- transparency of the dark layer over the game
Style.panel = { 22, 20, 16 } :: Colour
Style.cell = { 34, 31, 25 } :: Colour
Style.line = { 68, 61, 46 } :: Colour
Style.text = { 226, 220, 204 } :: Colour
Style.dim = { 152, 143, 123 } :: Colour
Style.accent = { 201, 165, 92 } :: Colour
Style.good = { 143, 174, 107 } :: Colour
Style.bad = { 204, 92, 74 } :: Colour

-- For the lower end of a surface that gets darker downwards.
Style.cellLow = { 22, 20, 16 } :: Colour
Style.accentHigh = { 226, 197, 131 } :: Colour
Style.accentLow = { 184, 148, 76 } :: Colour
Style.ink = { 20, 17, 11 } :: Colour -- letters on gold
Style.count = { 228, 203, 145 } :: Colour -- numbers on an item

Style.health = { 143, 174, 107 } :: Colour
Style.water = { 109, 159, 184 } :: Colour
Style.energy = { 201, 162, 79 } :: Colour
Style.weight = { 184, 178, 160 } :: Colour

-- Titillium Web comes with Roblox. Its letters are small for their size, so
-- sheets give sizes as if it were a common font and SheetView makes up for it.
Style.font = "rbxasset://fonts/families/TitilliumWeb.json"
Style.fontScale = 1.27

local function mix(a: Colour, b: Colour, share: number): Colour
	local out = {}
	for i = 1, 3 do
		out[i] = math.floor(a[i] + (b[i] - a[i]) * share + 0.5)
	end
	return out
end
Style.mix = mix

local TILE: Colour = { 22, 20, 16 }
local TINTS: { [LootRoll.Sort]: Colour } = {
	gun = { 110, 112, 102 },
	magazine = { 140, 118, 66 },
	part = { 112, 114, 120 },
	ammo = { 176, 138, 58 },
	armor = { 84, 116, 140 },
	worn = { 110, 116, 104 },
	bag = { 104, 122, 74 },
	medical = { 176, 70, 58 },
	food = { 140, 140, 72 },
	money = { 92, 150, 96 },
	other = { 130, 116, 100 },
}

-- Tiles are tinted by sort, quietly, so a full bag can be read at a glance:
-- `sorts` at the top of a tile, `sortsLow` at its foot, `sortsLine` around it.
Style.sorts = {} :: { [LootRoll.Sort]: Colour }
Style.sortsLow = {} :: { [LootRoll.Sort]: Colour }
Style.sortsLine = {} :: { [LootRoll.Sort]: Colour }
for sort, tint in TINTS do
	Style.sorts[sort] = mix(TILE, tint, 0.36)
	Style.sortsLow[sort] = mix(TILE, tint, 0.13)
	Style.sortsLine[sort] = mix(TILE, tint, 0.45)
end

return Style
