--!strict
-- The whole client and the raid's server with a bad connection in between
-- (tests/line): whatever comes late, the screen ends up with what the server knows.
local arena = require("./arena")
local clicker = require("./clicker")
local harness = require("./harness")
local Line = require("./line")
local roblox = require("@lune/roblox")
local Server = require("./server")
local Inventory = harness.shared("Inventory")
local V = roblox.Vector3

local RANGE = { build = function() end, hit = function() end }

-- Somebody in a raid. Messages take `slow` seconds each way.
local function raid(slow: number, models: boolean?): any
	local world = Server.new()
	world.copies = true -- what was sent is how it was then
	world.boot({ Range = RANGE })
	world.frame = 1 / 30
	local me = world.join(1, V.new(0, 3, 0))
	world.pass(8)
	local c = clicker.fighter(3, 1366, 768, { world = world, me = me, models = models })
	local t: any =
		{ world = world, me = me, c = c, m = c.m, line = Line.new(arena.random(3), { slow, slow }, 0) }
	c.m.line = t.line
	t.inv, t.health, t.guns = world.load("InventoryServer"), world.load("Health"), world.load("GunServer")
	t.ic = c.m.client("InventoryClient")
	c:wait(3)
	return t
end

local function asks(t: any, name: string): number
	local count = 0
	for _, sent in t.m.sent do
		count += if sent.name == "InventoryAsk" and (sent.args[1] == name or sent.args[2] == name)
			then 1
			else 0
	end
	return count
end

local function carry(t: any, id: string, uid: string): any
	local item = Inventory.new(id, uid)
	assert(Inventory.add(t.inv.person(t.me), item) == nil, `no room for {id}`)
	t.inv.touched(t.me)
	t.c:wait(2)
	return item
end

