--!strict
-- Buying, swapping and selling, worked out on a copy of the stash. The stash
-- itself changes in one step at the end, so a deal happens whole or not at all.
--
-- Money is a thing like any other: stacks of Marks and Crowns in the stash.
local Inventory = require("../Inventory")
local Items = require("../Items")
local Quests = require("../Progress/Quests")
local Traders = require("../Traders")
local Types = require("../Items/Types")

type Item = Types.Item

-- What one trader remembers about one player. Saved.
export type Record = {
	rep: number, -- trust, from quests
	traded: number?, -- Marks that went over the table, both ways
	restock: number, -- the restock that `bought` belongs to
	bought: { [string]: number }, -- offer id, times
}

export type Account = {
	stash: Item,
	person: Item?, -- what they carry can be sold and repaired too
	traders: { [string]: Record },
	progress: Quests.Progress,
	repairs: Traders.Share?, -- cheaper with a good hideout
}

export type Problem =
	Traders.No
	| "gone"
	| "count"
	| "level"
	| "quest"
	| "stock"
	| "money"
	| "things" -- a swap: you don't have what they want
	| "space"
	| "whole" -- nothing to repair
	| "mixed" -- Crowns together with something else

local Deals = {}

Deals.MOST_SOLD = 60 -- things in one go

function Deals.record(account: Account, trader: string, now: number): Record
	local record = account.traders[trader]
	if record == nil then
		local first: Record = { rep = 0, traded = 0, restock = 0, bought = {} }
		record = first
		account.traders[trader] = first
	end
	local restock = Traders.restock(trader, now)
	if record.restock ~= restock then
		record.restock = restock
		record.bought = {}
	end
	return record
end

-- How well this trader knows them, 1 to 4.
function Deals.level(record: Record?, progress: Quests.Progress?, trader: string): number
	return Traders.level(
		trader,
		if progress then Quests.level(progress) else 1,
		if record then record.rep else 0,
		if record then record.traded or 0 else 0
	)
end

-- How often it can still be bought. Doesn't change anything, so a screen can ask.
function Deals.left(record: Record?, offer: Traders.Offer, now: number): number
	if record == nil or record.restock ~= Traders.restock(offer.trader, now) then
		return offer.most
	end
	return math.max(0, offer.most - (record.bought[offer.id] or 0))
end

-- Whether it can be handed over in a swap: whole, empty and really yours.
local function swappable(item: Item): boolean
	if
		item.issued
		or item.locked
		or Traders.condition(item) < 1
		or #(item.rounds or {}) > 0
		or next(item.parts or {})
	then
		return false
	end
	for _, grid in item.grids or {} do
		if #grid > 0 then
			return false
		end
	end
	return true
end

-- The ones worth least come first: tags of high soldiers are worth more.
local function stacks(stash: Item, id: string): { Item }
	local list: { Item } = {}
	Inventory.walk(stash, function(item)
		if item.id == id and swappable(item) then
			table.insert(list, item)
		end
		return false
	end)
	local def = Items.get(id)
	if def and def.trophy then
		table.sort(list, function(a, b)
			return Traders.value(a) < Traders.value(b)
		end)
	end
	return list
end

function Deals.has(stash: Item, id: string): number
	local total = 0
	for _, item in stacks(stash, id) do
		total += Inventory.count(item)
	end
	return total
end

local function take(stash: Item, id: string, count: number): boolean
	local left = count
	for _, item in stacks(stash, id) do
		if left <= 0 then
			break
		end
		local all = Inventory.count(item)
		if all <= left then
			Inventory.remove(stash, item.uid)
		else
			item.count = all - left
		end
		left -= math.min(all, left)
	end
	return left <= 0
end

-- False when it doesn't fit.
local function give(stash: Item, id: string, count: number, newUid: Inventory.NewUid): boolean
	local def = assert(Items.get(id))
	local left = count
	while left > 0 do
		local item = Traders.make(id, newUid)
		local amount = math.min(left, def.stack)
		if def.stack > 1 then
			item.count = amount
		end
		if Inventory.add(stash, item) then
			return false
		end
		left -= amount
	end
	return true
end

-- Takes money (or anything else) for something that isn't a trader's offer.
-- False, with nothing changed, when there isn't enough.
function Deals.pay(stash: Item, id: string, amount: number): boolean
	if amount % 1 ~= 0 or amount < 0 or Deals.has(stash, id) < amount then
		return false
	end
	return take(stash, id, amount)
end

-- The other way round. False, with nothing changed, when there is no room.
function Deals.receive(stash: Item, id: string, amount: number, newUid: Inventory.NewUid): boolean
	if amount % 1 ~= 0 or amount < 0 then
		return false
	end
	local after = Inventory.copy(stash)
	if not give(after, id, amount, newUid) then
		return false
	end
	stash.grids = after.grids
	return true
end

