--!strict
-- The trading screen: who you deal with and their goods at the left, the deal in
-- the middle, your own stash at the right.
--
-- A click on their goods picks one to buy, a click on your stash gives that away
-- to be sold. The trader themselves is seen through a hole in the page, at its
-- top left: the camera stands so that they fill it (Set.portrait).
local Deals = require("./Deals")
local Facts = require("../Items/Facts")
local Gunsmith = require("../Gunsmith")
local Items = require("../Items")
local Inventory = require("../Inventory")
local InventoryLayout = require("../Menu/InventoryLayout")
local LootRoll = require("../Inventory/LootRoll")
local Look = require("../Menu/Look")
local Page = require("../Menu/Page")
local Quests = require("../Progress/Quests")
local Sheet = require("../Menu/Sheet")
local Shown = require("../Inventory/Shown")
local Style = require("../Menu/Style")
local Traders = require("../Traders")
local Types = require("../Items/Types")

type Item = Types.Item

export type Mode = "buy" | "sell"

-- How far each list is scrolled, in pixels.
export type Name = "goods" | "given" | "stash"
export type Scroll = { [Name]: number }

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
	filter: string?, -- only this kind of their goods
	pick: string?, -- offer id
	count: number,
	given: { string }, -- uids to sell
	scroll: Scroll,
	notice: string?,
	repairs: Traders.Share?,
}

-- What the mouse can scroll, and how far.
export type List = { x: number, y: number, w: number, h: number, most: number }
export type Areas = {
	lists: { [Name]: List },
	portrait: InventoryLayout.Box, -- where the trader has to be seen
}

local TraderLayout = {}

-- At 1920 x 1080. The stash is where the inventory page has it.
local TOP, FOOT = 80, 74
local CELL = 60
local ACROSS = 10 -- cells of their goods next to each other; a wide screen has more
local BIGGER, LITTLE = 84, 2 -- their cells when a thing fills fewer than this many of them
local GOODS = { x = 36, y = 294 }
local PORTRAIT = 136
local TABS = { x = 190, w = 250 } -- the traders, in the strip at the top
local DEAL = { x = 680, w = 564 }
local STASH = { x = 1284, y = 120 }
local STASHED = 10 -- cells of your stash next to each other
local GIVEN = 9 -- cells of what you sell next to each other
local ICON = 54 -- a button that shows only one kind of thing
local HEAD = 34 -- over the goods of one level
local BUTTON = 76
local PART = 68 -- one line of what is paid
local AWAY = 0.72 -- how faint what you can't have is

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
	sight = "optic_holo_box",
	mount = "mount_riser_q",
	muzzle = "fh_cage",
	barrel = "barrel_p9_std",
	handguard = "hg_sentry_std",
	grip = "grip_vert_post",
	stock = "stock_sentry_std",
	light = "tac_light",
	piece = "ch_sentry_std",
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
	sight = "Sights",
	mount = "Mounts and rails",
	muzzle = "Muzzles",
	barrel = "Barrels and receivers",
	handguard = "Handguards",
	grip = "Grips and bipods",
	stock = "Stocks",
	light = "Lights and lasers",
	piece = "Small parts",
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

-- Gun parts by where they go: one trader has hundreds. What isn't here is a small part.
local PARTS: { [string]: string } = {
	optic = "sight",
	magnifier = "sight",
	irons = "sight",
	frontsight = "sight",
	leaf = "sight",
	mount = "mount",
	offset = "mount",
	magbase = "mount",
	rail_seg = "mount",
	rail_ext = "mount",
	muzzle = "muzzle",
	barrel = "barrel",
	gasblock = "barrel",
	gastube = "barrel",
	receiver = "barrel",
	slide = "barrel",
	dustcover = "barrel",
	tube = "barrel",
	handguard = "handguard",
	foregrip = "grip",
	pistolgrip = "grip",
	bipod = "grip",
	stock = "stock",
	cheek = "stock",
	buttpad = "stock",
	tactical = "light",
	switch = "light",
}
local ORDER = { "sight", "mount", "muzzle", "barrel", "handguard", "grip", "stock", "light", "piece" }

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

-- What stands on a tile this many cells wide: six digits don't fit on one.
local function worthOn(value: number, cells: number): string
	return if cells < 2 and value >= 100000 then `{value // 1000}k` else Sheet.number(value)
