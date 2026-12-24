--!strict
-- The trader screen: from left to right who you talk to, what they sell, the
-- deal, and your stash.
--
-- A click on the shelf picks something to buy. Clicks on the stash put things
-- on the table to sell.
local Deals = require("./Deals")
local Inventory = require("../Inventory")
local InventoryLayout = require("../Menu/InventoryLayout")
local Items = require("../Items")
local LootRoll = require("../Inventory/LootRoll")
local Quests = require("../Progress/Quests")
local Page = require("../Menu/Page")
local Roots = require("../Inventory/Roots")
local Sheet = require("../Menu/Sheet")
local Style = require("../Menu/Style")
local Traders = require("../Traders")
local Types = require("../Items/Types")
local Widgets = require("../Menu/Widgets")

type Item = Types.Item

export type View = {
	width: number,
	height: number,
	notes: { [string]: string }?, -- for the tabs, see Menu/Page
	now: number, -- Unix time
	stash: Item,
	records: { [string]: Deals.Record },
	progress: Quests.Progress?,
	trader: string,
	filter: string?, -- only this kind on the shelf
	pick: string?, -- offer id
	count: number,
	table: { string }, -- uids to sell
	shelfScroll: number,
	stashScroll: number,
	notice: string?,
	repairs: Traders.Share?,
}

export type Areas = {
	shelf: { x: number, w: number, most: number }, -- most: how far it scrolls
	stash: { x: number, w: number, most: number },
}

local TraderLayout = {}

local CELL = 52
local PEOPLE = 210 -- how wide the traders' cards are
local SHELF, MIDDLE, STASH = 250, 826, 1308 -- where the other columns start
local DEAL = 430 -- how wide the middle is
local PAD = 18
local ROWS = 7 -- things on the table that are listed one by one

local CHIPS = 5 -- filters in one row
local KINDS: { [string]: string } = {
	gun = "Guns",
	magazine = "Magazines",
	ammo = "Ammo",
	armor = "Armor",
	worn = "Clothing",
	bag = "Rigs, bags",
	grenade = "Grenades",
	melee = "Melee",
	part = "Gun parts",
	tool = "Tools",
	medical = "Medicine",
	food = "Food",
	key = "Keys",
	money = "Money",
	other = "Other",
	swap = "Swaps",
}

local MONEY = { marks = "Marks", crowns = "Crowns" }

local WHY: { [string]: string } = {
	level = "They don't know you well enough",
	quest = "A quest has to be finished first",
	stock = "Sold out until the next delivery",
	money = "You can't afford this",
	things = "You don't have what they want",
	space = "No room in your stash",
	count = "Not that many at once",
	gone = "It's gone",
	unwanted = "They don't buy this",
	issued = "Free start gear can't be sold",
	whole = "There is nothing to repair",
	filled = "Empty it first",
}

function TraderLayout.why(problem: string): string
	return WHY[problem] or "That didn't work"
end

function TraderLayout.amount(value: number, currency: "marks" | "crowns"): string
	return `{Sheet.number(value)} {MONEY[currency]}`
end

-- How many are bought with one click on the shelf, and one step of plus or minus.
function TraderLayout.steps(offer: Traders.Offer): (number, number)
	local def = Items.get(offer.item)
	if def and def.stack > 1 and offer.wants == nil then
		return if def.money then 100 else def.stack, if def.money then 100 else 10
	end
	return 1, 1
end

local function duration(seconds: number): string
	local minutes = math.ceil(seconds / 60)
	return if minutes >= 60 then `{minutes // 60} h {minutes % 60} min` else `{minutes} min`
end

local function kindOf(offer: Traders.Offer): string
	return if offer.wants then "swap" else Traders.kind(Items.get(offer.item) :: Types.Def)
end

type Packed = { offer: Traders.Offer, x: number, y: number, w: number, h: number }

-- Puts offers on a shelf ten cells wide, each in the first place it fits.
local function pack(offers: { Traders.Offer }): ({ Packed }, number)
	local taken: { [number]: boolean } = {}
	local list: { Packed } = {}
	local rows = 0
	for _, offer in offers do
		local def = Items.get(offer.item) :: Types.Def
		local w, h = def.size.w, def.size.h
		local at = 0
		while true do
			local x, y = at % 10, at // 10
			local free = x + w <= 10
			for dy = 0, h - 1 do
				for dx = 0, w - 1 do
					free = free and not taken[(y + dy) * 10 + x + dx]
				end
			end
			if free then
				for dy = 0, h - 1 do
					for dx = 0, w - 1 do
						taken[(y + dy) * 10 + x + dx] = true
					end
				end
				table.insert(list, { offer = offer, x = x, y = y, w = w, h = h })
				rows = math.max(rows, y + h)
				break
			end
			at += 1
		end
	end
	return list, rows