-- The quest that has to be finished before they sell it, or nil. Of several, the
-- first that the map has. When it has none of them, nobody has to wait.
function Deals.waits(progress: Quests.Progress?, offer: Traders.Offer): string?
	local first: string? = nil
	for _, id in offer.quests or {} do
		if progress and Quests.done(progress, id) then
			return nil
		elseif first == nil and Quests.possible(id) then
			first = id
		end
	end
	return first
end

-- Whether the trader sells it to you at all, however much money you have.
function Deals.open(record: Record?, progress: Quests.Progress?, offer: Traders.Offer): boolean
	return Deals.level(record, progress, offer.trader) >= offer.level and Deals.waits(progress, offer) == nil
end

-- Why this can't be bought now, not looking at space. Also used by the screen.
function Deals.check(
	stash: Item,
	record: Record?,
	progress: Quests.Progress?,
	offer: Traders.Offer,
	count: number,
	now: number
): Problem?
	if count ~= count or count % 1 ~= 0 or count < 1 or count > offer.most then
		return "count"
	elseif not Deals.open(record, progress, offer) then
		return if Deals.level(record, progress, offer.trader) < offer.level then "level" else "quest"
	elseif count > Deals.left(record, offer, now) then
		return "stock"
	end
	if offer.price and Deals.has(stash, offer.currency) < offer.price * count then
		return "money"
	end
	for _, want in offer.wants or {} do
		if Deals.has(stash, want.id) < want.count * count then
			return "things"
		end
	end
	return nil
end

function Deals.buy(
	account: Account,
	trader: string,
	offerId: string,
	count: number,
	now: number,
	newUid: Inventory.NewUid
): Problem?
	local offer = Traders.offer(trader, offerId)
	if offer == nil then
		return "gone"
	end
	local record = Deals.record(account, trader, now)
	local problem = Deals.check(account.stash, record, account.progress, offer, count, now)
	if problem then
		return problem
	end
	local after = Inventory.copy(account.stash)
	if offer.price then
		assert(take(after, offer.currency, offer.price * count))
	end
	for _, want in offer.wants or {} do
		assert(take(after, want.id, want.count * count))
	end
	if not give(after, offer.item, offer.count * count, newUid) then
		return "space"
	end
	account.stash.grids = after.grids
	record.bought[offer.id] = (record.bought[offer.id] or 0) + count
	local def = assert(Items.get(offer.item))
	if not def.money then
		record.traded = (record.traded or 0) + offer.worth * offer.count * count
	end
	return nil
end

export type Quote = { total: number, currency: "marks" | "crowns" }

-- What a trader gives for several things together. Crowns are bought with Marks,
-- so they can't be sold together with anything else.
-- Why something can't join what already lies on the table, or nil. One thing
-- nobody wants would hold up the whole sale.
function Deals.refuses(trader: Traders.Trader, there: { Item }, item: Item): Problem?
	if trader.repairs and Traders.repair(item) then
		return nil
	end
	local worth, problem = Traders.worth(trader, item)
	if worth == nil then
		return problem
	end
	local first = there[1]
	return if first and (first.id == "crowns") ~= (item.id == "crowns") then "mixed" else nil
end

function Deals.quote(trader: Traders.Trader, items: { Item }): (Quote?, Problem?)
	local marks, money = 0, 0
	for _, item in items do
		local worth, problem = Traders.worth(trader, item)
		if worth == nil then
			return nil, problem
		end
		marks += worth
		money += if item.id == "crowns" then 1 else 0
	end
	if money > 0 and money < #items then
		return nil, "unwanted"
	end
	local currency = if money > 0 then "marks" :: "marks" else trader.currency
	return { total = Traders.pays(currency, marks), currency = currency }, nil
end

-- What somebody carries in their pockets, rig and bags, the backpack first: there is
-- what they just brought home. What they wear itself isn't for sale.
function Deals.carried(person: Item): { Item }
	local worn: { [string]: Item } = person.parts or {}
	local list: { Item } = {}
	for _, holder in { worn.backpack or false, worn.rig or false, person, worn.secure or false } :: { any } do
		for _, grid in if holder then (holder :: Item).grids or {} else {} do
			for _, placed in grid do
				table.insert(list, placed.item)
			end
		end
	end
	return list
end

-- How many of these somebody carries, free to be given away.
function Deals.carries(person: Item?, id: string): number
	local total = 0
	for _, item in if person then Deals.carried(person) else {} do
		total += if item.id == id and swappable(item) then Inventory.count(item) else 0
	end
	return total
end

-- The same as `pay`, from what they carry.
function Deals.hand(person: Item, id: string, amount: number): boolean
	if amount % 1 ~= 0 or amount < 0 or Deals.carries(person, id) < amount then
		return false
	end
	local left = amount
	for _, item in Deals.carried(person) do
		if left > 0 and item.id == id and swappable(item) then
			local all = Inventory.count(item)
			if all <= left then
				Inventory.remove(person, item.uid)
			else
				item.count = all - left
			end
			left -= math.min(all, left)
		end
	end
	return left <= 0