return {
	["messages come late, in order, and all at once after a break"] = function()
		local line, got = Line.new(arena.random(1), { 0.2, 0.2 }, 0), {}
		for i = 1, 3 do
			line:send("up", i * 0.1, function()
				table.insert(got, i)
			end)
		end
		line:step("up", 0.35)
		assert(#got == 1)
		line:cut(0.35, 4)
		line:step("up", 4.3)
		assert(#got == 1, "nothing gets through")
		line:step("up", 4.6)
		assert(table.concat(got) == "123")
	end,

	["a gun sunk beside an open cupboard still takes a quick click as a shot"] = harness.story(function()
		local t = raid(0.05, true)
		local hands = t.m.client("GunController")
		hands.aside(true)
		hands.aside = function() end -- nothing open lies here, and Interact would say so
		t.c:wait(2)
		local _, before = hands.current()
		local full = before.mag
		t.m.down()
		t.c:wait(0.05)
		t.m.up()
		local _, early = hands.current()
		assert(early.mag == full, "it fired out of the pocket")
		t.c:wait(0.3)
		local _, fired = hands.current()
		assert(fired.mag == full - 1, `{fired.mag} of {full}`)
	end),

	["shots the server never took come back into the gun"] = harness.story(function()
		local t = raid(0.2, true)
		local hands = t.m.client("GunController")
		local _, before = hands.current()
		local full = before.mag
		t.guns.lower(t.me, true) -- the hands there are busy, and nobody has said so yet
		t.m.down()
		t.c:wait(0.1)
		t.m.up()
		local _, fired = hands.current()
		assert(fired.mag < full, "no shot on the screen")
		t.c:wait(2)
		local _, after = hands.current()
		assert(after.mag == full and after.chambered, `{after.mag} of {full}`)
		-- What is older than the last thing they did doesn't count.
		local old = table.clone(after)
		old.mag = 3
		t.m.hear("GunState", hands.current().id, old, nil, hands.uid(), 0)
		local _, now = hands.current()
		assert(now.mag == full)
	end),

	["the screen counts the round the hands bring up at the start"] = harness.story(function()
		local world = Server.new()
		world.copies = true
		world.boot({ Range = RANGE })
		local me = world.join(1)
		world.pass(8)
		local function rounds(person: any): number
			return #person.parts.primary.parts.magazine.rounds
		end
		local real, shown = world.load("InventoryServer").person(me), world.last(me, "InventoryRoot")[2]
		assert(rounds(real) == rounds(shown), `{rounds(shown)} on the screen, {rounds(real)} in it`)
	end),

	["who leaves before the answer is here has left"] = harness.story(function()
		local t = raid(0.4)
		local crate = Inventory.new("@crate", "crate")
		Inventory.add(crate, Inventory.new("bandage", "crate_1"))
		t.inv.open(crate, function()
			return V.new(0, 2, -3)
		end)
		t.ic.ask("look", "crate")
		t.c:wait(0.1)
		t.ic.leave("crate")
		t.c:wait(3)
		assert(t.ic.roots().crate == nil, "it's still on the screen")
		assert(asks(t, "leave") == 1, "the server still shows it to them")
		t.ic.ask("look", "crate")
		t.c:wait(3)
		assert(t.ic.roots().crate, "it can't be opened again")
	end),

	["pressing again while it is on its way takes one thing once"] = harness.story(function()
		local t = raid(0.4)
		carry(t, "bandage", "one")
		t.ic.ask("drop", "one")
		t.c:wait(3)
		local there
		for _, part in t.m.game:GetService("CollectionService"):GetTagged("Loot") do
			there = if part:GetAttribute("Item") == "bandage" then part else there
		end
		assert(there, "it doesn't lie there")
		local eye = V.new(0, 4.5, 0)
		local refused = 0
		t.ic.onRefused(function()
			refused += 1
		end)
		for _ = 1, 4 do
			t.m.workspace.CurrentCamera.CFrame = roblox.CFrame.lookAt(eye, there.Position)
			t.m.key("F")
			t.c:wait(0.15)
		end
		t.c:wait(3)
		assert(
			asks(t, "look") == 1 and asks(t, "pick") == 1,
			`{asks(t, "look")} looks, {asks(t, "pick")} picks`
		)
		assert(refused == 0 and Inventory.find(t.inv.person(t.me), "one"), "they don't have it")
	end),

	["reaching for the gun stops a bandage that was only asked for"] = harness.story(function()
		local t = raid(0.5)
		carry(t, "bandage", "one")
		local body = t.health.body(t.me.Character)
		body.parts.leftArm.light = true
		t.health.setBody(t.me.Character, body)
		t.c:wait(2)
		t.m.key("H")
		t.c:wait(0.2)
		t.m.key("R")
		t.c:wait(1.5)
		assert(t.m.client("Health").using() == nil and t.me.Character:GetAttribute("HandsBusy") == nil)
		t.m.key("H")
		t.c:wait(1.5)
		assert(t.m.client("Health").using(), "and asked for again it starts")
	end),

	["giving up in the middle of a bandage ends it on the screen too"] = harness.story(function()
		local t = raid(0.1)
		carry(t, "bandage", "one")
		local body = t.health.body(t.me.Character)
		body.parts.leftArm.light = true
		t.health.setBody(t.me.Character, body)
		t.c:wait(2)
		t.m.key("H")
		t.c:wait(0.5)
		assert(t.m.client("Health").using(), "it doesn't start")
		t.m.shared("Net").event("RaidLeave"):FireServer("give up")
		t.c:wait(2)
		assert(t.me.Character == nil, "still out there")
		assert(t.m.client("Health").using() == nil, "the next raid starts with the gun down")
	end),

	["a kit isn't emptied into a wound that stays open"] = harness.story(function()
		local t = raid(0.1)
		-- Nothing that closes one.
		local person = t.inv.person(t.me)
		local medical = {}
		Inventory.walk(person, function(item)
			local def = harness.shared("Items").get(item.id)
			if def and def.medical then
				table.insert(medical, item.uid)
			end
			return false
		end)
		for _, uid in medical do
			Inventory.remove(person, uid)
		end
		carry(t, "medkit_pocket", "kit")
		local body = t.health.body(t.me.Character)
		for _, zone in { "leftArm", "rightArm", "rightLeg" } do
			body.parts[zone].light = true
			body.parts[zone].hp -= 20
		end
		t.health.setBody(t.me.Character, body)
		t.c:wait(2)
		t.m.key("H")
		t.c:wait(2)
		assert(t.m.client("Health").using(), "it isn't used at all")
		local idle = 0
		for _ = 1, 60 do
			t.c:wait(1)
			idle = if t.m.client("Health").using() then 0 else idle + 1
			if idle > 4 then
				break
			end
		end
		local kit = Inventory.find(t.inv.person(t.me), "kit")
		assert(idle > 4 and kit and kit.item.uses > 30, "it all drips out again")
	end),

	["taking something nobody has carried yet holds nobody up"] = harness.story(function()
		local t = raid(0.1)
		local crate = Inventory.new("@crate", "crate")
		Inventory.add(crate, Inventory.new("surgery_suture", "new"))
		t.inv.open(crate, function()
			return V.new(0, 2, -3)
		end)
		t.ic.ask("look", "crate")
		t.m.client("Models").with({ "Items/surgery_suture" }, function() end)
		t.c:wait(8)
		local done = false
		coroutine.wrap(function()
			t.ic.ask("pick", "crate", "new")
			done = true
		end)()
		assert(Inventory.find(t.ic.person(), "new"), "it isn't there at once")
		assert(done, "they wait for its model")
	end),
}
