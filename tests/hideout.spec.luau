--!strict
-- The hideout: rooms, power, making things. The server part is at the end.
local harness = require("./harness")
local Server = require("./server")
local Extras = harness.shared("Hideout/Extras")
local Gunsmith = harness.shared("Gunsmith")
local arena = require("./arena")
local Gifts = harness.shared("Hideout/Gifts")
local Skills = harness.shared("Progress/Skills")
local Deals = harness.shared("Traders/Deals")
local Errand = harness.shared("Traders/Errand")
local Hideout = harness.shared("Hideout")
local HideoutLayout = harness.shared("Hideout/HideoutLayout")
local Inventory = harness.shared("Inventory")
local Items = harness.shared("Items")
local People = harness.shared("Traders/People")
local Roots = harness.shared("Inventory/Roots")
local Traders = harness.shared("Traders")

local NOW = 1_800_000_000
local HOUR = 3600

local made = 0
local function uid(): string
	made += 1
	return `h{made}`
end

local function stashWith(things: { [string]: number }): any
	local stash = Inventory.new("@stash_4", uid())
	for id, count in things do
		assert(Deals.receive(stash, id, count, uid), id)
	end
	return stash
end

-- Everything any level or recipe asks for, many times over.
local function rich(): any
	local things: { [string]: number } = { marks = 5000000 }
	for _, room in Hideout.list do
		for _, step in room.steps do
			for _, need in step.goods do
				things[need.id] = math.max(things[need.id] or 0, need.count)
			end
		end
	end
	return stashWith(things)
end

local function whole(id: string): number
	return Traders.value(Traders.make(id, uid))
end

-- The least Marks one can cost, also through swaps and through making it.
local function costs(): { [string]: number }
	local least: { [string]: number } = {}
	for _, def in Items.list do
		least[def.id] = if def.price > 0 then whole(def.id) else math.huge
	end
	least.crowns = Traders.offer("broker", "crowns").price
	for _ = 1, 8 do
		local function try(needs: any, gives: any)
			local paid = 0
			for _, need in needs do
				paid += least[need.id] * need.count
			end
			least[gives.id] = math.min(least[gives.id], paid / gives.count)
		end
		for _, swap in People.swaps do
			try(swap.wants, swap.gives)
		end
		for _, recipe in Hideout.recipes do
			try(recipe.needs, recipe.gives)
		end
	end
	return least
end

local function has(sheet: any, action: string, arg: any?): boolean
	for _, e in sheet do
		if e.action and e.action.name == action and (arg == nil or e.action.arg == arg) then
			return true
		end
	end
	return false
end

