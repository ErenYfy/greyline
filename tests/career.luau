--!strict
-- Plays through somebody's first hours without the game itself: raid after
-- raid, with the real loot, prices, quests, levels and insurance. How often
-- people get out and what they hit is a guess, one for each sort of player.
-- tools/career.luau prints it, tests/career.spec.luau keeps it in bounds.
local harness = require("./harness")
local street = require("./street")
local town = require("./town")
local Body = harness.shared("Health/Body")
local Daily = harness.shared("Progress/Daily")
local Deals = harness.shared("Traders/Deals")
local Here = harness.shared("Map/Here")
local Hideout = harness.shared("Hideout")
local Injuries = harness.shared("Health/Injuries")
local Insurance = harness.shared("Economy/Insurance")
local Inventory = harness.shared("Inventory")
local Items = harness.shared("Items")
local Kinds = harness.shared("Ai/Kinds")
local AiKit = harness.shared("Ai/Kit")
local Kit = harness.shared("Inventory/Kit")
local Market = harness.shared("Economy/Market")
local Mastery = harness.shared("Progress/Mastery")
local Levels = harness.shared("Progress/Levels")
local LootRoll = harness.shared("Inventory/LootRoll")
local Quests = harness.shared("Progress/Quests")
local Skills = harness.shared("Progress/Skills")
local Smith = require("./smith")
local Spots = harness.shared("Progress/Spots")
local Traders = harness.shared("Traders")
local Zones = harness.shared("Progress/Zones")

local Vector3 = harness.Vector3

local career = {}

-- What a gun to order costs with the parts of a second level trader, by quest.
local costs: { [string]: number } = {}
local cheap: { [string]: boolean } = {}
for _, trader in Traders.list do
	for _, offer in Traders.offers(trader.id) do
		cheap[offer.item] = cheap[offer.item] or (offer.quests == nil and offer.level <= 3)
	end
end
for _, quest in Quests.list do
	for _, task in quest.tasks do
		if task.kind == "build" then
			costs[quest.id] = Traders.value(Smith.build(task, task.item, function(id)
				return cheap[id] == true
			end))
		end
	end
end
-- One gun of each sort, for quests that want a kill with it.
local PICKS = {
	pistol = "p9_warden",
	smg = "bh9_cicada",
	shotgun = "m12_harrow",
	rifle = "ar556_sentry",
	marksman = "sr308_longrun",
	bolt = "vm91_ploughman",
	machinegun = "lmg556_anvil",
}

export type Sort = {
	out: number, -- how often they get out alive with plain gear
	kills: number, -- enemies a raid
	players: number, -- other players a raid
	heads: number, -- share of kills to the head
	-- Places searched in a minute. Without stopping it is four to five (tools/worth);
	-- the rest of the time they listen, wait, fight and get away.
	quick: number,
	insures: boolean,
	minutes: number?, -- leaves after so long; else 14 to 26
	poor: boolean?, -- always goes with the free gear, and never spends on better
}

career.sorts = {
	new = { out = 0.34, kills = 9, players = 0.3, heads = 0.15, quick = 2.9, insures = false, minutes = 11 },
	usual = { out = 0.36, kills = 12, players = 0.7, heads = 0.25, quick = 3.1, insures = true, minutes = 11 },
	good = { out = 0.47, kills = 15, players = 1.2, heads = 0.4, quick = 3.3, insures = true, minutes = 11 },
} :: { [string]: Sort }

