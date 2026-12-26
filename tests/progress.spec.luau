--!strict
-- Player levels, the quests and their rules, and the quest screen.
local harness = require("./harness")
local Daily = harness.shared("Progress/Daily")
local Extracts = harness.shared("Raid/Extracts")
local Inventory = harness.shared("Inventory")
local Items = harness.shared("Items")
local Levels = harness.shared("Progress/Levels")
local Awards = harness.shared("Progress/Awards")
local PlayerLayout = harness.shared("Progress/PlayerLayout")
local QuestLayout = harness.shared("Progress/QuestLayout")
local Needs = harness.shared("Progress/Needs")
local Quests = harness.shared("Progress/Quests")
local Sheet = harness.shared("Menu/Sheet")
local Record = harness.shared("Progress/Record")
local Skills = harness.shared("Progress/Skills")
local Spots = harness.shared("Progress/Spots")
local Zones = harness.shared("Progress/Zones")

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
		assert(Levels.out(60, 0) < Levels.out(600, 0))
		assert(Levels.out(600, 50000) > Levels.out(600, 0))
		assert(Levels.out(600, 1e9) == Levels.out(600, 1e8), "one rich raid gives no end of experience")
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
		local progress = at(20)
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
		local progress = at(20)
		finished(progress, "qm_first")
		finished(progress, "broker_deposit")
		Quests.take(progress, "qm_return", NOW)
		Quests.take(progress, "broker_toll", NOW)
		assert(#Quests.count(progress, { kind = "extract", exit = "rail_tunnel" }) == 1)
		assert(#Quests.count(progress, { kind = "extract", exit = "south_checkpoint" }) == 2)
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
		local progress = at(4)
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
					== "Take a picture at the foot of the water tower"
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
		local step = Quests.placing(progress, "gas_garage")[1]
		assert(Quests.ready(person, step.quest.tasks[1]) and Quests.place(progress, step, person))
		assert(person.parts.special1 == nil and not Quests.ready(person, step.quest.tasks[1]))
	end,
	["a kill in the wrong part of the map doesn't count for one"] = function()
		local progress = at(4)
		finished(progress, "qm_return")
		assert(Quests.take(progress, "qm_town", NOW))
		local event = kill("drifter")
		event.area = "Rail yard"
		assert(#Quests.count(progress, event) == 0)
		event.area = "Town centre"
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
	["a spot counts as built when the map has it"] = function()
		local there: { [string]: boolean } = {}
		local zones: { [string]: boolean } = {}
		for _, area in harness.shared("Map").areas do
			zones[area.zone] = true
			for _, mark in area.build().marks do
				if mark.tag == "QuestSpot" then
					there[mark.attributes.Id] = true
				end
			end
		end
		for _, zone in Zones.list do
			assert(zone.built == (zones[zone.area] == true), `set built for {zone.id} in Progress/Zones`)
		end
		for _, spot in Spots.list do
			assert(spot.built == (there[spot.id] == true), `set built for {spot.id} in Progress/Spots`)
		end
	end,
	["leaving something needs the thing and the place"] = function()
		local progress = at(5)
		finished(progress, "ilse_bandages")
		finished(progress, "ilse_meals")
		Quests.take(progress, "ilse_shop", NOW)
		assert(#Quests.placing(progress, "gas_garage") == 0)
		local step = Quests.placing(progress, "gas_shop")[1]
		assert(not Quests.place(progress, step, stash()))
		local person = stash({ { id = "medkit_pocket" } })
		assert(Quests.place(progress, step, person) and Quests.has(person, "medkit_pocket") == 0)
		assert(#Quests.placing(progress, "gas_shop") == 0)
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
		assert(#QuestLayout.list(progress, "today", NOW + DAY) >= 5)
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
	["awards are read off what somebody has done"] = function()
		local new = Quests.new()
		assert(next(Awards.reached(new)) == nil)
		local raid: any = { outcome = "extracted", time = 600, kills = 10, found = 250000 }
		Record.raid(new.record, raid)
		Record.kill(new.record, "foreman", true, 160 * Record.STUDS)
		local got = Awards.reached(new)
		for _, id in { "out_1", "found_250", "raid_10", "boss_1", "far_150" } do
			assert(got[id], id)
		end
		assert(not got.out_25 and not got.boss_all and not got.far_300)
		local ids = {}
		for _, award in Awards.list do
			assert(not ids[award.id], award.id)
			ids[award.id] = true
			local now = Awards.at(award, new)
			assert(now <= award.goal)
		end
	end,
	["the quest screen fits on every window and its buttons work"] = function()
		for _, size in { { 1920, 1080 }, { 1366, 768 }, { 1024, 768 }, { 3840, 2160 } } do
			local progress = at(20)
			local names: { [string]: boolean } = {}
			for _, tab in QuestLayout.tabs do
				for _, quest in QuestLayout.list(progress, tab.id, NOW) do
					local view = {
						width = size[1],
						height = size[2],
						unix = NOW,
						progress = progress,
						stash = stash({ { id = "bandage", found = true } }),
						tab = tab.id,
						chosen = quest.id,
						news = { "Level 21" },
					}
					for _, e in QuestLayout.solve(view) do
						assert(e.x >= 0 and e.y >= 0 and e.x + e.w <= size[1], e.text)
						assert(e.y + e.h <= size[2], `{quest.id}: {e.text} is {e.y + e.h}`)
						if e.action then
							names[e.action.name] = true
						end
					end
					if Quests.status(progress, quest) == "open" then
						Quests.take(progress, quest.id, NOW)
					end
				end
			end
			assert(names.take and names.tab and names.choose and names.go)
		end
		local loading = QuestLayout.solve({
			width = 1366,
			height = 768,
			unix = NOW,
			progress = nil,
			stash = nil,
			tab = "ilse",
			chosen = nil,
			news = {},
		})
		assert(Sheet.at(loading, 0, 0) == nil)
	end,
}
