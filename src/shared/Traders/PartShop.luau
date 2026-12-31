--!strict
-- Which gun parts the traders sell, for the gun building screen: at what price, and
-- what is in the way. With `every` all kinds of things, for gear sets (OutfitShop).
local Deals = require("./Deals")
local Gunsmith = require("../Gunsmith")
local Items = require("../Items")
local Quests = require("../Progress/Quests")
local Traders = require("../Traders")

export type Sold = {
	trader: string, -- id
	offer: string,
	price: number, -- in Marks
	can: boolean, -- they would sell it, whatever money there is
	rich: boolean, -- and there is enough of that
	why: string, -- who sells it, or what has to happen first
}

local PartShop = {}

-- By part. Of several offers the first that can be had, then the one for less.
function PartShop.list(
	stash: Items.Item,
	records: { [string]: Deals.Record },
	progress: Quests.Progress?,
	now: number,
	every: boolean?
): { [string]: Sold }
	local list: { [string]: Sold } = {}
	local money = Deals.has(stash, "marks")
	for _, trader in Traders.list do
		local record = records[trader.id]
		local level = Deals.level(record, progress, trader.id)
		for _, offer in Traders.offers(trader.id) do
			local price = offer.price
			if price == nil or offer.currency ~= "marks" or not (every or Gunsmith.part(offer.item)) then
				continue
			end
			local waits = Deals.waits(progress, offer)
			local out = Deals.left(record, offer, now) < 1
			local can = level >= offer.level and waits == nil and not out
			local before = list[offer.item]
			if before and (before.can and not can or before.can == can and before.price <= price) then
				continue
			end
			local quest = if waits then Quests.get(waits) else nil
			list[offer.item] = {
				trader = trader.id,
				offer = offer.id,
				price = price,
				can = can,
				rich = money >= price,
				why = if can
					then trader.name
					elseif level < offer.level then `{trader.name}, level {offer.level}`
					elseif quest then `Quest: {quest.name}`
					else `{trader.name}, sold out`,
			}
		end
	end
	return list
end

return PartShop
