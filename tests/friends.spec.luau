--!strict
-- An evening of two friends, played with the real pages on the real servers, both on
-- slow lines: what they press arrives late, and so does what they see.
local harness = require("./harness")
local instances = require("./instances")
local Player = require("./player")
local Server = require("./server")
local Inventory = harness.shared("Inventory")
local CFrame, Vector3 = harness.CFrame, harness.Vector3

local LOBBY, RAID = 11, 22
local OUT = Vector3.new(800, 5, 0)
-- Seconds one way, hers and his.
local LINES = { { 0.05, 0.2 }, { 0.6, 0.3 } }

local function lobbyServer(game: any, now: number?): any
	local world = Server.new(game)
	world.now = now or world.now
	world.places = { lobby = LOBBY, raid = RAID }
	world.boot({}, "hideout")
	return world
end

local function marker(world: any, tag: string, at: any): any
	local part = instances.new("Part", tag, world.workspace)
	part.CFrame, part.Position, part.Size = at, at.Position, Vector3.new(20, 14, 20)
	part:AddTag(tag)
	return part
end

local function raidServer(game: any, now: number): any
	local world = Server.new(game)
	world.places = { lobby = LOBBY, raid = RAID }
	world.now, world.roll = now, 0
	for i = 1, 8 do
		marker(world, "PlayerSpawn", CFrame.Angles(0, i * math.pi / 4, 0) * CFrame.new(0, 0, -700))
	end
	marker(world, "Extract", CFrame.new(OUT)):SetAttribute("Id", "rail_tunnel")
	world.boot({ Range = { build = function() end, hit = function() end } })
	return world
end

-- One of them at their own screen.
local function sit(world: any, id: number, line: { number }, ticket: any?): any
	local who = world.join(id, nil, ticket)
	local wide, high = if id == 1 then 1920 else 1366, if id == 1 then 1080 else 768
	local me = Player.new(world, who, wide, high, ticket ~= nil)
	me.slow, me.who = line[id], who
	if ticket == nil then
		me.load("Returning").start()
	end
	return me
end

local function both(a: any, b: any)
	a.others, b.others = { b }, { a }
end

local function sees(me: any, words: string)
	assert(string.find(me.words(), words, 1, true), `no "{words}" in: {me.words()}`)
end

-- Clicks where the button is, and again in the same place a moment later.
local function twice(me: any, name: string, arg: any?, gap: number)
	for _, button in me.buttons() do
		if button.action.name == name and (arg == nil or button.action.arg == arg) then
			me.click(button.at)
			me.pass(gap)
			me.click(button.at)
			return
		end
	end
	error(`no button {name}: {me.words()}`)
end

local function invited(game: any, line: { number }): (any, any, any)
	local lobby = lobbyServer(game)
	lobby.referred = { [2] = 1 }
	local a, b = sit(lobby, 1, line), sit(lobby, 2, line)
	both(a, b)
	a.pass(3)
	twice(b, "accept", 1, 0.1)
	a.pass(2)
	assert(not string.find(b.words(), "gone", 1, true), b.words())
	sees(a, "Player2 is in your squad now")
	return lobby, a, b
end

