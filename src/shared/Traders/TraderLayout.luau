--!strict
-- The trader screen: who you talk to along the top, what they sell on the left,
-- the deal in the middle, your stash on the right.
--
-- A click on the shelf picks something to buy. Clicks on the stash put things
-- on the table to sell.
local Deals = require("./Deals")
local Inventory = require("../Inventory")
local InventoryLayout = require("../Menu/InventoryLayout")
local Items = require("../Items")
local LootRoll = require("../Inventory/LootRoll")
local Quests = require("../Progress/Quests")
local Roots = require("../Inventory/Roots")
local Sheet = require("../Menu/Sheet")
local Style = require("../Menu/Style")
local Traders = require("../Traders")
local Types = require("../Items/Types")

type Item = Types.Item

export type View = {
	width: number,
	height: number,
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
}

export type Areas = {
	shelf: { x: number, w: number, most: number }, -- most: how far it scrolls
	stash: { x: number, w: number, most: number },
}

local TraderLayout = {}

local CELL = 52
local SIDE = CELL * 10
local MIDDLE = 560
local BETWEEN = 56
local TABS, TOP = 84, 176 -- the row of traders, and where the columns start
local BOTTOM = 40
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
	local sheet: Sheet.Sheet = {}
	local scale = math.min(view.width / 1920, view.height / 1080)
	local function px(n: number): number
		return math.floor(n * scale + 0.5)
	end
	local function size(n: number): number
		return math.max(9, math.floor(n * scale))
	end
	local cell = px(CELL)
	local left = math.floor((view.width - px(SIDE * 2 + MIDDLE + BETWEEN * 2)) / 2)
	local middle = left + px(SIDE + BETWEEN)
	local right = middle + px(MIDDLE + BETWEEN)
	local top, bottom = px(TOP), view.height - px(BOTTOM)
	local within = { top = top, bottom = bottom }
	local trader = Traders.get(view.trader) or Traders.list[1]
	local record = view.records[trader.id]
	local level = Traders.level(if record then record.rep else 0)

	Sheet.box(sheet, 0, 0, view.width, view.height, Style.back)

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
	local chipRow = px(34)
	local shelfTop = top + math.ceil((#kinds + 1) / CHIPS) * chipRow + px(6)
	local shelfWithin = { top = shelfTop, bottom = bottom }

	local function shows(y: number, h: number): boolean
		return y + h > top and y < bottom
	end

	type Tile = {
		def: Types.Def,
		x: number,
		y: number,
		w: number,
		h: number,
		turned: boolean?,
		faded: boolean,
		chosen: boolean,
		note: string,
		noteColour: Style.Colour,
		action: Sheet.Action?,
		within: { top: number, bottom: number },
	}
	local function tile(t: Tile)
		if not shows(t.y, t.h) then
			return
		end
		local fade = if t.faded then 0.72 else 0
		table.insert(
			sheet,
			{
				x = t.x + 1,
				y = t.y + 1,
				w = t.w - 2,
				h = t.h - 2,
				fill = Style.sorts[LootRoll.sort(t.def)],
				fade = fade,
				line = if t.chosen then Style.accent else Style.line,
				picture = t.def.id,
				turned = t.turned,
				action = t.action,
				within = t.within,
			} :: Sheet.Element
		)
		local letters = size(if t.w < cell * 1.5 then 10 else 12)
		local colour = if t.faded then Style.dim else Style.text
		Sheet.text(sheet, t.x + 4, t.y + 1, t.w - 8, t.def.short, { size = letters, colour = colour })
		if t.note ~= "" then
			Sheet.text(
				sheet,
				t.x + 4,
				t.y + t.h - letters - 8,
				t.w - 8,
				t.note,
				{ size = letters, colour = t.noteColour, align = "right" }
			)
		end
	end

	-- Left: the shelf, one part for each level.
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
		local open = l <= level
		if shows(y, px(26)) then
			Sheet.text(
				sheet,
				left,
				y,
				px(SIDE),
				if open then `Level {l}` else `Level {l}, not yet`,
				{ size = size(13), colour = Style.dim }
			)
		end
		y += px(26)
		local packed, rows = pack(here)
		for _, place in packed do
			local offer = place.offer
			local def = Items.get(offer.item) :: Types.Def
			local out = Deals.left(record, offer, view.now) == 0
			local mine = Deals.open(record, view.progress, offer)
			local note = if open and not mine
				then "Quest"
				elseif out then "Sold out"
				elseif offer.price then Sheet.number(offer.price)
				else "Swap"
			tile({
				def = def,
				x = left + place.x * cell,
				y = y + place.y * cell,
				w = place.w * cell,
				h = place.h * cell,
				faded = not mine or out,
				chosen = offer.id == view.pick,
				note = note,
				noteColour = if offer.wants and mine and not out then Style.accent else Style.text,
				action = { name = "pick", arg = offer.id },
				within = shelfWithin,
			})
		end
		y += rows * cell + px(18)
	end
	local shelfHeight = y + view.shelfScroll - shelfTop

	-- Right: the stash as it is.
	local onTable: { [string]: boolean } = {}
	for _, uid in view.table do
		onTable[uid] = true
	end
	local chosen: { Item } = {}
	local shape = Roots[view.stash.id].grids[1]
	local stashTop = top - view.stashScroll
	for row = 0, shape.h - 1 do
		if shows(stashTop + row * cell, cell) then
			for col = 0, shape.w - 1 do
				table.insert(
					sheet,
					{
						x = right + col * cell,
						y = stashTop + row * cell,
						w = cell,
						h = cell,
						fill = Style.cell,
						line = Style.line,
					} :: Sheet.Element
				)
			end
		end
	end
	local grids: { { Types.Placed } } = view.stash.grids or {}
	for _, placed in grids[1] or {} do
		local item = placed.item
		local w, h = Inventory.size(item, placed.turned)
		local worth = Traders.worth(trader, item)
		if onTable[item.uid] then
			table.insert(chosen, item)
		end
		tile({
			def = Items.get(item.id) :: Types.Def,
			x = right + placed.x * cell,
			y = stashTop + placed.y * cell,
			w = w * cell,
			h = h * cell,
			turned = placed.turned,
			faded = worth == nil and not (trader.repairs and Traders.repair(item)),
			chosen = onTable[item.uid] == true,
			note = InventoryLayout.note(item),
			noteColour = Style.dim,
			action = { name = "table", arg = item.uid },
			within = within,
		})
	end

	-- Hides what scrolled out of the columns.
	Sheet.box(sheet, 0, 0, view.width, top - 2, Style.back)
	Sheet.box(sheet, 0, bottom, view.width, view.height - bottom, Style.back)

	Sheet.box(sheet, left, 0, px(SIDE) + 2, shelfTop - 2, Style.back)
	local chipW = math.floor((px(SIDE) - (CHIPS - 1) * px(6)) / CHIPS)
	for chip = 1, #kinds + 1 do
		local i = chip - 1
		local kind: string? = kinds[i] -- nil is the first one: everything
		Sheet.button(
			sheet,
			left + i % CHIPS * (chipW + px(6)),
			top + i // CHIPS * chipRow,
			chipW,
			chipRow - px(6),
			if kind then KINDS[kind] or kind else "All",
			{ name = "filter", arg = kind },
			{
				size = size(13),
				fill = if view.filter == kind then { 92, 78, 46 } else Style.panel,
				colour = if view.filter == kind then Style.text else Style.dim,
			}
		)
	end

	-- Along the top: the traders and your money.
	local tabW = px(270)
	for i, other in Traders.list do
		local x = left + (i - 1) * (tabW + px(10))
		local mine = other.id == trader.id
		local theirs = view.records[other.id]
		table.insert(
			sheet,
			{
				x = x,
				y = px(36),
				w = tabW,
				h = px(TABS),
				fill = if mine then Style.cell else Style.panel,
				line = if mine then Style.accent else Style.line,
				action = { name = "trader", arg = other.id },
			} :: Sheet.Element
		)
		table.insert(
			sheet,
			{
				x = x,
				y = px(36),
				w = px(TABS),
				h = px(TABS),
				picture = `trader_{other.id}`,
			} :: Sheet.Element
		)
		Sheet.text(sheet, x + px(TABS + 8), px(54), tabW - px(TABS + 12), other.name, {
			size = size(17),
			bold = true,
			colour = if mine then Style.text else Style.dim,
		})
		Sheet.text(
			sheet,
			x + px(TABS + 8),
			px(80),
			tabW - px(TABS + 12),
			`Level {Traders.level(if theirs then theirs.rep else 0)}`,
			{ size = size(13), colour = Style.dim }
		)
	end
	local edge = right + px(SIDE)
	Sheet.button(
		sheet,
		edge - px(130),
		px(36),
		px(130),
		px(36),
		"Back",
		{ name = "back", arg = nil },
		{ size = size(15) }
	)
	for i, currency in { "marks", "crowns" } :: { "marks" | "crowns" } do
		Sheet.text(
			sheet,
			edge - px(300),
			px(62 + i * 24),
			px(300),
			TraderLayout.amount(Deals.has(view.stash, currency), currency),
			{ size = size(17), align = "right", colour = if i == 1 then Style.text else Style.dim }
		)
	end
	local heads = px(140)
	Sheet.text(sheet, left, heads, px(SIDE), "For sale", { size = size(20) })
	local _, wait = Traders.restock(trader.id, view.now)
	Sheet.text(sheet, left, heads + px(5), px(SIDE), `New delivery in {duration(wait)}`, {
		size = size(13),
		align = "right",
		colour = Style.dim,
	})
	Sheet.text(sheet, right, heads, px(SIDE), "Your stash", { size = size(20) })

	-- Middle: the person.
	local w = px(MIDDLE)
	local face = px(200)
	table.insert(
		sheet,
		{
			x = middle,
			y = heads,
			w = face,
			h = face,
			fill = Style.panel,
			line = Style.line,
			picture = `trader_{trader.id}`,
		} :: Sheet.Element
	)
	local tx, tw = middle + face + px(20), w - face - px(20)
	Sheet.text(sheet, tx, heads, tw, trader.name, { size = size(26), bold = true })
	Sheet.text(sheet, tx, heads + px(38), tw, trader.role, { size = size(14), colour = Style.dim })
	Sheet.text(sheet, tx, heads + px(66), tw, trader.line, { size = size(14) })
	local rep = if record then record.rep else 0
	local from, to = Traders.LEVELS[level], Traders.LEVELS[level + 1]
	Sheet.text(sheet, tx, heads + px(122), tw, `Level {level}`, { size = size(17), bold = true })
	Sheet.text(
		sheet,
		tx,
		heads + px(125),
		tw,
		if to then `{math.floor(rep)} of {to} trust` else "Highest level",
		{ size = size(13), align = "right", colour = Style.dim }
	)
	Sheet.box(sheet, tx, heads + px(152), tw, px(6), Style.cell)
	Sheet.box(
		sheet,
		tx,
		heads + px(152),
		math.floor(tw * (if to then math.clamp((rep - from) / (to - from), 0, 1) else 1)),
		px(6),
		Style.accent
	)
	Sheet.text(sheet, tx, heads + px(168), tw, `Pays in {MONEY[trader.currency]}`, {
		size = size(13),
		colour = Style.dim,
	})

	-- Middle: the deal.
	local dealY = heads + face + px(28)
	local dealH = bottom - dealY
	local pad = px(20)
	local x, inner = middle + pad, w - pad * 2
	Sheet.box(sheet, middle, dealY, w, dealH, Style.panel)
	local buttonY = bottom - pad - px(54)

	local function finish(text: string, action: Sheet.Action?, problem: string?)
		Sheet.button(sheet, x, buttonY, inner, px(54), text, action, {
			size = size(19),
			bold = true,
			fill = { 92, 78, 46 },
		})
		local words = view.notice or problem
		if words then
			Sheet.text(sheet, x, buttonY - px(30), inner, words, {
				size = size(14),
				colour = Style.bad,
				align = "middle",
			})
		end
	end

	if picked then
		local offer = picked :: Traders.Offer
		local def = Items.get(offer.item) :: Types.Def
		local pictureH = px(190)
		table.insert(
			sheet,
			{
				x = x,
				y = dealY + pad,
				w = inner,
				h = pictureH,
				fill = Style.sorts[LootRoll.sort(def)],
				picture = def.id,
			} :: Sheet.Element
		)
		local at = dealY + pad + pictureH + px(14)
		local name = if offer.count > 1 then `{Sheet.number(offer.count)} x {def.name}` else def.name
		Sheet.text(sheet, x, at, inner, name, { size = size(20), bold = true })
		at += px(32)
		Sheet.text(sheet, x, at, inner, table.concat(facts(def), "  ·  "), {
			size = size(14),
			colour = Style.dim,
		})
		at += px(40)
		for _, want in offer.wants or {} do
			local thing = Items.get(want.id) :: Types.Def
			local have, need = Deals.has(view.stash, want.id), want.count * view.count
			table.insert(
				sheet,
				{
					x = x,
					y = at,
					w = px(52),
					h = px(52),
					fill = Style.sorts[LootRoll.sort(thing)],
					line = Style.line,
					picture = thing.id,
				} :: Sheet.Element
			)
			Sheet.text(sheet, x + px(66), at + px(15), inner - px(180), thing.name, { size = size(15) })
			Sheet.text(sheet, x, at + px(15), inner, `{have} of {need}`, {
				size = size(15),
				align = "right",
				colour = if have >= need then Style.good else Style.bad,
			})
			at += px(60)
		end
		local stock = Deals.left(record, offer, view.now)
		local _, step = TraderLayout.steps(offer)
		local stepY = buttonY - px(84)
		local small = px(40)
		Sheet.button(
			sheet,
			x,
			stepY,
			small,
			small,
			"-",
			if view.count > step then { name = "count", arg = view.count - step } else nil,
			{ size = size(20) }
		)
		Sheet.text(sheet, x + small, stepY + px(9), px(90), Sheet.number(view.count), {
			size = size(18),
			align = "middle",
		})
		Sheet.button(
			sheet,
			x + small + px(90),
			stepY,
			small,
			small,
			"+",
			if view.count + step <= stock then { name = "count", arg = view.count + step } else nil,
			{ size = size(20) }
		)
		Sheet.text(sheet, x + small * 2 + px(104), stepY + px(12), inner, `{Sheet.number(stock)} left`, {
			size = size(13),
			colour = Style.dim,
		})
		if offer.price then
			Sheet.text(
				sheet,
				x,
				stepY + px(8),
				inner,
				TraderLayout.amount(offer.price * view.count, offer.currency),
				{ size = size(20), align = "right", bold = true }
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
		Sheet.text(sheet, x, dealY + pad, inner, "On the table", { size = size(20), bold = true })
		local at = dealY + pad + px(40)
		for i, item in chosen do
			if i > ROWS then
				Sheet.text(sheet, x, at + px(6), inner, `and {#chosen - ROWS} more`, {
					size = size(14),
					colour = Style.dim,
				})
				break
			end
			local def = Items.get(item.id) :: Types.Def
			local many = Inventory.count(item)
			local worth = Traders.worth(trader, item)
			local currency = if item.id == "crowns" then "marks" :: "marks" else trader.currency
			table.insert(
				sheet,
				{
					x = x,
					y = at,
					w = px(40),
					h = px(40),
					fill = Style.sorts[LootRoll.sort(def)],
					line = Style.line,
					picture = def.id,
				} :: Sheet.Element
			)
			Sheet.text(
				sheet,
				x + px(54),
				at + px(9),
				inner - px(190),
				if many > 1 then `{Sheet.number(many)} x {def.name}` else def.name,
				{ size = size(15) }
			)
			Sheet.text(
				sheet,
				x,
				at + px(9),
				inner,
				if worth then Sheet.number(Traders.pays(currency, worth)) else "-",
				{ size = size(15), align = "right", colour = Style.dim }
			)
			at += px(46)
		end
		local repair = if trader.repairs then (Deals.repairs(trader, chosen)) else nil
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
				{ size = size(16) }
			)
		end
		if quote then
			Sheet.text(sheet, x, buttonY - px(76), inner, "You get", { size = size(15), colour = Style.dim })
			Sheet.text(
				sheet,
				x,
				buttonY - px(80),
				inner,
				TraderLayout.amount(quote.total, quote.currency),
				{ size = size(22), align = "right", bold = true }
			)
		end
		finish(
			"Sell",
			if quote then { name = "sell", arg = nil } else nil,
			if problem then TraderLayout.why(problem) else nil
		)
	else
		local words = view.notice or "Pick something to buy, or click things in your stash to sell them."
		Sheet.text(sheet, x, dealY + dealH // 2 - px(12), inner, words, {
			size = size(15),
			align = "middle",
			colour = if view.notice then Style.bad else Style.dim,
		})
	end

	local height = bottom - top
	return sheet,
		{
			shelf = { x = left, w = px(SIDE), most = math.max(0, shelfHeight - (bottom - shelfTop)) },
			stash = { x = right, w = px(SIDE), most = math.max(0, shape.h * cell - height) },
		}
end

return TraderLayout
