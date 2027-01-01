--!strict
-- Player levels, the quests and their rules, and the quest screen.
local harness = require("./harness")
harness.shared("Features").quests = true -- how they work once the story is there
local Daily = harness.shared("Progress/Daily")
local Extracts = harness.shared("Raid/Extracts")
local Here = harness.shared("Map/Here")
local Growth = harness.shared("Progress/Growth")
local Inventory = harness.shared("Inventory")
local Items = harness.shared("Items")
local Levels = harness.shared("Progress/Levels")
local Awards = harness.shared("Progress/Awards")
local PlayerLayout = harness.shared("Progress/PlayerLayout")
local QuestLayout = harness.shared("Progress/QuestLayout")
local Measure = harness.shared("Gunsmith/Measure")
local Orders = harness.shared("Progress/Orders")
local Smith = require("./smith")
local Traders = harness.shared("Traders")
local Set = harness.shared("Menu/Set")
local Needs = harness.shared("Progress/Needs")
local Quests = harness.shared("Progress/Quests")
local Sheet = harness.shared("Menu/Sheet")
local Record = harness.shared("Progress/Record")
local Skills = harness.shared("Progress/Skills")
local Spots = harness.shared("Progress/Spots")
local Zones = harness.shared("Progress/Zones")
local Vector3 = harness.Vector3

-- What the bosses carry. Quests for one hide until it's in the game.
local TROPHIES = {
	foreman_watch = true,
	dispatcher_log = true,
	brother_tags = true,
	ferry_token = true,
	burial_ledger = true,
}

local NOW = 1_800_000_000
local DAY = 86400

local TOWN = "station_street,miners_flats,station"

local uids = 0
local function newUid(): string
	uids += 1
	return `u{uids}`
end

local function stash(items: { { id: string, count: number?, found: boolean? } }?): any
	local root = Inventory.new("@stash", "stash")
	for _, wanted in items or {} do
		local item = Inventory.new(wanted.id, newUid())
		item.count = wanted.count or item.count
		item.found = wanted.found
		assert(Inventory.add(root, item) == nil, wanted.id)
	end
	return root
end

local function at(level: number): any
	local progress = Quests.new()
	progress.xp = Levels.start(level)
	return progress
end

local function finished(progress: any, id: string)
	progress.quests[id] = { counts = {}, done = true }
end

-- The parts of the map there are, as Workspace would say it.
local function on(places: string)
	Here.set(function(name)
		return if name == "Places" then places else nil
	end)
end

on(TOWN)

local function kill(who: string, head: boolean?, with: string?): any
	return { kind = "kill", who = who, head = head == true, with = with or "shot" }
end

local function all(): { any }
	local list = table.clone(Quests.list)
	for day = 0, 60 do
		for _, quest in Daily.offered(NOW + day * DAY) do
			table.insert(list, quest)
		end
	end
	return list
end

