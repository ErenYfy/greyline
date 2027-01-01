--!strict
-- Two friends, from the first invite to the end of a raid and on to the next one,
-- on real servers with fake players. Whatever one of them does, the other is told
-- in words, and neither is ever stuck.
local harness = require("./harness")
local instances = require("./instances")
local Server = require("./server")
local Going = harness.shared("Raid/Going")
local Rules = harness.shared("Raid/Rules")
local CFrame, Vector3 = harness.CFrame, harness.Vector3

local RANGE = { build = function() end, hit = function() end }
local LOBBY, RAID = 11, 22
local OUT = Vector3.new(800, 5, 0)

local function marker(world: any, tag: string, at: any): any
	local part = instances.new("Part", tag, world.workspace)
	part.CFrame, part.Position, part.Size = at, at.Position, Vector3.new(20, 14, 20)
	part:AddTag(tag)
	return part
end

local function lobbyServer(game: any, now: number?): any
	local world = Server.new(game)
	world.places = { lobby = LOBBY, raid = RAID }
	world.now = now or world.now
	world.boot({}, "hideout")
	return world
end

local function raidServer(game: any, now: number): any
	local world = Server.new(game)
	world.places = { lobby = LOBBY, raid = RAID }
	world.now, world.roll = now, 0
	for i = 1, 8 do
		marker(world, "PlayerSpawn", CFrame.Angles(0, i * math.pi / 4, 0) * CFrame.new(0, 0, -700))
	end
	marker(world, "Extract", CFrame.new(OUT)):SetAttribute("Id", "rail_tunnel")
	world.boot({ Range = RANGE })
	return world
end

local function view(world: any, player: any): any
	return world.last(player, "LobbyState")[1]
end

local function said(world: any, player: any): string?
	local message = world.last(player, "LobbyNo")
	return message and message[1]
end

local function ask(world: any, player: any, name: string, arg: any?)
	world.ask(player, "LobbyAsk", name, arg)
	world.pass(1)
end

local function expect(got: any, wanted: any)
	assert(got == wanted, `"{got}" instead of "{wanted}"`)
end

-- A lobby with both in one squad, the first one leads.
local function pair(game: any): (any, any, any)
	local lobby = lobbyServer(game)
	local a, b = lobby.join(1), lobby.join(2)
	lobby.pass(1)
	ask(lobby, a, "invite", 2)
	ask(lobby, b, "accept", 1)
	return lobby, a, b
end