end

-- Something for the table: from the stash, or from what they carry.
local function offered(account: Account, uid: string): (Item?, boolean)
	local place = Inventory.find(account.stash, uid)
	if place then
		return place.item, false
	end
	for _, item in if account.person then Deals.carried(account.person) else {} do
		if item.uid == uid then
			return item, true
		end
	end
	return nil, false
end

function Deals.sell(
	account: Account,
	trader: string,
	uids: { string },
	now: number,
	newUid: Inventory.NewUid
): Problem?
	local person = Traders.get(trader)
	if person == nil then
		return "gone"
	elseif #uids < 1 or #uids > Deals.MOST_SOLD then
		return "count"
	end
	local after = Inventory.copy(account.stash)
	local items: { Item } = {}
	local mine: { string }, seen: { [string]: boolean } = {}, {}
	for _, uid in uids do
		local item, carried = offered(account, uid)
		if seen[uid] then
			return "gone"
		end
		seen[uid] = true
		if carried then
			table.insert(mine, uid)
		else
			item = Inventory.remove(after, uid)
		end
		if item == nil then
			return "gone"
		end
		table.insert(items, item)
	end
	local quote, problem = Deals.quote(person, items)
	if quote == nil then
		return problem
	elseif not give(after, quote.currency, quote.total, newUid) then
		return "space"
	end
	account.stash.grids = after.grids
	for _, uid in mine do
		Inventory.remove(account.person :: Item, uid)
	end
	if items[1].id ~= "crowns" then
		local marks = 0
		for _, item in items do
			marks += Traders.worth(person, item) or 0
		end
		local record = Deals.record(account, trader, now)
		record.traded = (record.traded or 0) + marks
	end
	return nil
end

-- What a trader wants for repairing these, or why they won't.
function Deals.repairs(trader: Traders.Trader, items: { Item }, share: Traders.Share?): (number?, Problem?)
	local total = 0
	for _, item in items do
		total += Traders.repair(item, share) or 0
	end
	if not trader.repairs or total == 0 then
		return nil, "whole"
	end
	return total, nil
end

local function renew(item: Item)
	Inventory.walk(item, function(inner)
		local def = Items.get(inner.id)
		if def and def.armor then
			inner.durability = def.armor.durability
		elseif def and def.gun then
			inner.durability = nil -- new
		end
		return false
	end)
end

function Deals.repair(account: Account, trader: string, uids: { string }): Problem?
	local person = Traders.get(trader)
	if person == nil then
		return "gone"
	elseif #uids < 1 or #uids > Deals.MOST_SOLD then
		return "count"
	end
	local items: { Item }, seen: { [string]: boolean } = {}, {}
	for _, uid in uids do
		local item = offered(account, uid)
		if item == nil or seen[uid] then
			return "gone"
		end
		seen[uid] = true
		table.insert(items, item)
	end
	local cost, problem = Deals.repairs(person, items, account.repairs)
	if cost == nil then
		return problem
	elseif not Deals.pay(account.stash, "marks", cost) then
		return "money"
	end
	for _, item in items do
		renew(item)
	end
	return nil
end

-- Guns and armor somebody has on that have suffered: what making them whole costs.
-- A scratch isn't worth a word.
Deals.SCRATCH = 0.9
export type Damage = { count: number, worst: string, left: number, price: number }

local function suffered(person: Item): { Item }
	local list: { Item } = {}
	for _, item in person.parts or {} do
		local low = false
		Inventory.walk(item, function(inner)
			local def = Items.get(inner.id)
			low = def ~= nil and (def.gun or def.armor) ~= nil and Traders.condition(inner) < Deals.SCRATCH
			return low
		end)
		if low then
			table.insert(list, item)
		end
	end
	return list
end

function Deals.damage(person: Item, share: Traders.Share?): Damage?
	local found: Damage = { count = 0, worst = "", left = 1, price = 0 }
	for _, item in suffered(person) do
		found.count += 1
		found.price += Traders.repair(item, share) or 0
		Inventory.walk(item, function(inner)
			local def = Items.get(inner.id)
			if def and (def.gun or def.armor) and Traders.condition(inner) < found.left then
				found.worst, found.left = inner.id, Traders.condition(inner)
			end
			return false
		end)
	end
	return if found.count > 0 then found else nil
end

function Deals.mend(account: Account, person: Item): Problem?
	local damage = Deals.damage(person, account.repairs)
	if damage == nil then
		return "whole"
	elseif not Deals.pay(account.stash, "marks", damage.price) then
		return "money"
	end
	for _, item in suffered(person) do
		renew(item)
	end
	return nil
end

return Deals
