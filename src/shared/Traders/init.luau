--!strict
-- What traders sell, what they pay, and how a trader gets to know you. Pure, so
-- the client shows exactly the prices the server will use.
local Features = require("./Features")
local GunWear = require("./Guns/Wear")
local Gunsmith = require("./Gunsmith")
local Inventory = require("./Inventory")
local Items = require("./Items")
local Here = require("./Map/Here")
local Labels = require("./Inventory/Labels")
local LootRoll = require("./Inventory/LootRoll")
local People = require("@self/People")
local There = require("./Items/There")
local Types = require("./Items/Types")

type Item = Types.Item
export type Trader = People.Trader

export type Offer = {
	id: string,
	trader: string,
	level: number, -- needed to buy it
	quests: { string }?, -- one of these has to be finished first
	item: string,
	count: number, -- how many you get for the price
	worth: number, -- of one, in Marks
	price: number?, -- in `currency`
	currency: "marks" | "crowns",
	wants: { { id: string, count: number } }?, -- a swap: these instead of money
	most: number, -- times per restock, for each player
}

export type Share = { guns: number, armor: number }

local Traders = {}

Traders.list = People.list
Traders.RESTOCK = 3 * 60 * 60 -- seconds
-- What each level asks for, all of it: how far you are yourself, what you did for
-- them (only quests earn trust) and what went over the table (`player` and `traded`
-- in People).
Traders.TRUST = { 0, 100, 300, 600 }
local STAGGER = 45 * 60 -- so not everyone restocks at once
local WORN_OUT = 0.3 -- what's left of the value when it's broken
-- Of the new price, for something broken; less when it's less worn. More than a
-- trader pays extra for the repaired thing, less than a new one costs.
local REPAIR = 0.45

local byId: { [string]: Trader } = {}
local order: { [string]: number } = {}
for i, trader in People.list do
	byId[trader.id], order[trader.id] = trader, i
end

function Traders.get(id: string): Trader?
	return byId[id]
end

-- A little finer than the sort on an inventory tile.
function Traders.kind(def: Types.Def): string
	if def.special and def.goods and Features.quests then
		return "quest"
	elseif def.goods then
		return def.goods
	elseif def.keeps then
		return "case"
	elseif def.pack then
		return "box"
	elseif def.key then
		return "key"
	elseif def.grenade then
		return "grenade"
	elseif def.melee then
		return "melee"
	end
	return LootRoll.sort(def)
end

-- What finishing this quest puts on the shelves: a trader and an item each.
function Traders.opens(quest: string): { { trader: string, item: string } }
	local list = {}
	for _, trader in People.list do
		local told: { [string]: boolean } = {}
		for _, offer in Traders.offers(trader.id) do
			-- Some things are there for money and for a swap.
			if offer.quests and table.find(offer.quests, quest) and not told[offer.item] then
				told[offer.item] = true
				table.insert(list, { trader = trader.id, item = offer.item })
			end
		end
	end
	return list
end

function Traders.level(id: string, player: number, trust: number, traded: number): number
	local level = 1
	local trusted = not Features.quests -- nothing else earns trust
	local trader = byId[id] :: Trader
	for i, marks in trader.traded do
		if player >= trader.player[i] and (trusted or trust >= Traders.TRUST[i]) and traded >= marks then
			level = i
		end
	end
	return level
end

-- Which restock it is now, and when the next one comes.
function Traders.restock(id: string, now: number): (number, number)
	local shifted = now + (order[id] or 0) * STAGGER
	local number = shifted // Traders.RESTOCK
	return number, (number + 1) * Traders.RESTOCK - shifted
end

-- One as it comes off the shelf: a gun has its factory parts, but no magazine.
function Traders.make(id: string, newUid: Inventory.NewUid): Item
	local item = Inventory.new(id, newUid())
	Gunsmith.factory(item, newUid)
	return item
end

local function price(marks: number, def: Types.Def, currency: string): number
	local crowns = assert(Items.get("crowns"))
	if def.id == "crowns" then
		return math.ceil(marks * 1.04)
	end
	return if currency == "crowns" then math.ceil(marks / crowns.price) else marks
end

-- How often one player can buy it before the next restock.
local function most(def: Types.Def, marks: number): number
	if def.stack > 1 then
		return if def.money then 5000 else def.stack * 6
	elseif marks <= 5000 then
		return 10
	elseif marks <= 20000 then
		return 5
	end
	return if marks <= 50000 then 3 else 1
end

local shelves: { [string]: { Offer } } = {} -- by trader and by what the game has now