end

-- How many are bought with one click on their goods, and one step of plus or minus.
function TraderLayout.steps(offer: Traders.Offer): (number, number)
	local def = Items.get(offer.item)
	if def and def.stack > 1 and offer.wants == nil then
		return if def.money then 100 else def.stack, if def.money then 100 else 10
	end
	return 1, 1
end

local function kindOf(offer: Traders.Offer): string
	if offer.wants then
		return "swap"
	end
	local kind = Traders.kind(Items.get(offer.item) :: Types.Def)
	local part = if kind == "part" then Gunsmith.part(offer.item) else nil
	return if part then PARTS[part.kind] or "piece" else kind
end

type Size = { w: number, h: number }
type Spot = { x: number, y: number }

-- Finds room for things of these sizes, each in the first place it fits, and
-- says how many rows that takes.
local function pack(sizes: { Size }, across: number): ({ Spot }, number)
	local taken: { [number]: boolean } = {}
	local list: { Spot } = {}
	local rows = 0
	-- Where the last thing of this size went: nothing before that is free for
	-- another one. Some traders have hundreds of gun parts.
	local from: { [number]: number } = {}
	for _, size in sizes do
		local w, h = size.w, size.h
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
				table.insert(list, { x = x, y = y })
				rows = math.max(rows, y + h)
				from[w * 100 + h] = at
				break
			end
			at += 1
		end
	end
	return list, rows
end

type Packed = { offer: Traders.Offer, x: number, y: number, w: number, h: number }
type Shelf = {
	kinds: { string },
	across: number, -- cells next to each other
	levels: { { places: { Packed }, rows: number } },
}

-- What traders sell never changes, so each shelf is only filled once: the page
-- is laid out in every frame.
local filled: { [string]: Shelf } = {}

local function shelfOf(trader: string, filter: string?, across: number): Shelf
	local id = `{trader} {filter or ""} {across}`
	if filled[id] then
		return filled[id]
	end
	local kinds: { string } = {}
	local swaps = false
	local levels: { { Traders.Offer } } = {}
	for l = 1, #Traders.PLAYER do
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
	-- Gun parts from the front to the back, before everything else.
	local came = table.clone(kinds)
	table.sort(kinds, function(a: string, b: string): boolean
		local first, second = table.find(ORDER, a) or 99, table.find(ORDER, b) or 99
		if first == second then
			return (table.find(came, a) :: number) < (table.find(came, b) :: number)
		end
		return first < second
	end)
	-- Little things get bigger cells, or nobody would see what they are.
	local many, filledCells = 0, 0
	for _, offers in levels do
		for _, offer in offers do
			local size = (Items.get(offer.item) :: Types.Def).size
			many += 1
			filledCells += size.w * size.h
		end
	end
	if filledCells < many * LITTLE then
		across = across * CELL // BIGGER
	end
	local shelf: Shelf = { kinds = kinds, across = across, levels = {} }
	for l, offers in levels do
		local sizes: { Size } = {}
		for _, offer in offers do
			table.insert(sizes, (Items.get(offer.item) :: Types.Def).size)
		end
		local spots, rows = pack(sizes, across)
		local places: { Packed } = {}
		for i, spot in spots do
			table.insert(
				places,
				{ offer = offers[i], x = spot.x, y = spot.y, w = sizes[i].w, h = sizes[i].h }
			)
		end
		shelf.levels[l] = { places = places, rows = rows }
	end
	filled[id] = shelf
	return shelf
end

-- 1,234 in full, more as thousands or millions.
local function short(value: number): string
	if value < 10000 then
		return Sheet.number(math.floor(value))
	elseif value < 1e6 then
		return `{math.floor(value / 1000)}k`
	end
	return `{math.floor(value / 1e5) / 10}m`
end

