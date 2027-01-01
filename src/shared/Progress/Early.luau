--!strict
-- What somebody who is new does best next, for the card in the main menu: sell what
-- they brought home, then build their first rooms. Nothing once they have done both.
local Deals = require("../Traders/Deals")
local Hideout = require("../Hideout")
local Items = require("../Items")
local LootRoll = require("../Inventory/LootRoll")
local Money = require("../Economy/Money")
local Sheet = require("../Menu/Sheet")
local Traders = require("../Traders")
local Types = require("../Items/Types")
local Wanted = require("./Wanted")

type Item = Types.Item

export type Sale = { trader: string, name: string, uids: { string }, total: number, currency: string }
export type Step = { sale: Sale?, room: { id: string, name: string }?, first: boolean? }

local Early = {}

Early.LEAST = 2000 -- Marks: for less nobody has to go to a trader
Early.ROOMS = 3 -- after so many they know how it goes

-- The trader who gives most Marks for what is only good for selling: found in a raid, no
-- gear, and no room takes it next.
function Early.sale(state: Hideout.State, stash: Item): Sale?
	local takes = Wanted.takes(state)
	local things: { Item } = {}
	local grids: { { Types.Placed } } = stash.grids or {}
	for _, placed in grids[1] or {} do
		local item = placed.item
		local def = Items.get(item.id)
		-- A key may open the best room of the map.
		local free = def and item.found and not def.money and not def.key
		if def and free and not takes[item.id] and LootRoll.sort(def) == "other" then
			table.insert(things, item)
		end
	end
	local best: Sale?, most = nil, Early.LEAST
	-- Marks first: what Crowns are for somebody new doesn't know yet.
	local order = table.clone(Traders.list)
	table.sort(order, function(a, b)
		return a.currency == "marks" and b.currency ~= "marks"
	end)
	for _, trader in order do
		if best and trader.currency ~= "marks" then
			break
		end
		local taken: { Item }, marks = {}, 0
		for _, item in things do
			local worth = Traders.worth(trader, item)
			if worth and #taken < Deals.MOST_SOLD then
				table.insert(taken, item)
				marks += worth
			end
		end
		local quote = if marks >= most then Deals.quote(trader, taken) else nil
		if quote then
			local uids = {}
			for _, item in taken do
				table.insert(uids, item.uid)
			end
			most = marks + 1
			best = {
				trader = trader.id,
				name = trader.name,
				uids = uids,
				total = quote.total,
				currency = if quote.currency == "crowns" then "Crowns" else "Marks",
			}
		end
	end
	return best
end

-- The first room that could be built right now.
function Early.room(state: Hideout.State, stash: Item, who: Hideout.Who?): { id: string, name: string }?
	local money = Money.has(stash)
	for _, room in Hideout.list do
		local step = Hideout.next(state, room.id)
		local fine = step ~= nil
			and room.id ~= "stash"
			and step.marks <= money
			and Hideout.blocked(state, room.id, who) == nil
		for _, need in if step then step.goods else {} do
			fine = fine and Deals.has(stash, need.id) >= need.count
		end
		if fine then
			return { id = room.id, name = room.name }
		end
	end
	return nil
end

-- Rooms besides the stash, and whether one is on its way.
local function built(state: Hideout.State): (number, boolean)
	local count, busy = 0, false
	for _, room in Hideout.list do
		count += if room.id ~= "stash" and Hideout.level(state, room.id) > 0 then 1 else 0
		busy = busy or state.work[room.id] ~= nil
	end
	return count, busy
end

export type Goal = { id: string, name: string, first: boolean, lacks: { string } }

-- What takes least to build next, and what is still missing for it. Nil while
-- something is being built, and once they know how it goes.
function Early.goal(state: Hideout.State, stash: Item, who: Hideout.Who?): Goal?
	local count, busy = built(state)
	if busy or count >= Early.ROOMS then
		return nil
	end
	local money = Money.has(stash)
	local best: Goal?, least = nil, math.huge
	for i, room in Hideout.list do
		local step = Hideout.next(state, room.id)
		if room.id == "stash" or step == nil or Hideout.blocked(state, room.id, who) then
			continue
		end
		local lacks: { string } = {}
		local short = math.max(0, step.marks - money)
		for _, need in step.goods do
			local more = need.count - Deals.has(stash, need.id)
			local def = Items.get(need.id)
			if more > 0 and def then
				table.insert(lacks, `{more} × {def.short}`)
			end
		end
		if short > 0 then
			table.insert(lacks, `{Sheet.number(short)} Marks`)
		end
		-- Things have to be found, money comes by itself.
		local score = #lacks * 1e7 + short + i
		if score < least then
			best = { id = room.id :: string, name = room.name, first = count == 0, lacks = lacks }
			least = score
		end
	end
	return best
end

local function traded(records: { [string]: Deals.Record }): boolean
	for _, record in records do
		if (record.traded or 0) > 0 then
			return true
		end
	end
	return false
end

-- A room first: what it takes could be sold by mistake later.
function Early.step(
	state: Hideout.State,
	stash: Item,
	records: { [string]: Deals.Record },
	who: Hideout.Who?
): Step
	local count, busy = built(state)
	local room = if busy or count >= Early.ROOMS then nil else Early.room(state, stash, who)
	return {
		room = room,
		first = count == 0,
		sale = if room or traded(records) then nil else Early.sale(state, stash),
	}
end

return Early