-- What one hour of play looks like from outside.
export type Hour = {
	level: number,
	worth: number, -- Marks and everything else in the stash and worn
	marks: number,
	trust: { [string]: number }, -- trader levels
	quests: number, -- finished, without the daily ones
	open: number, -- quests taken or waiting to be taken
	rooms: number, -- hideout levels built or being built
}
-- Something new to look at or to use. `at` is minutes played.
export type News = {
	at: number,
	kind: "level" | "market" | "trader" | "room" | "gun",
	what: string,
	level: number,
}
export type Life = {
	hours: { Hour },
	raids: number,
	outs: number,
	broke: number, -- raids started with the free gear after the first
	dry: number, -- the longest time without a level, a quest or a trader level, in minutes
	idle: number, -- raids started without a single quest
	earned: { quests: number, loot: number }, -- Marks
	xp: { quests: number, raids: number },
	spent: number,
	built: number, -- Marks for the hideout, and for things it needs
	news: { News }, -- everything that opened, in order
	slow: { [string]: number }, -- quests that took more than ten raids
	took: { [string]: number }, -- raids for each finished quest
	stuck: { [string]: number }, -- and for those still open at the end
	each: { { worth: number, marks: number, built: number, out: boolean, level: number } }, -- after every raid
	food: Food,
}
-- What hunger and thirst did.
export type Food = {
	meals: number, -- bought at home
	paid: number, -- Marks for them
	inside: number, -- things eaten in a raid because it was that or going hungry
	low: number, -- raids that ended with less than a third of either
	found: number, -- food and drink brought home
}

local START = 60000 -- as in server/Saves
local DAY = 86400
local PURSE = 40000 -- Marks nobody builds with
local START_ROOMS = 1 -- the stash is there from the start
local PLAY = 2 * 3600 -- seconds played on one day
local LOBBY = 5 * 60 -- between two raids
local HOURLY = 3600
local MEAL = 4000 -- Marks for bandages, food and rounds
local TRADERS = { "quartermaster", "ilse", "tinker", "broker" }
local SLOTS = { "armor", "helmet", "rig", "backpack" }
local HEAVIEST = 28 -- kg of finds

-- The new town, with everything in it that can be searched (tests/town).
type Area = {
	zone: any,
	at: any,
	points: { town.Spot },
	spots: { [string]: boolean },
	danger: number,
	near: { number },
}
local PLACES = "station_street,miners_flats,station"
local TOWN = {
	{ zone = "street", danger = 0.4, near = { 2, 5 } },
	{ zone = "square", danger = 0.4, near = { 3, 4, 5 } },
	{ zone = "station", danger = 0.5, near = { 2, 4 } },
	{ zone = "goods_yard", danger = 0.6, near = { 2, 3, 6 } },
	{ zone = "upper_street", danger = 0.35, near = { 1, 2 } },
	{ zone = "flats_way", danger = 0.45, near = { 4, 7 } },
	{ zone = "miners_flats", danger = 0.5, near = { 6, 6 } },
}
local areas: { Area } = {}
Here.set(function(name)
	return if name == "Places" then PLACES else nil
end)
for _, one in TOWN do
	local zone = Zones.get(one.zone)
	local box = zone.box
	local middle = Vector3.new((box.x[1] + box.x[2]) / 2, 0, (box.z[1] + box.z[2]) / 2)
	table.insert(areas, {
		zone = zone,
		at = Here.at(zone.part) * middle,
		points = {},
		spots = {},
		danger = one.danger,
		near = one.near,
	})
end
-- Each spot belongs to the first of them it is in, or else to the closest.
for _, spot in Spots.list do
	local at = Spots.at(spot)
	local best, nearest = nil, math.huge
	for _, id in { 4, 2, 3, 5, 6, 1, 7 } do
		local area = areas[id]
		if area.zone.part ~= spot.part then
			continue
		end
		local far = if Zones.holds(area.zone, at) then -1 else (area.at - at).Magnitude
		if far < nearest then
			best, nearest = area, far
		end
	end
	assert(best, spot.id).spots[spot.id] = true
end
for _, spot in town do
	local at = Vector3.new(spot.at[1], spot.at[2], spot.at[3])
	local best, nearest = nil, math.huge
	for _, id in { 4, 2, 3, 5, 6, 1, 7 } do
		local far = if Zones.holds(areas[id].zone, at) then -1 else (areas[id].at - at).Magnitude
		if far < nearest then
			best, nearest = areas[id], far
		end
	end
	table.insert((best :: Area).points, spot)
end
Here.set(function()
	return nil
end)

local function cells(item: any): number
	local def = Items.get(item.id)
	return def.size.w * def.size.h
end

local function room(item: any?): number
	local total = 0
	for _, grid in if item then Items.get(item.id).grids or {} else {} do
		total += grid.w * grid.h
	end
	return total
