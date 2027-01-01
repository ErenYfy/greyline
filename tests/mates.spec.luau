--!strict
-- Two friends in a raid: handing things over, and bringing home what the other
-- one lost. Real servers with fake players.
local harness = require("./harness")
local instances = require("./instances")
local Server = require("./server")
local Belongings = harness.shared("Economy/Belongings")
local Inventory = harness.shared("Inventory")
local CFrame, Vector3 = harness.CFrame, harness.Vector3

local EXIT = Vector3.new(800, 5, 0)

local function marker(world: any, tag: string, at: any): any
	local part = instances.new("Part", tag, world.workspace)
	part.CFrame, part.Position, part.Size = at, at.Position, Vector3.new(20, 14, 20)
	part:AddTag(tag)
	return part
end

local function lobbyServer(game: any): any
	local world = Server.new(game)
	world.places = { lobby = 11, raid = 22 }
	world.boot({}, "hideout")
	return world
end

-- One and Two go in as a squad, Three alone. What they carry is their own.
local function together(change: ((game: any) -> ())?): (any, any, any, any, any)
	local game = Server.shared()
	local lobby = lobbyServer(game)
	local players = { lobby.join(1), lobby.join(2), lobby.join(3) }
	lobby.pass(0.2)
	for id = 1, 3 do
		Inventory.walk(game.saved[`player_{id}`].person, function(item: any)
			item.issued = nil
			return false
		end)
	end
	if change then
		change(game)
	end
	lobby.ask(players[1], "LobbyAsk", "invite", 2)
	lobby.ask(players[2], "LobbyAsk", "accept", 1)
	lobby.ask(players[2], "LobbyAsk", "ready", true)
	lobby.ask(players[3], "LobbyAsk", "start")
	lobby.ask(players[1], "LobbyAsk", "start")
	lobby.pass(63)
	for _, player in players do
		lobby.quit(player)
	end
	local raid = Server.new(game)
	raid.places = { lobby = 11, raid = 22 }
	raid.now, raid.roll = lobby.now, 0
	for i = 1, 8 do
		marker(raid, "PlayerSpawn", CFrame.Angles(0, i * math.pi / 4, 0) * CFrame.new(0, 0, -700))
	end
	marker(raid, "Extract", CFrame.new(EXIT)):SetAttribute("Id", "rail_tunnel")
	raid.boot({ Range = { build = function() end, hit = function() end } })
	local tickets = {}
	for _, trip in lobby.trips do
		tickets[trip.player.UserId] = trip.options.data
	end
	local ticket = lobby.trips[1].options.data
	local all = {}
	for id = 1, 3 do
		all[id] = raid.join(id, nil, tickets[id] or ticket)
	end
	raid.pass(2)
	return game, raid, all[1], all[2], all[3]
end

local function stand(world: any, player: any, at: any)
	player.Character:PivotTo(CFrame.new(at))
	world.load("Characters").moved(player, at)
end

local function getOut(world: any, player: any)
	stand(world, player, EXIT)
	world.pass(12)
	assert(world.last(player, "RaidResult")[1].outcome == "extracted")
end

local function put(person: any, id: string, count: number?): any
	local item = Inventory.new(id, `put_{id}`)
	item.count = count or item.count
	assert(Inventory.stow(person, item) == nil)
	return item
end

