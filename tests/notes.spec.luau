--!strict
-- The notes the private test place takes by itself: nobody's name or number in
-- them, nothing at all in the real game, and everything a tester won't write down.
local fs = require("@lune/fs")
local harness = require("./harness")
local roblox = require("@lune/roblox")
local Notes = harness.shared("Notes")
local Server = require("./server")
local Vector3 = harness.Vector3

local NOW = 1798778527
local Kind = roblox.Enum.MessageType

local function start(place: string, on: boolean): (any, any)
	local world = Server.new()
	world.places = { lobby = 11, raid = if place == "hideout" then 22 else nil }
	local stored: { [string]: any } = {}
	world.stores = stored
	if on then
		world.workspace:SetAttribute("TestNotes", true)
	end
	world.boot(
		if place == "raid" then { Range = { build = function() end, hit = function() end } } else {},
		place
	)
	return world, stored
end

-- The lines of the one entry that was kept.
local function kept(stored: any): { string }
	local found
	for _, value in stored.TestNotes_1 or {} do
		assert(found == nil, "two entries for one server")
		found = value
	end
	return if found then found.lines else {}
end

local function has(lines: { string }, pattern: string): boolean
	for _, line in lines do
		if string.find(line, pattern) then
			return true
		end
	end
	return false
end

return {
	["names and numbers of people never stay in a line"] = function()
		local names =
			{ Anna = "friend 1", ["Anna_2012"] = "friend 2", ["4711223344"] = "owner", Al = "friend 3" }
		local function clean(text: string): string
			return Notes.clean(text, names)
		end
		assert(clean("Players.Anna_2012.PlayerGui: nil") == "Players.friend 2.PlayerGui: nil")
		assert(clean("[Saves] 4711223344: Anna") == "[Saves] owner: friend 1")
		assert(clean("Al saw Also") == "friend 3 saw Also", "a short name inside a word")
		assert(
			clean("[Guard] 9876543210 reached 2") == "[Guard] (a number) reached 2",
			"somebody from elsewhere"
		)
		assert(clean("rbxassetid://123456789012345 line 120") == "rbxassetid://123456789012345 line 120")
	end,
	["the same error only counts up, and a full book says what it lost"] = function()
		local book = Notes.new()
		for i = 1, 5 do
			Notes.add(book, NOW + i, "server", "error", "attempt to\nindex n\u{e4}l")
		end
		assert(#book.lines == 1 and book.lines[1].times == 5)
		local line = Notes.line(book.lines[1])
		assert(string.find(line, " | server | error | attempt to index n%?%?l | 5 times, last "), line)
		for i = 1, Notes.LINES + 9 do
			Notes.add(book, NOW, "server", "speed", tostring(i))
		end
		assert(#book.lines == Notes.LINES and book.lost == 10)
	end,
	["a client sends only what it may"] = function()
		for _, bad in
			{ 1, "x", { 1, 2 }, { { "raid", "I won" } }, { { "error" } }, { { "error", 5 } } } :: { any }
		do
			assert(#Notes.take(bad) == 0)
		end
		assert(#Notes.take({ { "error", string.rep("x", 181) } }) == 0)
		local many = {}
		for _ = 1, 50 do
			table.insert(many, { "error", "x" })
		end
		assert(#Notes.take(many) == Notes.BATCH)
		assert(#Notes.short(string.rep("x", 900)) <= Notes.LONGEST)
	end,
	["how it ran, in one line"] = function()
		local frames = table.create(118, 1 / 60)
		table.insert(frames, 0.25)
		table.insert(frames, 0.12)
		local text = Notes.speed(frames)
		assert(text == "51 frames a second, slowest hundredth 8, 2 stutters, longest 0.25 s", text)
		assert(Notes.speed({}) == nil)
	end,
	["the real game never takes notes"] = function()
		for _, name in { "hideout", "raid", "look" } do
			assert(
				not string.find(fs.readFile(`{name}.project.json`), "TestNotes"),
				`{name} has the switch on`
			)
		end
		for _, place in { "raid", "hideout" } do
			local world, stored = start(place, false)
			local player = world.join(1)
			world.pass(5)
			world.ask(player, "TestNote", { { "wrong", "here" } })
			world.says.fire("boom", Kind.MessageError)
			world.pass(130)
			world.close()
			assert(stored.TestNotes_1 == nil, place)
		end
	end,
	["a raid: in, the key, an error, a death, all without a name"] = function()
		local world, stored = start("raid", true)
		local player = world.join(1)
		player:SetAttribute("SoldierName", "Wolf Brandt")
		world.pass(2)
		world.says.fire("Workspace.player1.Gun: Wolf Brandt has no barrel", Kind.MessageError)
		world.says.fire("only chatter", Kind.MessageOutput)
		world.ask(
			player,
			"TestNote",
			{ { "wrong", "looks 90 degrees, 0 up, 58 frames a second" }, { "raid", "lie" } }
		)
		player.Character:FindFirstChildOfClass("Humanoid").Health = 0
		world.pass(61)
		local lines = kept(stored)
		local all = table.concat(lines, "\n")
		assert(has(lines, "| friend 1 | trip | is on this server"), all)
		assert(has(lines, "| friend 1 | raid | goes in, %d+ things: "), all)
		assert(has(lines, "| server | error | Workspace.friend 1.Gun: friend 1 has no barrel$"), all)
		assert(has(lines, "| friend 1 | wrong | at .+%(.+%), %d+:%d%d left, looks 90 degrees"), all)
		assert(has(lines, "| friend 1 | raid | dies, "), all)
		assert(has(lines, "| friend 1 | raid | died after 0:%d%d, 0 players"), all)
		assert(not has(lines, "chatter") and not has(lines, "lie"), all)
		for _, name in { "Wolf", "player1", "Player1" } do
			assert(not string.find(all, name), `{name} in\n{all}`)
		end
	end,
	["the hideout: from START to the trip"] = function()
		local world, stored = start("hideout", true)
		local player = world.join(1)
		world.pass(2)
		world.ask(player, "LobbyAsk", "start")
		world.pass(40)
		world.close()
		local lines = kept(stored)
		local all = table.concat(lines, "\n")
		assert(has(lines, "| friend 1 | trip | presses START"), all)
		assert(has(lines, "| friend 1 | trip | leaves for the raid"), all)
	end,
	["a client that sends too much is only heard now and then"] = function()
		local world, stored = start("raid", true)
		local player = world.join(1)
		world.pass(1)
		for i = 1, 60 do
			world.ask(player, "TestNote", { { "wrong", `{i}` } })
		end
		world.pass(61)
		local count = 0
		for _, line in kept(stored) do
			count += if string.find(line, "| wrong |") then 1 else 0
		end
		assert(count == 10, tostring(count))
	end,
}
