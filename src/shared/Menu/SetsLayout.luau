--!strict
-- The page with gear sets (Inventory/Outfits): the picked one laid out like your
-- gear, with what is missing in red, and at the right all sets, what is missing
-- and the buttons. Pure, like every layout.
local Inventory = require("../Inventory")
local InventoryLayout = require("./InventoryLayout")
local InventorySheet = require("./InventorySheet")
local Items = require("../Items")
local Look = require("./Look")
local LootRoll = require("../Inventory/LootRoll")
local OutfitShop = require("../Traders/OutfitShop")
local Outfits = require("../Inventory/Outfits")
local Sheet = require("./Sheet")
local Shown = require("../Inventory/Shown")
local Style = require("./Style")
local Traders = require("../Traders")

type Item = Items.Item

export type View = {
	width: number,
	height: number,
	scale: number,
	person: Item,
	money: number,
	chart: boolean, -- there is a map tab
	sets: { Outfits.Thing },
	plans: { [number]: OutfitShop.Plan }, -- those that are worked out already
	chosen: number,
	asked: ("over" | "forget")?, -- clicked once
	notice: string?,
	notes: { [string]: string }?,
}

export type Out = { sheet: Sheet.Sheet, soldier: InventoryLayout.Box, shows: boolean }

local SetsLayout = {}

local ROW, GAP, BUTTON, LINE = 64, 6, 54, 48
local FULL = 40 -- kg, the bar for the weight is full with it

local function red(sheet: Sheet.Sheet, x: number, y: number, w: number, h: number)
	table.insert(sheet, { x = x, y = y, w = w, h = h, fill = Look.bad, fade = 0.68, line = Look.bad } :: any)
end

-- How many of it, its parts or its rounds are missing.
local function missing(item: Item, marks: { [string]: number }): number
	local count = marks[item.uid] or 0
	for _, part in item.parts or {} do
		count += missing(part, marks)
	end
	return count
end

local function worth(item: Item): number
	local total = 0
	Inventory.walk(item, function(inner)
		local def = Items.get(inner.id)
		total += if def then def.price * Inventory.count(inner) else 0
		return false
	end)
	return total
end

local function status(plan: OutfitShop.Plan?): (string, Style.Colour)
	if plan == nil then
		return "", Look.dim
	elseif plan.worn then
		return "You have it on", Look.good
	elseif #plan.lacking == 0 then
		return "All here", Look.text
	end
	return `{#plan.lacking} missing`, Look.amber
end

local function gunOf(like: Item): Item?
	local parts: { [string]: Item } = like.parts or {}
	return parts.primary or parts.secondary or parts.holster or parts.armor or parts.rig or parts.backpack
end