return {
	["a mate beside you takes what you hand over, nobody else does"] = function()
		local _, raid, one, two, three = together()
		local inventory = raid.load("InventoryServer")
		local mine, theirs = inventory.person(one), inventory.person(two)
		local ammo = put(mine, "bandage")
		local function give(uid: any)
			raid.ask(one, "InventoryAsk", "give", uid)
			raid.pass(1)
		end
		local spot = Vector3.new(50, 5, 50)
		stand(raid, one, spot)
		stand(raid, two, spot + Vector3.new(40, 0, 0))
		stand(raid, three, spot + Vector3.new(3, 0, 0))
		give(ammo.uid)
		assert(Inventory.contains(mine, ammo.uid), "to somebody far away or a stranger")
		stand(raid, two, spot + Vector3.new(5, 0, 0))
		give(ammo.uid)
		assert(not Inventory.contains(mine, ammo.uid) and Inventory.contains(theirs, ammo.uid))
		assert(string.find(raid.last(two, "ProgressNews")[1], "gave you"))
		for _, bad in
			{ "nothing", mine.uid, 7, {}, mine.parts.secure and mine.parts.secure.uid or "x" } :: { any }
		do
			give(bad)
		end
		assert(mine.parts.secure == nil or Inventory.contains(mine, mine.parts.secure.uid))
		-- No room: it stays where it is.
		theirs.parts = {}
		for i, grid in theirs.grids do
			table.clear(grid)
			theirs.grids[i] = { { x = 0, y = 0, turned = false, item = Inventory.new("bandage", `full{i}`) } }
		end
		local rifle = mine.parts.primary
		theirs.parts.primary, theirs.parts.secondary =
			Inventory.new("ar556_sentry", "g1"), Inventory.new("ar556_sentry", "g2")
		give(rifle.uid)
		assert(mine.parts.primary == rifle)
		-- The dead take nothing.
		theirs.parts.secondary = nil
		two.humanoid.Health = 0
		raid.pass(1)
		give(rifle.uid)
		assert(mine.parts.primary == rifle)
	end,
	["what a fallen mate had goes home with you, and back to them"] = function()
		local game, raid, one, two, three = together()
		local inventory = raid.load("InventoryServer")
		local mine, body, other = inventory.person(one), inventory.person(two), inventory.person(three)
		local rifle, rig = body.parts.primary, body.parts.armor or body.parts.rig
		local found = put(body, "bandage") -- picked up in there, so it isn't theirs
		local knife = Inventory.new("bandage", "mine_in_there")
		two.humanoid.Health = 0
		raid.pass(1)
		mine.parts.secondary = Inventory.remove(body, rifle.uid)
		assert(Inventory.stow(mine, Inventory.remove(body, found.uid)) == nil)
		if rig then
			other.parts.secondary = Inventory.remove(body, rig.uid)
		end
		getOut(raid, one)
		getOut(raid, three)
		local saved = game.saved.player_1
		assert(#saved.theirs == 1 and saved.theirs[1].owner == 2)
		assert(
			table.find(saved.theirs[1].uids, rifle.uid) and not table.find(saved.theirs[1].uids, found.uid)
		)
		assert(game.saved.player_3.theirs == nil, "a stranger keeps what they take")
		raid.quit(one)
		raid.quit(two)

		local lobby = lobbyServer(game)
		lobby.pass(raid.now - lobby.now)
		local home = lobby.join(1)
		lobby.pass(1)
		saved = game.saved.player_1
		assert(string.find(lobby.last(home, "ProgressNews")[1], "gear of"))
		assert(lobby.last(home, "ParcelState")[2][1].owner == 2)
		local before = #saved.person.parts
		lobby.ask(home, "InsuranceAsk", "giveBack", 99)
		assert(saved.person.parts.secondary.uid == rifle.uid and #saved.person.parts == before)
		lobby.ask(home, "InsuranceAsk", "giveBack", 2)
		lobby.pass(3)
		assert(saved.person.parts.secondary == nil and #saved.theirs == 0 and #saved.sending == 0)
		lobby.ask(home, "InsuranceAsk", "giveBack", 2)
		lobby.pass(1)
		local back = lobby.join(2)
		lobby.pass(1)
		local parcels = game.saved.player_2.parcels
		assert(#parcels == 1 and parcels[1].from == "mate" and parcels[1].who ~= nil)
		assert(#parcels[1].items == 1 and parcels[1].items[1].id == rifle.id)
		lobby.ask(back, "InsuranceAsk", "collect", parcels[1].id)
		assert(#game.saved.player_2.parcels == 0)
		local there = false
		Inventory.walk(game.saved.player_2.stash, function(item: any)
			there = there or item.id == rifle.id
			return false
		end)
		assert(there and knife)
	end,
	["a bag goes back without what you put into it, and sold things are forgotten"] = function()
		local stash, person = Inventory.new("@stash", "s"), Inventory.new("@person", "p")
		local bag, own, held =
			Inventory.new("daypack", "bag"), Inventory.new("bandage", "own"), Inventory.new("bandage", "held")
		person.parts = { backpack = bag }
		assert(Inventory.add(bag, own) == nil and Inventory.add(bag, held) == nil)
		local theirs = { owner = 2, name = "Dana", uids = { "bag", "held", "sold" } }
		assert(#Belongings.find(theirs, { person, stash }) == 1, "one thing with what is in it")
		local noted = Belongings.note({ theirs }, {}, { person, stash })
		assert(#noted == 1 and #noted[1].uids == 2)
		local taken, mine = Belongings.take(theirs, { person, stash })
		assert(#taken == 1 and taken[1] == bag and Inventory.contains(bag, "held"))
		assert(#mine == 1 and mine[1].uid == "own" and person.parts.backpack == nil)
		assert(#Belongings.note(noted, {}, { person, stash }) == 0)
	end,
}
