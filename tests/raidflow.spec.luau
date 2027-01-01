--!strict
-- From the lobby into a raid and back, on real servers with fake players. A
-- teleport is only written down, so the specs carry the players over by hand.
local harness = require("./harness")
local instances = require("./instances")
local Server = require("./server")
local Inventory = harness.shared("Inventory")
local Items = harness.shared("Items")
local Newcomer = harness.shared("Raid/Newcomer")
local Rules = harness.shared("Raid/Rules")
local Sky = harness.shared("Sky")
local CFrame, Vector3 = harness.CFrame, harness.Vector3

local RANGE = { build = function() end, hit = function() end }
local LOBBY, RAID = 11, 22
local EXITS = {
	rail_tunnel = Vector3.new(800, 5, 0),
	logging_road = Vector3.new(-800, 5, -800),
	canal_barge = Vector3.new(-200, 5, 800),
	freight_gate = Vector3.new(0, 5, -900),
	canal_weir = Vector3.new(-950, 5, 700),
	south_checkpoint = Vector3.new(850, 5, 900),
	radio_mast = Vector3.new(-850, 5, 0),
}

local function marker(world: any, tag: string, at: any): any
	local part = instances.new("Part", tag, world.workspace)
	part.CFrame, part.Position, part.Size = at, at.Position, Vector3.new(20, 14, 20)
	part:AddTag(tag)
	return part
end

local function map(world: any)
	for i = 1, 8 do
		marker(world, "PlayerSpawn", CFrame.Angles(0, i * math.pi / 4, 0) * CFrame.new(0, 0, -700))
	end
	for id, at in EXITS do
		marker(world, "Extract", CFrame.new(at)):SetAttribute("Id", id)
	end
end

local function lobbyServer(game: any): any
	local world = Server.new(game)
	world.places = { lobby = LOBBY, raid = RAID }
	world.boot({}, "hideout")
	return world
end

local function raidServer(game: any, now: number): any
	local world = Server.new(game)
	world.places = { lobby = LOBBY, raid = RAID }
	world.now = now
	world.roll = 0
	map(world)
	world.boot({ Range = RANGE })
	return world
end

-- A raid that nobody has to travel to, like in Studio.
local function studio(): (any, any, any)
	local world = Server.new()
	world.roll = 0
	map(world)
	world.boot({ Range = RANGE })
	local player = world.join(1)
	world.pass(0.5)
	return world, player, world.load("InventoryServer")
end

local function lobbyView(world: any, player: any): any
	return world.last(player, "LobbyState")[1]
end

local function stand(world: any, player: any, at: any)
	player.Character:PivotTo(CFrame.new(at))
	world.load("Characters").moved(player, at) -- or they'd be put back as a cheater
end

-- Puts an item in a crate-sized bag on the player, whatever else they carry.
local function carry(inventory: any, player: any, id: string, count: number?): any
	local person = inventory.person(player)
	table.clear(person.grids[1])
	table.clear(person.grids[2])
	local item = Inventory.new(id, `carried_{id}`)
	item.count = count or item.count
	item.found = true
	if Items.get(id).size.h > 1 then
		person.parts.backpack = item -- a radio is too long for a pocket
	else
		table.insert(person.grids[1], { x = 0, y = 0, turned = false, item = item })
	end
	return item
end

local function result(world: any, player: any): any
	local message = world.last(player, "RaidResult")
	return message and message[1]
end

-- The same words for the same contents.
local function written(value: any): string
	if type(value) ~= "table" then
		return tostring(value)
	end
	local lines = {}
	for key, each in value do
		table.insert(lines, `{key}={written(each)}`)
	end
	table.sort(lines)
	return `\{{table.concat(lines, ";")}}`
end

local function bodies(world: any): number
	local folder = world.workspace:FindFirstChild("Bodies")
	return if folder then #folder:GetChildren() else 0
end