return {
	["every award has a picture of a thing that exists"] = function()
		local Awards = harness.shared("Progress/Awards")
		local Items = harness.shared("Items")
		local used = {}
		for _, award in Awards.list do
			local id = Awards.pictures[award.id]
			assert(id and Items.get(id), award.id)
			assert(not used[id], `{id} twice`)
			used[id] = true
		end
	end,

	["levels take more and more, and stop at the top"] = function()
		assert(Levels.of(0).level == 1)
		local before = 0
		for level = 1, Levels.MAX - 1 do
			local now = Levels.of(Levels.start(level))
			assert(now.level == level and now.into == 0 and now.needed > before)
			assert(Levels.of(Levels.start(level + 1) - 1).level == level)
			before = now.needed
		end
		local top = Levels.of(1e9)
		assert(top.level == Levels.MAX and top.needed == 0)
	end,
	["running to the nearest exit pays less than a real raid"] = function()
		assert(Levels.out(true, 0) < Levels.out(false, 0))
		assert(Levels.out(false, 50000) > Levels.out(false, 0))
		assert(Levels.out(false, 1e9) == Levels.out(false, 1e8), "one rich raid gives no end of experience")
		assert(Levels.out(true, 1e6) == Levels.out(true, 0), "running through teaches nothing about loot")
		assert(Levels.through(200, {}) and Levels.through(419, { "drifter" }), "in and out")
		assert(not Levels.through(420, {}), "long enough")
		assert(not Levels.through(60, { "drifter", "drifter" }), "they fought")
		assert(not Levels.through(60, { "player" }), "they fought another player")
		assert(Levels.kill("foreman", false) > Levels.kill("player", false))
		assert(Levels.kill("player", true) > Levels.kill("player", false))
	end,
	["every quest can be done and says something"] = function()
		for _, quest in all() do
			assert(Quests.get(quest.id), quest.id)
			assert(#quest.tasks > 0 and #quest.text > 0 and quest.reward.xp > 0, quest.id)
			for _, line in quest.text do
				assert(#line <= 70, `{quest.id}: too long for the screen`)
			end
			if quest.after then
				local after = Quests.get(quest.after)
				assert(after and after.trader == quest.trader and after.level <= quest.level, quest.id)
			end
			for _, task in quest.tasks do
				assert(not string.find(Quests.words(task), "nil") and Quests.needed(task) >= 1)
				if task.kind == "kill" then
					assert(task.who == "enemy" or Quests.who[task.who], quest.id)
					assert(task.zone == nil or Zones.get(task.zone), quest.id)
				elseif task.kind == "extract" then
					assert(task.exit == nil or Extracts.get(task.exit), quest.id)
				elseif task.kind == "photo" then
					assert(Spots.get(task.spot), quest.id)
				elseif task.kind == "fetch" then
					assert(Spots.get(task.spot).at and Items.get(task.item) and #task.name > 0, quest.id)
				else
					assert(Items.get(task.item) or TROPHIES[task.item], `{quest.id}: no item {task.item}`)
					assert(task.kind ~= "place" or Spots.get(task.spot), quest.id)
				end
			end
			for _, line in quest.reward.items or {} do
				assert(Items.get(line.id), `{quest.id}: no item {line.id}`)
			end
		end
	end,
	["every quest of the list can be reached by finishing the others"] = function()
		local progress = at(Levels.MAX)
		local left = 0
		for _ = 1, #Quests.list do
			left = 0
			for _, trader in { "quartermaster", "ilse", "tinker", "broker" } do
				for _, quest in Quests.offered(trader) do
					if Quests.status(progress, quest) == "open" then
						finished(progress, quest.id)
					elseif Quests.status(progress, quest) == "locked" then
						left += 1
					end
				end
			end
		end
		assert(left == 0)
	end,
	["a quest waits for its level and for the one before"] = function()
		local progress = at(1)
		assert(not Quests.take(progress, "qm_return", NOW), "without the first one")
		finished(progress, "qm_first")
		assert(not Quests.take(progress, "qm_clean", NOW), "at level 1")
		assert(Quests.take(progress, "qm_return", NOW))
		assert(not Quests.take(progress, "qm_return", NOW), "twice")
		assert(not Quests.take(progress, "qm_first", NOW), "again")
		assert(not Quests.take(at(60), "ilse_pharmacy", NOW), "the map has no pharmacy yet")
	end,
	["things for a running quest are marked until there are enough"] = function()
		for _, quest in Quests.list do
			for i, task in quest.tasks do
				if task.kind == "give" and task.item then
					local progress = Quests.new()
					local item = { uid = "x", id = task.item, found = true }
					assert(not Needs.marked(progress, item), "not taken yet")
					progress.quests[quest.id] = { counts = table.create(#quest.tasks, 0) }
					assert(Needs.marked(progress, item), quest.id)
					assert(string.find(Needs.lines(progress, item)[1], quest.name, 1, true))
					item.found = nil
					assert(Needs.marked(progress, item) == not task.found)
					progress.quests[quest.id].counts[i] = Quests.needed(task)
					item.found = true
					local more = false
					for j, other in quest.tasks do
						more = more or (j ~= i and Quests.wants(other, item))
					end
					assert(Needs.marked(progress, item) == more)
				end
			end
		end
	end,
	["only the right kills count"] = function()
		local progress = at(35)
		for _, id in { "qm_first", "qm_clean", "qm_guards" } do
			finished(progress, id)
		end
		progress.quests.qm_clean = nil
		assert(Quests.take(progress, "qm_clean", NOW))
		assert(#Quests.count(progress, kill("drifter")) == 0)
		assert(#Quests.count(progress, kill("player", true)) == 0)
		assert(Quests.count(progress, kill("guard", true))[1].count == 1)
		finished(progress, "qm_clean")
		progress.quests.qm_quiet = nil
		assert(Quests.take(progress, "qm_quiet", NOW))
		assert(#Quests.count(progress, kill("drifter", true)) == 0)
		assert(#Quests.count(progress, kill("drifter", false, "melee")) == 1)
		assert(#Quests.count(progress, kill("drifter", false, "melee")) == 1)
		assert(#Quests.count(progress, kill("drifter", false, "melee")) == 0, "more than needed")
		assert(Quests.status(progress, Quests.get("qm_quiet")) == "ready")
	end,
	["ways out count, any or a certain one"] = function()
		local progress = at(35)
		finished(progress, "qm_first")
		finished(progress, "broker_deposit")
		Quests.take(progress, "qm_return", NOW)
		Quests.take(progress, "broker_toll", NOW)
		assert(#Quests.count(progress, { kind = "extract", exit = "west_line" }) == 1)
		assert(#Quests.count(progress, { kind = "extract", exit = "roadblock" }) == 2)
		assert(#Quests.running(progress) == 2)
	end,
	["handing in takes only what fits, and a part is fine"] = function()
		local progress = at(1)
		Quests.take(progress, "ilse_bandages", NOW)
		local used = Inventory.new("bandage", "used")
		used.uses, used.found = 0.5, true
		local box = stash({
			{ id = "bandage", found = true },
			{ id = "bandage" },
			{ id = "tourniquet" },
		})
		Inventory.add(box, used)
		assert(Quests.give(progress, "ilse_bandages", box) == 1)
		assert(Quests.give(progress, "ilse_bandages", box) == 0)
		assert(Quests.has(box, "bandage") == 1 and Inventory.contains(box, "used"))
		assert(Quests.finish(progress, "ilse_bandages", box, newUid) == "not done")
		assert(Quests.give(progress, "nothing", box) == 0)
	end,
	["any medicine means any, and the cheapest goes first"] = function()
		local progress = at(1)
		Quests.take(progress, "ilse_bandages", NOW)
		local box = stash({
			{ id = "surgery_kit", found = true },
			{ id = "splint", found = true },
			{ id = "water_bottle", found = true },
			{ id = "tourniquet" },
			{ id = "tourniquet", found = true },
		})
		assert(Quests.give(progress, "ilse_bandages", box) == 2)
		assert(Quests.has(box, "surgery_kit") == 1 and Quests.has(box, "splint") == 0)
		assert(Quests.has(box, "tourniquet") == 1 and Quests.has(box, "water_bottle") == 1)
	end,
	["the last quest needs one of every trader"] = function()
		local progress = at(Levels.MAX)
		local last = Quests.get("ilse_truth")
		finished(progress, last.after)
		assert(#Quests.before(progress, last) == 3)
		for _, id in last.also do
			finished(progress, id)
		end
		assert(#Quests.before(progress, last) == 0)
	end,
	["things not found in a raid go first, and stacks are split"] = function()
		local progress = at(35)
		finished(progress, "qm_first")
		finished(progress, "qm_return")
		Quests.take(progress, "qm_restock", NOW)
		local box = stash({
			{ id = "ammo_556_fmj", count = 60, found = true },
			{ id = "ammo_556_fmj", count = 60 },
			{ id = "ammo_556_fmj", count = 60 },
			{ id = "ammo_556_fmj", count = 40, found = true },
		})
		assert(Quests.has(box, "ammo_556_fmj") == 220 and Quests.has(box, "ammo_556_fmj", true) == 100)
		assert(Quests.give(progress, "qm_restock", box) == 180)
		assert(Quests.has(box, "ammo_556_fmj") == 40 and Quests.has(box, "ammo_556_fmj", true) == 40)
	end,
	["nothing is taken off a gun"] = function()
		local progress = at(2)
		Quests.take(progress, "tinker_magazines", NOW)
		local box = stash()
		local rifle = Inventory.new("ar556_sentry", "rifle")
		local mag = Inventory.new("mag_ar556_30", "mag")
		mag.found = true
		rifle.parts = { magazine = mag }
		Inventory.add(box, rifle)
		assert(Quests.give(progress, "tinker_magazines", box) == 0 and rifle.parts.magazine == mag)
	end,
	["the reward comes once, all of it or nothing"] = function()
		local progress = at(1)
		Quests.take(progress, "qm_first", NOW)
		for _ = 1, 3 do
			Quests.count(progress, kill("drifter"))
		end
		local full = stash()
		while Inventory.add(full, Inventory.new("splint_alu", newUid())) == nil do
		end
		while Inventory.add(full, Inventory.new("bandage", newUid())) == nil do
		end
		local before = progress.xp
		assert(Quests.finish(progress, "qm_first", full, newUid) == "space")
		assert(progress.xp == before and Quests.has(full, "marks") == 0)
		local box = stash()
		assert(Quests.finish(progress, "qm_first", box, newUid) == nil)
		local reward = Quests.get("qm_first").reward
		assert(Quests.has(box, "marks") == reward.marks and Quests.has(box, "ammo_556_fmj") == 60)
		assert(progress.xp == before + reward.xp and Quests.done(progress, "qm_first"))
		assert(Quests.finish(progress, "qm_first", box, newUid) == "not done")
	end,
	["a picture takes the camera in a special slot, and keeps it"] = function()
		local progress = Quests.new()
		progress.quests.broker_pictures = { counts = { 0, 0, 0 } }
		local steps = Quests.placing(progress, "water_tower")
		assert(
			#steps == 1
				and Quests.words(steps[1].quest.tasks[1])
					== "Take a picture at the iron door of the water tower"
		)
		local person, camera = Inventory.new("@person", "me"), Inventory.new("field_camera", "camera")
		assert(Inventory.add(person, camera) == nil)
		assert(not Quests.place(progress, steps[1], person), "it's only in a pocket")
		assert(Inventory.remove(person, "camera"))
		person.parts = { special2 = camera }
		assert(Quests.place(progress, steps[1], person) and person.parts.special2 == camera)
		assert(
			progress.quests.broker_pictures.counts[1] == 1 and #Quests.placing(progress, "water_tower") == 0
		)
	end,
	["a beacon goes from a special slot to its place"] = function()
		local progress = Quests.new()
		progress.quests.tinker_signal = { counts = { 0, 0 } }
		local person = Inventory.new("@person", "me")
		person.parts = { special1 = Inventory.new("signal_beacon", "beacon") }
		local step = Quests.placing(progress, "line_hut")[1]
		assert(Quests.ready(person, step.quest.tasks[1]) and Quests.place(progress, step, person))
		assert(person.parts.special1 == nil and not Quests.ready(person, step.quest.tasks[1]))
	end,
	["a kill in the wrong part of the map doesn't count for one"] = function()
		local progress = at(35)
		finished(progress, "qm_return")
		assert(Quests.take(progress, "qm_town", NOW))
		local event = kill("drifter")
		event.at = Vector3.new(16, 1, -30)
		assert(#Quests.count(progress, event) == 0)
		event.at = Vector3.new(16, 1, 130)
		assert(#Quests.count(progress, event) == 1)
	end,
	["what can't be done yet isn't offered, nor what comes after it"] = function()
		for _, trader in { "quartermaster", "ilse", "tinker", "broker" } do
			for _, quest in Quests.offered(trader) do
				for _, task in quest.tasks do
					assert(task.kind ~= "kill" or task.who ~= "ferryman" or Zones.lives("ferryman"))
				end
				assert(quest.after == nil or table.find(Quests.offered(trader), Quests.get(quest.after)))
			end
		end
	end,
	["every quest can be finished in the new town"] = function()
		for _, quest in Quests.list do
			assert(Quests.possible(quest.id), `{quest.id} can't be done in the new town`)
		end
	end,
	["each map only has quests that can be finished there"] = function()
		for places, least in
			{
				station_street = 30,
				["station_street,miners_flats"] = 36,
				[TOWN] = 80,
			}
		do
			on(places)
			local progress, offered = at(Levels.MAX), 0
			for _, trader in Traders.list do
				local open = 0
				for _, quest in Quests.offered(trader.id) do
					offered += 1
					open += if quest.level <= 5 then 1 else 0
					for _, task in quest.tasks do
						local spot, zone =
							task.spot and Spots.get(task.spot), task.zone and Zones.get(task.zone)
						local exit = task.exit and Extracts.get(task.exit)
						assert(spot == nil or Here.has(spot.part), quest.id)
						assert(zone == nil or Here.has(zone.part), quest.id)
						assert(exit == nil or Here.has(exit.part or Here.OLD), quest.id)
					end
				end
				assert(open >= 3, `{trader.name} has too little to start with on "{places}"`)
			end
			assert(offered >= least, `{offered} quests on "{places}"`)
			-- What can't be finished can't be taken by asking for it either.
			assert(Quests.take(progress, "qm_street", NOW) == false, "before the first one")
			finished(progress, "qm_first")
			assert(Quests.take(progress, "qm_street", NOW))
		end
		on("station_street")
		assert(not Zones.lives("foreman") and not Zones.lives("cordon") and Zones.lives("miner"))
		Here.set(function(name)
			return if name == "Chart" then "station_street" elseif name == "Foes" then "cordon" else nil
		end)
		assert(Here.has("station_street") and not Here.has(Here.OLD) and Zones.lives("cordon"))
		on(TOWN)
		assert(Zones.lives("foreman") and Zones.lives("miner"))
	end,
	["a part of the map that was moved takes its places along"] = function()
		local spot, zone = Spots.get("flat_clock"), Zones.get("miners_flats")
		local away = harness.CFrame.new(300, 5, -100) * harness.CFrame.Angles(0, math.rad(90), 0)
		Here.set(function(name)
			return if name == "Places" then "miners_flats" elseif name == "At_miners_flats" then away else nil
		end)
		assert((Spots.at(spot) - away * spot.at).Magnitude < 1e-3)
		assert(Zones.holds(zone, Spots.at(spot)) and not Zones.holds(zone, spot.at))
		on(TOWN)
		on("station_street")
		assert(not Zones.holds(zone, spot.at), "it isn't there")
		on(TOWN)
	end,
	["a kill has to be made the way it was asked for"] = function()
		local progress = at(35)
		local function count(id: string, change: { [string]: any }): number
			progress.quests = { [id] = { counts = { 0 } } }
			local event = kill("drifter")
			for key, value in change do
				event[key] = value
			end
			return #Quests.count(progress, event)
		end
		assert(count("qm_pump", { gun = "m12_harrow" }) == 1)
		assert(count("qm_pump", { gun = "ar556_sentry" }) == 0 and count("qm_pump", {}) == 0)
		assert(count("qm_far", { far = 25 }) == 1 and count("qm_far", { far = 24.9 }) == 0)
		assert(count("qm_far", {}) == 0, "a grenade has no distance")
		assert(count("qm_night", { night = true }) == 1 and count("qm_night", { night = false }) == 0)
		assert(count("qm_bolt", { gun = "vd98_boreal", far = 60 }) == 1)
		assert(count("qm_bolt", { gun = "vd98_boreal", far = 10 }) == 0)
		on("station_street")
		assert(count("qm_shift", { wearing = "uniform_miner_or" }) == 1)
		assert(count("qm_shift", { wearing = "uniform_drifter_work" }) == 0)
		assert(count("qm_street", { at = Vector3.new(60, 3, 15) }) == 1)
		assert(count("qm_street", { at = Vector3.new(400, 3, 15) }) == 0)
		on(TOWN)
	end,
	["close, quiet, from a lookout and all in one raid"] = function()
		local progress = at(35)
		local function count(id: string, task: number, change: { [string]: any }): number
			progress.quests = { [id] = { counts = { 9, 9, 9 } } }
			progress.quests[id].counts[task] = 0
			local event = kill("drifter")
			for key, value in change do
				event[key] = value
			end
			return #Quests.count(progress, event)
		end
		local flats = Spots.at(Spots.get("flat_clock"))
		assert(count("ilse_names", 1, { at = flats, far = 11 }) == 1)
		assert(
			count("ilse_names", 1, { at = flats, far = 13 }) == 0
				and count("ilse_names", 1, { at = flats }) == 0
		)
		assert(count("tinker_voice", 2, { quiet = true }) == 1 and count("tinker_voice", 2, {}) == 0)
		local loft = Vector3.new(116, 14, -30)
		assert(count("qm_loft", 2, { from = loft, at = Vector3.zero }) == 1)
		assert(count("qm_loft", 2, { from = loft - Vector3.new(0, 9, 0), at = loft }) == 0)
		progress.quests = { qm_veteran = { counts = { 0, 0, 0 } } }
		local counts = progress.quests.qm_veteran.counts
		for _ = 1, 4 do
			Quests.count(progress, kill("drifter"))
		end
		Quests.home(progress, true)
		assert(counts[2] == 0, "only four of five in that raid")
		for _ = 1, 5 do
			Quests.count(progress, kill("drifter"))
		end
		Quests.home(progress, false)
		assert(counts[2] == 5)
	end,
	["a thing from a room counts once it is out"] = function()
		on("station_street")
		local progress = at(35)
		finished(progress, "broker_deposit")
		assert(Quests.take(progress, "broker_till", NOW))
		assert(#Quests.finding(progress, "bus_shelter") == 0)
		local step = Quests.finding(progress, "market")[1]
		Quests.pick(progress, step)
		Quests.pick(progress, step)
		assert(Quests.holds(progress, "broker_till", 1) and #Quests.finding(progress, "market") == 0)
		assert(#Quests.home(progress, false) == 0 and #Quests.finding(progress, "market") == 1, "died")
		Quests.pick(progress, step)
		Quests.tidy(progress, NOW)
		assert(not Quests.holds(progress, "broker_till", 1), "the server went down")
		Quests.pick(progress, step)
		assert(#Quests.home(progress, true) == 1)
		assert(Quests.status(progress, Quests.get("broker_till")) == "ready")
		assert(#Quests.finding(progress, "market") == 0 and progress.quests.broker_till.held == nil)
		on(TOWN)
	end,
	["every gun a quest orders can be built from what is sold, for less than it pays"] = function()
		local level: { [string]: number } = {}
		for _, trader in Traders.list do
			for _, offer in Traders.offers(trader.id) do
				if offer.wants == nil and offer.quests == nil then
					level[offer.item] = math.min(level[offer.item] or 9, offer.level)
				end
			end
		end
		local orders = 0
		for _, quest in Quests.list do
			for _, task in quest.tasks do
				if task.kind == "build" then
					orders += 1
					local gun = Smith.build(task, task.item, function(id)
						return (level[id] or 9) <= 3
					end)
					assert(gun, `{quest.id}: nobody can build that`)
					assert(not Orders.fits(
						task,
						Smith.new(task.item, function()
							return true
						end)
					), "as sold")
					assert(Orders.fits(task, gun))
					gun.issued = true
					assert(not Orders.fits(task, gun), "free guns aren't paid for")
					gun.issued = nil
					local cost = Traders.value(gun)
					assert(cost < quest.reward.marks, `{quest.id} costs {cost}`)
					assert(cost > quest.reward.marks * 0.3, `{quest.id} is a present: {cost}`)
				end
			end
		end
		assert(orders == 5)
	end,
	["the cheapest gun that will do is handed in, never one that is worn"] = function()
		local progress = at(35)
		finished(progress, "tinker_magazines")
		assert(Quests.take(progress, "tinker_order1", NOW))
		local task = Quests.get("tinker_order1").tasks[1]
		local function sold(): boolean
			return true
		end
		local good, plain = Smith.build(task, "p9_warden", sold), Smith.new("p9_warden", sold)
		local dear = Smith.build(task, "hn57_wisp", sold)
		local box = stash()
		assert(Inventory.add(box, plain) == nil)
		assert(Orders.pick(task, box) == nil and Quests.give(progress, "tinker_order1", box) == 0)
		assert(Inventory.add(box, dear) == nil and Inventory.add(box, good) == nil)
		assert(Orders.pick(task, box) == good and #Orders.all(task, box) == 2)
		-- A chosen one goes instead, but only if it will do.
		assert(Orders.pick(task, box, dear.uid) == dear and Orders.pick(task, box, plain.uid) == nil)
		assert(Quests.give(progress, "tinker_order1", box, plain.uid) == 0)
		assert(Quests.give(progress, "tinker_order1", box) == 1)
		assert(not Inventory.contains(box, good.uid) and Inventory.contains(box, dear.uid))
		assert(Quests.give(progress, "tinker_order1", box) == 0, "a second one")
		local person = Inventory.new("@person", "me")
		person.parts = { pistol = dear }
		assert(Orders.pick(task, person) == nil)
		for _, term in Orders.terms(task, dear) do
			assert(term.met, term.text)
		end
		assert(Measure.kinds(dear).light)
	end,
	["the gun for an order is picked, and asked for twice"] = function()
		local progress, box = at(35), stash()
		finished(progress, "tinker_magazines")
		Quests.take(progress, "tinker_order1", NOW)
		local task = Quests.get("tinker_order1").tasks[1]
		local function sold(): boolean
			return true
		end
		local cheap, dear = Smith.build(task, "p9_warden", sold), Smith.build(task, "hn57_wisp", sold)
		assert(Inventory.add(box, cheap) == nil and Inventory.add(box, dear) == nil)
		local function actions(more: any): { [string]: { any } }
			local view: any = {
				width = 1920,
				height = 1080,
				unix = NOW,
				progress = progress,
				stash = box,
				filter = "all",
				chosen = "tinker_order1",
				scroll = 0,
				news = {},
			}
			for key, value in more do
				view[key] = value
			end
			local found: { [string]: { any } } = {}
			for _, e in (QuestLayout.solve(view)) do
				if e.action then
					found[e.action.name] = found[e.action.name] or {}
					table.insert(found[e.action.name], e.action.arg or true)
				end
			end
			return found
		end
		local first = actions({})
		assert(#first.gun == 2 and first.sure and first.hand == nil and first.give == nil)
		assert(actions({ sure = true }).hand[1].gun == cheap.uid)
		assert(actions({ sure = true, gun = dear.uid }).hand[1].gun == dear.uid)
		assert(actions({ sure = true, gun = "gone" }).hand[1].gun == cheap.uid)
	end,
	["leaving something needs the thing and the place"] = function()
		local progress = at(35)
		finished(progress, "ilse_bandages")
		finished(progress, "ilse_meals")
		Quests.take(progress, "ilse_shop", NOW)
		assert(#Quests.placing(progress, "line_hut") == 0)
		local step = Quests.placing(progress, "garden_hut")[1]
		assert(not Quests.place(progress, step, stash()))
		local person = stash({ { id = "medkit_pocket" } })
		assert(Quests.place(progress, step, person) and Quests.has(person, "medkit_pocket") == 0)
		assert(#Quests.placing(progress, "garden_hut") == 0)
	end,
	["daily quests change every day and end the day after"] = function()
		local today, tomorrow = Daily.offered(NOW), Daily.offered(NOW + DAY)
		assert(#today == 4 and today[1].id ~= tomorrow[1].id)
		assert(#today[2].id > 0 and today[2].tasks[1].item ~= tomorrow[2].tasks[1].item)
		local progress = at(Daily.LEVEL)
		assert(not Quests.take(at(1), today[1].id, NOW))
		assert(Quests.take(progress, today[1].id, NOW) and Quests.take(progress, today[4].id, NOW))
		assert(not Quests.take(progress, tomorrow[1].id, NOW), "tomorrow's")
		assert(not Quests.take(progress, today[2].id, NOW + DAY), "yesterday's")
		Quests.tidy(progress, NOW + DAY)
		assert(progress.quests[today[1].id], "gone too early")
		local daily = QuestLayout.daily(progress, NOW + DAY)
		assert(#daily == 5 and daily[5].id == today[1].id)
		assert(QuestLayout.shown(progress, "all", nil, today[1].id, NOW + DAY).id == today[1].id)
		assert(QuestLayout.shown(progress, "all", nil, today[2].id, NOW + DAY).id ~= today[2].id, "ran out")
		Quests.tidy(progress, NOW + 2 * DAY)
		assert(progress.quests[today[1].id] == nil)
		Quests.tidy(progress, NOW + 9 * DAY)
		assert(next(progress.quests) == nil)
	end,
	["the weekly quest changes on Monday"] = function()
		for day = 0, 200 do
			local seen: { [string]: boolean } = {}
			for _, quest in Daily.offered(NOW + day * DAY) do
				assert(not seen[quest.name], quest.name)
				seen[quest.name] = true
			end
		end
		for day = 0, 13 do
			local unix = NOW + day * DAY
			local changed = Daily.offered(unix)[4].id ~= Daily.offered(unix + DAY)[4].id
			-- 1 January 1970 was a Thursday; Lua counts Sunday as 1.
			local monday = os.date("!*t", unix + DAY).wday == 2
			assert(changed == monday)
		end
		local day, week = Daily.left(NOW)
		assert(day > 0 and day <= DAY and week >= day and week <= 7 * DAY)
	end,
	["old and broken quests are forgotten"] = function()
		local progress = at(1)
		finished(progress, "a_quest_we_removed")
		finished(progress, "day99999999_9")
		finished(progress, "qm_first")
		Quests.tidy(progress, NOW)
		assert(progress.quests.qm_first and next(progress.quests, "qm_first") == nil)
	end,
	["the record remembers the best raids and the last few"] = function()
		local record = Record.new()
		Record.kill(record, "drifter", true, 357)
		Record.kill(record, "player", false)
		for i = 1, Record.LAST + 2 do
			local out = i ~= 5
			Record.raid(record, {
				outcome = if out then "extracted" else "died",
				exit = if out then "Rail Tunnel" else nil,
				time = 600,
				kills = i,
				found = if out then 1000 * i else 99999,
			})
		end
		local enemies, players = Record.killed(record)
		assert(enemies == 1 and players == 1 and record.heads == 1 and record.farthest == 100)
		assert(record.raids == Record.LAST + 2 and record.outs == record.raids - 1)
		assert(record.bestStreak == 7 and record.streak == 7 and record.bestFound == 12000)
		assert(#record.last == Record.LAST and record.last[1].kills == record.raids)
	end,
	["a run through is neither survived nor died"] = function()
		local record = Record.new()
		local function out(through: boolean?)
			Record.raid(
				record,
				{ outcome = "extracted", exit = "Gate", time = 60, kills = 0, found = 900, through = through }
			)
		end
		out()
		out(true)
		assert(record.raids == 2 and record.outs == 1 and record.streak == 1 and record.through == 1)
		out()
		assert(record.bestStreak == 2 and record.last[2].through)
	end,
	["the player page fits on every window, new and well used"] = function()
		local old = at(Levels.MAX)
		for _, quest in Quests.list do
			finished(old, quest.id)
		end
		for _, def in Skills.list do
			old.skills[def.id] = { points = Skills.start(Skills.MAX), day = 0 }
		end
		for _, who in { "player", "drifter", "nils", "undertaker" } do
			old.record.kills[who] = 12345
		end
		old.record.seconds = 4e6
		old.record.guns = { ar556_sentry = 12345, vk47_bastion = 39, p9_warden = 1 }
		for _ = 1, Record.LAST do
			local raid: any = { outcome = "extracted", exit = "South Checkpoint", time = 2100, kills = 30 }
			raid.found = 1234567
			Record.raid(old.record, raid)
		end
		for _, size in { { 1920, 1080 }, { 1366, 768 }, { 1024, 768 }, { 3840, 2160 } } do
			for _, progress in { Quests.new(), old } do
				local view: any =
					{ width = size[1], height = size[2], name = "Longest_Name_Of_All", marks = 5 }
				view.progress = progress
				view.boards = { level = {} }
				for i = 1, 15 do
					view.boards.level[i] = { name = "Longest_Name_Of_All", value = 12345678, me = i == 3 }
				end
				for _, tab in PlayerLayout.tabs do
					view.tab = tab.id
					for _, e in PlayerLayout.solve(view) do
						assert(e.x >= 0 and e.y >= 0 and e.x + e.w <= size[1] + 1, e.text)
						assert(e.y + e.h <= size[2] + 1, `{e.text} at {size[1]}`)
					end
				end
			end
		end
	end,
	["your soldier stands between the tabs and their name, beside the numbers"] = function()
		for _, size in { { 1920, 1080 }, { 1920, 941 }, { 1280, 720 }, { 1821, 1366 }, { 3440, 1440 } } do
			local width, height = size[1], size[2]
			local shot = PlayerLayout.soldier(width, height)
			local tall = (shot.bottom - shot.top) * height
			local left, right = shot.x * width - tall * 0.38, shot.x * width + tall * 0.38
			assert(tall > height * 0.4 and left >= 0)
			local sheet =
				PlayerLayout.solve({ width = width, height = height, name = "Me", progress = Quests.new() })
			local tabs, most = 0, 0
			for _, e in sheet do
				most = if e.y > 70 then math.max(most, if e.line then e.x + e.w else 0) else most
				local aside = e.x >= right or e.x + e.w <= left
				local apart = e.y + e.h <= shot.top * height or e.y >= shot.bottom * height
				assert(e.text == nil or aside or apart, `{e.text} is on the soldier`)
				tabs += if e.action and e.action.name == "playerTab" then 1 else 0
			end
			assert(tabs == #PlayerLayout.tabs, "the other tabs, and the way to all awards")
			assert(width > 2000 or most >= width - 40 * math.min(width / 1920, height / 1080), "free space")
		end
	end,
	["a skill says how long it can rest"] = function()
		local saved: any = { medic = { points = Skills.start(12), day = 10 } }
		saved.hands = { points = Skills.start(20), day = 10 }
		assert(Skills.rest(saved, "medic", 10) == 3 and Skills.rest(saved, "medic", 12) == 1)
		assert(Skills.rest(saved, "medic", 40) == 0)
		assert(Skills.rest(saved, "hands", 40) == nil and Skills.rest(saved, "recoil", 40) == nil)
	end,
	["what a raid taught is told against how one went in"] = function()
		local progress = at(5)
		progress.skills.recoil = { points = Skills.start(3) - 4, day = 0 }
		progress.skills.search = { points = Skills.start(6) + 10, day = 0 }
		progress.record.guns = { vk47_bastion = 9 }
		Quests.take(progress, "qm_first", 0)
		local mark = Growth.mark(progress)
		local none = Growth.since(mark, progress)
		assert(#none.skills + #none.guns + #none.quests == 0, "nothing happened yet")
		progress.skills.recoil.points += 8
		progress.skills.search.points += 40
		for i = 1, 3 do
			Record.kill(progress.record, "drifter", false, 50, if i == 1 then "vk47_bastion" else "p9_warden")
			Quests.count(progress, { kind = "kill", who = "drifter", with = "shot" } :: any)
		end
		local new = Growth.since(mark, progress)
		assert(#new.skills == 2 and new.skills[1].name == "Recoil control" and new.skills[1].up)
		assert(new.skills[1].value == "Level 3" and new.skills[1].from == 0 and new.skills[1].to > 0)
		assert(new.skills[2].value == "Level 6" and not new.skills[2].up)
		assert(new.skills[2].from > 0 and new.skills[2].to > new.skills[2].from)
		assert(new.guns[1].value == "Level 2" and new.guns[2].value == "+2 kills", new.guns[2].value)
		assert(#new.quests == 1 and new.quests[1].value == "Goals done" and new.quests[1].to == 1)
		progress.record.guns.vk47_bastion = 9999
		assert(Growth.since(mark, progress).guns[1].to == 1, "no level comes after the last")
	end,
	["awards are read off what somebody has done"] = function()
		local new = Quests.new()
		assert(next(Awards.reached(new)) == nil)
		-- On the first day getting out alive comes first, and one of each kind is enough.
		local near, have = Awards.nearest(new)
		assert(near[1].award.id == "out_1" and have == 0)
		local kinds = {}
		for _, each in near do
			local kind = string.match(each.award.id, "^(.-)_") :: string
			assert(not kinds[kind] and each.share >= 0 and each.share < 1, each.award.id)
			kinds[kind] = true
		end
		local raid: any = { outcome = "extracted", time = 600, kills = 10, found = 250000 }
		Record.raid(new.record, raid)
		Record.kill(new.record, "foreman", true, 40 * Record.STUDS)
		local got = Awards.reached(new)
		for _, id in { "out_1", "found_250", "raid_10", "boss_1", "far_30" } do
			assert(got[id], id)
		end
		assert(not got.out_25 and not got.boss_all and not got.far_45)
		local ids = {}
		for _, award in Awards.list do
			assert(not ids[award.id], award.id)
			ids[award.id] = true
			local now = Awards.at(award, new)
			assert(now <= award.goal)
		end
	end,
	["a quest says where it takes you and how far it is"] = function()
		assert(Quests.where(Quests.get("qm_first")) == "Anywhere")
		assert(Quests.where(Quests.get("qm_town")) == "Railway station")
		assert(Quests.where(Quests.get("qm_station")) == "Railway station")
		assert(Quests.where(Quests.get("ilse_brothers")) == "Miners' flats")
		assert(Quests.where(Quests.get("broker_ferryman")) == "Several places")
		assert(Quests.where(Quests.get("broker_toll")) == "Roadblock")
		assert(Quests.where(Quests.get("ilse_tally")) == "Station Street")
		assert(Quests.where(Quests.get("tinker_bus")) == "Several places")
		assert(Quests.where(Quests.get("ilse_clock")) == "Miners' flats")
		local progress = at(35)
		local quest = Quests.get("qm_station")
		assert(Quests.share(progress, quest) == 0)
		progress.quests.qm_station = { counts = { 1, 2, 0 } }
		assert(math.abs(Quests.share(progress, quest) - 0.5) < 1e-9)
		finished(progress, "qm_station")
		assert(Quests.share(progress, quest) == 1)
	end,
	["the quest table is filtered, and what needs you comes first"] = function()
		local progress = at(35)
		finished(progress, "qm_first")
		progress.quests.qm_return = { counts = { 2 } }
		progress.quests.ilse_bandages = { counts = { 1 } }
		local all = QuestLayout.list(progress, "all")
		local here = 0
		for _, quest in Quests.list do
			here += if Quests.possible(quest.id) then 1 else 0
		end
		assert(#all == here and all[1].id == "qm_return" and all[2].id == "ilse_bandages")
		assert(all[#all].id == "qm_first")
		local sum = 0
		for _, filter in { "active", "open", "done" } do
			sum += #QuestLayout.list(progress, filter)
		end
		assert(#QuestLayout.list(progress, "active") == 2 and #QuestLayout.list(progress, "done") == 1)
		assert(sum < #all, "the locked ones are only under all")
		for _, quest in QuestLayout.list(progress, "all", "tinker") do
			assert(quest.trader == "tinker")
		end
		-- One that was just taken stays in view, though it left the filter.
		assert(QuestLayout.shown(progress, "open", nil, "ilse_bandages", NOW).id == "ilse_bandages")
	end,
	["the trader's face stands in its frame on every window"] = function()
		for _, size in { { 1920, 1080 }, { 1920, 941 }, { 1280, 720 }, { 1024, 768 }, { 2560, 1080 } } do
			local w, h = size[1], size[2]
			local shot = QuestLayout.shot(w, h)
			local eye = Set.camera(shot, w / h)
			local half = math.tan(math.rad(shot.field / 2))
			local s = math.min(w / 1920, h / 1080)
			local function seen(y: number): (number, number)
				local at = eye:PointToObjectSpace(Vector3.new(0, y, 0))
				return (1 + at.X / -at.Z / (half * w / h)) / 2 * w, (1 - at.Y / -at.Z / half) / 2 * h
			end
			local left = w - (36 + 740) * s
			for _, y in { 3.2, 5.4 } do
				local px, py = seen(y)
				assert(px > left + 60 * s and px < left + 140 * s, `{px} at {w}`)
				assert(py > 84 * s and py < 316 * s, `{py} at {w}`)
			end
		end
	end,
	["the quest page fits on every window and its buttons work"] = function()
		for _, size in { { 1920, 1080 }, { 1366, 768 }, { 1280, 720 }, { 1024, 768 }, { 3840, 2160 } } do
			local names: { [string]: boolean } = {}
			local function look(progress: any, quest: any, scroll: number): any
				local view: any = {
					width = size[1],
					height = size[2],
					unix = NOW,
					progress = progress,
					stash = stash({ { id = "bandage", found = true } }),
					filter = "all",
					chosen = quest.id,
					scroll = scroll,
					news = { "Level 21" },
				}
				local sheet, window = QuestLayout.solve(view)
				local s = math.min(size[1] / 1920, size[2] / 1080)
				for i, e in sheet do
					local inside = e.within == nil
					assert(e.x >= 0 and e.x + e.w <= size[1], e.text)
					assert(not inside or e.y + e.h <= size[2], `{quest.id}: {e.text} is {e.y + e.h}`)
					-- Letters are never cut off, nor behind the strip along the bottom.
					if e.text and e.look then
						local wide = harness.shared("Menu/Letters").width(e.text, math.floor(e.size + 0.5))
						assert(wide <= e.w + 1.6, `{quest.id}: "{e.text}" is {wide} in {e.w}`)
						if e.x > size[1] / 2 and e.size < 30 * s and e.y < size[2] - 60 * s then
							assert(e.y + e.h <= size[2] - 60 * s, `{quest.id}: {e.text} is too low`)
						end
					end
					if e.action then
						names[e.action.name] = true
						local bottom = if e.within then e.within.bottom else e.y + e.h
						local top = if e.within then math.max(e.y, e.within.top) else e.y
						if e.y + 2 < bottom and e.y + e.h - 2 > top then
							local y = (math.max(e.y, top) + math.min(e.y + e.h, bottom)) / 2
							local _, hit = Sheet.at(sheet, e.x + e.w / 2, y)
							assert(hit == i, `{quest.id}: {e.action.name} can't be hit`)
						end
					end
				end
				return window
			end
			-- Nothing taken yet, and in the middle of everything.
			for _, progress in { at(1), at(35) } do
				local before = {}
				for _, list in { QuestLayout.list(progress, "all"), QuestLayout.daily(progress, NOW) } do
					for _, quest in list do
						table.insert(before, quest)
					end
				end
				for i, quest in before do
					look(progress, quest, i * 40)
					if Quests.status(progress, quest) == "open" then
						Quests.take(progress, quest.id, NOW)
						look(progress, quest, 0)
						for t, task in quest.tasks do
							progress.quests[quest.id].counts[t] = Quests.needed(task)
						end
						local window = look(progress, quest, 1e6)
						assert(window.most > 0 and window.h > 0)
						if i % 2 == 0 then
							finished(progress, quest.id)
						end
					end
				end
			end
			for _, name in { "take", "give", "finish", "filter", "trader", "choose", "go" } do
				assert(names[name], `nothing to {name}`)
			end
		end
		local loading = QuestLayout.solve({
			width = 1366,
			height = 768,
			unix = NOW,
			progress = nil,
			stash = nil,
			filter = "all",
			chosen = nil,
			scroll = 0,
			news = {},
		})
		assert(Sheet.at(loading, 0, 0) == nil)
	end,
}
