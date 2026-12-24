--!strict
-- Colours and sizes shared by every screen. Plain numbers (0 to 255), so the
-- offline previews use exactly the same ones as the game.
local LootRoll = require("../Inventory/LootRoll")

export type Colour = { number }

local Style = {}

Style.back = { 12, 13, 12 } :: Colour
Style.backFade = 0.18 -- transparency of the dark layer over the game
Style.panel = { 24, 26, 24 } :: Colour
Style.cell = { 33, 36, 33 } :: Colour
Style.line = { 56, 60, 54 } :: Colour
Style.text = { 218, 214, 200 } :: Colour
Style.dim = { 142, 140, 130 } :: Colour
Style.accent = { 184, 156, 96 } :: Colour
Style.good = { 96, 150, 92 } :: Colour
Style.bad = { 170, 66, 56 } :: Colour

-- Tiles are tinted by sort, quietly, so a full bag can be read at a glance.
Style.sorts = {
	gun = { 62, 66, 62 },
	magazine = { 74, 68, 50 },
	part = { 58, 62, 68 },
	ammo = { 88, 76, 46 },
	armor = { 56, 66, 74 },
	worn = { 60, 66, 60 },
	bag = { 60, 70, 52 },
	medical = { 98, 52, 48 },
	food = { 78, 84, 54 },
	money = { 66, 84, 62 },
	other = { 70, 66, 62 },
} :: { [LootRoll.Sort]: Colour }

return Style