-- From the main menu until both stand in the raid. They click twice, `gap` apart.
local function into(game: any, line: { number }, lobby: any, a: any, b: any, gap: number): (any, any, any)
	for _, me in { a, b } do
		me.press("back") -- the first evening begins with a word of welcome
		for _, step in { "who", "where", "ready" } do
			me.press("step", step)
			a.pass(0.3)
		end
	end
	twice(b, "ready", nil, gap)
	a.pass(2)
	sees(b, "NOT READY AFTER ALL")
	twice(a, "start", nil, gap)
	a.pass(2)
	sees(a, "CANCEL")
	sees(b, "YOUR LEADER CAN CANCEL")
	assert(not string.find(a.words(), "already", 1, true), a.words())
	for _ = 1, 75 do -- how long a raid fills is in Raid/Rules
		if #lobby.trips < 2 then
			a.pass(1)
		end
	end
	assert(#lobby.trips == 2, `{#lobby.trips} went`)
	local ticket = lobby.trips[1].options.data
	lobby.quit(a.who)
	lobby.quit(b.who)
	local world = raidServer(game, lobby.now)
	local a2, b2 = sit(world, 1, line, ticket), sit(world, 2, line, ticket)
	both(a2, b2)
	a2.pass(8)
	assert(a2.who.Character and b2.who.Character, "not both are in")
	return world, a2, b2
end

local function walkOut(world: any, me: any)
	me.who.Character:PivotTo(CFrame.new(OUT))
	world.load("Characters").moved(me.who, OUT)
end

-- Through the pages about the raid, and off to the lobby.
local function home(world: any, me: any)
	for _ = 1, 10 do
		for _, trip in world.trips do
			if trip.player == me.who then
				assert(trip.place == LOBBY)
				return
			end
		end
		me.key("F")
		me.pass(1.5)
	end
	error(`never got home: {me.words()}`)
end

return {
	["clicking twice on a slow line undoes nothing"] = function()
		for _, gap in { 0.05, 0.3, 0.6, 0.9 } do
			local game, line = Server.shared(), { 0.12, 0.2 }
			local lobby, a, b = invited(game, line)
			into(game, line, lobby, a, b, gap)
		end
	end,
	["whoever means it can still take it back"] = function()
		local game, line = Server.shared(), { 0.12, 0.2 }
		local _, a, b = invited(game, line)
		for _, me in { a, b } do
			me.press("back")
			for _, step in { "who", "where", "ready" } do
				me.press("step", step)
				a.pass(0.3)
			end
		end
		b.press("ready")
		a.pass(2)
		assert(b.press("ready", false))
		a.pass(2)
		sees(a, "WAITING FOR YOUR SQUAD")
		b.press("ready")
		a.pass(2)
		a.press("start")
		a.pass(2)
		assert(a.press("stop"))
		a.pass(2)
		sees(b, "Player1 called it off")
	end,
	["one dies and watches, the other gets out, and they go again"] = function()
		for _, line in LINES do
			local game = Server.shared()
			local lobby, a, b = invited(game, line)
			local world, a2, b2 = into(game, line, lobby, a, b, 0.3)
			local shot = { damage = 300, penetration = 90, armorDamage = 1 }
			world.load("Health").damage(a2.who.Character, "head", shot)
			a2.pass(5)
			sees(a2, "YOU DIED")
			a2.key("R")
			a2.pass(5)
			sees(a2, "Watching")
			walkOut(world, b2)
			a2.pass(14)
			sees(b2, "Died") -- what became of the other one
			home(world, b2)
			home(world, a2)
			world.quit(a2.who)
			world.quit(b2.who)
			local second = lobbyServer(game, world.now)
			a, b = sit(second, 1, line), sit(second, 2, line)
			both(a, b)
			a.pass(4)
			into(game, line, second, a, b, 0.3)
		end
	end,
	["one falls: the other is told, finds the place, and brings the rifle home to them"] = function()
		local game, line = Server.shared(), { 0.12, 0.2 }
		local lobby, a, b = invited(game, line)
		lobby.load("InventoryServer").person(b.who).parts.primary = Inventory.new("ar556_sentry", "his_own")
		local world, a2, b2 = into(game, line, lobby, a, b, 0.3)
		local there = Vector3.new(60, 5, -60)
		a2.who.Character:PivotTo(CFrame.new(0, 5, 0))
		b2.who.Character:PivotTo(CFrame.new(there))
		world.load("Characters").moved(a2.who, Vector3.new(0, 5, 0))
		world.load("Characters").moved(b2.who, there)
		a2.pass(1)
		local inventory = world.load("InventoryServer")
		local mine, his = inventory.person(a2.who), inventory.person(b2.who)
		assert(his.parts.primary.uid == "his_own")
		world
			.load("Health")
			.damage(b2.who.Character, "head", { damage = 300, penetration = 90, armorDamage = 1 })
		a2.pass(2)
		sees(a2, "Player2 died")
		-- From ten steps away the place is marked, and no more once they have been there.
		a2.who.Character:PivotTo(CFrame.new(there + Vector3.new(0, 0, 20)))
		world.load("Characters").moved(a2.who, there + Vector3.new(0, 0, 20))
		a2.pass(4)
		sees(a2, "Player2 fell here")
		a2.who.Character:PivotTo(CFrame.new(there + Vector3.new(0, 0, 3)))
		world.load("Characters").moved(a2.who, there + Vector3.new(0, 0, 3))
		a2.pass(4)
		a2.who.Character:PivotTo(CFrame.new(there + Vector3.new(0, 0, 20)))
		world.load("Characters").moved(a2.who, there + Vector3.new(0, 0, 20))
		a2.pass(0.5)
		assert(not string.find(a2.words(), "fell here", 1, true), a2.words())
		mine.parts.secondary = Inventory.remove(his, "his_own")
		assert(mine.parts.secondary, "not on the body")
		walkOut(world, a2)
		a2.pass(14)
		home(world, a2)
		home(world, b2)
		world.quit(a2.who)
		world.quit(b2.who)
		local after = lobbyServer(game, world.now)
		a, b = sit(after, 1, line), sit(after, 2, line)
		both(a, b)
		a.pass(2)
		sees(a, "Player2 is back")
		a.pass(5)
		sees(a, "You have gear of Player2")
		for _, step in { "who", "where", "ready" } do
			a.press("step", step)
			a.pass(0.3)
		end
		assert(a.press("giveBack"), a.words())
		a.pass(2)
		sees(a, "Player2 gets it back")
		sees(b, "Player1 sent your gear back. It waits under Insurance")
	end,
	["one drops out and comes back, both get out, and meet from two lobbies"] = function()
		for _, line in LINES do
			local game = Server.shared()
			local lobby, a, b = invited(game, line)
			local world, a2, b2 = into(game, line, lobby, a, b, 0.3)
			a2.others = {}
			world.quit(b2.who)
			a2.pass(3)
			sees(a2, "Player2 lost the connection")
			local between = lobbyServer(game, world.now)
			b = sit(between, 2, line)
			b.pass(3)
			sees(b, "Your soldier is still out there")
			twice(b, "return", true, 0.3)
			b.pass(4)
			assert(#between.trips == 1 and between.trips[1].place == RAID, `{#between.trips} trips`)
			a2.pass(between.now - world.now)
			between.quit(b.who)
			b2 = sit(world, 2, line, between.trips[1].options.data)
			both(a2, b2)
			a2.pass(4)
			sees(a2, "Player2 is back")
			assert(b2.who.Character, "no soldier")
			walkOut(world, a2)
			walkOut(world, b2)
			a2.pass(14)
			sees(a2, "Survived")
			sees(b2, "Survived")
			home(world, a2)
			home(world, b2)
			world.quit(a2.who)
			world.quit(b2.who)

			local one, two = lobbyServer(game, world.now), lobbyServer(game, world.now)
			a, b = sit(one, 1, line), sit(two, 2, line)
			for _ = 1, 15 do
				a.pass(1)
				b.pass(1)
			end
			sees(a, "Player2 is in another lobby")
			assert(b.press("follow"), b.words())
			b.pass(3)
			assert(#two.trips == 1 and two.trips[1].options.ServerInstanceId == one.job)
			two.quit(b.who)
			a.pass(3)
			b = sit(one, 2, line)
			both(a, b)
			a.pass(4)
			into(game, line, one, a, b, 0.3)
		end
	end,
}
