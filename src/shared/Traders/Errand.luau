--!strict
-- What a room or a recipe of the hideout still takes, bought with one click from
-- whoever sells it. Things that are only found in raids stay missing.
local Deals = require("./Deals")
local Inventory = require("../Inventory")
local OutfitShop = require("./OutfitShop")
local PartShop = require("./PartShop")
local Traders = require("../Traders")

export type Need = { id: string, count: number }
export type Plan = {
	missing: number, -- kinds of things
	sold: number, -- of them somebody sells, as many as it takes
	price: number, -- for those
	where: { [string]: string }, -- by what can't be bought now: where it is from
}

local Errand = {}

-- Who gives it for other things or for Crowns.
local function swapped(id: string): string?
	for _, trader in Traders.list do
		for _, offer in Traders.offers(trader.id) do
			if offer.item == id then
				return `{trader.name}, {if offer.currency == "crowns" then "for Crowns" else "a swap"}`
			end
		end
	end
	return nil
end

-- By what is missing: how many of it to buy.
local function wants(
	account: Deals.Account,
	needs: { Need },
	now: number,
	shop: { [string]: PartShop.Sold }
): ({ Need }, Plan)
	local list: { Need } = {}
	local plan: Plan = { missing = 0, sold = 0, price = 0, where = {} }
	for _, need in needs do
		-- With `account.person` what they carry counts too.
		local short = need.count - Deals.has(account.stash, need.id) - Deals.carries(account.person, need.id)
		if short <= 0 then
			continue
		end
		plan.missing += 1
		local sold = shop[need.id]
		local offer = if sold and sold.can then Traders.offer(sold.trader, sold.offer) else nil
		if offer and Deals.left(account.traders[sold.trader], offer, now) >= short then
			plan.sold += 1
			plan.price += sold.price * short
			table.insert(list, { id = need.id, count = short })
		elseif sold and not sold.can then
			plan.where[need.id] = sold.why
		elseif sold then
			plan.where[need.id] = `{sold.why}, too few left`
		else
			plan.where[need.id] = swapped(need.id) or "Only in raids"
		end
	end
	return list, plan
end

-- `shop` is everything that is sold (PartShop.list), for asking about many at once.
function Errand.plan(
	account: Deals.Account,
	needs: { Need },
	now: number,
	shop: { [string]: PartShop.Sold }?
): Plan
	local all = shop or PartShop.list(account.stash, account.traders, account.progress, now, true)
	local _, plan = wants(account, needs, now, all)
	return plan
end

-- All that is sold, or nothing when the money or the room in the stash isn't enough.
function Errand.go(
	account: Deals.Account,
	needs: { Need },
	now: number,
	newUid: Inventory.NewUid
): Deals.Problem?
	local shop = PartShop.list(account.stash, account.traders, account.progress, now, true)
	local list, plan = wants(account, needs, now, shop)
	if #list == 0 then
		return "gone"
	elseif Deals.has(account.stash, "marks") < plan.price then
		return "money"
	end
	local trial: Deals.Account = {
		stash = Inventory.copy(account.stash),
		traders = {},
		progress = account.progress,
	}
	for id, record in account.traders do
		local copy = table.clone(record)
		copy.bought = table.clone(record.bought)
		trial.traders[id] = copy
	end
	local sell = OutfitShop.seller(trial, now, newUid, {}, true)
	for _, need in list do
		for _, item in sell(need.id, need.count) do
			if Inventory.add(trial.stash, item) then
				return "space"
			end
		end
	end
	account.stash.grids = trial.stash.grids
	for id, record in trial.traders do
		account.traders[id] = record
	end
	return nil
end

return Errand
