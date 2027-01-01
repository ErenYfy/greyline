--!strict
-- The first page of the traders: all of them next to each other, with how well
-- they know you, what the next level takes, what they sell and what they want
-- done. A click on one goes to their table (Traders/TraderLayout).
local Deals = require("./Deals")
local Features = require("../Features")
local Items = require("../Items")
local Kinds = require("./Kinds")
local Look = require("../Menu/Look")
local LootRoll = require("../Inventory/LootRoll")
local Page = require("../Menu/Page")
local Quests = require("../Progress/Quests")
local Sheet = require("../Menu/Sheet")
local Traders = require("../Traders")

export type View = {
	width: number,
	height: number,
	notes: { [string]: string }?, -- for the tabs, see Menu/Page
	now: number, -- Unix time
	money: string, -- at the right end of the top strip
	records: { [string]: Deals.Record },
	progress: Quests.Progress?,
}

local PeopleLayout = {}

-- At 1920 x 1080.
local WIDE = 448 -- of one of them, and how high the picture is
local PAD = 22
local FOOT = 62 -- the line about their quests
local BAR = 50
local ACROSS = 8 -- kinds of things they sell next to each other, in two rows
local BIG = 6 -- the same without quests
local MOST_APART = 60
local NEXT, NEXT_HIGH = 3, 72 -- things of the next level, and how high they are

export type Need = { name: string, have: number, need: number }

-- What the next level takes, all three. Nothing when there is none.
function PeopleLayout.needs(
	trader: Traders.Trader,
	record: Deals.Record?,
	progress: Quests.Progress?
): { Need }
	local level = Deals.level(record, progress, trader.id)
	local marks = trader.traded[level + 1]
	if marks == nil then
		return {}
	end
	local needs: { Need } = {
		{
			name = "Your level",
			have = if progress then Quests.level(progress) else 1,
			need = trader.player[level + 1],
		},
		{ name = "Traded", have = if record then record.traded or 0 else 0, need = marks },
	}
	if Features.quests then
		table.insert(needs, 2, {
			name = "Trust",
			have = math.floor(if record then record.rep else 0),
			need = Traders.TRUST[level + 1],
		})
	end
	return needs
end

