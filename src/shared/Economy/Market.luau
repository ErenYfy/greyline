--!strict
-- The rules of the player market. Offers lie on shelves, one shelf for each
-- sort of thing, shared by all servers. The seller's own save keeps a copy of
-- every offer, so nothing gets lost with a shelf:
-- * buying marks the offer as sold,
-- * closing takes an unsold offer off, or says that it was sold.
-- Both happen on the shelf in one step, so an offer has only one end. A sold one
-- stays there until the buyer has the thing and the seller the money, both in
-- their saves: whatever breaks in between, the shelf still knows.
local Inventory = require("../Inventory")
local Items = require("../Items")
local LootRoll = require("../Inventory/LootRoll")

type Item = Items.Item

export type Offer = {
	id: string,
	seller: number, -- user id
	name: string, -- of the seller
	price: number, -- for all of it
	till: number, -- Unix time
	item: Item?, -- gone once the buyer has it
	buyer: number?,
	deal: string?, -- the purchase it went to
	never: { string }?, -- purchases that were given up, should they still arrive
	paid: boolean?, -- the seller has the money
}
export type Shelf = { Offer }

-- What the seller's save keeps.
export type Mine = {
	id: string,
	shelf: string,
	price: number,
	till: number,
	item: Item,
	fee: number?, -- what putting it up cost; offers from before this was kept don't say
}

-- A purchase whose end the buyer's save doesn't know yet. The Marks are paid.
export type Deal = { id: string, shelf: string, offer: string, price: number }

-- The end of an offer that is in somebody's save, but not on the shelf yet.
export type End = { shelf: string, offer: string, bought: boolean }

-- What the page shows of an offer.
export type Row = { id: string, seller: number, name: string, price: number, item: Item, till: number }

-- In which order: by price, by the price against what it costs new, or by the time left.
export type Sort = "price" | "worth" | "till"
export type How = {
	sort: Sort?, -- price
	down: boolean?, -- the most first
	most: number?, -- nothing dearer than this
	people: boolean?, -- without the traders
}

-- One page of a shelf. `kinds` says how many offers there are of every kind of
-- thing on the shelf, whatever is shown of it.
export type Found = {
	rows: { Row },
	page: number,
	pages: number,
	count: number, -- on all pages
	kinds: { [string]: number },
}

local Market = {}

Market.LEVEL = 10 -- player level that opens the market
Market.LASTS = 48 * 3600
Market.ROWS = 12 -- on one page
Market.MOST = 10_000_000 -- Marks for one offer
local SHELF_ROOM = 1500 -- offers; keeps a shelf well under the store's limit
local SOLD_ROOM = 5000 -- with the sold ones, which are small
local SOLD_LASTS = 60 * 86400 -- seconds a seller has to come and get the money

-- How many offers a player can have up, from which level on.
Market.PLACES = { { level = 40, places = 8 }, { level = 20, places = 5 }, { level = 0, places = 3 } }

Market.SHELVES = {
	{ id = "gun", name = "Guns" },
	{ id = "part", name = "Gun parts" },
	{ id = "magazine", name = "Magazines" },
	{ id = "ammo", name = "Ammo" },
	{ id = "armor", name = "Armor" },
	{ id = "worn", name = "Clothing" },
	{ id = "bag", name = "Rigs and bags" },
	{ id = "medical", name = "Medicine" },
	{ id = "food", name = "Food" },
	{ id = "other", name = "Other" },
}

function Market.places(level: number): number
	for _, step in Market.PLACES do
		if level >= step.level then
			return step.places
		end
	end
	return 0
end

-- The shelf an item belongs on, or nil when nobody may sell it.
function Market.shelf(id: string): string?
	local def = Items.get(id)
	if def == nil or def.price <= 0 then
		return nil
	end
	local sort: string = LootRoll.sort(def)
	for _, shelf in Market.SHELVES do
		if shelf.id == sort then
			return sort
		end
	end
	return nil -- money
end

-- What a thing costs new, with everything on and in it.
function Market.value(item: Item): number
	local total = 0
	Inventory.walk(item, function(inner)
		local def = Items.get(inner.id)
		total += if def then def.price * Inventory.count(inner) else 0
		return false
	end)
	return math.max(1, total)
end

-- Paid when the offer goes up: a twentieth of the price, and a fifth of what
-- is asked above the thing's value. `share` is what the hideout leaves of it.
function Market.fee(price: number, value: number, share: number?): number
	return math.max(10, math.ceil((price * 0.05 + math.max(0, price - value) * 0.2) * (share or 1)))
end

function Market.isPrice(price: number): boolean
	return price == price and price >= 1 and price <= Market.MOST and price % 1 == 0
end

-- Why this can't be sold, or nil.
function Market.refuses(item: Item): string?
	if Market.shelf(item.id) == nil then
		return "Nobody buys this"
	end
	for _, grid in item.grids or {} do
		if #grid > 0 then
			return "Empty it first"
		end
	end
	local all = true
	Inventory.walk(item, function(inner)
		all = all and inner.found == true
		return false
	end)
	return if all then nil else "Only things found in a raid can be sold"
end

-- Everything in the stash that can be sold.
function Market.sellable(stash: Item): { Item }
	local list: { Item } = {}
	local parts: { [string]: boolean } = {} -- these are sold with what they're on
	Inventory.walk(stash, function(item)
		if parts[item.uid] == nil and Market.refuses(item) == nil then
			table.insert(list, item)
			Inventory.walk(item, function(part)
				parts[part.uid] = true
				return false
			end)
		end
		return false
	end)
	table.sort(list, function(a: Item, b: Item)
		local one, two = Market.value(a), Market.value(b)
		return if one == two then a.uid < b.uid else one > two
	end)
	return list
