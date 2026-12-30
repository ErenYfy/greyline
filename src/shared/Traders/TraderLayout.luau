--!strict
-- The trader screen: on the left who you talk to, then one big shelf with what
-- they sell, or with your stash when you sell. On the right the trader stands
-- behind a table for real (Menu/Set), with the deal below.
--
-- A click on the shelf picks something to buy. Clicks on the stash put things
-- on the table to sell.
local Deals = require("./Deals")
local Facts = require("../Items/Facts")
local Inventory = require("../Inventory")
local Items = require("../Items")
local LootRoll = require("../Inventory/LootRoll")
local Look = require("../Menu/Look")
local Quests = require("../Progress/Quests")
local Roots = require("../Inventory/Roots")
local Sheet = require("../Menu/Sheet")
local Style = require("../Menu/Style")
local Traders = require("../Traders")
local Types = require("../Items/Types")

type Item = Types.Item

export type Mode = "buy" | "sell"

export type View = {
	width: number,
	height: number,
	notes: { [string]: string }?, -- for the tabs, see Menu/Page
	now: number, -- Unix time
	stash: Item,
	records: { [string]: Deals.Record },
	progress: Quests.Progress?,
	mode: Mode,
	trader: string,
	filter: string?, -- only this kind on the shelf
	pick: string?, -- offer id
	count: number,
	table: { string }, -- uids to sell
	scroll: number,
	notice: string?,
	repairs: Traders.Share?,
}

-- What the mouse can scroll, and how far.
export type Areas = {
	shelf: { x: number, y: number, w: number, h: number, most: number },
}

local TraderLayout = {}

-- At 1920 x 1080. Both shelves are equally wide: the stash is ten cells, what is
-- for sale twelve.
local TOP, FOOT = 84, 74
local PEOPLE = { x = 36, w = 286, h = 148, gap = 10 }
local SHELF = { x = 350, w = 720 }
local ACROSS = { buy = 12, sell = 10 }
local DEAL = { x = 1150, w = 734, h = 300 }
local TAB = { w = 150, h = 52 }
local ICON = 54 -- a button that shows only one kind of thing
local HEAD = 34 -- over the goods of one level
local FACTS = 4 -- lines about an item
local AWAY = 0.72 -- how faint what you can't have is
local LISTED = 4 -- things on the table that are named one by one

-- What stands on the button for a kind: an item everyone knows. Without one it
-- is a word.
local ICONS: { [string]: string } = {
	gun = "vk47_bastion",
	magazine = "mag_ar556_30",
	ammo = "ammo_556_fmj",
	armor = "carrier_strake_op6",
	worn = "helmet_clearholt_warden",
	bag = "daypack",
	grenade = "grenade_frag",
	melee = "melee_k4",
	part = "optic_holo_box",
	tool = "pliers",
	quest = "field_radio",
	medical = "medkit_field",
	food = "ration_can",
	key = "key_dock_cage",
	case = "case_items",
	box = "ammobox_556",
	money = "crowns",
	other = "electric_motor",
	valuable = "gold_chain",
}
local KINDS: { [string]: string } = {
	gun = "Guns",
	magazine = "Magazines",
	ammo = "Ammunition",
	armor = "Armor",
	worn = "Clothing",
	bag = "Rigs and bags",
	grenade = "Grenades",
	melee = "Melee",
	part = "Gun parts",
	tool = "Tools",
	quest = "For quests",
	medical = "Medicine",
	food = "Food",
	key = "Keys",
	case = "Cases",
	box = "Ammunition boxes",
	money = "Money",
	other = "Other things",
	valuable = "Valuables",
	swap = "Swaps",
}

local ORDER =
	{ "gun", "magazine", "ammo", "part", "armor", "worn", "bag", "medical", "food", "other", "money" }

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
	mixed = "Crowns are changed on their own",
}

function TraderLayout.why(problem: string): string
	return WHY[problem] or "That didn't work"
end

function TraderLayout.amount(value: number, currency: "marks" | "crowns"): string
	return `{Sheet.number(value)} {MONEY[currency]}`
end

-- The money a trader pays for this: Crowns themselves are changed into Marks.
function TraderLayout.paid(trader: Traders.Trader, item: Item): "marks" | "crowns"
	return if item.id == "crowns" then "marks" else trader.currency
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

