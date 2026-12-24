--!strict
-- The rules of the player market. Offers lie on shelves, one shelf for each
-- sort of thing, shared by all servers. The seller's own save keeps a copy of
-- every offer, so nothing gets lost with a shelf:
-- * buying marks the offer as sold and hands out the thing,
-- * closing takes an unsold offer off, or says that it was sold.
-- Both happen on the shelf in one step, so an offer has only one end.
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
	item: Item?, -- gone once it's sold
	buyer: number?,
}
export type Shelf = { Offer }

-- What the seller's save keeps.
export type Mine = { id: string, shelf: string, price: number, till: number, item: Item }

-- What the page shows of an offer.
export type Row = { id: string, seller: number, name: string, price: number, item: Item }

local Market = {}

Market.LEVEL = 10 -- player level that opens the market
Market.LASTS = 48 * 3600
Market.ROWS = 9 -- on one page
Market.MOST = 10_000_000 -- Marks for one offer
local SHELF_ROOM = 1500 -- offers; keeps a shelf well under the store's limit

local PLACES = { { level = 40, places = 8 }, { level = 20, places = 5 }, { level = 0, places = 3 } }

Market.SHELVES = {
	{ id = "gun", name = "Guns" },
	{ id = "magazine", name = "Magazines" },
	{ id = "ammo", name = "Ammo" },
	{ id = "armor", name = "Armor" },
	{ id = "worn", name = "Clothing" },
	{ id = "bag", name = "Rigs and bags" },
	{ id = "medical", name = "Medical" },
	{ id = "food", name = "Food" },
	{ id = "other", name = "Other" },
}

function Market.places(level: number): number
	for _, step in PLACES do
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

-- Sold offers stay until the seller has the money.
function Market.tidy(shelf: Shelf, now: number)
	for i = #shelf, 1, -1 do
		if shelf[i].buyer == nil and now >= shelf[i].till then
			table.remove(shelf, i)
		end
	end
end

function Market.put(shelf: Shelf, offer: Offer, now: number): boolean
	Market.tidy(shelf, now)
	if #shelf >= SHELF_ROOM then
		return false
	end
	table.insert(shelf, offer)
	return true
end

local function find(shelf: Shelf, id: string): number?
	for i, offer in shelf do
		if offer.id == id then
			return i
		end
	end
	return nil
end

-- Returns the thing, or nil when it isn't there for this price any more.
function Market.buy(shelf: Shelf, id: string, buyer: number, price: number, now: number): (Item?, number?)
	local at = find(shelf, id)
	local offer = if at then shelf[at] else nil
	if offer == nil or offer.buyer or offer.seller == buyer then
		return nil, nil
	elseif offer.price ~= price or now >= offer.till then
		return nil, nil
	end
	local item = offer.item
	offer.item, offer.buyer = nil, buyer
	return item, offer.seller
end

-- Ends an offer. True when it was sold; that note stays until `forget`.
function Market.close(shelf: Shelf, id: string): boolean
	local at = find(shelf, id)
	if at and shelf[at].buyer == nil then
		table.remove(shelf, at)
		return false
	end
	return at ~= nil
end

function Market.forget(shelf: Shelf, id: string)
	local at = find(shelf, id)
	if at and shelf[at].buyer then
		table.remove(shelf, at)
	end
end

-- One page of what is for sale, cheapest first for each kind of thing. `only`
-- is an item id. Returns the rows, the page they are from and how many there are.
function Market.page(shelf: Shelf, only: string?, page: number, now: number): ({ Row }, number, number)
	local rows: { Row } = {}
	for _, offer in shelf do
		local item = offer.item
		if item and now < offer.till and (only == nil or item.id == only) then
			table.insert(
				rows,
				{ id = offer.id, seller = offer.seller, name = offer.name, price = offer.price, item = item }
			)
		end
	end
	local function each(row: Row): number
		return row.price / Inventory.count(row.item)
	end
	table.sort(rows, function(a: Row, b: Row)
		if a.item.id ~= b.item.id then
			return a.item.id < b.item.id
		elseif each(a) ~= each(b) then
			return each(a) < each(b)
		end
		return a.id < b.id
	end)
	local pages = math.max(1, math.ceil(#rows / Market.ROWS))
	page = math.clamp(page, 1, pages)
	local from = (page - 1) * Market.ROWS
	return table.move(rows, from + 1, math.min(#rows, from + Market.ROWS), 1, {}), page, pages
end

-- A price that is nice to read, a bit up or down from this one.
function Market.nudge(price: number, by: number): number
	local new = price * (1 + by)
	local step = 10 ^ math.max(0, math.floor(math.log10(math.max(1, new))) - 1)
	new = if by > 0 then math.ceil(new / step) * step else math.floor(new / step) * step
	return math.clamp(math.floor(new + 0.5), 1, Market.MOST)
end

return Market