end

-- What an item does, in one line each.
local function facts(def: Types.Def): { string }
	local list = {}
	if def.ammo then
		table.insert(list, `Damage {def.ammo.damage}  ·  Penetration {def.ammo.penetration}`)
	end
	if def.gun then
		table.insert(list, "Comes without a magazine")
	end
	if def.magazine then
		table.insert(list, `Holds {def.magazine.size} rounds`)
	end
	if def.armor then
		table.insert(list, `Armor class {def.armor.class}  ·  Durability {def.armor.durability}`)
	end
	if def.medical then
		local medical = def.medical
		if medical.heals then
			table.insert(list, `Heals {medical.heals} in all, {medical.time} s to use`)
		else
			table.insert(
				list,
				`{medical.uses} {if medical.uses == 1 then "use" else "uses"}, {medical.time} s each`
			)
		end
	end
	if def.food then
		local signed = function(n: number): string
			return if n > 0 then `+{n}` else `{n}`
		end
		table.insert(list, `Energy {signed(def.food.energy)}  ·  Water {signed(def.food.water)}`)
	end
	if def.key then
		table.insert(list, `Opens its door {def.key.uses} times`)
	end
	if not def.money then
		table.insert(list, string.format("%.2f kg", def.weight))
	end
	return list
end

function TraderLayout.solve(view: View): (Sheet.Sheet, Areas)
	local sheet, area = Page.start(view.width, view.height)
	local s, px = area.s, area.px
	local cell, side = px(CELL), px(CELL) * 10
	local left, middle, right = area.x + px(SHELF), area.x + px(MIDDLE), area.x + px(STASH)
	local bottom = area.bottom
	local trader = Traders.get(view.trader) or Traders.list[1]
	local record = view.records[trader.id]
	local level = Traders.level(if record then record.rep else 0)

	-- The filters: every kind this trader has, swaps last.
	local offers = Traders.offers(trader.id)
	local kinds: { string } = {}
	local swaps = false
	for _, offer in offers do
		local kind = kindOf(offer)
		swaps = swaps or kind == "swap"
		if kind ~= "swap" and table.find(kinds, kind) == nil then
			table.insert(kinds, kind)
		end
	end
	if swaps then
		table.insert(kinds, "swap")
	end
	local top = area.y + px(24) + px(7) -- under a heading
	local shelfTop = top + math.ceil((#kinds + 1) / CHIPS) * px(36) + px(6)

	type Tile = {
		x: number,
		y: number,
		w: number,
		h: number,
		faded: boolean,
		top: number, -- what is above this is hidden
		tile: Widgets.Tile,
	}
	local function tile(t: Tile)
		if t.y + t.h <= t.top or t.y >= bottom then
			return
		end
		t.tile.fade = if t.faded then 0.7 else nil
		if t.faded then
			Sheet.box(sheet, t.x + 1, t.y + 1, t.w - 1, t.h - 1, Style.back) -- hides the lines behind it
		end
		local first = #sheet + 1
		Widgets.tile(sheet, t.x, t.y, t.w, t.h, s, t.tile)
		for i = first, #sheet do
			sheet[i].within = { top = t.top, bottom = bottom }
			if t.faded and sheet[i].text then
				sheet[i].colour = Style.dim
			end
		end
	end

	-- The shelf, one part for each level.
	local y = shelfTop - view.shelfScroll
	local picked: Traders.Offer? = nil
	for l = 1, #Traders.LEVELS do
		local here: { Traders.Offer } = {}
		for _, offer in offers do
			if offer.level == l and (view.filter == nil or kindOf(offer) == view.filter) then
				table.insert(here, offer)
			end
			if offer.id == view.pick then
				picked = offer
			end
		end
		if #here == 0 then
			continue
		end
		if y + px(26) > shelfTop and y < bottom then
			Sheet.text(sheet, left, y, side, if l <= level then `Level {l}` else `Level {l}, not yet`, {
				size = 13 * s,
				colour = Style.dim,
			})
		end
		y += px(26)
		local packed, rows = pack(here)
		for _, place in packed do
			local offer = place.offer
			local def = Items.get(offer.item) :: Types.Def
			local out = Deals.left(record, offer, view.now) == 0
			local mine = Deals.open(record, view.progress, offer)
			tile({
				x = left + place.x * cell,
				y = y + place.y * cell,
				w = place.w * cell,
				h = place.h * cell,
				faded = not mine or out,
				top = shelfTop,
				tile = {
					picture = def.id,
					sort = LootRoll.sort(def),
					name = def.short,
					note = if l <= level and not mine
						then "Quest"
						elseif out then "Sold out"
						elseif offer.price then Sheet.number(offer.price)
						else "Swap",
					chosen = offer.id == view.pick,
					action = { name = "pick", arg = offer.id },
				},
			})
		end
		y += rows * cell + px(18)
	end
	local shelfHeight = y + view.shelfScroll - shelfTop

	-- The stash as it is.
	local onTable: { [string]: boolean } = {}
	for _, uid in view.table do
		onTable[uid] = true
	end
	local chosen: { Item } = {}
	local shape = Roots[view.stash.id].grids[1]
	local stashTop = top - view.stashScroll
	local firstRow = math.max(0, view.stashScroll // cell)
	local rows = math.min(shape.h - firstRow, (bottom - top) // cell + 2)
	if rows > 0 then
		Widgets.grid(sheet, right, stashTop + firstRow * cell, shape.w, rows, cell)
	end
	local grids: { { Types.Placed } } = view.stash.grids or {}
	for _, placed in grids[1] or {} do
		local item = placed.item
		local def = Items.get(item.id) :: Types.Def
		local w, h = Inventory.size(item, placed.turned)
		if onTable[item.uid] then
			table.insert(chosen, item)
		end
		tile({
			x = right + placed.x * cell,
			y = stashTop + placed.y * cell,
			w = w * cell,
			h = h * cell,
			faded = Traders.worth(trader, item) == nil and not (trader.repairs and Traders.repair(item)),
			top = top,
			tile = {
				picture = def.id,
				sort = LootRoll.sort(def),
				name = def.short,
				note = InventoryLayout.note(item),
				turned = placed.turned,
				found = item.found,
				chosen = onTable[item.uid],
				action = { name = "table", arg = item.uid },
			},
		})
	end

	-- Hides what scrolled out of the columns.
	Sheet.box(sheet, left, 0, side + 2, shelfTop - 1, Style.back)
	Sheet.box(sheet, right, 0, side + 2, top - 1, Style.back)
	Sheet.box(sheet, 0, bottom, view.width, view.height - bottom, Style.back)
	Widgets.scroll(sheet, left + side + px(8), shelfTop, bottom - shelfTop, s, shelfHeight, view.shelfScroll)
	Widgets.scroll(sheet, right + side + px(8), top, bottom - top, s, shape.h * cell, view.stashScroll)

	local _, wait = Traders.restock(trader.id, view.now)
	Widgets.heading(sheet, left, area.y, side, s, "FOR SALE", `New delivery in {duration(wait)}`)
	local chips = { { text = "All", action = { name = "filter", arg = nil } :: Sheet.Action } }
	local active = 1
	for i, kind in kinds do
		table.insert(chips, { text = KINDS[kind] or kind, action = { name = "filter", arg = kind } })
		if view.filter == kind then
			active = i + 1
		end
	end
	Page.chips(sheet, area, left, top, side, CHIPS, chips, active)
	Widgets.heading(
		sheet,
		right,
		area.y,
		side,
		s,
		"YOUR STASH",
		TraderLayout.amount(Deals.has(view.stash, "crowns"), "crowns")
	)

	-- Far left: the traders.
	local gap = px(12)
	local cardW, cardH = px(PEOPLE), (bottom - area.y - (#Traders.list - 1) * gap) // #Traders.list
	for i, other in Traders.list do
		local mine = other.id == trader.id
		local theirs = view.records[other.id]
		local cardY = area.y + (i - 1) * (cardH + gap)
		Widgets.slot(sheet, area.x, cardY, cardW, cardH, s, {
			label = "",
			action = { name = "trader", arg = other.id },
		})
		if mine then
			sheet[#sheet - 3].line = Style.accent
		end
		local face = math.min(cardW, cardH - px(52))
		table.insert(
			sheet,
			{
				x = area.x + (cardW - face) // 2,
				y = cardY + px(6),
				w = face,
				h = face,
				picture = `trader_{other.id}`,
				fade = if mine then 0 else 0.35,
			} :: Sheet.Element
		)
		Sheet.text(sheet, area.x + px(10), cardY + cardH - px(46), cardW, other.name, {
			size = 16 * s,
			bold = true,
			colour = if mine then Style.text else Style.dim,
		})
		Sheet.text(
			sheet,
			area.x + px(10),
			cardY + cardH - px(24),
			cardW,
			`Level {Traders.level(if theirs then theirs.rep else 0)}`,
			{ size = 12 * s, colour = if mine then Style.accent else Style.dim }
		)
	end

	-- Middle: the person.
	local w = px(DEAL)
	y = Widgets.heading(sheet, middle, area.y, w, s, string.upper(trader.name), trader.role)
	Sheet.text(sheet, middle, y, w, trader.line, { size = 13 * s, colour = Style.dim })
	Sheet.text(sheet, middle, y + px(22), w, `Pays in {MONEY[trader.currency]}`, {
		size = 13 * s,
		colour = Style.dim,
	})
	local rep = if record then record.rep else 0
	local from, to = Traders.LEVELS[level], Traders.LEVELS[level + 1]
	Widgets.meter(
		sheet,
		middle,
		y + px(50),
		w,
		px(48),
		s,
		`LEVEL {level}`,
		if to then `{math.floor(rep)} of {to} trust` else "Highest level",
		if to then (rep - from) / (to - from) else 1,
		Style.accent
	)

	-- Middle: the deal.
	local dealY = y + px(110)
	local dealH = bottom - dealY
	local pad = px(PAD)
	local x, inner = middle + pad, w - pad * 2
	Widgets.panel(sheet, middle, dealY, w, dealH, s)
	local buttonY = bottom - pad - px(54)

	local function finish(text: string, action: Sheet.Action?, problem: string?)
		Sheet.button(sheet, x, buttonY, inner, px(54), text, action, {
			size = 18 * s,
			bold = true,
			fill = Style.accent,
		})
		local words = view.notice or problem
		if words then
			Sheet.text(sheet, x, buttonY - px(30), inner, words, {
				size = 14 * s,
				colour = Style.bad,
				align = "middle",
			})
		end
	end

	if picked then
		local offer = picked :: Traders.Offer
		local def = Items.get(offer.item) :: Types.Def
		local pictureH = px(180)
		Page.thing(sheet, area, x, dealY + pad, inner, pictureH, def.id)
		local at = dealY + pad + pictureH + px(12)
		local name = if offer.count > 1 then `{Sheet.number(offer.count)} x {def.name}` else def.name
		Sheet.text(sheet, x, at, inner, name, { size = 18 * s, bold = true })
		at += px(32)
		for _, fact in facts(def) do
			Sheet.text(sheet, x, at, inner, fact, { size = 13 * s, colour = Style.dim })
			at += px(22)
		end
		at += px(14)
		for _, want in offer.wants or {} do
			local thing = Items.get(want.id) :: Types.Def
			local have, need = Deals.has(view.stash, want.id), want.count * view.count
			Page.thing(sheet, area, x, at, px(48), px(48), thing.id)
			Sheet.text(sheet, x + px(60), at + px(13), inner - px(150), thing.name, { size = 14 * s })
			Sheet.text(sheet, x, at + px(13), inner, `{have}/{need}`, {
				size = 14 * s,
				align = "right",
				bold = true,
				colour = if have >= need then Style.good else Style.bad,
			})
			at += px(54)
		end
		local stock = Deals.left(record, offer, view.now)
		local _, step = TraderLayout.steps(offer)
		local stepY, small, count = buttonY - px(84), px(36), px(70)
		Sheet.button(
			sheet,
			x,
			stepY,
			small,
			small,
			"-",
			if view.count > step then { name = "count", arg = view.count - step } else nil,
			{ size = 18 * s }
		)
		Sheet.text(sheet, x + small, stepY + px(6), count, Sheet.number(view.count), {
			size = 17 * s,
			align = "middle",
			bold = true,
		})
		Sheet.button(
			sheet,
			x + small + count,
			stepY,
			small,
			small,
			"+",
			if view.count + step <= stock then { name = "count", arg = view.count + step } else nil,
			{ size = 18 * s }
		)
		Sheet.text(
			sheet,
			x + small * 2 + count + px(12),
			stepY + px(9),
			px(90),
			`{Sheet.number(stock)} left`,
			{ size = 13 * s, colour = Style.dim }
		)
		if offer.price then
			Sheet.text(
				sheet,
				x,
				stepY + px(4),
				inner,
				TraderLayout.amount(offer.price * view.count, offer.currency),
				{ size = 19 * s, align = "right", bold = true }
			)
		end
		local quest = if offer.quest then Quests.get(offer.quest) else nil
		local problem = Deals.check(view.stash, record, view.progress, offer, view.count, view.now)
		finish(
			if offer.wants then "Swap" else "Buy",
			if problem then nil else { name = "buy", arg = nil },
			if problem == "level"
				then `You need level {offer.level} with this trader`
				elseif problem == "quest" and quest then `Finish the quest "{quest.name}" first`
				elseif problem then TraderLayout.why(problem)
				else nil
		)
	elseif #chosen > 0 then
		local quote, problem = Deals.quote(trader, chosen)
		Sheet.text(sheet, x, dealY + pad, inner, "On the table", { size = 18 * s, bold = true })
		local at = dealY + pad + px(38)
		for i, item in chosen do
			if i > ROWS then
				Sheet.text(sheet, x, at + px(4), inner, `and {#chosen - ROWS} more`, {
					size = 14 * s,
					colour = Style.dim,
				})
				break
			end
			local def = Items.get(item.id) :: Types.Def
			local many = Inventory.count(item)
			local worth = Traders.worth(trader, item)
			local currency = if item.id == "crowns" then "marks" :: "marks" else trader.currency
			Page.thing(sheet, area, x, at, px(42), px(42), def.id)
			Sheet.text(
				sheet,
				x + px(54),
				at + px(10),
				inner - px(140),
				if many > 1 then `{Sheet.number(many)} x {def.name}` else def.name,
				{ size = 14 * s }
			)
			Sheet.text(
				sheet,
				x,
				at + px(10),
				inner,
				if worth then Sheet.number(Traders.pays(currency, worth)) else "-",
				{ size = 14 * s, align = "right", colour = Style.count }
			)
			at += px(46)
		end
		local repair = if trader.repairs then (Deals.repairs(trader, chosen, view.repairs)) else nil
		if repair then
			local enough = Deals.has(view.stash, "marks") >= repair
			Sheet.button(
				sheet,
				x,
				buttonY - px(150),
				inner,
				px(44),
				`Repair for {TraderLayout.amount(repair, "marks")}`,
				if enough then { name = "repair", arg = nil } else nil,
				{ size = 15 * s }
			)
		end
		if quote then
			Sheet.text(sheet, x, buttonY - px(72), inner, "You get", { size = 14 * s, colour = Style.dim })
			Sheet.text(
				sheet,
				x,
				buttonY - px(78),
				inner,
				TraderLayout.amount(quote.total, quote.currency),
				{ size = 21 * s, align = "right", bold = true }
			)
		end
		finish(
			"Sell",
			if quote then { name = "sell", arg = nil } else nil,
			if problem then TraderLayout.why(problem) else nil
		)
	else
		-- Two short lines: the middle is narrow.
		local lines = if view.notice
			then { view.notice }
			else { "Pick something to buy,", "or click things in your stash to sell them." }
		for i, words in lines do
			Sheet.text(sheet, x, dealY + dealH // 2 + px(24 * (i - 2)), inner, words, {
				size = 14 * s,
				align = "middle",
				colour = if view.notice then Style.bad else Style.dim,
			})
		end
	end

	Page.finish(sheet, view.width, view.height, {
		page = "traders",
		notes = view.notes,
		marks = Deals.has(view.stash, "marks"),
		keys = { { key = "LMB", text = "Pick" }, { key = "WHEEL", text = "Scroll" } },
	})
	return sheet,
		{
			shelf = { x = left, w = side, most = math.max(0, shelfHeight - (bottom - shelfTop)) },
			stash = { x = right, w = side, most = math.max(0, shape.h * cell - (bottom - top)) },
		}
end

return TraderLayout