end

-- Sold offers stay until both have what is theirs.
function Market.tidy(shelf: Shelf, now: number)
	for i = #shelf, 1, -1 do
		local offer = shelf[i]
		local lasts = if offer.buyer then SOLD_LASTS else 0
		if now >= offer.till + lasts then
			table.remove(shelf, i)
		end
	end
end

local function find(shelf: Shelf, id: string): number?
	for i, offer in shelf do
		if offer.id == id then
			return i
		end
	end
	return nil
end

function Market.put(shelf: Shelf, offer: Offer, now: number): boolean
	Market.tidy(shelf, now)
	local open = 0
	for _, other in shelf do
		open += if other.item and other.buyer == nil then 1 else 0
	end
	if open >= SHELF_ROOM or #shelf >= SOLD_ROOM or find(shelf, offer.id) then
		return false
	end
	table.insert(shelf, offer)
	return true
end

-- For the purchase `deal`. Returns the thing, or nil when it isn't there for
-- this price any more. Asked again for the same purchase it says the same.
function Market.buy(
	shelf: Shelf,
	id: string,
	buyer: number,
	price: number,
	now: number,
	deal: string
): (Item?, number?)
	local at = find(shelf, id)
	local offer = if at then shelf[at] else nil
	if offer == nil or offer.item == nil or offer.seller == buyer or Items.get(offer.item.id) == nil then
		return nil, nil
	elseif offer.buyer then
		return if offer.deal == deal then offer.item else nil, offer.seller
	elseif offer.price ~= price or now >= offer.till or table.find(offer.never or {}, deal) then
		return nil, nil
	end
	offer.buyer, offer.deal, offer.never = buyer, deal, nil
	return offer.item, offer.seller
end

-- The end of a purchase nobody heard of again: the thing if it went through.
-- If not, it never will.
function Market.settle(shelf: Shelf, id: string, deal: string): (Item?, number?)
	local at = find(shelf, id)
	local offer = if at then shelf[at] else nil
	if offer and offer.deal == deal then
		return offer.item, offer.seller
	elseif offer and offer.buyer == nil then
		local never = offer.never or {}
		if not table.find(never, deal) then
			table.insert(never, deal)
		end
		offer.never = never
	end
	return nil, nil
end

-- Ends the seller's offer. True when it was sold. One that never got to the shelf
-- leaves a note, so that it can't get there later.
function Market.close(shelf: Shelf, own: Mine, seller: number): boolean
	local at = find(shelf, own.id)
	local offer = if at then shelf[at] else nil
	if offer and offer.buyer then
		return true
	elseif at and offer and offer.item then
		table.remove(shelf, at)
	elseif offer == nil then
		table.insert(shelf, { id = own.id, seller = seller, name = "", price = own.price, till = own.till })
	end
	return false
end

-- The buyer has the thing, or the seller the money. The last one clears it away.
function Market.finish(shelf: Shelf, id: string, bought: boolean)
	local at = find(shelf, id)
	local offer = if at then shelf[at] else nil
	if at == nil or offer == nil or offer.buyer == nil then
		return
	elseif bought then
		offer.item = nil
	else
		offer.paid = true
	end
	if offer.item == nil and offer.paid then
		table.remove(shelf, at)
	end
end

function Market.isSort(sort: unknown): boolean
	return sort == "price" or sort == "worth" or sort == "till"
end

-- An offer that can be bought now.
local function isOpen(offer: Offer, now: number): boolean
	return offer.item ~= nil and Items.get(offer.item.id) ~= nil and offer.buyer == nil and now < offer.till
end

function Market.count(shelf: Shelf, now: number): number
	local count = 0
	for _, offer in shelf do
		count += if isOpen(offer, now) then 1 else 0
	end
	return count
end

-- One page of what is for sale. `only` is an item id.
function Market.page(shelf: Shelf, only: string?, page: number, now: number, how: How?): Found
	local order: How = how or {}
	local most = order.most or math.huge
	local rows: { Row } = {}
	local kinds: { [string]: number } = {}
	for _, offer in shelf do
		local item = offer.item
		if item and isOpen(offer, now) then
			kinds[item.id] = (kinds[item.id] or 0) + 1
			if (only == nil or item.id == only) and offer.price <= most then
				table.insert(rows, {
					id = offer.id,
					seller = offer.seller,
					name = offer.name,
					price = offer.price,
					item = item,
					till = offer.till,
				})
			end
		end
	end
	local by: { [string]: number } = {}
	for _, row in rows do
		by[row.id] = if order.sort == "worth"
			then row.price / Market.value(row.item)
			elseif order.sort == "till" then row.till
			else row.price
	end
	table.sort(rows, function(a: Row, b: Row)
		local one, two = by[a.id], by[b.id]
		if one ~= two then
			return if order.down then one > two else one < two
		elseif a.price ~= b.price then
			return a.price < b.price
		end
		return a.id < b.id
	end)
	local pages = math.max(1, math.ceil(#rows / Market.ROWS))
	page = math.clamp(page, 1, pages)
	local from = (page - 1) * Market.ROWS
	return {
		rows = table.move(rows, from + 1, math.min(#rows, from + Market.ROWS), 1, {}),
		page = page,
		pages = pages,
		count = #rows,
		kinds = kinds,
	}
end

-- A price that is nice to read, a bit up or down from this one.
function Market.nudge(price: number, by: number): number
	local new = price * (1 + by)
	local step = 10 ^ math.max(0, math.floor(math.log10(math.max(1, new))) - 1)
	new = if by > 0 then math.ceil(new / step) * step else math.floor(new / step) * step
	return math.clamp(math.floor(new + 0.5), 1, Market.MOST)
end

return Market
