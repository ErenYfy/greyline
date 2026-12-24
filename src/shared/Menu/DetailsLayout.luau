--!strict
-- A closer look at one item: its picture, its name, and what there is to know.
-- Lies over the inventory; any click closes it.
local Facts = require("../Items/Facts")
local Gunsmith = require("../Gunsmith")
local Inventory = require("../Inventory")
local Items = require("../Items")
local LootRoll = require("../Inventory/LootRoll")
local Sheet = require("./Sheet")
local Style = require("./Style")
local Types = require("../Items/Types")
local Widgets = require("./Widgets")

export type View = {
	width: number,
	height: number,
	scale: number,
	id: string,
	facts: { string },
	needs: { string }, -- what it is needed for
}

local DetailsLayout = {}

local WIDE, PAD, PICTURE = 560, 26, 230

function DetailsLayout.solve(view: View): Sheet.Sheet
	local sheet: Sheet.Sheet = {}
	local def = Items.get(view.id)
	if def == nil then
		return sheet
	end
	local s = view.scale
	local function px(value: number): number
		return math.floor(value * s + 0.5)
	end
	local lines = #view.facts + #view.needs
	local w = px(WIDE)
	local h = px(PAD) * 2 + px(PICTURE) + px(62) + lines * px(26) + (if #view.needs > 0 then px(12) else 0)
	local x, y = (view.width - w) // 2, math.max(0, (view.height - h) // 2)
	table.insert(
		sheet,
		{ x = 0, y = 0, w = view.width, h = view.height, fill = Style.back, fade = 0.35, cover = true } :: Sheet.Element
	)
	table.insert(sheet, { x = x, y = y, w = w, h = h, fill = Style.back } :: Sheet.Element)
	Widgets.panel(sheet, x, y, w, h, s)
	local left, inner = x + px(PAD), w - px(PAD) * 2
	y += px(PAD)
	Widgets.tile(sheet, left, y, inner, px(PICTURE), s, {
		picture = def.id,
		sort = LootRoll.sort(def),
		name = "",
	})
	y += px(PICTURE) + px(16)
	Sheet.text(sheet, left, y, inner, def.name, { size = 20 * s, bold = true })
	y += px(40)
	for _, line in view.facts do
		Sheet.text(sheet, left, y, inner, line, { size = 15 * s, colour = Style.weight })
		y += px(26)
	end
	if #view.needs > 0 then
		y += px(12)
	end
	for _, line in view.needs do
		Sheet.text(sheet, left, y, inner, line, { size = 15 * s, colour = Style.accentHigh })
		y += px(26)
	end
	return sheet
end

-- Everything there is to say about this one.
function DetailsLayout.facts(item: Types.Item): { string }
	local def = Items.get(item.id)
	if def == nil then
		return {}
	end
	local lines = Facts(def)
	table.remove(lines) -- its own weight, with everything in it, comes last
	if item.tag then
		table.insert(lines, 1, `{item.tag.name}, level {item.tag.level}`)
	end
	if def.gun and Gunsmith.moddable(item.id) then
		table.insert(lines, `Condition {math.floor(item.durability or 100)}%`)
	end
	if item.issued then
		table.insert(lines, "Free start gear, can't be sold")
	elseif item.found then
		table.insert(lines, "Found in a raid")
	end
	table.insert(lines, string.format("%.2f kg", Inventory.weight(item)))
	if def.price > 0 and not def.money then
		local worth = 0
		Inventory.walk(item, function(inner)
			local thing = Items.get(inner.id)
			worth += if thing then thing.price * Inventory.count(inner) else 0
			return false
		end)
		table.insert(lines, `Worth about {Sheet.number(worth)} Marks`)
	end
	return lines
end

return DetailsLayout