end

local function worthOf(item: any): number
	return if item.id == "marks" then Inventory.count(item) else Traders.value(item) * 0.5
end

function career.play(sort: Sort, hours: number, seed: number): Life
	Here.set(function(name)
		return if name == "Places" then PLACES else nil
	end)
	local random = street.dice(seed)
	local made = 0
	local function uid(): string
		made += 1
		return `c{made}`
	end
	local function some(average: number): number
		return math.floor(average * (0.4 + 1.2 * random()) + random())
	end

	local stash = Inventory.new("@stash_4", uid()) -- so no life ends in tidying up
	local person = Inventory.new("@person", uid())
	local first = Inventory.new("marks", uid())
	first.count = START
	Inventory.add(stash, first)
	local progress = Quests.new()
	local hideout = Hideout.new()
	local account = { stash = stash, traders = {}, progress = progress }
	local coming: { { at: number, items: { any } } } = {}
	local played, unix = 0, 20000 * DAY
	local life: Life = {
		hours = {},
		raids = 0,
		outs = 0,
		broke = 0,
		dry = 0,
		idle = 0,
		earned = { quests = 0, loot = 0 },
		xp = { quests = 0, raids = 0 },
		spent = 0,
		built = 0,
		slow = {},
		news = {},
		took = {},
		stuck = {},
		each = {},
		food = { meals = 0, paid = 0, inside = 0, low = 0, found = 0 },
	}
	local hunger = Injuries.new()
	local shot: { [string]: number } = {} -- kills by gun
	local taken: { [string]: number } = {} -- raid in which a quest was taken
	local freshAt = 0
	local function fresh()
		life.dry = math.max(life.dry, played - freshAt)
		freshAt = played
	end
	local function note(kind: any, what: string, level: number)
		table.insert(life.news, { at = played / 60, kind = kind, what = what, level = level })
	end
	local function trustOf(id: string): number
		return Deals.level(account.traders[id], progress, id)
	end
	local known: { [string]: number } = {}
	for _, trader in TRADERS do
		known[trader] = 1
	end
	local function traded(trader: string)
		if trustOf(trader) > known[trader] then
			known[trader] = trustOf(trader)
			fresh()
			note("trader", trader, known[trader])
		end
	end
	local function gain(amount: number, from: "quests" | "raids")
		local before = Quests.level(progress)
		local more = if from == "raids" then amount * Hideout.help(hideout, "xp") else amount
		progress.xp += more
		life.xp[from] += more
		local now = Quests.level(progress)
		if now > before then
			fresh()
			note("level", "you", now)
			if before < Market.LEVEL and now >= Market.LEVEL then
				note("market", "market", 1)
			end
			for _, trader in TRADERS do
				if trustOf(trader) > known[trader] then
					known[trader] = trustOf(trader)
					note("trader", trader, known[trader])
				end
			end
		end
	end
	local function marks(): number
		return Deals.has(stash, "marks")
	end

	-- Buys it where it's for sale. Crowns are bought for it when they're needed.
	local function buy(id: string, most: number): boolean
		for _, trader in TRADERS do
			for _, offer in Traders.offers(trader) do
				if offer.item == id and offer.price and offer.worth <= most then
					if
						not Deals.open(account.traders[trader], progress, offer)
						or marks() < offer.worth * 1.1
					then
						continue
					end
					if offer.currency == "crowns" and id ~= "crowns" then
						local missing = offer.price - Deals.has(stash, "crowns")
						if missing > 0 and Deals.buy(account, "broker", "crowns", missing, unix, uid) then
							continue
						end
					end
					if Deals.buy(account, trader, offer.id, 1, unix, uid) == nil then
						life.spent += offer.worth
						traded(trader)
						return true
					end
				end
			end
		end
		return false
	end

	-- What somebody can do after this many hours isn't played, only guessed.
	local function who(): any
		local saved = {}
		for _, def in Skills.list do
			saved[def.id] =
				{ points = Skills.start(math.min(20, math.floor(played / HOURLY * 1.2))), day = 0 }
		end
		return { skills = saved, trust = trustOf }
	end

	-- The next levels they could build now if they had the things: not more than
	-- 70 % of what they have besides the money for the next raid.
	local function plans(): { { id: string, step: any } }
		local list, me, now = {}, who(), marks() - PURSE
		for _, one in Hideout.list do
			local step = Hideout.next(hideout, one.id)
			if step and step.marks <= now * 0.7 and Hideout.blocked(hideout, one.id, me) == nil then
				table.insert(list, { id = one.id, step = step })
			end
		end
		table.sort(list, function(a, b): boolean
			return if a.step.marks == b.step.marks then a.id < b.id else a.step.marks < b.step.marks
		end)
		return list
	end

	local function build()
		for id, ready in table.clone(hideout.work) do
			if ready <= unix and Hideout.finish(hideout, stash, id, unix) == nil then
				stash.id = "@stash_4"
				fresh()
				note("room", id, Hideout.level(hideout, id))
			end
		end
		for _, plan in plans() do
			if plan.step.marks > (marks() - PURSE) * 0.7 then
				break
			end
			for _, need in plan.step.goods do
				while
					Deals.has(stash, need.id) < need.count
					and Items.get(need.id).price * need.count < marks() * 0.35
				do
					local before = marks()
					if not buy(need.id, 1e9) then
						break
					end
					life.built += before - marks()
				end
			end
			if Hideout.build(hideout, stash, plan.id, unix, who()) == nil then
				life.built += plan.step.marks
				life.spent += plan.step.marks
				fresh()
			end
		end
	end

	-- Things quests still want, by id, and by sort for "any medicine".
	local function wanted(): { [string]: number }
		local wants: { [string]: number } = {}
		local running = Quests.running(progress)
		for _, quest in Quests.list do
			if Quests.status(progress, quest) == "open" then
				table.insert(running, quest)
			end
		end
		for _, quest in running do
			for _, task in quest.tasks do
				if task.kind == "give" or task.kind == "place" then
					local key = if task.any then `any {task.any}` else task.item
					wants[key] = (wants[key] or 0) + (task.count or 1)
				elseif task.kind == "photo" then
					wants[Quests.CAMERA] = 1
				end
			end
		end
		-- And what the next level of every room takes, also while there is no money for it.
		for _, one in Hideout.list do
			local step = Hideout.next(hideout, one.id)
			for _, need in if step then step.goods else {} do
				wants[need.id] = (wants[need.id] or 0) + need.count
			end
		end
		return wants
	end
	local function anyOf(item: any): string
		local def = Items.get(item.id)
		return `any {def.goods or (if def.medical
			then "medical"
			elseif def.food then "food"
			elseif def.magazine then "magazine"
			else "")}`
	end

	local function sell()
		local keep = wanted()
		keep.marks, keep.crowns = math.huge, 0
		local sorted: { [string]: { string } } = {}
		for _, placed in stash.grids[1] do
			local item = placed.item
			local count = Inventory.count(item)
			if (keep[item.id] or 0) >= count then
				keep[item.id] -= count
				continue
			elseif item.found and (keep[anyOf(item)] or 0) >= count then
				keep[anyOf(item)] -= count
				continue
			end
			for _, grid in item.grids or {} do
				table.clear(grid) -- empty bags only
			end
			local best, where = 0, nil
			for _, trader in Traders.list do
				local worth = Traders.worth(trader, item)
				if worth and worth > best then
					best, where = worth, trader.id
				end
			end
			if where then
				local list = if item.id == "crowns" then "crowns" else where
				sorted[list] = sorted[list] or {}
				table.insert(sorted[list], item.uid)
			end
		end
		for _, list in { "quartermaster", "ilse", "tinker", "broker", "crowns" } do
			local uids = sorted[list] or {}
			local trader = if list == "crowns" then "broker" else list
			for from = 1, #uids, Deals.MOST_SOLD do
				Deals.sell(
					account,
					trader,
					table.move(uids, from, math.min(#uids, from + Deals.MOST_SOLD - 1), 1, {}),
					unix,
					uid
				)
			end
			traded(trader)
		end
		-- Crowns from this sale.
		local crowns = {}
		for _, placed in stash.grids[1] do
			if placed.item.id == "crowns" then
				table.insert(crowns, placed.item.uid)
			end
		end
		if #crowns > 0 then
			Deals.sell(account, "broker", crowns, unix, uid)
		end
	end

	local function quests()
		Quests.tidy(progress, unix)
		local again = true
		while again do
			again = false
			local all = table.clone(Quests.list)
			for _, daily in Daily.offered(unix) do
				table.insert(all, daily)
			end
			for _, quest in Quests.running(progress) do
				if Daily.get(quest.id) then
					table.insert(all, quest)
				end
			end
			for _, quest in all do
				if Quests.take(progress, quest.id, unix) then
					taken[quest.id] = life.raids
				end
				if Quests.status(progress, quest) == "active" then
					for i, task in quest.tasks do
						local cost = if task.kind == "build" then costs[quest.id] else math.huge
						local counts = progress.quests[quest.id].counts
						if
							counts[i] == 0
							and cost < marks() * 0.5
							and Deals.pay(stash, "marks", cost // 1)
						then
							life.spent += cost
							counts[i] = 1
						end
						-- Things anybody can buy, when it doesn't cost the last Mark.
						if task.kind == "give" and not task.found and not task.any then
							local def = Items.get(task.item)
							while
								def.price * task.count < marks() * 0.3
								and Quests.has(stash, task.item) < task.count
								and buy(task.item, 1e9)
							do
							end
						end
					end
					Quests.give(progress, quest.id, stash)
				end
				local xp = progress.xp
				if Quests.finish(progress, quest.id, stash, uid, Hideout.help(hideout, "reward")) == nil then
					progress.xp = xp
					gain(quest.reward.xp, "quests")
					local record = Deals.record(account, quest.trader, unix)
					record.rep += quest.reward.trust
					life.earned.quests += quest.reward.marks
					life.took[quest.id] = life.raids - (taken[quest.id] or 0)
					if life.raids - (taken[quest.id] or 0) > 10 then
						life.slow[quest.id] = life.raids - taken[quest.id]
					end
					fresh()
					again = true
				end
			end
		end
	end

	-- Dresses up again with a share of the money.
	local function gear()
		person.parts = person.parts or {}
		if Kit.needed(person, stash) then
			if life.raids > 0 and not sort.poor and marks() > 90000 and buy("ar556_sentry", 1e9) then
				for _, id in { "mag_ar556_30", "mag_ar556_30", "mag_ar556_30", "ammo_556_fmj" } do
					buy(id, 1e9)
				end
			else
				Kit.give(person, stash, uid)
				life.broke += if life.raids > 0 then 1 else 0
			end
		end
		if person.parts.primary == nil then
			local gun = nil
			for _, placed in stash.grids[1] do
				local def = Items.get(placed.item.id)
				if def.gun and table.find(def.slots, "primary") then
					gun = placed.item
				end
			end
			if gun then
				Inventory.remove(stash, gun.uid)
				Inventory.put(person, gun, { holder = person.uid, slot = "primary" })
			end
		end
		local purse = if sort.poor then 0 else marks() * 0.12
		for _, slot in SLOTS do
			if person.parts[slot] == nil then
				local best = nil
				for _, trader in TRADERS do
					for _, offer in Traders.offers(trader) do
						local def = Items.get(offer.item)
						if
							offer.price
							and table.find(def.slots, slot)
							and offer.worth <= purse
							and (best == nil or offer.worth > best.worth)
							and Deals.open(account.traders[trader], progress, offer)
						then
							best = offer
						end
					end
				end
				if best and buy(best.item, 1e9) then
					local bought = Inventory.first(stash, best.item)
					Inventory.remove(stash, bought.uid)
					Inventory.put(person, bought, { holder = person.uid, slot = slot })
				end
			end
		end
		local price = math.min(MEAL, marks())
		Deals.pay(stash, "marks", price)
		life.spent += price
		if sort.insures then
			local open, cost = Insurance.open(person, 1)
			if cost < marks() * 0.1 and Deals.pay(stash, "marks", cost) then
				life.spent += cost
				for _, item in open do
					item.insured = 1
				end
			end
		end
	end

	-- Has a meal made when it is worth a word. Food itself is only eaten in raids.
	local function eat()
		local now = Injuries.now(hunger, unix, 1)
		hunger = { at = unix, parts = {}, energy = now.energy, water = now.water }
		local price = Injuries.price(hunger)
		if price > 0 and Deals.pay(stash, "marks", price) then
			life.food.meals += 1
			life.food.paid += price
			life.spent += price
			hunger = Injuries.new()
		end
	end

	local function raid()
		life.raids += 1
		local tasks: { { task: any, quest: any, index: number } } = {}
		local running = Quests.running(progress)
		life.idle += if #running == 0 then 1 else 0
		for _, quest in running do
			local counts = progress.quests[quest.id].counts
			for i, task in quest.tasks do
				if counts[i] < Quests.needed(task) then
					table.insert(tasks, { task = task, quest = quest, index = i })
				end
			end
		end
		-- They go where most of their quests are, and through a place next to it:
		-- the town is small.
		local best, most = math.floor(random() * #areas) + 1, 0
		for i, one in areas do
			local here = 0
			for _, wants in tasks do
				local zone = wants.task.zone or wants.task.from
				local spot = wants.task.spot and one.spots[wants.task.spot]
				here += if spot or zone == one.zone.id then 1 + random() else 0
			end
			if here > most then
				best, most = i, here
			end
		end
		local area = areas[best]
		local way = { area, areas[area.near[math.floor(random() * #area.near) + 1]] }
		local function inside(id: string?): boolean
			local zone = id and Zones.get(id)
			if zone == nil then
				return true
			end
			for _, one in way do
				local box = zone.box
				local middle = Vector3.new((box.x[1] + box.x[2]) / 2, 15, (box.z[1] + box.z[2]) / 2)
				if zone == one.zone or Zones.holds(one.zone, Here.at(zone.part) * middle) then
					return true
				end
			end
			return false
		end
		local function middle(id: string?): any
			local zone = id and Zones.get(id)
			if zone == nil then
				return area.at
			end
			local box = zone.box
			return Here.at(zone.part)
				* Vector3.new(
					(box.x[1] + box.x[2]) / 2,
					if box.y then (box.y[1] + box.y[2]) / 2 else 0,
					(box.z[1] + box.z[2]) / 2
				)
		end
		local safe = 0
		for _, slot in { "armor", "helmet" } do
			local def = person.parts[slot] and Items.get(person.parts[slot].id)
			safe += if def and def.armor then def.armor.class * 0.012 else 0
		end
		-- People learn: a few percent over the first ten hours.
		local alive = random() < sort.out + safe + math.min(0.08, life.raids * 0.003) - area.danger * 0.06
		local minutes = if sort.minutes
			then sort.minutes * (0.8 + 0.4 * random())
			elseif alive then 14 + 12 * random()
			else 4 + 14 * random()
		local share = minutes / 20

		local killed = {}
		local gun = person.parts.primary and person.parts.primary.id
		local function learn()
			if gun then
				local had = shot[gun] or 0
				shot[gun] = had + 1
				if Mastery.levelOf(had + 1) > Mastery.levelOf(had) then
					fresh()
					note("gun", gun, Mastery.levelOf(had + 1))
				end
			end
		end
		for _ = 1, some(sort.kills * share) do
			table.insert(killed, "drifter")
			learn()
			local head = random() < sort.heads
			gain(Levels.kill("drifter", head), "raids")
			local at = way[if random() < 0.65 then 1 else 2].at
			local wearing = if random() < 0.5 then Quests.MINER else nil
			Quests.count(progress, {
				kind = "kill",
				who = "drifter",
				head = head,
				with = "gun",
				at = at,
				far = 4 + 30 * random() ^ 2,
				wearing = wearing,
			})
		end
		for _ = 1, some(sort.players * share) do
			table.insert(killed, "player")
			learn()
			gain(Levels.kill("player", false), "raids")
			Quests.count(progress, {
				kind = "kill",
				who = "player",
				head = random() < sort.heads,
				with = "gun",
				at = area.at,
				far = 25,
			})
		end
		-- Hiding, fetching and taking pictures costs time, so it is only a few a raid.
		local errands = if alive then 3 else 1
		for _, wants in tasks do
			local task = wants.task
			if
				task.kind == "kill"
				and (task.with or task.gun or task.far or task.night or task.quiet or task.near or task.from or Kinds.all[task.who])
				and inside(task.zone)
				and inside(task.from)
				and random() < sort.kills * 0.12
			then
				Quests.count(progress, {
					kind = "kill",
					who = if Kinds.all[task.who] then task.who else "drifter",
					head = task.head == true,
					with = task.with or "gun",
					at = middle(task.zone),
					from = middle(task.from),
					quiet = task.quiet,
					gun = PICKS[task.gun or "rifle"],
					far = task.far or task.near,
					night = task.night,
				})
			elseif
				task.kind == "fetch"
				and errands > 0
				and (way[1].spots[task.spot] or way[2].spots[task.spot])
				and random() < 0.8
			then
				errands -= 1
				Quests.pick(progress, { quest = wants.quest, task = wants.index })
			elseif
				(task.kind == "place" or task.kind == "photo")
				and errands > 0
				and (way[1].spots[task.spot] or way[2].spots[task.spot])
				and random() < (if alive then 0.85 else 0.4)
			then
				local id = if task.kind == "place" then task.item else Quests.CAMERA
				if Quests.has(stash, id) > 0 or buy(id, marks() * 0.5) then
					if task.kind == "place" then
						Inventory.remove(stash, Inventory.first(stash, id).uid)
					end
					errands -= 1
					progress.quests[wants.quest.id].counts[wants.index] = 1
				end
			end
		end

		local finds: { any } = {}
		-- Others were here too: a third is already empty.
		local places: { town.Spot } = {}
		for _, one in way do
			for _, spot in one.points do
				if random() < spot.open * 0.67 then
					table.insert(places, spot)
				end
			end
		end
		for _ = 1, math.floor(minutes * sort.quick * (0.6 + 0.4 * random())) do
			if #places == 0 then
				break
			end
			local spot = table.remove(places, math.floor(random() * #places) + 1) :: town.Spot
			local space = spot.space
			if space then
				local item = LootRoll.at(spot.kind, uid, random, Vector3.new(space[1], space[2], space[3]))
				table.insert(finds, item)
			else
				for _, item in street.things(street.fill(spot.kind, random)) do
					table.insert(finds, item)
				end
			end
		end
		for _ = 1, some(sort.kills * share * 0.7) do
			local body, gun = AiKit.make(Kinds.get("drifter"), area.danger, random, uid)
			table.insert(finds, gun)
			for _, slot in SLOTS do
				local worn = body.parts[slot]
				for _, grid in if worn then worn.grids or {} else {} do
					for _, placed in grid do
						table.insert(finds, placed.item)
					end
					table.clear(grid)
				end
				if worn then
					table.insert(finds, worn)
				end
			end
		end

		Quests.home(progress, alive)
		local body = Injuries.body(hunger)
		body.energy -= Body.ENERGY_USE * minutes * 60
		body.water -= Body.WATER_USE * minutes * 60
		for _, need in { "energy", "water" } do
			if body[need] < 10 then
				life.food.inside += 1
				body[need] = math.max(body[need], 0) + 45
			elseif body[need] < 33 then
				life.food.low += 1
			end
		end
		local home = unix + minutes * 60
		hunger = Injuries.after(if alive then body else nil, Quests.level(progress), home)
		hunger.parts = {} -- wounds are paid for below
		if alive then
			life.outs += 1
			local seek = wanted()
			local rank: { [any]: number } = {}
			for _, item in finds do
				local worth = worthOf(item) / cells(item)
				-- What they would have to buy counts for more than what it sells for.
				rank[item] = if seek[item.id] or seek[anyOf(item)] then worth * 3 else worth
			end
			table.sort(finds, function(a: any, b: any): boolean
				return if rank[a] == rank[b] then a.uid < b.uid else rank[a] > rank[b]
			end)
			local through = Levels.through(minutes * 60, killed)
			local free = room(person.parts.rig) + room(person.parts.backpack) + 4 - 8
			local kilos, brought = 0, 0
			for _, item in finds do
				local w = Inventory.weight(item)
				if cells(item) <= free and kilos + w <= HEAVIEST then
					free, kilos = free - cells(item), kilos + w
					brought += Traders.value(item)
					life.food.found += if Items.get(item.id).food then 1 else 0
					if through then
						Inventory.unfind(item)
					end
					Inventory.add(stash, item)
				end
			end
			life.earned.loot += brought * 0.5
			gain(Levels.out(through, brought), "raids")
			local exits = {}
			for _, wants in tasks do
				if wants.task.kind == "extract" and wants.task.exit then
					table.insert(exits, wants.task.exit)
				end
			end
			-- The way out a quest wants is often shut, or too far away.
			local exit = if random() < 0.5 then "bus_stop" else "west_line"
			if #exits > 0 and random() < 0.6 then
				exit = exits[math.floor(random() * #exits) + 1]
			end
			Quests.count(progress, { kind = "extract", exit = exit })
		else
			local covered = Insurance.covered(person, 1)
			local kept = Inventory.death(person, uid)
			local back = {}
			for _, item in Insurance.lost(covered, kept, {}) do
				if random() < 0.6 then -- the rest was looted
					table.insert(back, item)
				end
			end
			-- Treated right away, like most would.
			local treat = Injuries.price(Injuries.after(nil, Quests.level(progress), unix))
			if Deals.pay(stash, "marks", treat) then
				life.spent += treat
			end
			table.insert(coming, { at = unix + Insurance.TAKES, items = back })
			person = kept
		end
		local before = played
		local took = minutes * 60 + LOBBY
		played += took
		unix += took
		if played // PLAY > before // PLAY then
			unix += DAY - PLAY
		end
		for i = #coming, 1, -1 do
			if coming[i].at <= unix then
				for _, item in coming[i].items do
					Inventory.add(stash, item)
				end
				table.remove(coming, i)
			end
		end
	end

	local function owned(): number
		local worth = 0
		for _, placed in stash.grids[1] do
			worth += worthOf(placed.item)
		end
		for _, item in person.parts or {} do
			worth += worthOf(item)
		end
		return worth
	end

	while played < hours * HOURLY do
		local outs = life.outs
		quests()
		build()
		eat()
		sell()
		gear()
		raid()
		quests()
		table.insert(life.each, {
			worth = owned(),
			marks = marks(),
			built = life.built,
			out = life.outs > outs,
			level = Quests.level(progress),
		})
		while #life.hours < played // HOURLY and #life.hours < hours do
			local trust, finished, open = {}, 0, 0
			for _, id in TRADERS do
				trust[id] = trustOf(id)
			end
			for _, quest in Quests.list do
				local status = Quests.status(progress, quest)
				finished += if status == "done" then 1 else 0
				open += if status == "open" or status == "active" then 1 else 0
			end
			local built = 0
			for _, one in Hideout.list do
				built += Hideout.level(hideout, one.id) + (if hideout.work[one.id] then 1 else 0)
			end
			table.insert(life.hours, {
				level = Quests.level(progress),
				worth = owned(),
				marks = marks(),
				trust = trust,
				quests = finished,
				open = open,
				rooms = built - START_ROOMS,
			})
		end
	end
	life.dry = math.max(life.dry, played - freshAt) / 60
	(life :: any).at = { hideout = hideout, stash = stash, who = who(), marks = marks() }
	for _, quest in Quests.running(progress) do
		life.stuck[quest.id] = life.raids - (taken[quest.id] or 0)
	end
	Here.set(function() -- as it was, for the specs after this one
		return nil
	end)
	return life
end

-- The middle of many lives, for each number in one.
function career.middle(lives: { Life }, get: (life: Life) -> number): number
	local all = {}
	for _, life in lives do
		table.insert(all, get(life))
	end
	table.sort(all)
	return all[#all // 2 + 1]
end

return career