return {
	["once all are here it counts down, and everybody learns only where they start"] = function()
		local world = Server.new()
		Rules.COUNT = 6
		world.roll = 0
		map(world)
		world.boot({ Range = RANGE })
		local a, b = world.join(1), world.join(2)
		world.pass(1)
		local one, two = world.last(a, "RaidState")[1], world.last(b, "RaidState")[1]
		assert(one.phase == "waiting" and a.Character == nil)
		assert(math.abs(one.startsAt - world.workspace:GetServerTimeNow() - 5) < 0.5, "no countdown")
		assert(one.at ~= nil and two.at ~= nil and one.at ~= two.at)
		-- Whoever quits now doesn't hold up the others.
		world.quit(b)
		world.pass(4)
		assert(a.Character == nil, "too early")
		world.pass(1.5)
		one = world.last(a, "RaidState")[1]
		assert(one.phase == "running" and one.startsAt == nil and one.at == nil)
		assert((a.humanoid.RootPart.Position - two.at).Magnitude > 100)
		assert(a.ReplicationFocus == nil, "they are sent the wrong place")
		Rules.COUNT = 0
	end,

	["day and night are different raids"] = function()
		local game = Server.shared()
		local lobby = lobbyServer(game)
		local a, b = lobby.join(1), lobby.join(2)
		lobby.pass(0.2)
		lobby.ask(a, "LobbyAsk", "start", false)
		lobby.ask(b, "LobbyAsk", "start", true)
		assert(not lobbyView(lobby, a).queue.late and lobbyView(lobby, b).queue.late)
		lobby.pass(63)
		assert(#lobby.trips == 2)
		local hours = {}
		for i, trip in lobby.trips do
			assert(
				trip.options.data.raid
					~= (lobby.trips[i - 1] or { options = { data = {} } }).options.data.raid
			)
			local raid = raidServer(game, lobby.now)
			lobby.quit(trip.player)
			raid.join(trip.player.UserId, nil, trip.options.data)
			raid.pass(2)
			hours[i] = raid.lighting.ClockTime
		end
		assert(math.abs(math.abs(hours[1] - hours[2]) - 12) < 0.1)
	end,
	["who has hardly played only meets others like that"] = function()
		for _, late in { false, true } do
			local lobby = lobbyServer(Server.shared())
			local who = {}
			for i = 1, 6 do
				who[i] = lobby.join(i)
			end
			lobby.pass(0.2)
			-- 3 and 4 know the town, and 6 brings a friend to their first raid.
			for _, i in { 3, 4, 6 } do
				lobby.load("Saves").data(who[i]).progress.record.raids = Newcomer.AMONG
			end
			lobby.ask(who[6], "LobbyAsk", "late", late)
			lobby.ask(who[6], "LobbyAsk", "invite", 5)
			lobby.ask(who[5], "LobbyAsk", "accept", 6)
			lobby.ask(who[5], "LobbyAsk", "ready", true)
			lobby.pass(1)
			for _, i in { 1, 3, 2, 4, 6 } do
				lobby.ask(who[i], "LobbyAsk", "start", late)
			end
			lobby.pass(5)
			assert(lobbyView(lobby, who[1]).queue.players == 2)
			assert(lobbyView(lobby, who[6]).queue.players == 4)
			assert(lobbyView(lobby, who[1]).queue.new == nil, "told that they are spared")
			-- One who takes it back leaves it a raid for newcomers.
			lobby.ask(who[1], "LobbyAsk", "stop")
			lobby.pass(1)
			lobby.ask(who[1], "LobbyAsk", "start", late)
			lobby.pass(Rules.GATHER + 3)
			local raids = {}
			for _, trip in lobby.trips do
				raids[trip.player.UserId] = trip.options.data.raid
			end
			assert(#lobby.trips == 6 and raids[1] == raids[2] and raids[1] ~= raids[3])
			assert(raids[3] == raids[4] and raids[3] == raids[5] and raids[3] == raids[6])
		end
	end,
	["a squad goes from the lobby into a raid, gets out, and meets again"] = function()
		local game = Server.shared()
		local lobby, other = lobbyServer(game), lobbyServer(game)
		local a, b = lobby.join(1), lobby.join(2)
		lobby.join(9) -- somebody who stays, so this lobby is still there afterwards
		local c = other.join(3)
		lobby.pass(0.2)
		lobby.ask(a, "Uniform", "uniform_field_wood")
		lobby.ask(a, "Uniform", "uniform_of_a_cheater")
		assert(lobby.last(a, "Uniform")[1] == "uniform_field_wood")
		lobby.ask(a, "LobbyAsk", "invite", 2)
		assert(lobbyView(lobby, b).invites[1].name == "Player1")
		lobby.ask(b, "LobbyAsk", "accept", 1)
		assert(#lobbyView(lobby, a).squad == 2)
		lobby.ask(a, "LobbyAsk", "start")
		assert(lobby.last(a, "LobbyNo")[1] == "Not everyone is ready")
		lobby.ask(b, "LobbyAsk", "ready", true)
		lobby.ask(a, "LobbyAsk", "start")
		assert(lobbyView(lobby, b).queue.players == 2)
		-- Someone in another lobby lands in the same raid.
		other.pass(10)
		lobby.pass(10)
		other.ask(c, "LobbyAsk", "start")
		lobby.pass(3)
		assert(lobbyView(lobby, a).queue.players == 3 and #lobby.trips == 0)
		lobby.pass(20)
		other.pass(23)
		assert(#lobby.trips == 2 and #other.trips == 1)
		local ticket = lobby.trips[1].options.data
		local id = lobby.trips[1].options.ReservedServerId
		assert(lobby.trips[1].place == RAID and id == ticket.raid)
		assert(other.trips[1].options.ReservedServerId == id)
		local before = game.saved.player_1.person.parts.primary.uid
		lobby.quit(a)
		lobby.quit(b)
		other.quit(c)

		local raid = raidServer(game, lobby.now)
		local a2 = raid.join(1, nil, ticket)
		raid.pass(5)
		local state = raid.last(a2, "RaidState")[1]
		assert(state.phase == "waiting" and state.here == 1 and state.expected == 3)
		assert(a2.Character == nil, "went in without the others")
		local b2, c2 = raid.join(2, nil, ticket), raid.join(3, nil, ticket)
		raid.pass(1)
		state = raid.last(b2, "RaidState")[1]
		assert(state.phase == "running" and #state.exits == 7 and #state.squad == 2)
		local function at(player: any): any
			return player.humanoid.RootPart.Position
		end
		assert((at(a2) - at(b2)).Magnitude < 12 and (at(a2) - at(b2)).Magnitude > 4)
		assert((at(a2) - at(c2)).Magnitude > 480, "another squad next door")
		-- Calls reach the squad and nobody else, and only from places you could see.
		raid.ask(a2, "SquadCall", "enemy", at(a2) + Vector3.new(100, 0, 0))
		for _, player in { a2, b2 } do
			local call = raid.last(player, "SquadCall")
			assert(call[1] == "enemy" and call[2] == 1 and call[3] == at(a2) + Vector3.new(100, 0, 0))
		end
		raid.ask(b2, "SquadCall", "help", Vector3.new(0, 0, 0))
		assert((raid.last(a2, "SquadCall")[3] - at(b2)).Magnitude < 5, "help is where they are")
		raid.pass(5)
		for _, bad in
			{ { "wave" }, { "enemy" }, { "enemy", Vector3.new(9e9, 0, 0) }, { 5, "here" }, {} } :: { any }
		do
			raid.ask(a2, "SquadCall", bad[1], bad[2])
			raid.pass(1)
		end
		assert(raid.last(b2, "SquadCall")[1] == "help" and raid.last(c2, "SquadCall") == nil)
		assert(string.find(a2.Character:GetAttribute("Worn"), "uniform_field_wood", 1, true))
		assert(string.find(b2.Character:GetAttribute("Worn"), "uniform_combat_multi", 1, true))
		local inventory = raid.load("InventoryServer")
		assert(inventory.person(a2).parts.primary.uid == before)
		carry(inventory, a2, "marks", 700)
		local early = raid.now < 7 * 60

		stand(raid, a2, EXITS.rail_tunnel)
		raid.pass(2)
		local warned = raid.last(a2, "RaidExit")[1].early
		raid.pass(4)
		assert(result(raid, a2) == nil and raid.last(a2, "RaidExit")[1].leaveAt)
		raid.pass(2)
		local out = result(raid, a2)
		assert(out.outcome == "extracted" and out.exit == "Rail Tunnel" and out.found == 700)
		-- In and out: it is all theirs, but nothing of it is "found in a raid" any more.
		assert(early and out.through and warned)
		Inventory.walk(game.saved.player_1.person, function(item: any)
			assert(not item.found, item.id)
			return false
		end)
		assert(a2.Character == nil and bodies(raid) == 0)
		raid.pass(3)
		raid.ask(a2, "RaidLeave")
		raid.ask(a2, "RaidLeave")
		assert(#raid.trips == 1 and raid.trips[1].place == LOBBY)
		assert(raid.trips[1].options.ServerInstanceId == lobby.job)
		raid.quit(a2)
		assert(bodies(raid) == 0 and #raid.trips == 1, "leaving after getting out dropped a body")

		-- The other one dies.
		b2.humanoid.Health = 0
		assert(result(raid, b2).outcome == "died" and bodies(raid) == 0)
		raid.pass(Rules.RESULT + 1)
		assert(#raid.trips == 2 and bodies(raid) == 1)
		raid.quit(b2)

		local a3 = lobby.join(1)
		lobby.pass(3)
		local squad = lobbyView(lobby, a3).squad
		assert(#squad == 2 and squad[2].away)
		assert(Inventory.contains(game.saved.player_1.person, "carried_marks"), "lost what was brought out")
		assert(game.saved.player_1.person.parts.primary.uid == before)
		lobby.ask(a3, "LobbyAsk", "start")
		assert(lobby.last(a3, "LobbyNo")[1] == "Someone is still in a raid")
		local b3 = lobby.join(2)
		lobby.pass(3)
		assert(not lobbyView(lobby, b3).squad[2].away and lobbyView(lobby, b3).queue == nil)
	end,
	["a practice raid is for one squad, and nothing in it counts"] = function()
		local game = Server.shared()
		local lobby = lobbyServer(game)
		local a, b, c = lobby.join(1), lobby.join(2), lobby.join(3)
		lobby.pass(0.2)
		lobby.ask(a, "LobbyAsk", "invite", 2)
		lobby.ask(b, "LobbyAsk", "accept", 1)
		lobby.ask(b, "LobbyAsk", "ready", true)
		lobby.ask(b, "LobbyAsk", "practice", true)
		assert(lobby.last(b, "LobbyNo")[1] == "Only the leader can do that")
		lobby.ask(a, "LobbyAsk", "practice", 1)
		assert(not lobbyView(lobby, a).practice)
		lobby.ask(a, "LobbyAsk", "practice", true)
		assert(lobby.last(b, "LobbyNo")[1] == "Your leader wants to practice")
		assert(lobbyView(lobby, b).practice and not lobbyView(lobby, b).squad[2].ready)
		lobby.pass(1)
		lobby.ask(b, "LobbyAsk", "ready", true)
		-- Somebody else wants to go at the same moment.
		lobby.ask(c, "LobbyAsk", "start")
		lobby.ask(a, "LobbyAsk", "start")
		lobby.pass(Rules.PRACTICE + 2)
		assert(#lobby.trips == 2, "nobody else is waited for")
		local ticket = lobby.trips[1].options.data
		lobby.pass(Rules.GATHER - Rules.PRACTICE)
		assert(#lobby.trips == 3 and lobby.trips[3].options.data.raid ~= ticket.raid)
		-- What they have, with a part of it insured.
		local saved = game.saved
		saved.player_1.person.parts.primary.insured = 1
		local function picture(id: number): string
			local data = table.clone(saved[`player_{id}`])
			data.stamp, data.watch = 0, nil
			return written(data)
		end
		lobby.quit(a)
		lobby.quit(b)
		local first, second = picture(1), picture(2)

		local raid = raidServer(game, lobby.now)
		local a2, b2 = raid.join(1, nil, ticket), raid.join(2, nil, ticket)
		raid.pass(2)
		local state = raid.last(a2, "RaidState")[1]
		assert(state.phase == "running" and state.practice and state.expected == 2)
		carry(raid.load("InventoryServer"), b2, "marks", 700)
		-- Something sold on the market meanwhile.
		raid.load("Saves").message(1, { kind = "market", id = "x" })
		assert(#game.messages.player_1 == 1, "forgotten with the raid")
		a2.humanoid.Health = 0
		local dead = result(raid, a2)
		assert(dead.outcome == "died" and dead.practice and dead.loss == nil)
		raid.ask(b2, "RaidLeave", "give up")
		local out = result(raid, b2)
		assert(out.outcome == "missing" and out.practice and out.gaveUp and out.loss == nil)
		raid.pass(Rules.RESULT + 1)
		raid.quit(a2)
		raid.quit(b2)
		assert(picture(1) ~= first and picture(2) ~= second)

		local a3 = lobby.join(1)
		lobby.join(2)
		lobby.pass(3)
		assert(saved.player_1.before == nil and saved.player_2.before == nil)
		assert(#game.messages.player_1 == 0, "the market's word never came")
		saved.player_1.letters, saved.player_2.letters = nil, nil
		assert(saved.player_1.person.parts.primary.insured == 1)
		assert(not Inventory.contains(saved.player_2.person, "carried_marks"))
		assert(picture(2) == second, "the practice left something")
		assert(#lobbyView(lobby, a3).squad == 2)
	end,
	["who quits in a practice raid has everything back too"] = function()
		local game = Server.shared()
		local lobby = lobbyServer(game)
		local a = lobby.join(1)
		lobby.pass(0.2)
		lobby.ask(a, "LobbyAsk", "practice", true)
		lobby.ask(a, "LobbyAsk", "start")
		lobby.pass(Rules.PRACTICE + 2)
		local ticket = lobby.trips[1].options.data
		local gun = game.saved.player_1.person.parts.primary.uid
		lobby.quit(a)
		local raid = raidServer(game, lobby.now)
		local a2 = raid.join(1, nil, ticket)
		raid.pass(5)
		assert(a2.Character)
		raid.quit(a2)
		lobby.pass(20)
		local a3 = lobby.join(1)
		lobby.pass(1)
		assert(game.saved.player_1.person.parts.primary.uid == gun)
		lobby.ask(a3, "LobbyAsk", "start")
		lobby.pass(1)
		assert(lobbyView(lobby, a3).queue, "can't go again")
	end,
	["what somebody draws on their map stays, and only the squad sees it"] = function()
		local world, player = studio()
		world.workspace:SetAttribute("Chart", "station_street")
		local other = world.join(2)
		world.pass(1)
		local flow = world.load("RaidFlow")
		local function drawn(who: any): any
			local message = world.last(who, "MapPencil")
			return message and message[1]
		end
		world.ask(player, "MapPencil", 20.4, 30.2, "loot")
		world.pass(1)
		local mine = drawn(player)[1]
		assert(mine.who == 1 and #mine.marks == 1 and mine.marks[1].x == 20 and mine.marks[1].kind == "loot")
		assert(not flow.sameSquad(player, other) and drawn(other) == nil, "a stranger was told")
		for _, bad in
			{
				{ 1e9, 0, "loot" },
				{ 0 / 0, 0, "loot" },
				{ 20, 30, "bomb" },
				{ "20", 30 },
				{ 20, nil, "loot" },
			} :: { any }
		do
			world.ask(player, "MapPencil", bad[1], bad[2], bad[3])
			world.pass(1)
		end
		assert(#world.saved.player_1.drawn.station_street == 1)
		for i = 1, 12 do
			world.ask(player, "MapPencil", i * 4, 60, "cross")
			world.pass(1)
		end
		local marks = world.saved.player_1.drawn.station_street
		assert(#marks == 10 and marks[1].x == 12, "the oldest didn't go")
		for _, mark in table.clone(marks) do
			world.ask(player, "MapPencil", mark.x, mark.z)
			world.pass(1)
		end
		assert(world.saved.player_1.drawn.station_street == nil and #drawn(player)[1].marks == 0)
	end,
	["the dead can watch their squad, and nobody else, until it is over for all"] = function()
		local game = Server.shared()
		local lobby = lobbyServer(game)
		local players = {}
		for id = 1, 4 do
			players[id] = lobby.join(id)
		end
		lobby.pass(0.2)
		for id = 2, 3 do
			lobby.ask(players[1], "LobbyAsk", "invite", id)
			lobby.ask(players[id], "LobbyAsk", "accept", 1)
			lobby.ask(players[id], "LobbyAsk", "ready", true)
			lobby.pass(1)
		end
		lobby.ask(players[1], "LobbyAsk", "start")
		lobby.ask(players[4], "LobbyAsk", "start")
		lobby.pass(63)
		assert(#lobby.trips == 4, `{#lobby.trips}`)
		local ticket = lobby.trips[1].options.data
		local raid = raidServer(game, lobby.now)
		for id = 1, 4 do
			lobby.quit(players[id])
			players[id] = raid.join(id, nil, ticket)
		end
		raid.pass(2)
		local dead, second, third, other = players[1], players[2], players[3], players[4]
		raid.ask(dead, "RaidWatch")
		assert(raid.last(dead, "RaidWatch") == nil, "watched while alive")
		dead.humanoid.Health = 0
		assert(result(raid, dead).mates == 2)
		raid.pass(3)
		raid.ask(dead, "RaidWatch")
		assert(raid.last(dead, "RaidWatch")[1] == 2)
		assert(dead.ReplicationFocus == second.humanoid.RootPart)
		raid.pass(1)
		raid.ask(dead, "RaidWatch")
		assert(raid.last(dead, "RaidWatch")[1] == 3)
		raid.pass(1)
		raid.ask(dead, "RaidWatch")
		assert(raid.last(dead, "RaidWatch")[1] == 2, "round again, never the other squad")
		raid.pass(Rules.RESULT + 5)
		assert(#raid.trips == 0, "sent home while watching")
		second.humanoid.Health = 0
		raid.pass(1)
		assert(raid.last(dead, "RaidWatch")[1] == 3, "on to the next one")
		assert(raid.last(third, "ProgressNews")[1] == "Player2 died")
		local fate = raid.last(third, "SquadFate")
		assert(fate[1] == 2 and fate[3] == "died" and fate[4], "not where they lie")
		local told = raid.last(dead, "RaidSquad")[1]
		assert(told.mates == 1 and #told.squad == 2, "who already reads the pages")
		assert(told.squad[1].name == "Player2" and told.squad[1].how == "died")
		assert(told.squad[2].how == "in" and raid.last(third, "RaidSquad") == nil)
		third.humanoid.Health = 0
		assert(#result(raid, third).squad == 2 and result(raid, third).mates == 0)
		raid.pass(1)
		assert(raid.last(dead, "RaidWatch")[1] == nil and other.humanoid.Health > 0)
		raid.pass(12)
		assert(#raid.trips == 0, "no time to read how it ended")
		assert(raid.last(dead, "RaidSquad")[1].backAt > raid.now)
		raid.pass(9)
		assert(#raid.trips == 1 and raid.trips[1].player == dead and dead.ReplicationFocus == nil)
	end,
	["a new leader's squad is offered the brighter time until somebody picks"] = function()
		local lobby = lobbyServer(Server.shared())
		local DAY = 24 * 3600 / Sky.SPEED
		-- The next midnight a raid could begin at.
		local night = DAY - (Server.EPOCH + Rules.GATHER) % DAY
		local noon = night + DAY / 2
		lobby.now = night
		local a, b = lobby.join(1), lobby.join(2)
		lobby.pass(0.2)
		local function ask(player: any, name: string, arg: any)
			lobby.ask(player, "LobbyAsk", name, arg)
			lobby.pass(1)
		end
		assert(lobbyView(lobby, a).late, "a newcomer sent into the night")
		ask(a, "invite", 2)
		ask(b, "accept", 1)
		assert(lobbyView(lobby, b).late)
		-- It goes with the clock, but not under somebody who said yes to it.
		lobby.now = noon
		ask(b, "look", 1)
		ask(b, "ready", false)
		assert(not lobbyView(lobby, b).late)
		ask(b, "ready", true)
		lobby.now = night + DAY
		ask(a, "invite", 9)
		assert(not lobbyView(lobby, b).late and lobbyView(lobby, b).squad[2].ready)
		-- Alone again and with a few raids behind them, the other one counts too.
		local c, d = lobby.join(3), lobby.join(4)
		lobby.pass(0.2)
		assert(lobbyView(lobby, c).late)
		ask(c, "late", false)
		assert(not lobbyView(lobby, c).late, "what they picked didn't count")
		lobby.load("Saves").data(d).progress.record.raids = Newcomer.RAIDS
		for i = 1, Newcomer.LOST do
			lobby.load("Saves").data(d).progress.record.last[i] = { outcome = "extracted" }
		end
		ask(d, "ready", false)
		assert(not lobbyView(lobby, d).late, "somebody with experience is offered what's first")
	end,
	["the squad in the lobby hears who comes, goes and picks another time"] = function()
		local lobby = lobbyServer(Server.shared())
		local a, b, c = lobby.join(1), lobby.join(2), lobby.join(3)
		lobby.pass(0.2)
		local function said(player: any): string?
			local message = lobby.last(player, "LobbyNo")
			assert(message == nil or message[2] == true, "as if something went wrong")
			return message and message[1]
		end
		local function ask(player: any, name: string, arg: any)
			lobby.ask(player, "LobbyAsk", name, arg)
			lobby.pass(1)
		end
		ask(a, "invite", 2)
		ask(b, "decline", 1)
		assert(said(a) == "Player2 doesn't want to right now")
		for _, player in { b, c } do
			ask(a, "invite", player.UserId)
			ask(player, "accept", 1)
			ask(player, "ready", true)
		end
		assert(said(a) == "Player3 is ready. You can start" and said(c) == nil)
		assert(said(b) == "Player3 is in your squad now")
		-- What the squad sees of each other.
		local folder = lobby.lastBody.Parent
		local gun = folder:FindFirstChild("2"):GetAttribute("Gun")
		assert(gun and string.find(gun, "magazine=", 1, true), "nothing in the hands")
		-- By night one needs other things than by day.
		ask(b, "late", true)
		assert(lobby.last(b, "LobbyNo")[1] == "Only the leader can do that")
		ask(a, "late", false)
		assert(not lobbyView(lobby, c).late)
		ask(b, "ready", true)
		ask(c, "ready", true)
		ask(a, "late", true)
		local view = lobbyView(lobby, c)
		assert(view.late and not view.squad[2].ready and not view.squad[3].ready)
		assert(string.find(said(c) :: string, "picked another time: %d%d:%d%d"))
		ask(c, "ready", true)
		ask(a, "late", true) -- the same again
		assert(lobbyView(lobby, c).squad[3].ready)
		ask(c, "leave")
		assert(said(a) == "Player3 left your squad")
		ask(a, "kick", 2)
		assert(lobby.last(b, "LobbyNo")[1] == "The leader took you out of the squad")
		ask(a, "invite", 3)
		ask(c, "accept", 1)
		lobby.quit(c)
		assert(said(a) == "Player3 left the game")
	end,
	["a drifter joins a raid that is running, with borrowed things, and gets a parcel"] = function()
		local game = Server.shared()
		local lobby = lobbyServer(game)
		local a, d = lobby.join(1), lobby.join(4)
		lobby.pass(0.2)
		lobby.ask(a, "LobbyAsk", "start")
		lobby.pass(63)
		assert(#lobby.trips == 1)
		lobby.quit(a)
		local raid = raidServer(game, lobby.now)
		local a2 = raid.join(1, nil, lobby.trips[1].options.data)
		raid.pass(5 * 60)
		assert(a2.Character)
		-- Five minutes in, somebody asks for a drifter run.
		lobby.pass(raid.now - lobby.now)
		assert(lobbyView(lobby, d).drifter.standing == 0)
		lobby.ask(d, "LobbyAsk", "drift")
		lobby.pass(3)
		assert(#lobby.trips == 2, "sent there at once")
		assert(lobby.trips[2].options.data.raid == lobby.trips[1].options.data.raid)
		local own = game.saved.player_4.person.parts.primary.uid
		lobby.quit(d)
		local d2 = raid.join(4, nil, lobby.trips[2].options.data)
		raid.pass(1)
		local inventory, drifters = raid.load("InventoryServer"), raid.load("Drifters")
		local person = inventory.person(d2)
		assert(person and person.parts.primary.uid ~= own and drifters.is(d2) and not drifters.is(a2))
		assert(raid.last(d2, "RaidState")[1].phase == "running" and #raid.last(d2, "RaidState")[1].squad == 1)
		local a3, d3 = a2.humanoid.RootPart.Position, d2.humanoid.RootPart.Position
		assert((a3 - d3).Magnitude > 900, "next to somebody")
		assert(drifters.friend(d2.Character, "drifter") and not drifters.friend(d2.Character, "guard"))
		assert(not drifters.friend(a2.Character, "drifter"))
		assert(game.saved.player_4.drifter.readyAt > 1_800_000_000 + raid.now + 1100)
		local borrowed = person.parts.primary.id
		stand(raid, d2, EXITS.rail_tunnel)
		raid.pass(9)
		local out = result(raid, d2)
		assert(out.outcome == "extracted" and out.standing == 0.2)
		local saved = game.saved.player_4
		assert(saved.person.parts.primary.uid == own, "their own gear changed")
		assert(#saved.parcels == 1 and saved.parcels[1].from == "drifter")
		local gun = false
		for _, item in saved.parcels[1].items do
			gun = gun or item.id == borrowed
		end
		assert(gun and saved.progress.xp == 0)
		raid.quit(d2)
		-- Not again so soon.
		local d4 = lobby.join(4)
		lobby.pass(1)
		lobby.ask(d4, "LobbyAsk", "drift")
		assert(lobby.last(d4, "LobbyNo")[1] == "The drifters aren't ready for you yet")
	end,
	["without a raid that runs a drifter goes along with the next one"] = function()
		local game = Server.shared()
		local lobby = lobbyServer(game)
		local d = lobby.join(4)
		lobby.pass(0.2)
		lobby.ask(d, "LobbyAsk", "drift")
		assert(lobbyView(lobby, d).queue.players == 0, "nobody is told about a drifter")
		lobby.pass(63)
		local raid = raidServer(game, lobby.now)
		local d2 = raid.join(4, nil, lobby.trips[1].options.data)
		raid.pass(2)
		assert(raid.load("Drifters").is(d2) and d2.Character)
	end,
	["a drifter who dies or shoots their own loses only standing"] = function()
		local world = Server.new()
		world.roll = 0
		map(world)
		world.workspace:SetAttribute("TestDrifter", true)
		world.boot({ Range = RANGE })
		local one, two = world.join(1), world.join(2)
		world.pass(0.5)
		local health, drifters = world.load("Health"), world.load("Drifters")
		local own = world.saved.player_1.person.parts.primary.uid
		local shot = { damage = 500, penetration = 90, armorDamage = 1, by = one.Character }
		health.damage(two.Character, "head", shot)
		assert(world.saved.player_1.drifter.standing == -1 and not drifters.friend(one.Character, "drifter"))
		assert(result(world, two).standing == 0 and world.saved.player_2.drifter.standing == 0)
		local enemy = instances.character(world.workspace)
		enemy:SetAttribute("Enemy", "drifter")
		health.add(enemy)
		health.damage(enemy, "head", shot)
		assert(world.saved.player_1.drifter.standing == -1.6)
		world.pass(1)
		one.humanoid.Health = 0
		world.pass(1)
		assert(world.saved.player_1.person.parts.primary.uid == own and #world.saved.player_1.parcels == 0)
		assert(world.saved.player_1.progress.xp == 0)
	end,
	["whoever shoots their squad mates can't join a squad for a while"] = function()
		local game = Server.shared()
		local lobby = lobbyServer(game)
		local a, b = lobby.join(1), lobby.join(2)
		lobby.pass(0.2)
		lobby.ask(a, "LobbyAsk", "invite", 2)
		lobby.ask(b, "LobbyAsk", "accept", 1)
		lobby.ask(b, "LobbyAsk", "ready", true)
		game.saved.player_1.progress.xp = 1000
		game.saved.player_1.blame = { kills = 1, last = 1_800_000_000, till = 0 }
		lobby.ask(a, "LobbyAsk", "start")
		lobby.pass(63)
		local ticket = lobby.trips[1].options.data
		lobby.quit(a)
		lobby.quit(b)
		local raid = raidServer(game, lobby.now)
		local a2, b2 = raid.join(1, nil, ticket), raid.join(2, nil, ticket)
		raid.pass(2)
		local shot = { damage = 500, penetration = 90, armorDamage = 1, by = a2.Character }
		raid.load("Health").damage(b2.Character, "head", shot)
		local saved = game.saved.player_1
		assert(saved.blame.kills == 2 and saved.progress.xp == 800, "a level or nothing was lost")
		assert(string.find(raid.last(a2, "ProgressNews")[1], "30 minutes"))
		raid.quit(a2)
		lobby.pass(raid.now - lobby.now)
		local a3 = lobby.join(1)
		lobby.ask(a3, "RaidReturn", false)
		lobby.join(3)
		lobby.pass(3)
		lobby.ask(a3, "LobbyAsk", "invite", 3)
		assert(string.find(lobby.last(a3, "LobbyNo")[1], "No squads"))
	end,
	["the gate: nobody opens its leaves by hand, the key swings both out for good"] = function()
		local Layout = harness.shared("Map/Doors")
		Layout.GATES.steel_door = "freight_gate"
		local world = Server.new()
		world.roll = 0
		map(world)
		local at = EXITS.freight_gate
		for _, side in { -1, 1 } do
			local hinge = CFrame.new(at.X - 5, at.Y - 5, at.Z + side * 4)
				* CFrame.Angles(0, side * math.pi / 2, 0)
			marker(world, "DoorPoint", hinge):SetAttribute("Prop", "steel_door")
		end
		world.boot({ Range = RANGE })
		local player = world.join(1)
		world.pass(0.5)
		local doors = world.tagged("Door")
		assert(#doors == 2)
		stand(world, player, at - Vector3.new(3, 0, 0))
		world.pass(0.5)
		for _, door in doors do
			world.ask(player, "DoorUse", door)
			world.ask(player, "DoorUse", door, "kick")
			assert(door:GetAttribute("Locked") and not door:GetAttribute("Open"))
		end
		carry(world.load("InventoryServer"), player, "key_freight_gate")
		world.pass(0.5)
		world.ask(player, "RaidUse")
		for _, door in doors do
			assert(door:GetAttribute("Open") and door:FindFirstChild("Leaf").Position.X < at.X - 6, "out")
			world.pass(1)
			world.ask(player, "DoorUse", door)
			assert(door:GetAttribute("Open"), "nobody shuts it again")
		end
		Layout.GATES.steel_door = nil
	end,
	["every way out works, with what it asks for"] = function()
		for id, item in
			{
				rail_tunnel = "",
				logging_road = "",
				canal_barge = "",
				freight_gate = "key_freight_gate",
				south_checkpoint = "marks",
				radio_mast = "field_radio",
			}
		do
			local world, player, inventory = studio()
			stand(world, player, EXITS[id])
			world.pass(0.5)
			local said = world.last(player, "RaidExit")[1]
			assert(said.id == id)
			if item ~= "" then
				-- Not without it, and not from outside.
				world.ask(player, "RaidUse")
				world.pass(12)
				assert(result(world, player) == nil and said.leaveAt == nil, id)
				carry(inventory, player, item, if item == "marks" then 5000 else nil)
				stand(world, player, Vector3.new(0, 5, 0))
				world.pass(0.5)
				world.ask(player, "RaidUse")
				assert(Inventory.contains(inventory.person(player), `carried_{item}`))
				stand(world, player, EXITS[id])
				world.pass(0.5)
				world.ask(player, "RaidUse")
				world.pass(0.5)
				said = world.last(player, "RaidExit")[1]
				if id == "radio_mast" then
					assert(said.status == "coming")
					world.pass(60)
				end
			end
			world.pass(11)
			local out = result(world, player)
			assert(out and out.outcome == "extracted", id)
			local kept = world.saved.player_1.person
			local money = Inventory.find(kept, "carried_marks")
			assert(id ~= "south_checkpoint" or (money and money.item.count == 2000))
			assert(id ~= "freight_gate" or Inventory.find(kept, "carried_key_freight_gate").item.uses == 1)
			assert(id ~= "radio_mast" or not Inventory.contains(kept, "carried_field_radio"))
		end
	end,
	["the weir needs the whole squad and lets everyone out together"] = function()
		local game = Server.shared()
		game.memory.weir = {
			id = "weir",
			leavesAt = 1_800_000_100,
			squads = { { ids = { 1, 2 }, home = "home" }, { ids = { 3 }, home = "home" } },
		}
		local world = raidServer(game, 100)
		local ticket = { raid = "weir" }
		local a, b, c = world.join(1, nil, ticket), world.join(2, nil, ticket), world.join(3, nil, ticket)
		world.pass(2)
		local function says(player: any): any
			local message = world.last(player, "RaidExit")
			return message and message[1]
		end
		stand(world, c, EXITS.canal_weir)
		stand(world, a, EXITS.canal_weir)
		world.pass(10)
		assert(says(c).status == "squad" and says(a).status == "squad", "one was enough")
		assert(result(world, a) == nil and result(world, c) == nil)
		stand(world, b, EXITS.canal_weir)
		world.pass(1)
		assert(says(a).status == "open" and says(b).leaveAt and says(c).status == "squad")
		world.pass(9)
		assert(result(world, a).outcome == "extracted" and result(world, b).outcome == "extracted")
		assert(result(world, c) == nil)
	end,
	["a closed barge stays closed"] = function()
		local world = Server.new()
		world.roll = 0.9
		map(world)
		world.boot({ Range = RANGE })
		local player = world.join(1)
		world.pass(0.5)
		for _, exit in world.last(player, "RaidState")[1].exits do
			assert(exit.open == (exit.id ~= "canal_barge"), exit.id)
		end
		stand(world, player, EXITS.canal_barge)
		world.pass(15)
		assert(result(world, player) == nil and world.last(player, "RaidExit")[1].status == "closed")
	end,
	["stepping out starts the count again, and the dead don't get out"] = function()
		local world, player, inventory = studio()
		stand(world, player, EXITS.rail_tunnel)
		world.pass(5)
		stand(world, player, Vector3.new(0, 5, 0))
		world.pass(0.5)
		assert(#world.last(player, "RaidExit") == 0)
		stand(world, player, EXITS.rail_tunnel)
		world.pass(5)
		assert(result(world, player) == nil)
		player.humanoid.Health = 0
		world.pass(5)
		assert(result(world, player).outcome == "died" and inventory.person(player) == nil)
	end,
	["whatever one does at the very moment of getting out, the gun is in one place"] = function()
		local ways = {
			quits = function() end,
			["gives up"] = function(world, player)
				world.ask(player, "RaidLeave", "give up")
			end,
			dies = function(_, player)
				if player.Character then
					player.humanoid.Health = 0
				end
			end,
			drops = function(world, player, gun)
				world.ask(player, "InventoryAsk", "drop", gun)
			end,
		}
		local kept, lost = 0, 0
		for name, act in ways do
			for _, late in { -0.05, 0, 0.05, 0.3 } do
				local world, player, inventory = studio()
				local root: { any } = {}
				local open, close = inventory.open, inventory.close
				function inventory.open(item: any, ...: any)
					root[item.uid] = item
					return open(item, ...)
				end
				function inventory.close(uid: string)
					root[uid] = nil
					return close(uid)
				end
				local gun = inventory.person(player).parts.primary.uid
				stand(world, player, EXITS.rail_tunnel)
				world.pass(0.5)
				local out = world.last(player, "RaidExit")[1].leaveAt
				world.pass(out + late - world.workspace:GetServerTimeNow())
				act(world, player, gun)
				world.quit(player)
				world.pass(1)
				local places = if Inventory.contains(world.saved.player_1.person, gun) then 1 else 0
				kept, lost = kept + places, lost + 1 - places
				for _, item in root do
					places += if Inventory.contains(item, gun) then 1 else 0
				end
				assert(places == 1, `{name} {late}: in {places} places`)
			end
		end
		assert(kept > 0 and lost > 0, `{kept} got out, {lost} did not`)
	end,
	["giving up loses what one carries, and lies there for others"] = function()
		local world, player, inventory = studio()
		local gun = inventory.person(player).parts.primary.uid
		world.pass(20)
		for _, bad in { false, 1, true, "up", {} } :: { any } do
			world.ask(player, "RaidLeave", bad)
		end
		assert(result(world, player) == nil and player.Character, "a word was enough")
		world.ask(player, "RaidLeave", "give up")
		local over = result(world, player)
		assert(over.outcome == "missing" and over.gaveUp and #over.loss.gone > 0)
		assert(player.Character == nil and not Inventory.contains(world.saved.player_1.person, gun))
		world.ask(player, "RaidLeave", "give up") -- twice changes nothing
		assert(result(world, player) == over)
	end,
	["when the time is up everything is lost"] = function()
		local world, player, inventory = studio()
		local gun = inventory.person(player).parts.primary.uid
		world.pass(Rules.LENGTH - 5)
		assert(result(world, player) == nil)
		world.pass(6)
		assert(result(world, player).outcome == "missing" and player.Character == nil)
		assert(#result(world, player).loss.gone > 0)
		assert(not Inventory.contains(world.saved.player_1.person, gun))
		-- In Studio the next raid begins by itself.
		world.pass(Rules.RESULT + 2)
		assert(player.Character and inventory.person(player))
		assert(world.last(player, "RaidState")[1].phase == "running")
	end,
	["nobody is hurt before they see the raid, but not for long"] = function()
		local world, player = studio()
		local health = world.load("Health")
		local function hit(who: any): boolean
			local before = health.condition(who.Character).health
			health.damage(who.Character, "thorax", { damage = 20, penetration = 90, armorDamage = 1 })
			return health.condition(who.Character).health < before
		end
		assert(hit(player), "who sees the raid is safe")
		local slow, walker, late = world.join(2), world.join(3), world.join(4)
		slow.blind, walker.blind, late.blind = true, true, true
		world.pass(1)
		assert(health.sheltered(slow.Character) and not hit(slow), "shot behind a black screen")
		late.blind = false
		world.pass(0.5)
		assert(hit(late), "they see it now")
		local root = walker.Character:FindFirstChild("HumanoidRootPart")
		root.CFrame += Vector3.new(9, 0, 0)
		world.pass(0.5)
		assert(hit(walker), "safe while they walk about")
		world.pass(10)
		assert(hit(slow), "safe for ever")
	end,
	["whoever hurts somebody can be hurt, whatever their screen says"] = function()
		local world, player = studio()
		local cheat = world.join(2)
		cheat.blind = true
		world.pass(0.5)
		local health = world.load("Health")
		local shot = { damage = 1, penetration = 0, armorDamage = 0, by = cheat.Character }
		assert(health.sheltered(cheat.Character))
		health.damage(player.Character, "head", shot)
		assert(not health.sheltered(cheat.Character), "shoots, and nobody can shoot back")
	end,
	["the result counts kills"] = function()
		local world, player = studio()
		local health = world.load("Health")
		local victim = world.join(2)
		world.pass(0.5)
		local shot = { damage = 500, penetration = 90, armorDamage = 1, by = player.Character }
		health.damage(victim.Character, "head", shot)
		local enemy = instances.character(world.workspace)
		health.add(enemy)
		health.damage(enemy, "head", shot)
		player.humanoid.Health = 0
		local out = result(world, player)
		assert(out.players == 1 and out.enemies == 1)
		assert(#out.kills == 2 and out.kills[1].player and out.kills[1].who == "player")
		assert(out.kills[2].name == "A drifter" and out.kills[2].zone == "head" and out.kills[2].xp > 100)
	end,
	["the result says what dying cost, before the body has it"] = function()
		local world, player, inventory = studio()
		local person = inventory.person(player)
		local chain = Inventory.new("gold_chain", "chain")
		person.parts.special1 = Inventory.new("surgery_kit", "kit")
		table.clear(person.grids[1])
		table.insert(person.grids[1], { x = 0, y = 0, turned = false, item = chain })
		person.parts.helmet = Inventory.new("helmet_anvil", "helmet")
		person.parts.helmet.insured = player.UserId
		player.humanoid.Health = 0
		local loss = result(world, player).loss
		assert(loss.gone[1].id == "gold_chain" and loss.gone[1].worth == Items.get("gold_chain").price)
		assert(loss.insured[1].id == "helmet_anvil" and loss.kept[1].id == "surgery_kit")
		for _, find in loss.gone do
			assert(find.id ~= "soldier_tag", "their own tag is no loss")
		end
	end,
	["a dead player gets a new life in Studio, on their own place"] = function()
		local world, player, inventory = studio()
		local first = player.Character
		player.humanoid.Health = 0
		world.pass(1)
		world.ask(player, "RaidLeave")
		world.pass(1)
		assert(
			player.Character ~= first and inventory.person(player) == nil,
			"left before the body lay still"
		)
		world.ask(player, "RaidLeave")
		world.pass(0.5)
		assert(inventory.person(player) and player.humanoid.Health == 100)
		local at = player.humanoid.RootPart.Position
		assert(math.abs(at.Magnitude - 700) < 40)
	end,
	["only who is on the list gets into a raid, and only once"] = function()
		local game = Server.shared()
		game.memory.r1 = {
			id = "r1",
			leavesAt = 1_800_000_100,
			squads = { { ids = { 1 }, home = "home" }, { ids = { 2 }, home = "home" } },
		}
		local raid = raidServer(game, 100)
		local stranger = raid.join(9, nil, { raid = "r1" })
		local direct = raid.join(8)
		local liar = raid.join(7, nil, { raid = { "r1" } })
		raid.pass(1)
		assert(#raid.trips == 3 and not (stranger.Character or direct.Character or liar.Character))
		raid.quit(stranger)
		raid.quit(direct)
		raid.quit(liar)
		local player = raid.join(1, nil, { raid = "r1" })
		raid.pass(Rules.ARRIVE + 1) -- the other one never comes
		assert(player.Character)
		stand(raid, player, EXITS.rail_tunnel)
		raid.pass(8)
		assert(result(raid, player).outcome == "extracted")
		raid.quit(player)
		raid.join(1, nil, { raid = "r1" })
		raid.pass(1)
		assert(#raid.trips == 4 and raid.trips[4].place == LOBBY)
		-- Slow, but still in time; the next one isn't.
		local slow = raid.join(2, nil, { raid = "r1" })
		raid.pass(1)
		assert(slow.Character)
	end,
	["too late for a raid means back to the lobby with everything"] = function()
		local game = Server.shared()
		game.memory.r1 = {
			id = "r1",
			leavesAt = 1_800_000_100,
			squads = { { ids = { 1 }, home = "home" }, { ids = { 2 }, home = "home" } },
		}
		local raid = raidServer(game, 100)
		raid.join(1, nil, { raid = "r1" })
		raid.pass(Rules.ARRIVE + Rules.LATE + 5)
		local late = raid.join(2, nil, { raid = "r1" })
		raid.pass(1)
		assert(late.Character == nil and #raid.trips == 1 and raid.trips[1].player == late)
		local gun = game.saved.player_2.person.parts.primary
		raid.quit(late)
		assert(gun and game.saved.player_2.person.parts.primary == gun)
	end,
	["quitting in a raid leaves the body and the gear there"] = function()
		local world, player = studio()
		local gun = world.load("InventoryServer").person(player).parts.primary.uid
		world.quit(player)
		assert(bodies(world) == 1 and not Inventory.contains(world.saved.player_1.person, gun))
	end,
	["when Roblox can't move someone it's tried again, then they're told"] = function()
		local game = Server.shared()
		local lobby = lobbyServer(game)
		local player = lobby.join(1)
		lobby.pass(0.2)
		lobby.ask(player, "LobbyAsk", "start")
		lobby.pass(Rules.GATHER + 3)
		assert(#lobby.trips == 1 and lobbyView(lobby, player).queue.going)
		lobby.teleport.TeleportInitFailed.fire(player, nil, "flooded")
		lobby.pass(3)
		assert(
			#lobby.trips == 2
				and lobby.trips[2].options.ReservedServerId == lobby.trips[1].options.ReservedServerId
		)
		lobby.stuck = true
		lobby.teleport.TeleportInitFailed.fire(player, nil, "flooded")
		lobby.pass(60)
		assert(lobby.last(player, "LobbyNo")[1] == "Couldn't get to the raid. Your gear is safe")
		assert(lobbyView(lobby, player).queue == nil)
		lobby.stuck = false
		lobby.ask(player, "LobbyAsk", "start")
		assert(lobbyView(lobby, player).queue)
	end,
	["stopping, quitting and a broken list all let the squad try again"] = function()
		local lobby = lobbyServer(Server.shared())
		local a, b = lobby.join(1), lobby.join(2)
		lobby.pass(0.2)
		lobby.ask(a, "LobbyAsk", "invite", 2)
		lobby.ask(b, "LobbyAsk", "accept", 1)
		lobby.ask(b, "LobbyAsk", "ready", true)
		lobby.noMemory = true
		lobby.ask(a, "LobbyAsk", "start")
		assert(string.find(lobby.last(a, "LobbyNo")[1], "Try again"))
		lobby.noMemory = false
		lobby.pass(3)
		lobby.ask(b, "LobbyAsk", "ready", true)
		lobby.ask(a, "LobbyAsk", "start")
		lobby.ask(b, "LobbyAsk", "stop")
		assert(lobbyView(lobby, a).queue, "someone else than the leader stopped it")
		lobby.pass(3)
		lobby.ask(a, "LobbyAsk", "stop")
		assert(lobbyView(lobby, a).queue == nil)
		lobby.ask(b, "LobbyAsk", "ready", true)
		lobby.ask(a, "LobbyAsk", "start")
		assert(lobbyView(lobby, a).queue.players == 2, "still on the list from before")
		lobby.quit(b)
		local view = lobbyView(lobby, a)
		assert(view.queue == nil and #view.squad == 1)
		lobby.pass(Rules.GATHER * 2)
		assert(#lobby.trips == 0)
	end,
	["what the lists didn't take while they were down is told again"] = function()
		local game = Server.shared()
		local lobby = lobbyServer(game)
		local a, b = lobby.join(1), lobby.join(2)
		lobby.pass(0.2)
		lobby.ask(a, "LobbyAsk", "start")
		lobby.ask(b, "LobbyAsk", "start")
		lobby.pass(Rules.GATHER + 3)
		local ticket = lobby.trips[1].options.data
		lobby.quit(a)
		lobby.quit(b)
		local raid = raidServer(game, lobby.now)
		local a2, b2 = raid.join(1, nil, ticket), raid.join(2, nil, ticket)
		raid.pass(20)
		local record = game.memory[ticket.raid]
		assert(raid.last(b2, "RaidState")[1].phase == "running" and record.standing == 2)
		raid.noMemory = true
		a2.humanoid.Health = 0
		raid.pass(5)
		assert(record.standing == 2)
		raid.noMemory = false
		raid.pass(10)
		record = game.memory[ticket.raid]
		assert(record.standing == 1 and table.find(record.out, 1), "whoever died could be sent in again")
	end,
	["whoever comes a little later goes after a squad that is alone"] = function()
		local game = Server.shared()
		local lobby, other = lobbyServer(game), lobbyServer(game)
		local a, b, c = lobby.join(1), other.join(2), other.join(3)
		lobby.pass(0.2)
		lobby.ask(a, "LobbyAsk", "start")
		lobby.pass(Rules.GATHER + 3)
		lobby.quit(a)
		local ticket = lobby.trips[1].options.data
		local raid = raidServer(game, lobby.now)
		local a2 = raid.join(1, nil, ticket)
		raid.pass(70)
		assert(raid.last(a2, "RaidState")[1].phase == "running" and game.memory[ticket.raid].standing == 1)

		other.pass(raid.now - other.now)
		other.ask(b, "LobbyAsk", "start")
		assert(lobbyView(other, b).queue.running)
		other.pass(3)
		assert(#other.trips == 1 and other.trips[1].options.data.raid == ticket.raid, "a raid of their own")
		-- That makes two, and a third one would only come from behind.
		other.ask(c, "LobbyAsk", "start")
		assert(not lobbyView(other, c).queue.running)
		other.quit(b)
		raid.pass(5)
		stand(raid, a2, CFrame.new(0, 3, -700).Position)
		local b2 = raid.join(2, nil, ticket)
		raid.pass(3)
		local state = raid.last(b2, "RaidState")[1]
		assert(b2.Character and state.phase == "running" and #state.squad == 1)
		local away = (b2.humanoid.RootPart.Position - a2.humanoid.RootPart.Position).Magnitude
		assert(away > 1000, `they start {away} from the other one`)

		-- Once one is out it is a lone squad again, but not for who was in it.
		a2.humanoid.Health = 0
		raid.pass(3)
		local record = game.memory[ticket.raid]
		assert(record.standing == 1 and table.find(record.out, 1))
	end,
	["one of a squad whose trip failed can go after the others"] = function()
		local game = Server.shared()
		local lobby = lobbyServer(game)
		local a, b = lobby.join(1), lobby.join(2)
		lobby.pass(0.2)
		lobby.ask(a, "LobbyAsk", "invite", 2)
		lobby.ask(b, "LobbyAsk", "accept", 1)
		lobby.ask(b, "LobbyAsk", "ready", true)
		lobby.ask(a, "LobbyAsk", "start")
		lobby.pass(Rules.GATHER + 3)
		local ticket = lobby.trips[1].options.data
		lobby.quit(a)
		lobby.stuck = true
		lobby.teleport.TeleportInitFailed.fire(b, nil, "flooded")
		lobby.pass(25)
		lobby.stuck = false
		assert(lobby.last(b, "LobbyNo")[1] == "Couldn't get to the raid. Your gear is safe")
		local raid = raidServer(game, lobby.now)
		local a2 = raid.join(1, nil, ticket)
		raid.pass(Rules.ARRIVE + 10)
		assert(a2.Character and raid.last(a2, "RaidState")[1].phase == "running", "waits for ever")
		lobby.pass(raid.now - lobby.now)
		-- Also while the next raid is filling up already.
		lobby.ask(lobby.join(3), "LobbyAsk", "start")
		lobby.pass(0.5)
		lobby.ask(b, "LobbyAsk", "leave")
		lobby.ask(b, "LobbyAsk", "start")
		lobby.pass(3)
		assert(lobby.trips[#lobby.trips].options.data.raid == ticket.raid, "a raid without the others")
		lobby.quit(b)
		local b2 = raid.join(2, nil, ticket)
		raid.pass(3)
		assert(b2.Character and raid.load("RaidFlow").sameSquad(a2, b2))
	end,
	["newcomers and others never share a raid, not one that has left either"] = function()
		local lobby = lobbyServer(Server.shared())
		local Rosters = lobby.load("Rosters")
		local function into(id: number, new: boolean): any
			return Rosters.join({ ids = { id }, home = "" }, false, new)
		end
		local first, other = into(1, true), into(2, false)
		assert(first.new and not other.new and first.id ~= other.id)
		lobby.pass(Rules.GATHER + 5)
		local late, after = into(3, true), into(4, false)
		assert(late.id == first.id and late.new, "no newcomer after the newcomer")
		assert(after.id == other.id and not after.new)
		-- Nobody is pointed from one kind at the other when there is no more room.
		local five, six = into(5, true), into(6, false)
		assert(five.new and not six.new and five.id ~= six.id)
		assert(five.id ~= first.id and six.id ~= other.id, "behind two who fight")
	end,
	["a full raid sends the next squad to a new one"] = function()
		local lobby = lobbyServer(Server.shared())
		local players = {}
		for id = 1, 10 do
			players[id] = lobby.join(id)
		end
		lobby.pass(0.2)
		for id = 1, 10 do
			lobby.ask(players[id], "LobbyAsk", "start")
		end
		lobby.pass(3)
		assert(#lobby.trips == 10 // Rules.SQUADS * Rules.SQUADS, `{#lobby.trips}`)
		assert(lobbyView(lobby, players[10]).queue.players == 2)
		for id = 1, #lobby.trips do
			lobby.quit(players[id])
		end
		lobby.pass(Rules.GATHER)
		assert(#lobby.trips == 10)
		assert(lobby.trips[9].options.ReservedServerId ~= lobby.trips[1].options.ReservedServerId)
	end,
	["the server's log says what everybody took in and out"] = function()
		local world, player, inventory = studio()
		local function last(): string
			for i = #world.lines, 1, -1 do
				if string.find(world.lines[i], "^%[Raid%]") then
					return world.lines[i]
				end
			end
			return ""
		end
		assert(string.find(last(), " 1 goes in, %d+ things: "), last())
		carry(inventory, player, "bandage", 3)
		player.Character:FindFirstChildOfClass("Humanoid").Health = 0
		world.pass(0.5)
		local line = last()
		assert(string.find(line, " 1 dies, ") and string.find(line, "bandage x3"), line)
		assert(#line <= 904, "Studio would cut it")
		local things, names = world.load("RaidLog").list({ id = "pmc", uid = "a", parts = {} })
		assert(things == 0 and names == "")
	end,
	["nonsense from a client changes nothing"] = function()
		local lobby = lobbyServer(Server.shared())
		local player = lobby.join(1)
		local world, runner, inventory = studio()
		local gear = inventory.person(runner)
		for _, bad in { 0 / 0, math.huge, 1.5, "x", {}, true, 1 } :: { any } do
			for _, name in
				{ "invite", "accept", "decline", "kick", "ready", "leave", "stop", "nothing", bad } :: { any }
			do
				lobby.pass(0.3)
				lobby.ask(player, "LobbyAsk", name, bad)
			end
			world.pass(1)
			world.ask(runner, "RaidUse", bad)
			world.ask(runner, "RaidLeave", bad)
		end
		local view = lobbyView(lobby, player)
		assert(#view.squad == 1 and view.queue == nil and #lobby.trips == 0)
		assert(inventory.person(runner) == gear and result(world, runner) == nil)
	end,
}