-- Everything a trader has, for every level, cheapest level first. Nobody sells a key
-- to a door that isn't there.
function Traders.offers(id: string): { Offer }
	local key = `{id} {Here.version} {Features.quests}`
	if shelves[key] then
		return shelves[key]
	end
	local trader = assert(byId[id], `no trader {id}`)
	local waits: { [string]: { string } } = People.quests[id] or {}
	local quests: { [string]: { string } } = if Features.quests then waits else {}
	-- Without quests, what waited for one comes a level later instead.
	local function from(level: number, item: string): number
		return if Features.quests or waits[item] == nil then level else math.min(level + 1, #Traders.TRUST)
	end
	local list: { Offer } = {}
	for _, def in Items.list do
		local steps: { number } = trader.sells[Traders.kind(def)] or {}
		local marks = Traders.value(Traders.make(def.id, function()
			return ""
		end))
		local level: number? = nil
		for i, dearest in steps do
			if level == nil and marks > 0 and marks <= dearest then
				level = i
			end
		end
		if level and def.id ~= "marks" and not def.trophy and There.is(def) then
			local currency = if def.money then "marks" else trader.currency
			table.insert(
				list,
				{
					id = def.id,
					trader = id,
					level = from(level, def.id),
					quests = quests[def.id],
					worth = marks,
					item = def.id,
					count = 1,
					price = price(marks, def, currency),
					currency = currency,
					most = most(def, marks),
				} :: Offer
			)
		end
	end
	for _, swap in People.swaps do
		if swap.trader == id and There.is(Items.get(swap.gives.id) :: Types.Def) then
			table.insert(
				list,
				{
					id = `swap_{swap.gives.id}`,
					trader = id,
					level = from(swap.level, swap.gives.id),
					quests = quests[swap.gives.id],
					worth = Traders.value(Traders.make(swap.gives.id, function()
						return ""
					end)),
					item = swap.gives.id,
					count = swap.gives.count,
					currency = trader.currency,
					wants = swap.wants,
					most = swap.most,
				} :: Offer
			)
		end
	end
	local place: { [Offer]: number } = {}
	for i, offer in list do
		place[offer] = i
	end
	table.sort(list, function(a: Offer, b: Offer): boolean
		if a.level ~= b.level then
			return a.level < b.level
		elseif (a.wants == nil) ~= (b.wants == nil) then
			return a.wants == nil
		end
		return place[a] < place[b]
	end)
	shelves[key] = list
	return list
end

function Traders.offer(id: string, offerId: string): Offer?
	for _, offer in if byId[id] then Traders.offers(id) else {} do
		if offer.id == offerId then
			return offer
		end
	end
	return nil
end

-- What's left of it: 1 is new.
function Traders.condition(item: Item): number
	local def = Items.get(item.id)
	if def == nil then
		return 0
	end
	local full, left = 0, 0
	if def.armor then
		full, left = def.armor.durability, item.durability or def.armor.durability
	elseif def.gun then
		full, left = GunWear.NEW, item.durability or GunWear.NEW
	elseif def.medical then
		full = def.medical.heals or def.medical.uses
		left = item.uses or full
	elseif def.key then
		full, left = def.key.uses, item.uses or def.key.uses
	end
	return if full > 0 then math.clamp(left / full, 0, 1) else 1
end

-- The shop price of an item as it is, with what is fitted and loaded. Free
-- start gear counts for nothing, also when it is fitted to something else.
function Traders.value(item: Item): number
	local def = Items.get(item.id)
	if def == nil or item.issued then
		return 0
	end
	local total = def.price * (item.count or 1) * (WORN_OUT + (1 - WORN_OUT) * Traders.condition(item))
	if item.tag then
		total *= 0.5 + item.tag.level / 20
	end
	local rounds = item.rounds or {}
	for i = 1, #rounds - Inventory.freeRounds(item) do
		local round = Items.get(rounds[i])
		total += if round then round.price else 0
	end
	local round = if item.chamber then Items.get(item.chamber) else nil
	total += if round then round.price else 0
	for _, part in item.parts or {} do
		total += Traders.value(part)
	end
	return total
end

-- What it costs to make guns and armor as good as new, with what is fitted, or
-- nil when there is nothing to repair. `share` is what the hideout leaves of it.
function Traders.repair(item: Item, share: Share?): number?
	local cost = 0
	Inventory.walk(item, function(inner)
		local def = Items.get(inner.id)
		if def and (def.gun or def.armor) then
			local part = if share == nil then 1 elseif def.gun then share.guns else share.armor
			cost += def.price * REPAIR * (1 - Traders.condition(inner)) * part
		end
		return false
	end)
	return if cost > 0 then math.max(1, math.ceil(cost)) else nil
end

export type No =
	"unwanted" -- not their kind of thing
	| "issued"
	| "filled" -- there is something in it
	| "locked" -- its owner keeps it

-- Quests paid for more than half of what a player owns. While there are none the
-- traders give this much more of the price (tools/career), but only for what was
-- found in a raid: else buying, swapping and crafting in circles would pay.
Traders.ALONE = 0.08
-- The share of that price for what was not found in a raid: bought, or carried out by
-- somebody who only ran through. Grabbing a few things near the start and leaving
-- would otherwise pay more than any real raid.
Traders.BARE = 0.7

-- What a trader gives for an item, in Marks, or why they don't want it.
-- Traders.pays turns a total into their own money.
function Traders.worth(trader: Trader, item: Item): (number?, No?)
	local def = Items.get(item.id)
	if def == nil or def.id == "marks" or table.find(def.slots, "secure" :: Types.Slot) then
		return nil, "unwanted"
	end
	local kind = Traders.kind(def)
	local share = trader.buys[kind] or trader.buys.any
	if share == nil then
		return nil, "unwanted"
	elseif item.issued then
		return nil, "issued"
	elseif Labels.locked(item) then
		return nil, "locked"
	end
	for _, grid in item.grids or {} do
		if #grid > 0 then
			return nil, "filled"
		end
	end
	if kind ~= "money" then
		share = if not item.found
			then share * Traders.BARE
			elseif Features.quests then share
			else share + Traders.ALONE
	end
	return Traders.value(item) * share, nil
end

-- The trader who gives most for it, and how much that is in Marks.
function Traders.best(item: Item): (Trader?, number)
	local best: Trader?, most = nil, 0
	for _, trader in Traders.list do
		local worth = Traders.worth(trader, item)
		if worth and worth > most then
			best, most = trader, worth
		end
	end
	return best, most
end

function Traders.pays(currency: string, marks: number): number
	local crowns = assert(Items.get("crowns"))
	return math.floor((if currency == "crowns" then marks / crowns.price else marks) + 1e-6)
end

return Traders
