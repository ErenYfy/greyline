--!strict
-- What the traders sell for Marks stands on the market too, beside what players
-- offer, so it is never empty. Only what they would sell this player now, a stack
-- at a time. Bought there it is the same deal as at their table (Traders/Deals).
local Deals = require("../Traders/Deals")
local Items = require("../Items")
local Market = require("./Market")
local Traders = require("../Traders")

local TraderShelf = {}

TraderShelf.SELLER = 0 -- nobody has this user id
local MARK = "trader/"

local shown: { [string]: Items.Item } = {} -- one of each stands for all, by how many
local function sample(id: string, count: number): Items.Item
	local key = `{id} {count}`
	local item = shown[key]
	if item == nil then
		local made = 0
		item = Traders.make(id, function()
			made += 1
			return `{MARK}{id}/{made}`
		end)
		item.count = if (Items.get(id) :: any).stack > 1 then count else nil
		shown[key] = item
	end
	return item
end

local function each(
	account: Deals.Account,
	now: number,
	visit: (shelf: string, offer: Traders.Offer, left: number) -> ()
)
	for _, trader in Traders.list do
		local record = account.traders[trader.id]
		for _, offer in Traders.offers(trader.id) do
			local shelf = if offer.price and offer.currency == "marks" then Market.shelf(offer.item) else nil
			if shelf and Deals.open(record, account.progress, offer) then
				local left = Deals.left(record, offer, now)
				if left > 0 then
					visit(shelf, offer, left)
				end
			end
		end
	end
end

function TraderShelf.offers(shelfId: string, account: Deals.Account, now: number): Market.Shelf
	local list: Market.Shelf = {}
	each(account, now, function(shelf, offer, left)
		if shelf == shelfId then
			local count = math.min(left, (Items.get(offer.item) :: any).stack)
			local _, wait = Traders.restock(offer.trader, now)
			table.insert(list, {
				id = `{MARK}{offer.trader}/{offer.id}`,
				seller = TraderShelf.SELLER,
				name = (Traders.get(offer.trader) :: Traders.Trader).name,
				price = offer.price :: number * count,
				till = now + math.max(1, wait),
				item = sample(offer.item, count),
			})
		end
	end)
	return list
end

-- How many there are on every shelf.
function TraderShelf.counts(account: Deals.Account, now: number): { [string]: number }
	local counts: { [string]: number } = {}
	each(account, now, function(shelf)
		counts[shelf] = (counts[shelf] or 0) + 1
	end)
	return counts
end

-- The trader and their offer behind an id from `offers`, or nil for a player's.
function TraderShelf.read(id: string): (string?, string?)
	local trader, offer = string.match(id, `^{MARK}([^/]+)/(.+)$`)
	return trader, offer
end

return TraderShelf
