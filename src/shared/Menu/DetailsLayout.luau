--!strict
-- A closer look at one item: its picture, its name, and what there is to know.
-- Lies over the inventory; any click closes it.
local Facts = require("../Items/Facts")
local Gunsmith = require("../Gunsmith")
local Inventory = require("../Inventory")
local Items = require("../Items")
local Look = require("./Look")
local LootRoll = require("../Inventory/LootRoll")
local Sheet = require("./Sheet")
local Types = require("../Items/Types")

export type View = {
	width: number,
	height: number,
	scale: number,
	id: string,
	facts: { string },
	needs: { string }, -- what it is needed for right now
	uses: { string }, -- what it is good for at any time
}

local DetailsLayout = {}

local WIDE, PAD, PICTURE, LINE = 620, 26, 240, 31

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
	local lines = #view.facts + #view.uses + #view.needs
	local w = px(WIDE)
	local h = px(PAD) * 2
		+ px(PICTURE)
		+ px(62)
		+ lines * px(LINE)
		+ (if #view.uses > 0 then px(12) else 0)
		+ (if #view.needs > 0 then px(12) else 0)
	local x, y = (view.width - w) // 2, math.max(0, (view.height - h) // 2)
	table.insert(
		sheet,
		{ x = 0, y = 0, w = view.width, h = view.height, fill = Look.back, fade = 0.35, cover = true } :: Sheet.Element
	)
	table.insert(sheet, { x = x, y = y, w = w, h = h, fill = Look.panel, line = Look.line } :: Sheet.Element)
	local left, inner = x + px(PAD), w - px(PAD) * 2
	y += px(PAD)
	Look.tile(sheet, left, y, inner, px(PICTURE), s, {
		picture = def.id,
		sort = LootRoll.sort(def),
		name = "",
	})
	y += px(PICTURE) + px(14)
	Look.words(sheet, left, y, inner, s, def.name, { size = 32, bold = true })
	y += px(48)
	for _, line in view.facts do
		Look.words(sheet, left, y, inner, s, line, { size = 24, colour = Look.dim })
		y += px(LINE)
	end
	if #view.uses > 0 then
		y += px(12)
	end
	for _, line in view.uses do
		Look.words(sheet, left, y, inner, s, line, { size = 24 })
		y += px(LINE)
	end
	if #view.needs > 0 then
		y += px(12)
	end
	for _, line in view.needs do
		Look.words(sheet, left, y, inner, s, line, { size = 24, colour = Look.amber })
		y += px(LINE)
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