-- Both in a raid, and the lobby they came from is closed.
local function raid(game: any, only: number?): (any, any, any, any)
	local lobby, a, b = pair(game)
	ask(lobby, b, "ready", true)
	ask(lobby, a, "start")
	lobby.pass(Rules.GATHER + 2)
	assert(#lobby.trips == 2)
	local ticket = lobby.trips[1].options.data
	lobby.quit(a)
	lobby.quit(b)
	local world = raidServer(game, lobby.now)
	local a2 = world.join(1, nil, ticket)
	local b2 = if only then nil else world.join(2, nil, ticket)
	world.pass(if only then Rules.ARRIVE + 2 else 3)
	return world, a2, b2, { ticket = ticket, home = lobby.job }
end

local function die(world: any, player: any)
	player.humanoid.Health = 0
	world.pass(3)
end

local function goHome(world: any, player: any): any
	world.ask(player, "RaidLeave")
	world.pass(1)
	local trip = world.trips[#world.trips]
	assert(trip.player == player and trip.place == LOBBY, "not on the way home")
	world.quit(player)
	return trip.options.ServerInstanceId
end

return {
	["a whole evening: asked, ready, in, one dies, the other plays on, and again"] = function()
		local game = Server.shared()
		local lobby = lobbyServer(game)
		local a = lobby.join(1)
		lobby.pass(1)
		-- The friend came by the message Roblox sent them.
		lobby.referred = { [2] = 1 }
		local b = lobby.join(2)
		lobby.pass(1)
		expect(said(lobby, a), "Player2 is here. They are asked into your squad")
		expect(view(lobby, b).invites[1].id, 1)
		ask(lobby, b, "accept", 1)
		expect(said(lobby, a), "Player2 is in your squad now")
		expect(Going.squad(view(lobby, a)), "Player2 isn't ready yet")
		local words, mine = Going.squad(view(lobby, b))
		assert(words == "Your squad waits for you" and mine)
		ask(lobby, a, "start")
		expect(said(lobby, a), "Not everyone is ready")
		ask(lobby, b, "ready", true)
		expect(said(lobby, a), "Player2 is ready. You can start")
		expect(Going.squad(view(lobby, b)), "Your leader can start")
		ask(lobby, b, "ready", false)
		expect(said(lobby, a), "Player2 isn't ready any more")
		ask(lobby, b, "ready", true)
		ask(lobby, a, "start")
		ask(lobby, a, "stop")
		expect(said(lobby, b), "Player1 called it off. Say again when you're ready")
		ask(lobby, b, "ready", true)
		ask(lobby, a, "start")
		lobby.pass(Rules.GATHER + 2)
		local ticket = lobby.trips[1].options.data
		lobby.quit(a)
		lobby.quit(b) -- and with that the lobby is gone
		local world = raidServer(game, lobby.now)
		a = world.join(1, nil, ticket)
		world.pass(1)
		expect(world.last(a, "RaidState")[1].called[2], "Player2")
		b = world.join(2, nil, ticket)
		world.pass(3)
		assert(a.Character and b.Character)

		-- The leader dies and goes home, to a lobby that isn't there any more.
		die(world, a)
		expect(goHome(world, a), lobby.job)
		local second = lobbyServer(game, world.now)
		a = second.join(1)
		second.pass(3)
		local now = view(second, a)
		assert(#now.squad == 2 and now.squad[2].away and not now.squad[2].elsewhere, "forgot the friend")
		expect(now.squad[2].name, "Player2")
		expect(Going.squad(now), "Player2 is still in a raid")
		assert(now.follow == nil)
		ask(second, a, "start")
		expect(said(second, a), "Someone is still in a raid")
		second.pass(5 * 60)
		assert(#view(second, a).squad == 2, "lost patience")

		-- The friend gets out, and is sent where the other one is now.
		world.pass(8)
		b.Character:PivotTo(CFrame.new(OUT))
		world.load("Characters").moved(b, OUT)
		world.pass(12)
		expect(world.last(b, "RaidResult")[1].outcome, "extracted")
		expect(goHome(world, b), second.job)
		b = second.join(2)
		second.pass(3)
		expect(said(second, a), "Player2 is back")
		now = view(second, b)
		assert(#now.squad == 2 and now.leader == 1 and not now.squad[1].away)
		ask(second, b, "ready", true)
		ask(second, a, "start")
		assert(view(second, b).queue.players == 2, "no second raid")
	end,

	["no, no answer, and too late"] = function()
		local lobby = lobbyServer(Server.shared())
		local a, b, c = lobby.join(1), lobby.join(2), lobby.join(3)
		lobby.pass(1)
		ask(lobby, a, "invite", 2)
		ask(lobby, b, "decline", 1)
		expect(said(lobby, a), "Player2 doesn't want to right now")
		ask(lobby, a, "invite", 2)
		lobby.pass(200)
		expect(said(lobby, a), "Player2 didn't answer")
		assert(#view(lobby, b).invites == 0)
		ask(lobby, b, "accept", 1)
		expect(said(lobby, b), "That invite is gone")
		-- Whoever is about to leave can't be asked any more, and it shows.
		ask(lobby, c, "start")
		for _, other in view(lobby, a).others do
			assert(other.busy == (other.id == 3))
		end
		ask(lobby, a, "invite", 3)
		expect(said(lobby, a), "They are about to leave for a raid")
	end,

	["the leader leaves, and the next one is told"] = function()
		local lobby, a, b = pair(Server.shared())
		local c = lobby.join(3)
		ask(lobby, a, "invite", 3)
		ask(lobby, c, "accept", 1)
		ask(lobby, a, "leave")
		expect(said(lobby, a), "You left the squad")
		expect(said(lobby, b), "Player1 left your squad. You lead it now")
		expect(said(lobby, c), "Player1 left your squad")
		expect(view(lobby, c).leader, 2)
		-- With nobody else there is nothing to lead.
		ask(lobby, c, "leave")
		expect(said(lobby, b), "Player3 left your squad")
	end,

	["closing the game while it counts down, and coming back"] = function()
		local lobby, a, b = pair(Server.shared())
		ask(lobby, b, "ready", true)
		ask(lobby, a, "start")
		lobby.quit(b)
		expect(said(lobby, a), "Player2 left the game, so the raid is off")
		assert(view(lobby, a).queue == nil)
		lobby.pass(30)
		b = lobby.join(2)
		lobby.pass(1)
		expect(said(lobby, a), "Player2 is back. They are asked into your squad")
		ask(lobby, b, "accept", 1)
		ask(lobby, b, "ready", true)
		ask(lobby, a, "start")
		assert(view(lobby, b).queue)
	end,

	["one goes to a friend in another lobby, and only to a friend"] = function()
		local game = Server.shared()
		local one, two = lobbyServer(game), lobbyServer(game)
		local a, b = one.join(1), two.join(2)
		one.pass(3)
		two.pass(3)
		two.playing = { [1] = { LOBBY, one.job } }
		assert(view(two, b).raids == RAID)
		ask(two, b, "visit", 1)
		expect(said(two, b), "You can only go to friends")
		two.friends = { ["2 1"] = true }
		ask(two, b, "visit", "1")
		ask(two, b, "visit", 1.5)
		assert(#two.trips == 0)
		two.playing = { [1] = { RAID, "raid 7" } }
		ask(two, b, "visit", 1)
		expect(said(two, b), "They are in a raid now")
		two.playing = nil
		ask(two, b, "visit", 1)
		expect(said(two, b), "They aren't playing any more")
		-- With a squad of their own they'd leave it behind.
		two.playing = { [1] = { LOBBY, one.job } }
		local c = two.join(3)
		two.pass(1)
		ask(two, c, "invite", 2)
		ask(two, b, "accept", 3)
		ask(two, b, "visit", 1)
		expect(said(two, b), "Leave your squad first")
		ask(two, b, "leave")
		ask(two, b, "visit", 1)
		assert(#two.trips == 1)
		local options = two.trips[1].options
		expect(options.ServerInstanceId, one.job)
		two.quit(b)
		one.friends = two.friends
		b = one.join(2, nil, options.data)
		one.pass(3)
		expect(said(one, a), "Player2 came to you. They are asked into your squad")
		assert(view(one, b).invites[1].id == 1)
		-- Somebody who only says that they came for a friend is asked by nobody.
		local d = one.join(4, nil, { visit = 1 })
		one.pass(3)
		assert(#view(one, d).invites == 0)
	end,

	["friends who play: those one can go to first, nobody twice"] = function()
		local Friends = harness.shared("Raid/Friends")
		local function at(id: number, name: string, place: number?): any
			return { VisitorId = id, UserName = name, DisplayName = "", PlaceId = place }
		end
		local list = Friends.pick({
			at(1, "Zoe", LOBBY),
			at(2, "Ada", RAID),
			at(3, "Bo", LOBBY),
			at(4, "Cy", 5),
			at(5, "Di"),
			at(6, "Eve", LOBBY),
		}, LOBBY, RAID, { [6] = true })
		local names = {}
		for _, friend in list do
			table.insert(names, `{friend.name}{if friend.raid then " raid" else ""}`)
		end
		expect(table.concat(names, ", "), "Bo, Zoe, Ada raid")
		-- Before there is a raid place nobody is in one.
		assert(#Friends.pick({ at(2, "Ada", RAID) }, LOBBY, nil, {}) == 0)
	end,

	["both home at once in different lobbies find together again"] = function()
		local game = Server.shared()
		local world, a, b = raid(game)
		die(world, a)
		die(world, b)
		goHome(world, a)
		goHome(world, b)
		local one, two = lobbyServer(game, world.now), lobbyServer(game, world.now)
		a, b = one.join(1), two.join(2)
		one.pass(13)
		two.pass(13)
		local hers = view(two, b)
		assert(#hers.squad == 2 and hers.squad[1].elsewhere and hers.follow == 1)
		expect(Going.squad(hers), "Player1 is in another lobby")
		-- Only one of the two goes, or they'd change places.
		assert(view(one, a).squad[2].elsewhere and view(one, a).follow == nil)
		ask(one, a, "follow")
		assert(#one.trips == 0)
		ask(two, b, "follow")
		expect(said(two, b), "On the way to Player1")
		expect(two.trips[1].options.ServerInstanceId, one.job)
		two.quit(b)
		b = one.join(2)
		one.pass(3)
		local now = view(one, b)
		assert(#now.squad == 2 and now.leader == 1 and not now.squad[1].away and now.follow == nil)
		expect(said(one, a), "Player2 is back")
	end,

	["who leaves the squad, or the game, isn't waited for"] = function()
		for _, how in { "squad", "game" } do
			local game = Server.shared()
			local world, a, b = raid(game)
			die(world, b)
			goHome(world, b)
			local lobby = lobbyServer(game, world.now)
			b = lobby.join(2)
			lobby.pass(3)
			assert(#view(lobby, b).squad == 2)
			die(world, a)
			if how == "game" then
				world.quit(a)
			else
				goHome(world, a)
				local other = lobbyServer(game, world.now)
				a = other.join(1)
				other.pass(3)
				ask(other, a, "leave")
				other.pass(1)
			end
			lobby.pass(13)
			expect(said(lobby, b), "Player1 isn't in your squad any more")
			assert(#view(lobby, b).squad == 1)
			ask(lobby, b, "start")
			assert(view(lobby, b).queue, how)
		end
	end,

	["who never gets into the raid, or late"] = function()
		local world, a, _, know = raid(Server.shared(), 1)
		world.pass(12)
		expect(world.last(a, "ProgressNews")[1], "Player2 didn't get here. You go without them")
		world.join(2, nil, know.ticket)
		world.pass(3)
		expect(world.last(a, "ProgressNews")[1], "Player2 is here now")
		-- Somebody who lost the connection was in it: that is said in its own words.
		local other, c, d = raid(Server.shared())
		other.pass(3)
		other.quit(d)
		other.pass(12)
		expect(other.last(c, "ProgressNews")[1], "Player2 lost the connection")
	end,

	["when only one of two can be moved, the other still gets there"] = function()
		local lobby, a, b = pair(Server.shared())
		ask(lobby, b, "ready", true)
		ask(lobby, a, "start")
		lobby.pass(Rules.GATHER + 2)
		for _ = 1, 5 do
			lobby.teleport.TeleportInitFailed.fire(a, nil, "full")
			lobby.pass(12)
		end
		expect(said(lobby, a), "Couldn't get to the raid. Your gear is safe")
		assert(view(lobby, a).queue == nil)
		assert(view(lobby, b).queue and view(lobby, b).queue.going, "their loading screen went away")
		lobby.quit(b)
		lobby.pass(3)
		expect(Going.squad(view(lobby, a)), "Player2 is still in a raid")
		ask(lobby, a, "leave")
		ask(lobby, a, "start")
		assert(view(lobby, a).queue, "stuck")
	end,

	["without the shared memory everybody still gets home"] = function()
		local game = Server.shared()
		local world, a, b, know = raid(game)
		world.noMemory = true
		die(world, a)
		expect(goHome(world, a), know.home)
		local lobby = lobbyServer(game, world.now)
		lobby.noMemory = true
		a = lobby.join(1)
		lobby.pass(20)
		assert(#view(lobby, a).squad == 1 and b.Character)
		ask(lobby, a, "invite", 7)
		expect(said(lobby, a), "They aren't here")
	end,
	["they let a leader who comes back their way pass before they go along"] = function()
		local met, back = 0, 0
		for seed = 1, 6 do
			local a = arena.new({}, seed, 400)
			local squad = arena.squad(a)
			local first = a:add({ side = "b", at = Vector3.new(0, 0, 60), squad = squad })
			local second = a:add({ side = "b", at = Vector3.new(4, 0, 72), squad = squad })
			first.route = harness.shared("Ai/Routes").new({ Vector3.zero, Vector3.new(0, 0, 90) })
			local turned = false
			a:run(60, function()
				turned = turned or first.position.Z < 8
				if turned and first.velocity.Z > 1 and first.position.Z < second.position.Z - 2 then
					met += 1
					back += if second.velocity.Z < -1 then 1 else 0
				end
				return turned and first.position.Z > 60
			end)
			assert(second.position.Z > 25, `stayed behind at {second.position}`)
		end
		assert(met > 20, `they never met: {met}`)
		assert(back <= met / 12, `walked towards the leader {back} of {met} times`)
	end,
}
