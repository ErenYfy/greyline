--!strict
-- Whether loot, prices, quests and trust fit together. The bounds are wide: a
-- new item or price may shift things a bit, but not turn the game around.
-- Traders and hideout specs check that nobody earns by trading in circles.
local harness = require("./harness")
local Daily = harness.shared("Progress/Daily")
local Items = harness.shared("Items")
local LootRoll = harness.shared("Inventory/LootRoll")
local Quests = harness.shared("Progress/Quests")
local Traders = harness.shared("Traders")

local made = 0
local function uid(): string
	made += 1
	return `e{made}`
end

local seed = 7
local function random(): number
	seed = (seed * 1103515245 + 12345) % 2147483648
	return seed / 2147483648
end

local function best(item: any): number
	if item.id == "marks" then
		return item.count
	end
	local most = 0
	for _, trader in Traders.list do
		most = math.max(most, Traders.worth(trader, item) or 0)
	end
	return most
end

-- What a loot point of this kind sells for, on average.
local function yield(kind: string): number
	local total = 0
	for _ = 1, 1500 do
		local item = LootRoll.at(kind, uid, random)
		if item and item.id == "@crate" then
			for _, placed in item.grids[1] do
				total += best(placed.item)
			end
		elseif item then
			total += best(item)
		end
	end
	return total / 1500
end

local function whole(id: string): number
	return Traders.value(Traders.make(id, uid))
end

return {
	["a good raid pays for the gear of one or two"] = function()
		-- What someone finds who searches one place like the petrol station.
		local found = 0
		for kind, count in
			{ crate = 3, shelf = 6, kitchen = 3, tools = 3, weapon = 2, medbox = 1, gunbox = 1, safe = 1 }
		do
			found += yield(kind) * count
		end
		local gear = 120 * whole("ammo_556_fmj")
		for id, count in
			{
				ar556_sentry = 1,
				mag_ar556_30 = 4,
				vest_soft = 1,
				helmet_steelpot = 1,
				daypack = 1,
				bandage = 2,
			}
		do
			gear += whole(id) * count
		end
		assert(found > gear * 0.5 and found < gear * 2, `finds {found}, gear {gear}`)
	end,
	["no place is worth many times the others"] = function()
		for kind in LootRoll.places do
			local worth = yield(kind)
			assert(worth > 1000 and worth < 40000, `{kind}: {worth}`)
		end
	end,
	["harder quests pay more, and today's tasks can't be bought"] = function()
		local early, late, few, many = 0, 0, 0, 0
		for _, quest in Quests.list do
			if quest.level <= 4 then
				early, few = early + quest.reward.marks, few + 1
			elseif quest.level >= 9 then
				late, many = late + quest.reward.marks, many + 1
			end
		end
		assert(late / many > early / few * 3)
		for day = 20000, 20060 do
			for _, quest in Daily.offered(day * 86400) do
				for _, task in quest.tasks do
					assert(task.kind ~= "give" or task.found, `{quest.name} can be bought`)
				end
			end
		end
	end,
	["quests give enough trust for every level, but it takes trading too"] = function()
		for _, trader in Traders.list do
			local trust = 0
			for _, quest in Quests.list do
				trust += if quest.trader == trader.id then quest.reward.trust else 0
			end
			assert(trust >= Traders.TRUST[4], `{trader.id}: {trust}`)
			assert(Traders.level(trader.id, 60, trust, 0) == 1, "without trading too")
			assert(Traders.level(trader.id, 60, 0, 1e9) == 1, "trust can be bought")
		end
	end,
	["everything quests ask for can be found or bought"] = function()
		for _, trader in Traders.list do
			for _, quest in Quests.offered(trader.id) do
				for _, task in quest.tasks do
					local def = task.item and Items.get(task.item)
					assert(task.item == nil or (def and def.price > 0), quest.id)
				end
			end
		end
	end,
}