-- What they sell from their next level on, the best of each kind first, and how many
-- things that are.
function PeopleLayout.next(trader: string, level: number): { string }
	local list: { Traders.Offer } = {}
	for _, offer in Traders.offers(trader) do
		if offer.level == level + 1 and offer.wants == nil then
			table.insert(list, offer)
		end
	end
	table.sort(list, function(a: Traders.Offer, b: Traders.Offer)
		return if a.worth ~= b.worth then a.worth > b.worth else a.item < b.item
	end)
	local first: { string }, others: { string }, kinds = {}, {}, {} :: { [string]: boolean }
	for _, offer in list do
		local kind = Kinds.of(offer.item)
		table.insert(if kinds[kind] then others else first, offer.item)
		kinds[kind] = true
	end
	return table.move(others, 1, #others, #first + 1, first)
end

-- What waits at them: amber when it is something to do.
local function errands(progress: Quests.Progress?, trader: string): (string, boolean)
	local counts: { [string]: number } = { open = 0, active = 0, ready = 0 }
	if progress then
		for _, quest in Quests.offered(trader :: any) do
			local status = Quests.status(progress, quest) :: string
			if counts[status] then
				counts[status] += 1
			end
		end
	end
	if counts.ready > 0 then
		return `{counts.ready} done, collect it`, true
	elseif counts.open > 0 then
		return `{counts.open} new`, true
	elseif counts.active > 0 then
		return `{counts.active} running`, false
	end
	return "None now", false
end

function PeopleLayout.solve(view: View): Sheet.Sheet
	local sheet, area = Page.start(view.width, view.height)
	local s, px = area.s, area.px
	local function add(element: any)
		table.insert(sheet, element :: Sheet.Element)
	end
	local many = #Traders.list
	local wide = math.min(px(WIDE), (area.w - px(12) * (many - 1)) // many)
	local gap = math.min(px(MOST_APART), (area.w - wide * many) // (many - 1))
	local x = area.x + (area.w - wide * many - gap * (many - 1)) // 2
	for _, trader in Traders.list do
		local record = view.records[trader.id]
		local level = Deals.level(record, view.progress, trader.id)
		local foot = area.bottom - if Features.quests then px(FOOT) else 0
		Look.surface(sheet, x, area.y, wide, area.bottom - area.y)
		add({ x = x + 1, y = area.y + 1, w = wide - 2, h = wide - 2, picture = `trader_{trader.id}` })
		-- Their name on the darker foot of the picture.
		local shade = px(150)
		local under = area.y + wide - 1
		add({
			x = x + 1,
			y = under - shade,
			w = wide - 2,
			h = shade,
			fill = Look.back,
			fade = 0.05,
			fades = "up",
		})
		local left, room = x + px(PAD), wide - px(PAD) * 2
		Look.words(sheet, left, under - px(76), room, s, trader.name, { size = 40, bold = true })
		Look.words(sheet, left, under - px(34), room, s, trader.role, { size = Look.small })
		Look.words(sheet, left, under - px(76), room, s, tostring(level), {
			size = 40,
			bold = true,
			align = "right",
		})
		Look.words(sheet, left, under - px(34), room, s, "Level", {
			size = Look.small,
			colour = Look.dim,
			align = "right",
		})

		local y = under + px(18)
		for _, text in Look.wrap(`"{trader.line}"`, room / s, Look.small, 2) do
			Look.words(sheet, left, y, room, s, text, { size = Look.small, colour = Look.dim })
			y += px(26)
		end
		y = under + px(18 + 26 * 2 - 4)
		local needs = PeopleLayout.needs(trader, record, view.progress)
		for _, bar in needs do
			local met = bar.have >= bar.need
			local have, need = Sheet.number(math.floor(bar.have)), Sheet.number(bar.need)
			Look.meter(
				sheet,
				left,
				y,
				room,
				s,
				bar.name,
				if met then "Done" else `{have} / {need}`,
				bar.have / bar.need,
				if met then Look.good else Look.bone
			)
			y += px(BAR)
		end
		if #needs == 0 then
			Look.words(sheet, left, y, room, s, "They trust you with everything they have", {
				size = Look.small,
				colour = Look.good,
			})
		end

		-- What they sell, by kind, and when there is more of it.
		local kinds = Kinds.sold(trader.id)
		-- Bigger while there is room, because no quests stand under them.
		local across = if Features.quests then ACROSS else BIG
		local size = (room - px(6) * (across - 1)) // across
		local row = foot - px(PAD) - size * 2 - px(6)
		local shown = 0
		for _, kind in kinds do
			local picture = Kinds.icons[kind]
			if picture then
				local cell = left + shown % across * (size + px(6))
				local top = row + shown // across * (size + px(6))
				add({ x = cell, y = top, w = size, h = size, fill = Look.cell, line = Look.line })
				add({ x = cell, y = top, w = size, h = size, picture = picture, pad = 0.1 })
				shown += 1
			end
		end
		-- And what there will be: something to work for.
		local later = PeopleLayout.next(trader.id, level)
		local high = px(NEXT_HIGH)
		local at = row - px(34 + 14) - high
		if #later > 0 and at - px(34) >= y - px(8) then
			Look.words(sheet, left, at - px(34), room, s, `From level {level + 1}`, {
				size = Look.small,
				colour = Look.dim,
			})
			Look.words(
				sheet,
				left,
				at - px(34),
				room,
				s,
				if #later == 1 then "1 more thing" else `{#later} more things`,
				{ size = Look.small, colour = Look.dim, align = "right" }
			)
			local each = (room - px(6) * (NEXT - 1)) // NEXT
			for i = 1, math.min(NEXT, #later) do
				local def = assert(Items.get(later[i]))
				Look.tile(sheet, left + (i - 1) * (each + px(6)), at, each, high, s, {
					picture = def.id,
					sort = LootRoll.sort(def),
					name = def.short or def.name,
				})
			end
		end
		local _, wait = Traders.restock(trader.id, view.now)
		Look.words(sheet, left, row - px(34), room, s, "Sells", { size = Look.small, colour = Look.dim })
		Look.words(sheet, left, row - px(34), room, s, `New goods in {Page.time(wait)}`, {
			size = Look.small,
			colour = Look.dim,
			align = "right",
		})
		add({
			x = x + 1,
			y = area.y + 1,
			w = wide - 2,
			h = foot - area.y - 1,
			over = Look.bone, -- only a veil
			fade = 0.92,
			action = { name = "trader", arg = trader.id },
		})

		if not Features.quests then
			x += wide + gap
			continue
		end
		-- Their quests are another page.
		local text, waits = errands(view.progress, trader.id)
		add({
			x = x + 1,
			y = foot,
			w = wide - 2,
			h = area.bottom - foot - 1,
			fill = Look.cell,
			over = Look.line,
			action = { name = "quest", arg = trader.id },
		})
		add({ x = x, y = foot, w = wide, h = 1, fill = Look.line })
		Page.word(sheet, left, foot, room, px(FOOT), s, "Quests", { bold = true })
		Page.word(sheet, left, foot, room, px(FOOT), s, text, {
			colour = if waits then Look.amber else Look.dim,
			align = "right",
		})
		x += wide + gap
	end
	Page.finish(sheet, view.width, view.height, {
		page = "traders",
		title = "Traders",
		fact = view.money,
		notes = view.notes,
	})
	return sheet
end

return PeopleLayout
