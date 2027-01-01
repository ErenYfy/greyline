--!strict
-- What it takes to put a gear set (Inventory/Outfits) on: what is there, what the
-- traders sell and for how much, and what can't be had now.
local Deals = require("./Deals")
local Inventory = require("../Inventory")
local Items = require("../Items")
local Outfits = require("../Inventory/Outfits")
local PartShop = require("./PartShop")
local Traders = require("../Traders")

type Item = Items.Item

export type Buy = { id: string, count: number, price: number, trader: string } -- price: all of it
export type Plan = {
	worn: boolean, -- they have it on already
	lacking: { Outfits.Lack }, -- what is neither on them nor in the stash
	marks: { [string]: number }, -- the same by the uids of `Outfits.make`
	buys: { Buy },
	price: number,
	never: { { id: string, count: number, why: string } }, -- and what nobody sells them now
	problem: Inventory.Problem?, -- without buying
	full: Inventory.Problem?, -- with everything bought
}

local OutfitShop = {}

local FOUND = "Only found in raids"

-- Somebody to ask for missing things. What they give is written into `buys`. With
-- `pays` it's for real: money goes and the trader remembers it.
function OutfitShop.seller(
	account: Deals.Account,
	now: number,
	newUid: Inventory.NewUid,
	buys: { Buy },
	pays: boolean
)
	local shop = PartShop.list(account.stash, account.traders, account.progress, now, true)
	local bought: { [string]: Buy } = {}
	return function(id: string, count: number): { Item }
		local sold = shop[id]
		local offer = sold and Traders.offer(sold.trader, sold.offer)
		local def = Items.get(id)
		if sold == nil or offer == nil or def == nil or not sold.can then
			return {}
		end
		local buy = bought[id]
		local before = if buy and not pays then buy.count else 0
		local amount = math.min(count, Deals.left(account.traders[sold.trader], offer, now) - before)
		if amount < 1 then
			return {}
		end
		if pays then
			local record = Deals.record(account, sold.trader, now)
			if not Deals.pay(account.stash, "marks", sold.price * amount) then
				return {}
			end
			record.bought[offer.id] = (record.bought[offer.id] or 0) + amount
			record.traded = (record.traded or 0) + offer.worth * amount
		end
		if buy == nil then
			local new: Buy = { id = id, count = 0, price = 0, trader = sold.trader }
			buy = new
			bought[id] = new
			table.insert(buys, new)
		end
		buy.count += amount
		buy.price += sold.price * amount
		local list = {}
		while amount > 0 do
			local item = Traders.make(id, newUid)
			local some = math.min(amount, def.stack)
			item.count = if def.stack > 1 then some else nil
			amount -= some
			table.insert(list, item)
		end
		return list
	end
end

local function counter(): Inventory.NewUid
	local made = 0
	return function()
		made += 1
		return `plan_{made}`
	end
end

function OutfitShop.plan(person: Item, account: Deals.Account, set: Outfits.Thing, now: number): Plan
	local like = Outfits.make(set)
	local bare = Outfits.wear(Inventory.copy(person), Inventory.copy(account.stash), like, counter())
	local plan: Plan = {
		worn = Outfits.worn(set, person),
		lacking = bare.lacking,
		marks = bare.marks,
		buys = {},
		price = 0,
		never = {},
		problem = bare.problem,
		full = nil,
	}
	if #bare.lacking == 0 then
		return plan
	end
	local stash = Inventory.copy(account.stash)
	local sell = OutfitShop.seller({
		stash = stash,
		traders = account.traders,
		progress = account.progress,
	}, now, counter(), plan.buys, false)
	local rich = Outfits.wear(Inventory.copy(person), stash, like, counter(), sell)
	plan.full = rich.problem
	for _, buy in plan.buys do
		plan.price += buy.price
	end
	local shop = PartShop.list(account.stash, account.traders, account.progress, now, true)
	for _, one in rich.lacking do
		local sold = shop[one.id]
		table.insert(plan.never, {
			id = one.id,
			count = one.count,
			why = if sold == nil
				then FOUND
				elseif sold.can then `{(Traders.get(sold.trader) :: Traders.Trader).name}, sold out`
				else sold.why,
		})
	end
	return plan
end

-- Puts it on: all of it or nothing changes. With `buy` what is missing is bought
-- first; what can't be had is left out.
function OutfitShop.wear(
	person: Item,
	account: Deals.Account,
	set: Outfits.Thing,
	buy: boolean,
	now: number,
	newUid: Inventory.NewUid
): string?
	local like = Outfits.make(set)
	local function go(on: Item, mine: Deals.Account): string?
		local buys: { Buy } = {}
		local sell = if buy then OutfitShop.seller(mine, now, newUid, buys, true) else nil
		return Outfits.wear(on, mine.stash, like, newUid, sell).problem
	end
	if buy and Deals.has(account.stash, "marks") < OutfitShop.plan(person, account, set, now).price then
		return "money"
	end
	local records: { [string]: Deals.Record } = {}
	for id, record in account.traders do
		local copy = table.clone(record)
		copy.bought = table.clone(record.bought)
		records[id] = copy
	end
	local trial: Deals.Account =
		{ stash = Inventory.copy(account.stash), traders = records, progress = account.progress }
	-- What worked is taken over as it is. Doing it a second time could end another
	-- way: a copy goes through its slots in another order.
	local dressed = Inventory.copy(person)
	local problem = go(dressed, trial)
	if problem == nil then
		person.parts, person.grids = dressed.parts, dressed.grids
		account.stash.grids = trial.stash.grids
		for id, record in records do
			account.traders[id] = record
		end
	end
	return problem
end

return OutfitShop