-- Puts offers on the shelf, each in the first place it fits.
local function pack(offers: { Traders.Offer }): ({ Packed }, number)
	local across = ACROSS.buy
	local taken: { [number]: boolean } = {}
	local list: { Packed } = {}
	local rows = 0
	-- Where the last thing of this size went: nothing before that is free for
	-- another one. Some shelves have hundreds of gun parts.
	local from: { [number]: number } = {}
	for _, offer in offers do
		local def = Items.get(offer.item) :: Types.Def
		local w, h = def.size.w, def.size.h
		local at = from[w * 100 + h] or 0
		while true do
			local x, y = at % across, at // across
			local free = x + w <= across
			for dy = 0, h - 1 do
				for dx = 0, w - 1 do
					free = free and not taken[(y + dy) * across + x + dx]
				end
			end
			if free then
				for dy = 0, h - 1 do
					for dx = 0, w - 1 do
						taken[(y + dy) * across + x + dx] = true
					end
				end
				table.insert(list, { offer = offer, x = x, y = y, w = w, h = h })
				rows = math.max(rows, y + h)
				from[w * 100 + h] = at
				break
			end
			at += 1
		end
	end
	return list, rows
end

type Shelf = { kinds: { string }, levels: { { places: { Packed }, rows: number } } }

-- What traders sell never changes, so each shelf is only filled once: the page
-- is laid out in every frame.
local filled: { [string]: Shelf } = {}

local function shelfOf(trader: string, filter: string?): Shelf
	local id = `{trader} {filter or ""}`
	if filled[id] then
		return filled[id]
	end
	local kinds: { string } = {}
	local swaps = false
	local levels: { { Traders.Offer } } = {}
	for l = 1, #Traders.LEVELS do
		levels[l] = {}
	end
	for _, offer in Traders.offers(trader) do
		local kind = kindOf(offer)
		swaps = swaps or kind == "swap"
		if kind ~= "swap" and table.find(kinds, kind) == nil then
			table.insert(kinds, kind)
		end
		if filter == nil or kind == filter then
			table.insert(levels[offer.level], offer)
		end
	end
	if swaps then
		table.insert(kinds, "swap")
	end
	local shelf: Shelf = { kinds = kinds, levels = {} }
	for l, offers in levels do
		local places, rows = pack(offers)
		shelf.levels[l] = { places = places, rows = rows }
	end
	filled[id] = shelf
	return shelf
end

type Window = { x: number, y: number, w: number, h: number }

