--!strict
-- What the main menu tells somebody new to do next (Progress/Early).
local harness = require("./harness")
local Early = harness.shared("Progress/Early")
local Hideout = harness.shared("Hideout")
local Inventory = harness.shared("Inventory")
local Traders = harness.shared("Traders")

local count = 0
local function uid(): string
	count += 1
	return `e{count}`
end

local function stash(things: { { any } }): any
	local root = Inventory.new("@stash", uid())
	for _, thing in things do
		local item = Inventory.new(thing[1], uid())
		item.found, item.count = thing[2], thing[3]
		assert(Inventory.add(root, item) == nil, thing[1])
	end
	return root
end

local who = {
	skills = {},
	trust = function()
		return 1
	end,
}

return {
	["what was found and no room takes is sold, all to who pays most"] = function()
		local root = stash({ { "gold_chain", true }, { "gold_chain", true }, { "gold_chain", false } })
		local home = Hideout.new()
		local step = Early.step(home, root, {}, who)
		local sale = step.sale
		assert(step.room == nil and sale and #sale.uids == 2, "the wrong things")
		assert(sale.trader == "broker" and sale.currency == "Crowns" and sale.total > 0, sale.trader)
		assert(Early.step(home, root, { ilse = { rep = 0, traded = 50, bought = {} } }, who).sale == nil)
		assert(Early.step(home, stash({}), {}, who).sale == nil)
	end,

	["whoever pays Marks is asked first, and keys are kept"] = function()
		local home = Hideout.new()
		for _, def in harness.shared("Items").list do
			if def.key and not def.hidden then
				assert(Early.sale(home, stash({ { def.id, true } })) == nil, def.id)
			end
		end
		local marks = 0
		for _, def in harness.shared("Items").list do
			local one = { uid = "x", id = def.id, found = true }
			local sale = if def.hidden
				then nil
				else Early.sale(home, { uid = "s", id = "@stash", grids = { { { item = one } } } })
			if sale and sale.currency == "Marks" then
				marks += 1
			elseif sale then
				for _, trader in Traders.list do
					local worth = trader.currency == "marks" and Traders.worth(trader, one)
					assert(not worth or worth < Early.LEAST, `{def.id}: {trader.id}`)
				end
			end
		end
		assert(marks > 5, tostring(marks))
	end,

	["the hideout says what is missing for the next room"] = function()
		local home = Hideout.new()
		local goal = Early.goal(home, stash({}), who)
		assert(goal and #goal.lacks > 0)
		assert(string.find(goal.lacks[1], "Marks", 1, true), goal.lacks[1])
		-- The lights cost nothing but Marks, what comes after them takes things too.
		home.rooms.light = 1
		local after = Early.goal(home, stash({}), who)
		assert(after)
		local said = table.concat(after.lacks, ", ")
		assert(string.find(said, "Marks", 1, true) and string.find(said, " × ", 1, true), said)
		for _, room in Hideout.list do
			home.rooms[room.id] = 1
		end
		assert(Early.goal(home, stash({}), who) == nil, "they know how it goes")
	end,

	["the first room comes before selling, and only the first"] = function()
		local room = Hideout.room("door")
		local things: { { any } } = { { "marks", nil, room.steps[1].marks }, { "gold_chain", true } }
		for _, need in room.steps[1].goods do
			for _ = 1, need.count do
				table.insert(things, { need.id, true })
			end
		end
		local root, home = stash(things), Hideout.new()
		local step = Early.step(home, root, {}, who)
		assert(step.sale == nil and step.room, "no room")
		local goal = Early.goal(home, root, who)
		assert(goal.id == step.room.id and goal.first and #goal.lacks == 0, "the hideout says another one")
		assert(Hideout.build(home, root, step.room.id, 0, who) == nil, "it can't be built")
		assert(Early.goal(home, root, who) == nil, "one is on its way")
		assert(Early.step(home, root, {}, who).room == nil)
	end,
} :: { [string]: () -> () }