return {
	["every level of every room does something, and says so"] = function()
		local own = { stash = true, server = true, hatch = true, runner = true, gym = true }
		for _, id in { "range", "trophies", "guns", "gear" } do
			own[id] = true -- more room, or something to do there
		end
		for _, room in Hideout.list do
			local before = ""
			for level, step in room.steps do
				local words = table.concat(Hideout.words(room.id, level), ", ")
				local makes = false
				for _, recipe in Hideout.recipes do
					makes = makes or (recipe.room == room.id and recipe.level == level)
				end
				assert(step.gives ~= "" and (own[room.id] or makes or words ~= before), `{room.id} {level}`)
				before = words
			end
		end
		assert(Hideout.words("door", 1)[1] == "Drifter runs 5% sooner")
		assert(table.find(Hideout.words("wall", 4), "Fuel lasts 25% longer"))
		-- And what it says is so.
		local state, recipe = Hideout.new(), Hideout.recipes[1]
		local slow = Hideout.time(state, recipe)
		state.rooms.light = 3
		assert(math.abs(Hideout.time(state, recipe) - slow * 0.85) <= 1)
	end,
	["something opens every few levels, and never everything at once"] = function()
		local Ahead = harness.shared("Progress/Ahead")
		local level, times = 1, 0
		while true do
			local next = Ahead.after(level)
			if next == nil then
				break
			end
			assert(next.level > level and next.level - level <= 4, next.text)
			assert(not string.find(next.text, ","), next.text)
			level, times = next.level, times + 1
		end
		assert(times == 13 and level == 24)
	end,
	["every room, level and recipe asks for things that exist"] = function()
		for _, room in Hideout.list do
			for level, step in room.steps do
				assert(#step.goods <= 3, "the page has room for three")
				for _, need in step.goods do
					assert(Items.get(need.id) and need.count >= 1, need.id)
				end
				for other, needed in step.rooms or {} do
					assert(Hideout.room(other).steps[needed], other)
				end
				assert(level == 1 or step.marks > room.steps[level - 1].marks, room.id)
			end
			assert(room.makes == nil or #room.makes.every == #room.steps)
		end
		for level = 1, 4 do
			assert(
				Roots[Hideout.stash(level)].grids[1].h
					> (if level > 1 then Roots[Hideout.stash(level - 1)].grids[1].h else 0)
			)
		end
		assert(#Hideout.room("stash").steps == 4)
		for _, recipe in Hideout.recipes do
			assert(Hideout.room(recipe.room).steps[recipe.level] and Items.get(recipe.gives.id), recipe.id)
		end
	end,
	["making something is worth it, but nobody can sell it for more than it cost"] = function()
		local least = costs()
		for id, cost in least do
			local def = Items.get(id)
			for _, trader in Traders.list do
				local item = Traders.make(id, uid)
				local many = math.min(def.stack, 1000)
				item.count = if def.stack > 1 then many else nil
				local quote = Deals.quote(trader, { item })
				if quote then
					local rate = if quote.currency == "crowns" then Items.get("crowns").price * 0.92 else 1
					local back = quote.total * rate / many
					assert(back < cost, `{id}: costs {cost}, {trader.id} pays {back}`)
				end
			end
		end
		for _, recipe in Hideout.recipes do
			local paid = 0
			for _, need in recipe.needs do
				paid += whole(need.id) * need.count
			end
			local worth = whole(recipe.gives.id) * recipe.gives.count
			assert(paid < worth, `{recipe.id}: {paid} for {worth}`)
		end
	end,
	["all rooms can be built to the top, one after the other"] = function()
		local state, now, steps = Hideout.new(), NOW, 0
		local all = 0
		for _, room in Hideout.list do
			all += #room.steps
		end
		for _ = 1, 20 do
			for _, room in Hideout.list do
				if Hideout.next(state, room.id) and Hideout.blocked(state, room.id) == nil then
					local stash = rich()
					assert(Hideout.build(state, stash, room.id, now) == nil, room.id)
					assert(Hideout.build(state, stash, room.id, now) ~= nil, "built twice")
					local ready = state.work[room.id]
					assert(Hideout.finish(state, stash, room.id, ready - 1) ~= nil or ready == now)
					now = math.max(now, ready)
					if state.work[room.id] then
						assert(Hideout.finish(state, stash, room.id, now) == nil)
					end
					steps += 1
				end
			end
		end
		for _, room in Hideout.list do
			assert(Hideout.level(state, room.id) == #room.steps, room.id)
		end
		assert(steps == all - 1 and #Hideout.list == 26, `{steps} of {all}, {#Hideout.list} stations`)
	end,
	["building costs exactly what it says, or nothing"] = function()
		local state = Hideout.new()
		state.rooms = { solar = 1, water = 3 }
		local stash = stashWith({ marks = 20000, wrench_adjust = 1, bolts_box = 1 })
		assert(Hideout.build(state, stash, "workbench", NOW) == "Something is missing")
		do
			-- Just home: part of it is still in the backpack, and only what is missing leaves it.
			local home, step = Inventory.copy(stash), Hideout.next(state, "workbench")
			local function new(id: string): any
				return Inventory.new(id, uid())
			end
			local person, bag = new("@person"), new("daypack")
			person.parts = { backpack = bag }
			for _, need in step.goods do
				for _ = 1, need.count + 1 do
					assert(Inventory.add(bag, new(need.id)) == nil, "no room")
				end
			end
			assert(Inventory.add(home, new(step.goods[1].id)) == nil)
			local marks = new("marks")
			marks.count = step.marks
			assert(Inventory.add(home, marks) == nil)
			local copy =
				{ rooms = table.clone(state.rooms), work = {}, jobs = {}, made = {}, power = state.power }
			setmetatable(copy, { __index = state })
			local stored: { [string]: number } = {}
			for _, need in step.goods do
				stored[need.id] = Deals.has(home, need.id)
			end
			assert(Hideout.build(copy, home, "workbench", NOW, nil, person) == nil)
			for _, need in step.goods do
				local left = Deals.carries(person, need.id)
				local taken = math.max(0, need.count - stored[need.id])
				assert(left == need.count + 1 - taken, `{need.id}: {left} left`)
			end
		end
		assert(Deals.has(stash, "marks") == 20000 and Deals.has(stash, "wrench_adjust") == 1)
		Deals.receive(stash, "pliers", 2, uid)
		assert(Hideout.build(state, stash, "workbench", NOW) == nil)
		local left = 20000 - Hideout.room("workbench").steps[1].marks
		assert(Deals.has(stash, "marks") == left and Deals.has(stash, "wrench_adjust") == 0)
		assert(Deals.has(stash, "pliers") == 1 and Deals.has(stash, "bolts_box") == 1)
		assert(Hideout.build(state, stash, "server", NOW) == "Needs Map table level 2")
	end,
	["things are made, and the tank is filled, with what is still in the backpack"] = function()
		local state = Hideout.new()
		local recipe = Hideout.recipe("fmj")
		state.rooms = { [recipe.room] = recipe.level, generator = 1 }
		state.power.left = 0
		local person, bag = Inventory.new("@person", uid()), Inventory.new("daypack", uid())
		person.parts = { backpack = bag }
		local stash = Inventory.new("@stash", uid())
		for _, need in recipe.needs do
			for _ = 1, need.count do
				assert(Inventory.add(bag, Inventory.new(need.id, uid())) == nil, "no room")
			end
		end
		assert(Hideout.make(state, stash, "fmj", NOW) == "Something is missing")
		assert(Hideout.make(state, stash, "fmj", NOW, person) == nil)
		for _, need in recipe.needs do
			assert(Deals.carries(person, need.id) == 0, need.id)
		end
		assert(Hideout.fuel(state, stash, NOW, person) == "You have no fuel canister")
		assert(Inventory.add(bag, Inventory.new("fuel_canister", uid())) == nil)
		assert(Hideout.fuel(state, stash, NOW, person) == nil)
		assert(Deals.carries(person, "fuel_canister") == 0)
	end,
	["the stash grows with everything in it"] = function()
		local state, stash = Hideout.new(), Inventory.new("@stash", uid())
		assert(Hideout.blocked(state, "stash") == "Needs Air shafts level 1")
		state.rooms.vents = 1
		Deals.receive(stash, "bandage", 5, uid)
		Deals.receive(stash, "marks", Hideout.room("stash").steps[2].marks, uid)
		Deals.receive(stash, "bolts_box", 3, uid)
		Deals.receive(stash, "wrench_adjust", 1, uid)
		assert(Hideout.build(state, stash, "stash", NOW) == nil and stash.id == "@stash")
		assert(Hideout.finish(state, stash, "stash", NOW + HOUR) == nil and stash.id == "@stash_2")
		assert(Deals.has(stash, "bandage") == 5 and #Inventory.repair(stash) == 0)
		assert(
			Deals.receive(stash, "pliers", 10 * 44 - 5, uid) and not Deals.receive(stash, "pliers", 1, uid)
		)
	end,
	["some upgrades ask for skills and for trust"] = function()
		local state, stash = Hideout.new(), rich()
		state.rooms = { vents = 2, generator = 1 }
		local points, level = 0, 1
		local who = {
			skills = { strength = { points = points, day = 0 } },
			trust = function()
				return level
			end,
		}
		assert(Hideout.build(state, stash, "vents", NOW, who) == "Needs Strength level 2")
		who.skills.strength.points = Skills.start(2)
		assert(Hideout.build(state, stash, "vents", NOW, who) == nil)
		state.rooms = { wall = 4, light = 2 }
		assert(Hideout.blocked(state, "gear", who) == "Needs level 2 with Quartermaster")
		level = 2
		assert(Hideout.blocked(state, "gear", who) == nil)
	end,
	["what stations help with adds up, and a level never makes it worse"] = function()
		local state = Hideout.new()
		for _, room in Hideout.list do
			for what, steps in room.helps or {} do
				assert(#steps == #room.steps, `{room.id} {what}`)
				local up = steps[#steps] > 1
				local last = 1
				for _, share in steps do
					assert(share == last or (share > last) == up, `{room.id} {what}`)
					last = share
				end
			end
			assert(Hideout.help(state, "xp") == 1)
		end
		state.rooms = { kitchen = 3, heat = 3 }
		harness.near(Hideout.help(state, "hunger"), 0.8 * 0.88, 1e-9)
		state.shown = { "old_watch", "silver_coin" }
		harness.near(Hideout.help(state, "train_guns"), 1.04, 1e-9)
		-- Half the fuel with panels on the roof.
		state = Hideout.new()
		state.rooms = { generator = 1, solar = 1 }
		assert(Hideout.fuel(state, stashWith({ fuel_canister = 1 }), NOW) == nil)
		Hideout.switch(state, NOW)
		harness.near(Hideout.lasts(state), 40 * HOUR, 1)
		assert(Hideout.at(state, NOW + 39 * HOUR).power.on)
		assert(not Hideout.at(state, NOW + 41 * HOUR).power.on)
	end,
	["gifts are worth about what they should be"] = function()
		local random, total = arena.random(4), 0
		for _, worth in { 100, 9000, 34000, 104000, 700000 } do
			for _ = 1, 200 do
				local sum = 0
				for _, gift in Gifts.draw(worth, random) do
					local def = Items.get(gift.id)
					assert(gift.count >= 1 and gift.count % 1 == 0 and not def.trophy and def.price > 0)
					sum += def.price * gift.count
				end
				assert(sum <= math.max(worth, 4000), `{sum} for {worth}`)
				total += sum / worth
				assert(sum > worth * 0.25, `{sum} for {worth}`)
			end
		end
	end,
	["three workouts a day"] = function()
		local state = Hideout.new()
		assert(Extras.workout(state, "strength", NOW) ~= nil)
		state.rooms.gym = 1
		assert(Extras.workout(state, "recoil", NOW) ~= nil)
		for i = 1, 3 do
			assert(Extras.workouts(state, NOW) == 4 - i)
			assert(Extras.workout(state, "strength", NOW) == nil)
			assert(Extras.workout(state, "endurance", NOW) == "One workout at a time")
			assert(Hideout.collect(state, rich(), "gym", NOW + HOUR, uid) == nil)
		end
		assert(Extras.workout(state, "strength", NOW + HOUR) == "Enough for today")
		assert(Extras.workout(state, "strength", NOW + 24 * HOUR) == nil)
	end,
	["the runner and the hatch take things and bring others, once"] = function()
		local random = arena.random(9)
		local state, stash = Hideout.new(), stashWith({ marks = 8000, old_watch = 1 })
		state.rooms = { runner = 1, hatch = 1 }
		assert(Extras.send(state, stash, "town", NOW, random) == "Something is missing")
		assert(Extras.send(state, stash, "near", NOW, random, 0.8) == nil and Deals.has(stash, "marks") == 0)
		assert(state.jobs.runner.ready == NOW + 2 * HOUR * 0.8)
		assert(Hideout.blocked(state, "runner") ~= nil)
		assert(Extras.send(state, stash, "near", NOW, random) == "He is still out there")
		assert(Hideout.collect(state, stash, "runner", NOW + 5, uid) == "Not ready yet")
		local brings = table.clone(state.jobs.runner.brings)
		assert(#brings > 0 and Hideout.collect(state, stash, "runner", NOW + 3 * HOUR, uid) == nil)
		for _, gift in brings do
			assert(Deals.has(stash, gift.id) >= gift.count, gift.id)
		end
		assert(state.jobs.runner == nil)

		local watch = Inventory.first(stash, "old_watch").uid
		local bag = Inventory.new("daypack", uid())
		assert(Inventory.add(stash, bag) == nil)
		assert(
			Inventory.put(
				stash,
				Inventory.new("pliers", uid()),
				Inventory.spot(bag, Inventory.new("pliers", uid()))
			) == nil
		)
		assert(Extras.leave(state, stash, { watch, watch }, NOW, random) == "You can't leave that")
		assert(
			Extras.leave(state, stash, { watch, bag.uid }, NOW, random) == "You can't leave that",
			"a full bag"
		)
		assert(Extras.leave(state, stash, {}, NOW, random) ~= nil and Deals.has(stash, "old_watch") == 1)
		assert(
			Extras.leave(state, stash, { watch }, NOW, random) == nil and Deals.has(stash, "old_watch") == 0
		)
		assert(#state.jobs.hatch.brings > 0)
		-- What doesn't fit waits.
		local full = Inventory.new("@stash", uid())
		while Inventory.add(full, Inventory.new("pliers", uid())) == nil do
		end
		assert(
			Hideout.collect(state, full, "hatch", NOW + 9 * HOUR, uid)
				== "Make room in your stash for the rest"
		)
		assert(#state.jobs.hatch.brings > 0)
	end,
	["trophies, guns and sets of gear move and nothing is lost"] = function()
		local state, stash = Hideout.new(), stashWith({ old_watch = 2, pliers = 1 })
		assert(Extras.hang(state, stash, "old_watch") == "No room on the wall")
		state.rooms = { trophies = 1, guns = 1, gear = 1 }
		assert(Extras.hang(state, stash, "pliers") == "That is no trophy")
		assert(Extras.hang(state, stash, "old_watch") == nil and Deals.has(stash, "old_watch") == 1)
		assert(Extras.hang(state, stash, "old_watch") == "One of each is enough")
		assert(Extras.unhang(state, stash, "old_watch", uid) == nil and Deals.has(stash, "old_watch") == 2)

		local rifle = Inventory.new("ar556_sentry", uid())
		Gunsmith.factory(rifle, uid)
		assert(Inventory.add(stash, rifle) == nil)
		assert(Extras.rack(state, stash, Inventory.first(stash, "pliers").uid) == "Only guns hang here")
		assert(Extras.rack(state, stash, rifle.uid) == nil and not Inventory.contains(stash, rifle.uid))
		assert(state.guns[1] == rifle and #Extras.kept(state) == 1)
		assert(Extras.unrack(state, stash, rifle.uid) == nil and Inventory.contains(stash, rifle.uid))

		local person = Inventory.new("@person", uid())
		local function wear(id: string, slot: string): any
			local item = Inventory.new(id, uid())
			assert(Inventory.put(person, item, { holder = person.uid, slot = slot }) == nil, id)
			return item
		end
		local pack, box = wear("daypack", "backpack"), wear("secure_box_s", "secure")
		assert(Extras.swap(state, person, 2) == "There is no such stand")
		assert(Extras.swap(state, person, 1) == nil)
		assert(person.parts.backpack == nil and person.parts.secure == box)
		assert(state.stands[1].backpack == pack)
		local other = wear("pack_patrol", "backpack")
		assert(Extras.swap(state, person, 1) == nil)
		assert(person.parts.backpack == pack and state.stands[1].backpack == other)
		for _, bad in { 0, -1, 1.5, 0 / 0, 1e9 } do
			assert(Extras.swap(state, person, bad) ~= nil)
		end
	end,
	["power burns fuel by the clock, also while nobody is there"] = function()
		local state = Hideout.new()
		local stash = stashWith({ fuel_canister = 4 })
		assert(Hideout.fuel(state, stash, NOW) ~= nil, "no generator")
		state.rooms = { generator = 1, water = 1 }
		assert(Hideout.switch(state, NOW) == "No fuel")
		for _ = 1, 3 do
			assert(Hideout.fuel(state, stash, NOW) == nil)
		end
		assert(
			Hideout.fuel(state, stash, NOW) == "The tank is full" and Deals.has(stash, "fuel_canister") == 1
		)
		assert(Hideout.switch(state, NOW) == nil and state.power.on)
		local later = Hideout.at(state, NOW + 15 * HOUR)
		assert(later.power.left == 45 * HOUR and state.power.left == 60 * HOUR, "looking changed it")
		harness.near(later.made.water, 2.5, 1e-6)
		-- Asked often or once, it comes to the same.
		for i = 1, 150 do
			Hideout.pass(state, NOW + i * HOUR / 10)
		end
		harness.near(state.made.water, 2.5, 1e-6)
		assert(Hideout.collect(state, stash, "water", NOW + 15 * HOUR, uid) == nil)
		assert(Deals.has(stash, "water_bottle") == 2)
		assert(Hideout.collect(state, stash, "water", NOW + 15 * HOUR, uid) == "Nothing here yet")
		harness.near(state.made.water, 0.5, 1e-6)
		Hideout.pass(state, NOW + 900 * HOUR)
		assert(not state.power.on and state.power.left == 0 and state.made.water == 3)
		Hideout.pass(state, NOW) -- a clock that goes back
		assert(state.made.water == 3)
	end,
	["making things takes time, and less with power"] = function()
		local state = Hideout.new()
		local stash = stashWith({ copper_wire = 2, duct_tape = 1 })
		assert(Hideout.make(state, stash, "fmj", NOW) == "Needs level 1")
		state.rooms = { workbench = 1, generator = 1 }
		assert(Hideout.make(state, stash, "frag", NOW) == "Needs level 2")
		assert(Hideout.make(state, stash, "nothing", NOW) ~= nil)
		assert(Hideout.make(state, stash, "fmj", NOW) == nil and Deals.has(stash, "copper_wire") == 1)
		assert(Hideout.make(state, stash, "magazines", NOW) == "Something is being made already")
		assert(Hideout.build(state, rich(), "workbench", NOW) ~= nil, "built over the job")
		local ready = state.jobs.workbench.ready
		assert(ready == NOW + 40 * 60)
		assert(Hideout.collect(state, stash, "workbench", ready - 1, uid) == "Not ready yet")
		assert(Hideout.collect(state, stash, "workbench", ready, uid) == nil)
		assert(Deals.has(stash, "ammo_556_fmj") == 120 and state.jobs.workbench == nil)
		assert(Hideout.collect(state, stash, "workbench", ready, uid) ~= nil, "taken twice")
		state.power = { on = true, left = HOUR, at = ready }
		assert(Hideout.make(state, stash, "fmj", ready) == nil)
		assert(state.jobs.workbench.ready == ready + 40 * 60 * 0.85)
	end,
	["power makes things faster only while it is on"] = function()
		local recipe = Hideout.recipe("fmj")
		local function start(on: boolean, left: number): any
			local state = Hideout.new()
			state.rooms = { workbench = 1, generator = 1 }
			state.power = { on = on, left = left, at = NOW }
			assert(Hideout.make(state, rich(), "fmj", NOW) == nil)
			return state
		end
		local T = recipe.time
		-- On for a moment to start it brings next to nothing.
		local state = start(true, 20 * HOUR)
		assert(Hideout.switch(state, NOW + 1) == nil)
		assert(state.jobs.workbench.ready >= NOW + T - 1, "the whole bonus for a second of fuel")
		-- Switched on half way.
		state = start(false, 20 * HOUR)
		Hideout.switch(state, NOW + T / 2)
		harness.near(state.jobs.workbench.ready, NOW + T / 2 + T / 2 * 0.85, 1)
		-- The fuel runs out while nobody is there; it says so from the start.
		state = start(true, 600)
		local ready = NOW + 600 + T - 600 / 0.85
		harness.near(state.jobs.workbench.ready, ready, 1)
		local later = Hideout.at(state, NOW + 1200)
		harness.near(later.jobs.workbench.ready, ready, 1)
		assert(state.jobs.workbench.work == T, "looking changed it")
		-- More fuel in time, and it goes on fast.
		Hideout.fuel(state, stashWith({ fuel_canister = 1 }), NOW + 300)
		harness.near(state.jobs.workbench.ready, NOW + T * 0.85, 1)
		-- What is ready stays ready, whatever happens to the power.
		local done = state.jobs.workbench.ready
		Hideout.switch(state, done + 5)
		Hideout.switch(state, done + 6)
		assert(state.jobs.workbench.ready == done and Hideout.ready(state, "workbench", done + 6))
		-- A better generator helps from then on.
		state = start(true, 20 * HOUR)
		state.work.generator = NOW + 600
		assert(Hideout.finish(state, rich(), "generator", NOW + 600) == nil)
		harness.near(state.jobs.workbench.ready, NOW + 600 + (T - 600 / 0.85) * 0.75, 1)
		-- One from an older save keeps its time.
		state.jobs.workbench = { recipe = "fmj", ready = NOW + 5000 }
		Hideout.switch(state, NOW + 700)
		assert(state.jobs.workbench.ready == NOW + 5000)
	end,
	["looking in often or never, things are ready at the same time"] = function()
		local random = arena.random(3)
		local takes: { [string]: number } = {}
		for _, need in Hideout.recipe("fmj").needs do
			takes[need.id] = need.count
		end
		for _ = 1, 200 do
			local often, never = Hideout.new(), Hideout.new()
			for _, state in { often, never } do
				state.rooms = { workbench = 1, generator = 1 + math.floor(random() * 3) }
			end
			often.rooms.generator = never.rooms.generator
			local now, shares = NOW, 0
			local left = random() * 3000
			for _, state in { often, never } do
				state.power = { on = true, left = left, at = now }
				assert(Hideout.make(state, stashWith(takes), "fmj", now) == nil)
			end
			for _ = 1, 5 do
				local till = now + math.floor(random() * 900)
				while now < till do
					now = math.min(till, now + 1 + math.floor(random() * 120))
					Hideout.pass(often, now)
					local share = Hideout.share(often, often.jobs.workbench, now)
					assert(share >= shares and share <= 1, "goes back")
					shares = share
				end
				for _, state in { often, never } do
					Hideout.switch(state, now)
				end
				harness.near(often.jobs.workbench.ready, never.jobs.workbench.ready, 1.01)
			end
		end
	end,
	["with a full stash the thing waits"] = function()
		local state, stash = Hideout.new(), Inventory.new("@stash", uid())
		state.rooms = { workbench = 1 }
		state.jobs = { workbench = { recipe = "fmj", ready = NOW } }
		while Inventory.add(stash, Inventory.new("pliers", uid())) == nil do
		end
		assert(Hideout.collect(state, stash, "workbench", NOW, uid) == "Make room in your stash first")
		assert(state.jobs.workbench)
	end,
	["the page fits every window, and its buttons are what the rules allow"] = function()
		local states: { any } = { Hideout.new(), Hideout.new(), Hideout.new() }
		states[2].rooms = { generator = 2, workbench = 2, medical = 1, water = 1, server = 1, stash = 2 }
		states[2].work = { medical = NOW - 5, stash = NOW + 500 }
		states[2].jobs = { workbench = { recipe = "frag", ready = NOW - 1 } }
		states[2].power = { on = true, left = 5000, at = NOW }
		states[2].made = { water = 1.5, server = 0.2 }
		for _, room in Hideout.list do
			states[3].rooms[room.id] = #room.steps
		end
		states[3].shown = { "old_watch", "silver_coin" }
		states[3].jobs = { hatch = { recipe = "night", ready = NOW + 50, took = 100 } }
		for i = 1, 9 do
			states[3].guns[i] = Inventory.new("ar556_sentry", uid())
		end
		states[3].stands[2] = { backpack = Inventory.new("daypack", uid()) }
		states[4] = table.clone(states[3])
		states[4].jobs = {}

		for i, state in states do
			for _, stash in { rich(), Inventory.new("@stash", uid()) } do
				for _, size in { { 1920, 1080 }, { 1280, 720 }, { 1366, 768 }, { 1024, 768 }, { 3840, 2160 } } do
					for _, room in Hideout.list do
						local sheet = HideoutLayout.solve({
							width = size[1],
							height = size[2],
							now = NOW,
							state = state,
							stash = stash,
							room = room.id,
							news = { "a" },
						})
						for _, e in sheet do
							local inside = e.x >= 0
								and e.y >= 0
								and e.x + e.w <= size[1]
								and e.y + e.h <= size[2]
							assert(inside and e.w > 0, `{room.id} {size[1]}: {e.text}`)
						end
						local copy = table.clone(state)
						copy.work = table.clone(state.work)
						local can = Hideout.build(copy, Inventory.copy(stash), room.id, NOW) == nil
						assert(has(sheet, "build", room.id) == can, `{i} {room.id}`)
						assert(has(sheet, "finish") == (i == 2 and room.id == "medical"))
						local out = i == 2 and (room.id == "workbench" or room.id == "water")
						assert(has(sheet, "collect") == out, `{i} {room.id}`)
					end
				end
			end
		end
	end,
	["a tile for every room somebody knows, and all there is to make can be reached"] = function()
		local Place = harness.shared("Hideout/Place")
		for _, room in Hideout.list do
			local tile = HideoutLayout.TILES[room.id]
			assert(tile and Items.get(tile.like), room.id)
		end
		local start, full = Hideout.new(), Hideout.new()
		for _, room in Hideout.list do
			full.rooms[room.id] = #room.steps
		end
		for _, state in { start, full } do
			for _, size in { { 1920, 1080 }, { 1920, 941 }, { 1190, 893 }, { 2560, 1080 } } do
				local view: any = {
					width = size[1],
					height = size[2],
					now = NOW,
					state = state,
					stash = rich(),
					spots = { stash = { x = 600, y = 300 } },
					pointed = "stash",
					news = {},
				}
				local seen: { [string]: any } = {}
				local last: any = nil
				for _, e in HideoutLayout.solve(view) do
					if e.action and e.action.name == "room" and e.line and e.h > 60 and e.w < 110 then -- not the marks, nor the card with the next one
						assert(seen[e.action.arg] == nil, "twice")
						assert(last == nil or last.x + last.w <= e.x, "one tile on another")
						assert(e.x >= 0 and e.x + e.w <= size[1] and e.w >= 38, `{e.w} wide`)
						seen[e.action.arg], last = e, e
					end
				end
				for _, room in Hideout.list do
					assert((seen[room.id] ~= nil) == Place.known(room.id, state.rooms), room.id)
				end
				view.room = "workbench"
				local made: { [string]: boolean } = {}
				for page = 0, 8 do
					view.page = page
					for _, e in HideoutLayout.solve(view) do
						if e.action and e.action.name == "make" then
							made[e.action.arg] = true
						end
					end
				end
				for _, recipe in Hideout.recipes do
					assert(
						state == start or recipe.room ~= "workbench" or made[recipe.id],
						`{recipe.id} is on no page`
					)
				end
			end
		end
	end,
	["in the lobby: build, wait, open, and it is saved"] = function()
		local world = Server.new()
		world.boot({}, "hideout")
		local player = world.join(1)
		world.pass(0.5)
		local saved = world.saved.player_1
		assert(world.last(player, "HideoutState")[1].rooms == saved.hideout.rooms)
		assert(saved.person.parts.secure.id == "secure_box_s" and saved.person.parts.secure.issued)
		-- What is missing for it is bought with one click.
		local poor = Deals.has(saved.stash, "marks")
		world.ask(player, "HideoutAsk", "errand", "room/workbench")
		local paid = poor - Deals.has(saved.stash, "marks")
		local plan = Errand.plan(
			{ stash = saved.stash, traders = saved.traders, progress = saved.progress },
			Hideout.next(saved.hideout, "workbench").goods,
			os.time()
		)
		assert(paid > 0 and plan.sold == 0, `{paid} {plan.sold} of {plan.missing}`)
		for _, bad in { "room/", "make/nothing", "room/medical/x", "x" } do
			world.pass(0.5)
			world.ask(player, "HideoutAsk", "errand", bad)
		end
		assert(poor - Deals.has(saved.stash, "marks") == paid)
		world.pass(1)
		for _, id in { "duct_tape", "cable_ties", "cable_ties" } do
			Deals.receive(saved.stash, id, 1, uid)
		end
		local marks = Deals.has(saved.stash, "marks")
		local price = Hideout.room("medical").steps[1].marks
		world.ask(player, "HideoutAsk", "build", "medical")
		assert(Deals.has(saved.stash, "marks") == marks - price and saved.hideout.work.medical)
		world.ask(player, "HideoutAsk", "finish", "medical")
		assert(saved.hideout.rooms.medical == nil)
		world.pass(301)
		world.ask(player, "HideoutAsk", "finish", "medical")
		assert(saved.hideout.rooms.medical == 1)
		-- Someone else has their own.
		world.join(2)
		world.pass(0.5)
		assert(world.saved.player_2.hideout.rooms.medical == nil)
		for _, bad in { 0 / 0, {}, true, "x", string.rep("a", 99), 5 } :: { any } do
			for _, name in { "build", "leave", "swap", "rack", "send", "hang", "workout", bad } :: { any } do
				world.pass(0.5)
				world.ask(player, "HideoutAsk", name, bad)
			end
		end
		assert(Deals.has(saved.stash, "marks") == marks - price)
	end,
	["everything that is finished is taken out at once, and only that"] = function()
		local world = Server.new()
		world.boot({}, "hideout")
		local player = world.join(1)
		world.pass(0.5)
		local saved = world.saved.player_1
		local home = saved.hideout
		home.rooms = { generator = 1, workbench = 1, medical = 1, water = 1, light = 1 }
		home.made.water = 2
		for _, recipe in { "fmj", "bandages" } do
			for _, need in Hideout.recipe(recipe).needs do
				assert(Deals.receive(saved.stash, need.id, need.count, uid))
			end
			world.ask(player, "HideoutAsk", "make", recipe)
		end
		assert(home.jobs.workbench and home.jobs.medical)
		world.pass(0.5)
		local water = Hideout.room("water").makes.id
		local had = Deals.has(saved.stash, water)
		world.ask(player, "HideoutAsk", "all", "")
		assert(Deals.has(saved.stash, water) == had + 2, "no water")
		assert(home.jobs.workbench and home.jobs.medical, "not finished yet")
		world.pass(40000)
		home.work.light = 1 -- built, that one is opened by itself
		world.ask(player, "HideoutAsk", "all", "")
		assert(home.jobs.workbench == nil and home.jobs.medical == nil)
		assert(home.work.light and #Hideout.finished(home, 0) == 0)
	end,
	["what is missing costs what it says, or nothing is bought"] = function()
		local progress = { xp = 30000, skills = {}, quests = {}, done = {} }
		local places = 0
		for _, room in Hideout.list do
			for _, step in room.steps do
				for _, marks in { 400000, 100 } do
					local account =
						{ stash = stashWith({ marks = marks }), traders = {}, progress = progress }
					local plan = Errand.plan(account, step.goods, NOW)
					local why = Errand.go(account, step.goods, NOW, uid)
					local paid = marks - Deals.has(account.stash, "marks")
					local left = Errand.plan(account, step.goods, NOW)
					if why then
						assert(paid == 0 and left.sold == plan.sold, `{room.id}: {why}`)
						assert(plan.sold == 0 or marks == 100, `{room.id}: {why}`)
					else
						assert(paid == plan.price and left.sold == 0, `{room.id}: {paid}`)
						assert(left.missing == plan.missing - plan.sold, room.id)
					end
					for id, where in plan.where do
						places += 1
						assert(where ~= "" and Deals.has(account.stash, id) == 0)
					end
				end
			end
		end
		assert(places > 20)
	end,
	["the secure container stays, and nobody gets a second one"] = function()
		local world = Server.new()
		world.boot({}, "hideout")
		local player = world.join(1)
		world.pass(0.5)
		local saved = world.saved.player_1
		local box = saved.person.parts.secure
		world.quit(player)
		world.join(1)
		world.pass(0.5)
		assert(saved.person.parts.secure == box)
		for _, trader in Traders.list do
			assert(Traders.worth(trader, box) == nil)
		end
	end,
}