function TraderLayout.solve(view: View): (Sheet.Sheet, Areas)
	local sheet: Sheet.Sheet = {}
	local s = math.min(view.width / 1920, view.height / 1080)
	local function px(value: number): number
		return math.floor(value * s + 0.5)
	end
	local function add(element: any)
		table.insert(sheet, element :: Sheet.Element)
	end
	local left = math.floor((view.width - 1920 * s) / 2)
	local top, bottom = px(TOP), view.height - px(FOOT)
	local trader = Traders.get(view.trader) or Traders.list[1]
	local record = view.records[trader.id]
	local level = Traders.level(if record then record.rep else 0)
	local selling = view.mode == "sell"
	local cell = px(SHELF.w) // (if selling then ACROSS.sell else ACROSS.buy)
	local shelfTop = top + px(TAB.h + ICON + 24)
	local window: Window = { x = left + px(SHELF.x), y = shelfTop, w = px(SHELF.w), h = bottom - shelfTop }
	local content = 0 -- how high everything on the shelf is
	local onTable: { [string]: boolean } = {}
	for _, uid in view.table do
		onTable[uid] = true
	end
	local chosen: { Item } = {}

	-- Behind the shelf it is dark, on the right the trader can be seen.
	local solid, soft = left + px(SHELF.x + SHELF.w + 24), px(170)
	Sheet.box(sheet, 0, 0, solid, view.height, Look.back)
	add({ x = solid, y = 0, w = soft, h = view.height, fill = Look.back, fade = 0, fades = "right" })

	local function tile(
		x: number,
		y: number,
		w: number,
		h: number,
		chosenOne: boolean,
		how: Look.Tile,
		action: Sheet.Action
	)
		if y + h <= window.y or y >= bottom then
			return
		end
		Look.tile(sheet, x, y, w, h, s, how)
		add({
			x = x + 1,
			y = y + 1,
			w = w - 1,
			h = h - 1,
			over = Look.bone, -- only a veil, or it would hide the thing
			fade = 0.86,
			action = action,
			within = { top = window.y, bottom = bottom },
		})
		if chosenOne then
			local thick = math.max(2, px(4))
			for _, edge in
				{
					{ x, y, w, thick },
					{ x, y + h - thick, w, thick },
					{ x, y, thick, h },
					{ x + w - thick, y, thick, h },
				}
			do
				add({ x = edge[1], y = edge[2], w = edge[3], h = edge[4], fill = Look.bone })
			end
		end
	end

	local kinds: { string } = {}
	local picked = if view.pick and not selling then Traders.offer(trader.id, view.pick) else nil
	if selling then
		local shape = Roots[view.stash.id].grids[1]
		local from = window.y - view.scroll
		local firstRow = math.max(0, view.scroll // cell)
		local rows = math.min(shape.h - firstRow, window.h // cell + 2)
		if rows > 0 then
			Look.grid(sheet, window.x, from + firstRow * cell, shape.w, rows, cell)
		end
		content = shape.h * cell
		local grids: { { Types.Placed } } = view.stash.grids or {}
		for _, placed in grids[1] or {} do
			local item = placed.item
			local def = Items.get(item.id) :: Types.Def
			local w, h = Inventory.size(item, placed.turned)
			if onTable[item.uid] then
				table.insert(chosen, item)
			end
			local sort: string = LootRoll.sort(def)
			if table.find(kinds, sort) == nil then
				table.insert(kinds, sort)
			end
			local worth = Traders.worth(trader, item)
			local wanted = worth ~= nil or trader.repairs == true and Traders.repair(item) ~= nil
			tile(window.x + placed.x * cell, from + placed.y * cell, w * cell, h * cell, onTable[item.uid], {
				picture = def.id,
				sort = LootRoll.sort(def),
				name = def.short,
				-- What it brings, not how many there are: that is why you're here.
				note = if worth
					then Sheet.number(Traders.pays(TraderLayout.paid(trader, item), worth))
					else nil,
				turned = placed.turned,
				found = item.found,
				fade = if wanted and (view.filter == nil or view.filter == sort) then nil else AWAY,
			}, { name = "table", arg = item.uid })
		end
		table.sort(kinds, function(a: string, b: string): boolean
			return (table.find(ORDER, a) or 0) < (table.find(ORDER, b) or 0)
		end)
	else
		local shelf = shelfOf(trader.id, view.filter)
		kinds = shelf.kinds
		local y = window.y - view.scroll
		for l, part in shelf.levels do
			if #part.places == 0 then
				continue
			end
			if y + px(HEAD) > window.y and y < bottom then
				local missing = Traders.LEVELS[l] - (if record then record.rep else 0)
				Look.words(sheet, window.x, y + px(4), window.w, s, `Level {l}`, {
					size = Look.small,
					bold = l <= level,
					colour = if l <= level then Look.text else Look.dim,
				})
				if l > level then
					Look.words(
						sheet,
						window.x,
						y + px(4),
						window.w,
						s,
						`{math.ceil(missing)} more trust needed`,
						{
							size = Look.small,
							colour = Look.dim,
							align = "right",
						}
					)
				end
			end
			y += px(HEAD)
			-- The empty cells, only as many as can be seen.
			local skip = math.clamp((window.y - y) // cell, 0, part.rows)
			local rows = math.min(part.rows - skip, window.h // cell + 2)
			if rows > 0 and y + skip * cell < bottom then
				Look.grid(sheet, window.x, y + skip * cell, ACROSS.buy, rows, cell)
			end
			for _, place in part.places do
				local offer = place.offer
				local def = Items.get(offer.item) :: Types.Def
				local out = Deals.left(record, offer, view.now) == 0
				local mine = Deals.open(record, view.progress, offer)
				tile(
					window.x + place.x * cell,
					y + place.y * cell,
					place.w * cell,
					place.h * cell,
					offer.id == view.pick,
					{
						picture = def.id,
						sort = LootRoll.sort(def),
						name = def.short,
						note = if l <= level and not mine
							then "Quest"
							elseif out then "Sold out"
							elseif offer.price then Sheet.number(offer.price)
							else "Swap",
						fade = if mine and not out then nil else AWAY,
					},
					{ name = "pick", arg = offer.id }
				)
			end
			y += part.rows * cell + px(18)
		end
		content = y + view.scroll - window.y
	end

	-- Hides what is scrolled out of the shelf.
	Sheet.box(sheet, window.x - 2, 0, window.w + 4, window.y - 1, Look.back)
	Sheet.box(sheet, window.x - 2, bottom + 1, window.w + 4, view.height - bottom, Look.back)
	Look.scroll(sheet, window.x + window.w + px(9), window.y, window.h, s, content, view.scroll)

	-- Buy or sell, and which kinds of things.
	for i, mode in { "buy", "sell" } :: { Mode } do
		local on = mode == view.mode
		add({
			x = window.x + (i - 1) * px(TAB.w + 6),
			y = top,
			w = px(TAB.w),
			h = px(TAB.h),
			fill = if on then Look.bone else Look.cell,
			line = if on then nil else Look.line,
			over = if on then nil else Look.line,
			text = if mode == "buy" then "Buy" else "Sell",
			look = true,
			flat = on,
			size = 30 * s,
			bold = true,
			colour = if on then Look.ink else Look.text,
			align = "middle",
			action = if on then nil else { name = "mode", arg = mode },
		})
	end
	local _, wait = Traders.restock(trader.id, view.now)
	local beside = px(TAB.w * 2 + 24)
	Look.words(
		sheet,
		window.x + beside,
		top + px(14),
		window.w - beside,
		s,
		if view.filter
			then KINDS[view.filter] or view.filter
			elseif selling then "The number is what you get for it"
			else `New goods in {duration(wait)}`,
		{ size = Look.small, colour = if view.filter then Look.text else Look.dim, align = "right" }
	)
	local buttons = { "" }
	table.move(kinds, 1, #kinds, 2, buttons)
	local step = math.min(px(ICON + 6), (window.w + px(6)) // #buttons)
	for i, kind in buttons do
		local on = (view.filter or "") == kind
		local picture = ICONS[kind]
		local x, y, size = window.x + (i - 1) * step, top + px(TAB.h + 10), step - px(6)
		add({
			x = x,
			y = y,
			w = size,
			h = px(ICON),
			fill = if on then Look.bone else Look.panel,
			line = if on then Look.bone else Look.line,
			over = if on then nil else Look.line,
			text = if picture then nil elseif kind == "" then "All" else KINDS[kind],
			look = true,
			flat = on,
			size = (if kind == "" then 24 else 19) * s,
			colour = if on then Look.ink else Look.text,
			align = "middle",
			bold = true,
			action = { name = "filter", arg = if kind == "" then nil else kind },
		})
		if picture then
			add({
				x = x,
				y = y,
				w = size,
				h = px(ICON),
				picture = picture,
				pad = 0.16,
			})
		end
	end

	-- Far left: the traders.
	local cardX, cardW, cardH = left + px(PEOPLE.x), px(PEOPLE.w), px(PEOPLE.h)
	for i, other in Traders.list do
		local theirs = view.records[other.id]
		local rep = if theirs then theirs.rep else 0
		local at = Traders.level(rep)
		local from, to = Traders.LEVELS[at], Traders.LEVELS[at + 1]
		local y = top + (i - 1) * (cardH + px(PEOPLE.gap))
		local on = other.id == trader.id
		Look.choice(sheet, cardX, y, cardW, cardH, s, on, { name = "trader", arg = other.id })
		local x, w = cardX + px(20), cardW - px(36)
		local under = Look.words(sheet, x, y + px(10), w, s, other.name, { size = Look.head, bold = true })
		local lines = Look.name(other.role, w, Look.small * s)
		for _, line in lines do
			under = Look.words(sheet, x, under, w, s, line, { size = Look.small, colour = Look.dim })
		end
		local meter = y + cardH - px(16)
		Look.words(sheet, x, meter - px(32), w, s, `Level {at}`, { size = Look.small })
		Look.words(sheet, x, meter - px(32), w, s, if to then `{math.floor(rep)} of {to}` else "Highest", {
			size = Look.small,
			colour = Look.dim,
			align = "right",
		})
		local thick = math.max(2, px(4))
		add({ x = x, y = meter, w = w, h = thick, fill = Look.line, fade = 0.3 })
		add({
			x = x,
			y = meter,
			w = w * (if to then math.clamp((rep - from) / (to - from), 0, 1) else 1),
			h = thick,
			fill = Look.bone,
		})
	end

	-- The deal, under the table.
	local dealX, dealW, dealH = left + px(DEAL.x), px(DEAL.w), px(DEAL.h)
	local dealY = bottom - dealH
	Look.surface(sheet, dealX, dealY, dealW, dealH)
	local pad = px(20)
	local x, w = dealX + pad, dealW - pad * 2
	local half = (w - px(24)) // 2
	local buttonH = px(66)
	local buttonY = bottom - pad - buttonH
	local at = dealY + px(14)

	-- The one big button, with the price on it, and why it can't be pressed.
	local function finish(from: number, text: string, price: string?, action: Sheet.Action?, problem: string?)
		Look.button(sheet, from, buttonY, x + w - from, buttonH, s, {
			text = text,
			size = 32,
			note = price,
			noteSize = 28,
			noteColour = if action then Look.ink else Look.text,
			main = true,
			action = action,
		})
		local words = view.notice or problem
		if words then
			Look.words(sheet, from, buttonY - px(36), x + w - from, s, words, {
				size = Look.small,
				colour = Look.bad,
				align = "right",
			})
		end
	end

	-- A small picture, a name and something on the right.
	local function line(
		from: number,
		y: number,
		wide: number,
		id: string,
		name: string,
		note: string,
		colour: Style.Colour
	)
		local size = px(38)
		add({ x = from, y = y, w = size, h = size, picture = id, pad = 0.04 })
		local noteW = Look.width(note, Look.small, s) + px(14)
		local room = wide - size - px(10) - noteW
		local most = math.max(1, math.floor(room / (Look.small * s * 0.45)))
		local text = if #name > most then string.sub(name, 1, most - 2) .. ".." else name
		Look.words(sheet, from + size + px(10), y + px(6), room, s, text, { size = Look.small })
		Look.words(sheet, from, y + px(6), wide, s, note, {
			size = Look.small,
			colour = colour,
			align = "right",
			bold = true,
		})
	end

	if picked then
		local offer = picked :: Traders.Offer
		local def = Items.get(offer.item) :: Types.Def
		local name = if offer.count > 1 then `{Sheet.number(offer.count)} x {def.name}` else def.name
		at = Look.words(sheet, x, at, w, s, name, { size = 32, bold = true }) + px(4)
		local wants = offer.wants or {}
		local factsW = if #wants > 0 then half else w
		local factsY = at
		for i, fact in Facts(def) do
			if i > FACTS then
				break
			end
			-- In half of the room a long one goes on in the next line.
			local lines = Look.name(fact, factsW, Look.small * s)
			for _, part in lines do
				factsY =
					Look.words(sheet, x, factsY, factsW, s, part, { size = Look.small, colour = Look.dim })
			end
		end
		for i, want in wants do
			local thing = Items.get(want.id) :: Types.Def
			local have, need = Deals.has(view.stash, want.id), want.count * view.count
			line(
				x + w - half,
				at + (i - 1) * px(42),
				half,
				thing.id,
				thing.name,
				`{have} of {need}`,
				if have >= need then Look.good else Look.bad
			)
		end
		local stock = Deals.left(record, offer, view.now)
		local _, more = TraderLayout.steps(offer)
		local countW = px(92)
		Look.button(sheet, x, buttonY, buttonH, buttonH, s, {
			text = "-",
			size = 36,
			middle = true,
			action = if view.count > more then { name = "count", arg = view.count - more } else nil,
		})
		Look.words(sheet, x + buttonH, buttonY + px(4), countW, s, Sheet.number(view.count), {
			size = 30,
			bold = true,
			align = "middle",
		})
		Look.words(sheet, x + buttonH, buttonY + px(38), countW, s, `of {Sheet.number(stock)}`, {
			size = Look.small,
			colour = Look.dim,
			align = "middle",
		})
		Look.button(sheet, x + buttonH + countW, buttonY, buttonH, buttonH, s, {
			text = "+",
			size = 36,
			middle = true,
			action = if view.count + more <= stock then { name = "count", arg = view.count + more } else nil,
		})
		local waits = Deals.waits(view.progress, offer)
		local quest = if waits then Quests.get(waits) else nil
		local problem = Deals.check(view.stash, record, view.progress, offer, view.count, view.now)
		finish(
			x + buttonH * 2 + countW + px(24),
			if offer.wants then "Swap" else "Buy",
			if offer.price then TraderLayout.amount(offer.price * view.count, offer.currency) else nil,
			if problem then nil else { name = "buy", arg = nil },
			if problem == "level"
				then `You need level {offer.level} with this trader`
				elseif problem == "quest" and quest then `Finish the quest "{quest.name}" first`
				elseif problem then TraderLayout.why(problem)
				else nil
		)
	elseif #chosen > 0 then
		local quote, problem = Deals.quote(trader, chosen)
		at = Look.words(
			sheet,
			x,
			at,
			w,
			s,
			if #chosen == 1 then "1 thing on the table" else `{#chosen} things on the table`,
			{ size = 32, bold = true }
		) + px(4)
		-- Two next to each other; the last place says how many more there are.
		for i, item in chosen do
			local spotX, spotY = x + (i - 1) % 2 * (w - half), at + (i - 1) // 2 * px(42)
			if i == LISTED and #chosen > LISTED then
				Look.words(sheet, spotX, spotY + px(6), half, s, `and {#chosen - LISTED + 1} more`, {
					size = Look.small,
					colour = Look.dim,
				})
				break
			end
			local def = Items.get(item.id) :: Types.Def
			local many = Inventory.count(item)
			local worth = Traders.worth(trader, item)
			line(
				spotX,
				spotY,
				half,
				def.id,
				if many > 1 then `{Sheet.number(many)} x {def.name}` else def.name,
				if worth then Sheet.number(Traders.pays(TraderLayout.paid(trader, item), worth)) else "no",
				if worth then Look.text else Look.bad
			)
		end
		local repair = if trader.repairs then (Deals.repairs(trader, chosen, view.repairs)) else nil
		if repair then
			Look.button(sheet, x, buttonY, half, buttonH, s, {
				text = "Repair",
				size = 32,
				note = TraderLayout.amount(repair, "marks"),
				noteSize = 28,
				noteColour = Look.text,
				action = if Deals.has(view.stash, "marks") >= repair
					then { name = "repair", arg = nil }
					else nil,
			})
		end
		finish(
			if repair then x + w - half else x,
			"Sell",
			if quote then TraderLayout.amount(quote.total, quote.currency) else nil,
			if quote then { name = "sell", arg = nil } else nil,
			if problem then TraderLayout.why(problem) else nil
		)
	else
		at = Look.words(sheet, x, at, w, s, trader.name, { size = 32, bold = true }) + px(4)
		at = Look.words(sheet, x, at, w, s, `"{trader.line}"`) + px(18)
		if view.notice then
			Look.words(sheet, x, at, w, s, view.notice, { colour = Look.bad })
		else
			for _, words in
				if selling
					then {
						if trader.repairs
							then "Click what you want to sell or have repaired."
							else "Click what you want to sell.",
						"What is faded they don't take.",
					}
					else { "Click something to look at it.", `Pays and takes {MONEY[trader.currency]}.` }
			do
				at = Look.words(sheet, x, at, w, s, words, { size = Look.small, colour = Look.dim })
			end
		end
	end

	Look.top(
		sheet,
		view.width,
		s,
		"Traders",
		`{TraderLayout.amount(Deals.has(view.stash, "crowns"), "crowns")}   ·   {TraderLayout.amount(
			Deals.has(view.stash, "marks"),
			"marks"
		)}`
	)
	Look.nav(sheet, view.width, view.height, s, "traders", view.notes)
	return sheet,
		{
			shelf = {
				x = window.x,
				y = window.y,
				w = window.w,
				h = window.h,
				most = math.max(0, content - window.h),
			},
		}
end

return TraderLayout
