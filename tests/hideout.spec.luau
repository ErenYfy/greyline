--!strict
-- The hideout: rooms, power, making things. The server part is at the end.
local harness = require("./harness")
local Server = require("./server")
local Deals = harness.shared("Traders/Deals")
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
		for _ = 1, 10 do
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
		assert(steps == 3 * 6)
	end,
	["building costs exactly what it says, or nothing"] = function()
		local state = Hideout.new()
		local stash = stashWith({ marks = 20000, wrench_adjust = 1, pliers = 1, bolts_box = 1 })
		assert(Hideout.build(state, stash, "workbench", NOW) == "Something is missing")
		assert(Deals.has(stash, "marks") == 20000 and Deals.has(stash, "bolts_box") == 1)
		Deals.receive(stash, "bolts_box", 2, uid)
		assert(Hideout.build(state, stash, "workbench", NOW) == nil)
		assert(Deals.has(stash, "marks") == 5000 and Deals.has(stash, "bolts_box") == 1)
		assert(Hideout.build(state, stash, "server", NOW) == "Needs Generator level 2")
	end,
	["the stash grows with everything in it"] = function()
		local state, stash = Hideout.new(), Inventory.new("@stash", uid())
		Deals.receive(stash, "bandage", 5, uid)
		Deals.receive(stash, "marks", 90000, uid)
		Deals.receive(stash, "bolts_box", 3, uid)
		Deals.receive(stash, "wrench_adjust", 1, uid)
		assert(Hideout.build(state, stash, "stash", NOW) == nil and stash.id == "@stash")
		assert(Hideout.finish(state, stash, "stash", NOW + HOUR) == nil and stash.id == "@stash_2")
		assert(Deals.has(stash, "bandage") == 5 and #Inventory.repair(stash) == 0)
		assert(
			Deals.receive(stash, "pliers", 10 * 44 - 5, uid) and not Deals.receive(stash, "pliers", 1, uid)
		)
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
		local states = { Hideout.new(), Hideout.new(), Hideout.new() }
		states[2].rooms = { generator = 2, workbench = 2, medical = 1, water = 1, server = 1, stash = 2 }
		states[2].work = { medical = NOW - 5, stash = NOW + 500 }
		states[2].jobs = { workbench = { recipe = "frag", ready = NOW - 1 } }
		states[2].power = { on = true, left = 5000, at = NOW }
		states[2].made = { water = 1.5, server = 0.2 }
		states[3].rooms = { generator = 3, workbench = 3, medical = 3, water = 3, server = 3, stash = 4 }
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
	["in the lobby: build, wait, open, and it is saved"] = function()
		local world = Server.new()
		world.boot({}, "hideout")
		local player = world.join(1)
		world.pass(0.5)
		local saved = world.saved.player_1
		assert(world.last(player, "HideoutState")[1] == saved.hideout)
		assert(saved.person.parts.secure.id == "secure_box_s" and saved.person.parts.secure.issued)
		for _, id in { "duct_tape", "cable_ties", "cable_ties" } do
			Deals.receive(saved.stash, id, 1, uid)
		end
		local marks = Deals.has(saved.stash, "marks")
		world.ask(player, "HideoutAsk", "build", "medical")
		assert(Deals.has(saved.stash, "marks") == marks - 15000 and saved.hideout.work.medical)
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
			for _, name in { "build", "finish", "make", "collect", "fuel", "switch", bad } :: { any } do
				world.pass(0.5)
				world.ask(player, "HideoutAsk", name, bad)
			end
		end
		assert(Deals.has(saved.stash, "marks") == marks - 15000)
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