function SetsLayout.solve(view: View): Out
	local s = view.scale
	local function px(length: number): number
		return math.floor(length * s + 0.5)
	end
	local set = view.sets[view.chosen]
	local plan = if set then view.plans[view.chosen] else nil
	local now = Outfits.of(view.person)
	local shown = set or now
	local like = if shown then Outfits.make(shown) else Inventory.new("@person", "set_1")
	-- What is never lost stays on with any set.
	local always: { [string]: Item } = view.person.parts or {}
	local parts: { [string]: Item } = like.parts or {}
	parts.melee, parts.armband = always.melee, always.armband
	like.parts = parts
	local marks = if plan then plan.marks else {}
	local layout = InventoryLayout.solve({
		width = view.width,
		height = view.height,
		scale = s,
		lobby = true,
		set = true,
		person = like,
		others = {},
		scroll = {} :: any,
	})
	local weight = Inventory.weight(like)
	local price = worth(like)
	local sheets = InventorySheet.build(layout, {
		width = view.width,
		height = view.height,
		money = view.money,
		notes = view.notes,
		chart = view.chart,
		set = true,
		scroll = {} :: any,
		meters = {
			InventorySheet.armor(like),
			{
				name = "Weight",
				value = string.format("%.1f kg", weight),
				share = weight / FULL,
				colour = Look.weight,
			},
			{ name = "Worth", value = `{Sheet.number(price)} Marks`, share = 1, colour = Look.weight },
		},
	})
	local sheet = sheets.back
	for _, name in { "worn", "carried" } :: { InventoryLayout.Column } do
		local column = layout.columns[name]
		for _, element in sheets.columns[name] do
			element.x += column.x
			element.y += column.y
			table.insert(sheet, element)
		end
	end
	for _, tile in layout.tiles do
		if missing(tile.item, marks) > 0 then
			red(sheet, tile.x, tile.y, tile.w, tile.h)
		end
	end

	-- In the middle of what is worn: which one this is. With it on, you stand there.
	local shows = set == nil or (plan ~= nil and plan.worn)
	if not shows and set then
		local x, w = layout.soldier.x + px(140), layout.soldier.w - px(280)
		local y = layout.soldier.y + px(150)
		y = Look.words(sheet, x, y, w, s, `Set {view.chosen}`, { colour = Look.dim, align = "middle" })
		for _, line in string.split(Outfits.name(set), ", ") do
			y = Look.words(sheet, x, y, w, s, line, { size = Look.head, bold = true, align = "middle" })
		end
		local words, colour = status(plan)
		Look.words(sheet, x, y + px(8), w, s, words, { colour = colour, align = "middle" })
	end

	-- Right: all of them.
	local column = layout.columns.other
	local x, y, w = column.x + px(4), layout.soldier.y, column.w - px(8)
	local foot = column.y + column.h - px(4)
	y = Look.heading(sheet, x, y, w, s, "Your sets", `{#view.sets} of {Outfits.MOST}`)
	for i, one in view.sets do
		local h = px(ROW)
		Look.choice(sheet, x, y, w, h, s, i == view.chosen, { name = "set", arg = i })
		local lead = gunOf(if i == view.chosen then like else Outfits.make(one))
		local def = lead and Items.get(lead.id)
		if lead and def then
			table.insert(
				sheet,
				{
					x = x + px(14),
					y = y + px(4),
					w = px(150),
					h = h - px(8),
					picture = lead.id,
					gun = Shown.of(lead),
					pad = 0.04,
				} :: any
			)
		end
		local words, colour = status(view.plans[i])
		local room = Look.width(words, Look.small, s) + px(24)
		Look.words(sheet, x + px(180), y + px(6), w - px(190) - room, s, Outfits.name(one), { bold = true })
		Look.words(sheet, x + px(180), y + px(35), w - px(190) - room, s, `{Outfits.size(one)} things`, {
			size = Look.small,
			colour = Look.dim,
		})
		Look.words(sheet, x + w - room - px(14), y + (h - px(26)) // 2, room, s, words, {
			size = Look.small,
			colour = colour,
			align = "right",
		})
		y += h + px(GAP)
	end
	local full = #view.sets >= Outfits.MOST
	if not full then
		Look.button(sheet, x, y, w, px(BUTTON), s, {
			text = "Save what you wear now",
			note = if now then nil else "You wear nothing",
			main = #view.sets == 0,
			action = if now then { name = "save" } else nil,
		})
		y += px(BUTTON)
	end
	y += px(18)
	if set == nil then
		for _, line in
			{
				"A set remembers all your gear: guns with their parts,",
				"armor, rig, backpack and where everything in them lies.",
				"One click puts it on again from your stash, and what is",
				"missing can be bought with it.",
			}
		do
			y = Look.words(sheet, x, y, w, s, line, { size = Look.small, colour = Look.dim })
		end
	end

	-- From the foot up: the small buttons, then the big ones.
	if set and plan then
		local half = (w - px(GAP)) // 2
		foot -= px(BUTTON)
		local over, forget = view.asked == "over", view.asked == "forget"
		Look.button(sheet, x, foot, half, px(BUTTON), s, {
			text = if over then "Sure? Click again" else "Change to what you wear",
			size = 23,
			quiet = not over,
			middle = true,
			action = if now and not plan.worn then { name = "over", arg = view.chosen } else nil,
		})
		Look.button(sheet, x + half + px(GAP), foot, half, px(BUTTON), s, {
			text = if forget then "Sure? Click again" else "Delete this set",
			size = 23,
			quiet = not forget,
			middle = true,
			action = { name = "forget", arg = view.chosen },
		})
		local lacks = #plan.lacking > 0
		local buys = #plan.buys
		if lacks then
			foot -= px(BUTTON + GAP)
			Look.button(sheet, x, foot, w, px(BUTTON), s, {
				text = if buys > 0 then "Put on without buying" else "Put on what is here",
				note = if plan.problem then "No room in the stash" else nil,
				noteColour = Look.bad,
				main = buys == 0,
				action = if plan.problem then nil else { name = "wear", arg = view.chosen },
			})
		end
		if not lacks or buys > 0 then
			foot -= px(BUTTON + GAP)
			local poor = plan.price > view.money
			local problem = if lacks then plan.full else plan.problem
			Look.button(sheet, x, foot, w, px(BUTTON), s, {
				text = if plan.worn
					then "You have it on"
					elseif not lacks then "Put it on"
					elseif #plan.never > 0 then "Buy what there is and put it on"
					else "Buy the rest and put it on",
				note = if plan.worn
					then nil
					elseif problem then "No room in the stash"
					elseif lacks then `{Sheet.number(plan.price)} Marks`
					else nil,
				noteColour = if problem or poor then Look.bad else Look.ink,
				main = true,
				action = if plan.worn
						or problem
						or poor
					then nil
					elseif lacks then { name = "buy", arg = view.chosen }
					else { name = "wear", arg = view.chosen },
			})
		end
		if view.notice then
			foot -= px(34)
			Look.words(sheet, x, foot, w, s, view.notice, { size = Look.small, colour = Look.amber })
		end
		-- Between them what is missing: first what nobody sells.
		if lacks then
			y = Look.heading(sheet, x, y, w, s, "Missing", nil)
			local rows: { { id: string, count: number, text: string, colour: Style.Colour } } = {}
			for _, one in plan.never do
				table.insert(rows, { id = one.id, count = one.count, text = one.why, colour = Look.bad })
			end
			for _, buy in plan.buys do
				table.insert(rows, {
					id = buy.id,
					count = buy.count,
					text = `{(Traders.get(buy.trader) :: Traders.Trader).name}, {Sheet.number(buy.price)}`,
					colour = Look.text,
				})
			end
			local h = px(LINE)
			local fits = math.max(1, (foot - px(12) - y) // h)
			local most = if #rows > fits then fits - 1 else #rows
			for i = 1, most do
				local row = rows[i]
				local def = Items.get(row.id) :: any
				local side = px(LINE - 6)
				Look.tile(sheet, x, y, side, side, s, {
					picture = row.id,
					sort = LootRoll.sort(def),
					name = "",
				})
				local room = Look.width(row.text, Look.small, s) + px(12)
				local name = if row.count > 1 then `{def.short} x{row.count}` else def.short
				Look.words(sheet, x + side + px(12), y + px(6), w - side - px(16) - room, s, name)
				Look.words(sheet, x + w - room, y + px(8), room, s, row.text, {
					size = Look.small,
					colour = row.colour,
					align = "right",
				})
				y += h
			end
			if most < #rows then
				Look.words(sheet, x, y + px(6), w, s, `and {#rows - most} more`, {
					size = Look.small,
					colour = Look.dim,
				})
			end
		end
	elseif view.notice then
		Look.words(sheet, x, y + px(10), w, s, view.notice, { size = Look.small, colour = Look.amber })
	end
	table.move(sheets.fixed, 1, #sheets.fixed, #sheet + 1, sheet)
	return { sheet = sheet, soldier = layout.soldier, shows = shows }
end

return SetsLayout