function TraderLayout.solve(view: View): (Sheet.Sheet, Areas)
	local sheet: Sheet.Sheet = {}
	local s = math.min(view.width / 1920, view.height / 1080)
	local function px(value: number): number
		return math.floor(value * s + 0.5)
	end
	local function add(element: any)
		table.insert(sheet, element :: Sheet.Element)
	end
	-- What a wide screen has more of goes to their goods.
	local wider = Page.wider(view.width, view.height)
	local left = math.floor((view.width - (1920 + wider) * s) / 2)
	local across = ACROSS + wider // CELL
	local top, bottom = px(TOP), view.height - px(FOOT)
	local cell = px(CELL)
	local trader = Traders.get(view.trader) or Traders.list[1]
	local record = view.records[trader.id]
	local level = Deals.level(record, view.progress, trader.id)
	local selling = view.mode == "sell"
	local picked = if view.pick and not selling then Traders.offer(trader.id, view.pick) else nil

	-- The page is dark all over but for the hole the trader is seen through.
	local hole = { x = left + px(GOODS.x), y = top, w = px(PORTRAIT), h = px(PORTRAIT) }
	local beside, under = hole.x + hole.w, hole.y + hole.h
	Sheet.box(sheet, 0, 0, view.width, hole.y, Look.back)
	Sheet.box(sheet, 0, hole.y, hole.x, hole.h, Look.back)
	Sheet.box(sheet, beside, hole.y, view.width - beside, hole.h, Look.back)
	Sheet.box(sheet, 0, under, view.width, view.height - under, Look.back)
	add({ x = hole.x, y = hole.y, w = hole.w, h = hole.h, line = Look.line })

	local function tile(
		x: number,
		y: number,
		w: number,
		h: number,
		chosen: boolean,
		how: Look.Tile,
		action: Sheet.Action
	)
		Look.tile(sheet, x, y, w, h, s, how)
		add({
			x = x + 1,
			y = y + 1,
			w = w - 1,
			h = h - 1,
			over = Look.bone, -- only a veil, or it would hide the thing
			fade = 0.86,
			action = action,
		})
		if chosen then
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

	-- The empty cells of a list that starts at `y`, only those that can be seen.
	local function cells(window: List, y: number, across: number, rows: number, cell: number)
		local skip = math.max(0, (window.y - y) // cell)
		local count = math.min(rows - skip, window.h // cell + 2)
		if count > 0 and y + skip * cell < window.y + window.h then
			Look.grid(sheet, window.x, y + skip * cell, across, count, cell)
		end
	end

	-- Ends a list whose elements start with `first`: only what is in its window
	-- stays, and next to it is how far it is scrolled.
	local function close(window: List, first: number, content: number, at: number)
		Sheet.cut(sheet, first, window.y, window.y + window.h)
		window.most = math.max(0, content - window.h)
		Look.scroll(sheet, window.x + window.w + px(8), window.y, window.h, s, content, at)
	end

	-- A button for each kind of thing in a list.
	local function filters(x: number, y: number, kinds: { string }, chosen: string?, action: string)
		local buttons = { "" }
		table.move(kinds, 1, #kinds, 2, buttons)
		local step = math.min(cell, (across * cell + px(6)) // #buttons)
		for i, kind in buttons do
			local on = (chosen or "") == kind
			local picture = ICONS[kind]
			local at, size = x + (i - 1) * step, step - px(6)
			add({
				x = at,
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
				action = { name = action, arg = if kind == "" then nil else kind },
			})
			if picture then
				add({ x = at, y = y, w = size, h = px(ICON), picture = picture, pad = 0.16 })
			end
		end
	end

	-- Left: what they sell, level by level.
	local shelf = shelfOf(trader.id, view.filter, across)
	local goods: List = {
		x = hole.x,
		y = px(GOODS.y),
		w = across * cell,
		h = bottom - px(GOODS.y),
		most = 0,
	}
	-- Theirs may be bigger than yours.
	local shelfCell = if shelf.across == across then cell else goods.w // shelf.across
	local first = #sheet + 1
	local y = goods.y - view.scroll.goods
	for l, part in shelf.levels do
		if #part.places == 0 then
			continue
		end
		if y + px(HEAD) > goods.y and y < bottom then
			local what = if view.filter then `   {KINDS[view.filter]}` else ""
			Look.words(sheet, goods.x, y + px(3), goods.w, s, `Level {l}{what}`, {
				size = Look.small,
				bold = l <= level,
				colour = if l <= level then Look.text else Look.dim,
			})
			if l > level then
				Look.words(sheet, goods.x, y + px(3), goods.w, s, "Locked", {
					size = Look.small,
					colour = Look.dim,
					align = "right",
				})
			end
		end
		y += px(HEAD)
		cells(goods, y, shelf.across, part.rows, shelfCell)
		for _, place in part.places do
			local tileY, h = y + place.y * shelfCell, place.h * shelfCell
			if tileY + h <= goods.y or tileY >= bottom then
				continue
			end
			local offer = place.offer
			local def = Items.get(offer.item) :: Types.Def
			local out = Deals.left(record, offer, view.now) == 0
			local open = Deals.open(record, view.progress, offer)
			tile(goods.x + place.x * shelfCell, tileY, place.w * shelfCell, h, offer == picked, {
				picture = def.id,
				gun = Shown.new(def.id),
				sort = LootRoll.sort(def),
				name = def.short,
				note = if l <= level and not open
					then "Quest"
					elseif out then "Sold out"
					elseif offer.price then worthOn(offer.price, place.w * shelfCell // cell)
					else "Swap",
				fade = if open and not out then nil else AWAY,
			}, { name = "pick", arg = offer.id })
		end
		y += part.rows * shelfCell + px(14)
	end
	close(goods, first, y + view.scroll.goods - goods.y, view.scroll.goods)

	-- Over it: who they are, how well they know you and what they have.
	local x = beside + px(18)
	local w = goods.x + goods.w - x
	local _, wait = Traders.restock(trader.id, view.now)
	Look.words(sheet, x, top - px(5), w, s, trader.name, { size = 32, bold = true })
	Look.words(sheet, x, top + px(31), w, s, trader.role, { size = Look.small, colour = Look.dim })
	Look.words(sheet, x, top + px(62), w, s, `Level {level}`, { bold = true })
	Look.words(sheet, x, top + px(65), w, s, `New goods in {Page.time(wait)}`, {
		size = Look.small,
		colour = Look.dim,
		align = "right",
	})
	-- The next level takes all three: what is reached is green.
	local marks = trader.traded[level + 1]
	if marks then
		local bars = {
			{
				name = "Your level",
				have = if view.progress then Quests.level(view.progress) else 1,
				need = Traders.PLAYER[level + 1],
			},
			{
				name = "Trust",
				have = math.floor(if record then record.rep else 0),
				need = Traders.TRUST[level + 1],
			},
			{ name = "Traded", have = if record then record.traded or 0 else 0, need = marks },
		}
		local gap = px(16)
		local wide = (w + gap) // #bars - gap
		for i, bar in bars do
			local at = x + (i - 1) * (wide + gap)
			local met = bar.have >= bar.need
			local have, need = short(bar.have), short(bar.need)
			if string.sub(have, -1) == "k" and string.sub(need, -1) == "k" then
				have = string.sub(have, 1, -2)
			end
			local value = if met then "Done" else `{have} / {need}`
			-- Too much to stand beside its name.
			if Look.width(value, Look.body, s) + Look.width(bar.name, Look.small, s) > wide then
				value = `{math.floor(bar.have / bar.need * 100)} %`
			end
			Look.meter(
				sheet,
				at,
				top + px(98),
				wide,
				s,
				bar.name,
				value,
				bar.have / bar.need,
				if met then Look.good else Look.bone
			)
		end
	else
		Look.words(sheet, x, top + px(100), w, s, "They trust you with everything they have", {
			size = Look.small,
			colour = Look.dim,
		})
	end
	filters(goods.x, goods.y - px(ICON + 10), shelf.kinds, view.filter, "filter")

	-- Right: your stash, as the inventory page lays it out.
	local stash: List = {
		x = left + px(STASH.x + wider),
		y = px(STASH.y),
		w = STASHED * cell,
		h = bottom - px(STASH.y),
		most = 0,
	}
	local layout = InventoryLayout.solve({
		width = view.width,
		height = view.height,
		scale = s,
		person = view.stash, -- nobody is looked at
		others = { view.stash },
		alone = stash,
		scroll = { other = view.scroll.stash } :: any,
	})
	local given: { Item } = {}
	first = #sheet + 1
	for _, zone in layout.zones do
		cells(stash, zone.y, zone.cols, zone.rows, cell)
	end
	for _, thing in layout.tiles do
		local item = thing.item
		local chosen = selling and table.find(view.given, item.uid) ~= nil
		if chosen then
			table.insert(given, item)
		end
		if thing.y + thing.h <= stash.y or thing.y >= bottom then
			continue
		end
		local worth = if selling then Traders.worth(trader, item) else nil
		local wanted = not selling or worth or trader.repairs and Traders.repair(item)
		tile(thing.x, thing.y, thing.w, thing.h, chosen, {
			picture = item.id,
			gun = Shown.of(item),
			sort = thing.sort,
			name = thing.name,
			-- When you sell it is what a thing brings, not how many there are.
			note = if worth
				then worthOn(Traders.pays(TraderLayout.paid(trader, item), worth), thing.w // cell)
				elseif selling then nil
				else thing.note,
			turned = thing.turned,
			found = thing.found,
			fade = if wanted then nil else AWAY,
		}, { name = "give", arg = item.uid })
	end
	close(stash, first, layout.content.other, view.scroll.stash)
	Look.heading(sheet, stash.x, top - px(2), stash.w, s, "Stash", InventoryLayout.used(view.stash))

	-- The middle: the deal.
	local dealX = goods.x + goods.w + px(DEAL.x - GOODS.x - ACROSS * CELL)
	local dealW = stash.x - px(STASH.x - DEAL.x - DEAL.w) - dealX
	local dealY = Page.tabs(sheet, dealX, top, dealW, s, {
		{ text = "Buy", action = { name = "mode", arg = "buy" } },
		{ text = "Sell", action = { name = "mode", arg = "sell" } },
	}, if selling then 2 else 1) + px(10)
	Look.surface(sheet, dealX, dealY, dealW, bottom - dealY)
	local pad = (dealW - GIVEN * cell) // 2
	x, w = dealX + pad, dealW - pad * 2
	local buttonY = bottom - pad - px(BUTTON)
	local noteY = buttonY - px(36)
	local window: List = { x = x, y = dealY + px(56), w = w, h = 0, most = 0 }

	-- The one big button, and over it why it can't be pressed.
	local function finish(action: Sheet.Action?, problem: string?)
		Look.button(sheet, x, buttonY, w, px(BUTTON), s, {
			text = "Deal",
			size = 38,
			middle = true,
			main = true,
			action = action,
		})
		local words = view.notice or problem
		if words then
			Look.words(sheet, x, noteY, w, s, words, {
				size = Look.small,
				colour = Look.bad,
				align = "middle",
			})
		end
	end

	-- One thing that is paid: its picture, what it is, and a word at the right.
	local function part(at: number, id: string, name: string, note: string?, colour: Style.Colour?)
		local size = px(PART - 8)
		local def = Items.get(id) :: Types.Def
		Look.tile(sheet, x, at, size, size, s, { picture = id, sort = LootRoll.sort(def), name = "" })
		local noteW = if note then Look.width(note, Look.small, s) + px(18) else 0
		local start = size + px(14)
		local room = w - start - noteW
		local letters = math.min(28, 28 * room / math.max(1, Look.width(name, 28, s)))
		Page.word(sheet, x + start, at, room, size, s, name, { size = letters, bold = true })
		if note then
			Page.word(sheet, x, at, w, size, s, note, {
				size = Look.small,
				colour = colour,
				align = "right",
			})
		end
	end

	local function money(currency: string, total: number): string
		return TraderLayout.amount(total, if currency == "crowns" then "crowns" else "marks")
	end

	if picked then
		local offer = picked :: Traders.Offer
		local def = Items.get(offer.item) :: Types.Def
		local total = offer.count * view.count
		local stock = Deals.left(record, offer, view.now)
		local _, more = TraderLayout.steps(offer)

		-- From the button up: how many, and what that takes.
		local countH = px(58)
		local countY = noteY - px(8) - countH
		local function step(at: number, text: string, to: number)
			Look.button(sheet, at, countY, countH, countH, s, {
				text = text,
				size = 36,
				middle = true,
				action = if to >= 1 and to <= stock then { name = "count", arg = to } else nil,
			})
		end
		local amountW = px(120)
		local plus = x + w - countH
		Page.word(sheet, x, countY, w, countH, s, "How many")
		Page.word(
			sheet,
			x,
			countY,
			plus - amountW - countH - px(18) - x,
			countH,
			s,
			if stock > 0 then `{Sheet.number(stock)} left` else "Sold out",
			{ size = Look.small, colour = Look.dim, align = "right" }
		)
		step(plus - amountW - countH, "-", view.count - more)
		Page.word(sheet, plus - amountW, countY, amountW, countH, s, Sheet.number(view.count), {
			size = 30,
			bold = true,
			align = "middle",
		})
		step(plus, "+", view.count + more)

		local wants = offer.wants or {}
		local paid = countY - px(14) - math.max(1, #wants) * px(PART)
		if offer.price then
			local price, have = offer.price * view.count, Deals.has(view.stash, offer.currency)
			part(
				paid,
				offer.currency,
				money(offer.currency, price),
				`You have {Sheet.number(have)}`,
				if have >= price then Look.good else Look.bad
			)
		end
		for i, want in wants do
			local thing = Items.get(want.id) :: Types.Def
			local have, need = Deals.has(view.stash, want.id), want.count * view.count
			part(
				paid + (i - 1) * px(PART),
				want.id,
				`{need} x {thing.name}`,
				`You have {have}`,
				if have >= need then Look.good else Look.bad
			)
		end
		local payY = paid - px(42)
		add({ x = x, y = payY - px(10), w = w, h = 1, fill = Look.line })
		Look.words(sheet, x, payY, w, s, if offer.wants then "They want" else "You pay", {
			colour = Look.dim,
		})

		-- From the top down: what you get for it, and what there is to know about it.
		type Line = { name: string?, text: string }
		local lines: { Line } = {}
		local nameW = px(170)
		local facts = Facts(def)
		table.insert(facts, { name = "Weight", value = string.format("%.2f kg", def.weight) })
		for _, fact in facts do
			for i, text in Look.lines(fact.value, w - nameW, Look.small, s) do
				table.insert(lines, { name = if i == 1 then fact.name else nil, text = text })
			end
		end
		local lineH = px(28)
		local room = payY - px(24) - dealY - pad - px(60) -- for the picture and the facts
		local pictureH = math.clamp(room - #lines * lineH, px(190), px(330))
		local at = dealY + pad
		Look.tile(sheet, x, at, w, pictureH, s, {
			picture = def.id,
			gun = Shown.new(def.id),
			sort = LootRoll.sort(def),
			name = "",
		})
		at += pictureH + px(12)
		local name = if total > 1 then `{Sheet.number(total)} x {def.name}` else def.name
		local letters = math.min(34, 34 * w / math.max(1, Look.width(name, 34, s)))
		at = Look.words(sheet, x, at, w, s, name, { size = letters, bold = true }) + px(4)
		for _, line in lines do
			if at + lineH > payY - px(10) then
				break
			end
			if line.name then
				Look.words(sheet, x, at, nameW, s, line.name, { size = Look.small, colour = Look.dim })
			end
			Look.words(sheet, x + nameW, at, w - nameW, s, line.text, { size = Look.small })
			at += lineH
		end

		local waits = Deals.waits(view.progress, offer)
		local quest = if waits then Quests.get(waits) else nil
		local problem = Deals.check(view.stash, record, view.progress, offer, view.count, view.now)
		finish(
			if problem then nil else { name = "buy", arg = nil },
			if problem == "level"
				then `You need level {offer.level} with this trader`
				elseif problem == "quest" and quest then `Finish the quest "{quest.name}" first`
				elseif problem then TraderLayout.why(problem)
				else nil
		)
	elseif selling then
		-- What you give, on cells of its own.
		local paid = noteY - px(PART)
		local repair = if trader.repairs then (Deals.repairs(trader, given, view.repairs)) else nil
		local repairH = if repair then px(58) else 0
		local payY = paid - repairH - px(if repair then 58 else 42)
		window.h = (payY - px(20) - window.y) // cell * cell + 1 -- with the last line
		local sizes: { Size } = {}
		for _, item in given do
			local w, h = Inventory.size(item, false)
			table.insert(sizes, { w = w, h = h })
		end
		local spots, rows = pack(sizes, GIVEN)
		first = #sheet + 1
		local start = window.y - view.scroll.given
		cells(window, start, GIVEN, math.max(rows, window.h // cell), cell)
		for i, item in given do
			local def = Items.get(item.id) :: Types.Def
			local worth = Traders.worth(trader, item)
			tile(
				x + spots[i].x * cell,
				start + spots[i].y * cell,
				sizes[i].w * cell,
				sizes[i].h * cell,
				false,
				{
					picture = def.id,
					gun = Shown.of(item),
					sort = LootRoll.sort(def),
					name = def.short,
					note = if worth
						then worthOn(Traders.pays(TraderLayout.paid(trader, item), worth), sizes[i].w)
						else "Repair",
				},
				{ name = "give", arg = item.uid }
			)
		end
		close(window, first, rows * cell, view.scroll.given)
		Look.heading(
			sheet,
			x,
			dealY + px(12),
			w,
			s,
			if #given == 0
				then "You sell"
				elseif #given == 1 then "You sell 1 thing"
				else `You sell {#given} things`,
			if #given > 0 then "Click one to take it back" else nil
		)
		if #given == 0 then
			local middle = window.y + window.h // 2 - px(34)
			for i, words in
				{
					if trader.repairs
						then "Click things in your stash to sell or repair them"
						else "Click things in your stash to sell them",
					"What is faded they don't take",
				}
			do
				middle = Look.words(sheet, x, middle, w, s, words, {
					size = if i == 1 then Look.body else Look.small,
					colour = if i == 1 then Look.text else Look.dim,
					align = "middle",
				}) + px(4)
			end
		end

		local quote, problem: string? = nil, nil
		if #given > 0 then
			quote, problem = Deals.quote(trader, given)
		end
		add({ x = x, y = payY - px(10), w = w, h = 1, fill = Look.line })
		if repair then
			Look.button(sheet, x, payY, w, repairH, s, {
				text = "Repair",
				note = TraderLayout.amount(repair, "marks"),
				noteSize = Look.body,
				noteColour = Look.text,
				action = if Deals.has(view.stash, "marks") >= repair
					then { name = "repair", arg = nil }
					else nil,
			})
			payY += repairH + px(16)
		end
		Look.words(sheet, x, payY, w, s, "You get", { colour = Look.dim })
		local currency = if quote then quote.currency else trader.currency
		part(paid, currency, money(currency, if quote then quote.total else 0))
		finish(
			if quote then { name = "sell", arg = nil } else nil,
			if problem and repair
				then "They repair it, but don't buy it all"
				elseif problem then TraderLayout.why(problem)
				else nil
		)
	else
		local at = (dealY + noteY) // 2 - px(60)
		for _, line in Look.lines(`"{trader.line}"`, w - px(40), 28, s) do
			at = Look.words(sheet, x, at, w, s, line, { size = 28, align = "middle" })
		end
		for _, words in { "Click something they have to buy it", `Takes and pays {MONEY[trader.currency]}` } do
			at = Look.words(sheet, x, at + px(10), w, s, words, {
				size = Look.small,
				colour = Look.dim,
				align = "middle",
			})
		end
		finish(nil, nil)
	end

	Look.top(
		sheet,
		view.width,
		s,
		"Traders",
		`{TraderLayout.amount(Deals.has(view.stash, "crowns"), "crowns")}   ·   {TraderLayout.amount(
			Deals.has(view.stash, "marks"),
			"marks"
		)}`,
		left + px(GOODS.x)
	)
	-- All traders, on the strip.
	for i, other in Traders.list do
		local theirs = view.records[other.id]
		local on = other.id == trader.id
		local tab = { x = left + px(TABS.x + (i - 1) * TABS.w), y = px(8), w = px(TABS.w - 6), h = px(44) }
		add({
			x = tab.x,
			y = tab.y,
			w = tab.w,
			h = tab.h,
			fill = if on then Look.bone else Look.cell,
			over = if on then nil else Look.line,
			action = if on then nil else { name = "trader", arg = other.id },
		})
		local colour = if on then Look.ink else Look.text
		local x, w = tab.x + px(14), tab.w - px(28)
		Page.word(sheet, x, tab.y, w, tab.h, s, other.name, { bold = true, colour = colour })
		Page.word(sheet, x, tab.y, w, tab.h, s, `Level {Deals.level(theirs, view.progress, other.id)}`, {
			size = Look.small,
			colour = if on then Look.ink else Look.dim,
			align = "right",
		})
	end
	Look.nav(sheet, view.width, view.height, s, "traders", view.notes)
	return sheet,
		{ lists = { goods = goods, given = window, stash = stash } :: { [Name]: List }, portrait = hole }
end

return TraderLayout
