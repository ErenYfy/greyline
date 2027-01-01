--!strict
-- Losing the connection in the middle of a raid and coming back, between a real
-- lobby and a real raid server with fake players.
local harness = require("./harness")
local instances = require("./instances")
local Server = require("./server")
local Inventory = harness.shared("Inventory")
local Queue = harness.shared("Raid/Queue")
local Return = harness.shared("Raid/ReturnLayout")
local Zoom = harness.shared("Menu/Zoom")
local CFrame, Vector3 = harness.CFrame, harness.Vector3

local RANGE = { build = function() end, hit = function() end }
local LOBBY, RAID = 11, 22

local function server(game: any, place: string?, now: number?): any
	local world = Server.new(game)
	world.places = { lobby = LOBBY, raid = RAID }
	world.now = now or world.now
	if place == nil then
		for i = 1, 8 do
			local part = instances.new("Part", "PlayerSpawn", world.workspace)
			local at = CFrame.Angles(0, i * math.pi / 4, 0) * CFrame.new(0, 0, -700)
			part.CFrame, part.Position, part.Size = at, at.Position, Vector3.new(20, 14, 20)
			part:AddTag("PlayerSpawn")
		end
		local out = instances.new("Part", "Extract", world.workspace)
		out.CFrame, out.Position, out.Size =
			CFrame.new(800, 5, 0), Vector3.new(800, 5, 0), Vector3.new(20, 14, 20)
		out:AddTag("Extract")
		out:SetAttribute("Id", "rail_tunnel")
		for i = 1, 12 do
			local point = instances.new("Part", "LootPoint", world.workspace)
			point.CFrame = CFrame.new(118 + i, 3, 44)
			point.Position = point.CFrame.Position
			point:AddTag("LootPoint")
			point:SetAttribute("Kind", "shelf")
		end
	end
	world.roll = if place then 0 else 0.99 -- so every shelf has something
	world.boot(if place then {} else { Range = RANGE }, place)
	world.roll = 0
	return world
end

-- Two strangers in one raid that runs.
local function start(blind: boolean?, together: boolean?): any
	local game = Server.shared()
	local lobby = server(game, "hideout")
	local a, b = lobby.join(1), lobby.join(2)
	lobby.pass(0.2)
	if together then
		lobby.ask(a, "LobbyAsk", "invite", 2)
		lobby.ask(b, "LobbyAsk", "accept", 1)
		lobby.ask(b, "LobbyAsk", "ready", true)
	else
		lobby.ask(b, "LobbyAsk", "start")
	end
	lobby.ask(a, "LobbyAsk", "start")
	lobby.pass(63)
	local ticket = lobby.trips[1].options.data
	lobby.quit(a)
	lobby.quit(b)
	local raid = server(game, nil, lobby.now)
	local t: any = { game = game, lobby = lobby, raid = raid, ticket = ticket }
	t.a, t.b = raid.join(1, nil, ticket), raid.join(2, nil, ticket)
	t.a.blind = blind
	raid.pass(2)
	assert(t.a.Character and t.b.Character, "they are in")
	t.inventory, t.health = raid.load("InventoryServer"), raid.load("Health")
	-- Something found, and something used up.
	local person = t.inventory.person(t.a)
	table.clear(person.grids[1])
	local coin = Inventory.new("gold_chain", "found_chain")
	coin.found = true
	table.insert(person.grids[1], { x = 0, y = 0, turned = false, item = coin })
	t.gun = person.parts.primary.uid
	return t
end

local function has(person: any, uid: string): boolean
	return Inventory.contains(person, uid)
end

-- How often a thing is anywhere in the saves and in the raid's hands.
local function times(t: any, uid: string): number
	local n = 0
	for _, data in t.game.saved do
		n += (if has(data.person, uid) then 1 else 0) + (if has(data.stash, uid) then 1 else 0)
	end
	return n
end

-- The raid's server is empty and goes down.
local function down(t: any)
	t.raid.close()
	t.raid.pass(1)
end

-- Through the question in the lobby into a new server of the same raid, or into
-- `raid`. Returns the player there, or nil and why the lobby said no.
local function again(t: any, id: number?, raid: any?): (any, string?)
	t.lobby.now = math.max(t.lobby.now, t.raid.now)
	local waiting = t.lobby.join(id or 1)
	t.lobby.pass(1)
	if t.lobby.last(waiting, "RaidReturn") == nil or t.lobby.last(waiting, "RaidReturn")[1] == nil then
		local no = t.lobby.last(waiting, "LobbyNo")
		t.lobby.quit(waiting)
		return nil, no and no[1]
	end
	t.lobby.ask(waiting, "RaidReturn", true)
	t.lobby.pass(1)
	local ticket = t.lobby.trips[#t.lobby.trips].options.data
	assert(ticket.raid == t.ticket.raid)
	t.lobby.quit(waiting)
	if raid == nil then
		raid = server(t.game, nil, t.lobby.now)
		t.raid, t.inventory, t.health = raid, raid.load("InventoryServer"), raid.load("Health")
	end
	raid.now = math.max(raid.now, t.lobby.now)
	local back = raid.join(id or 1, nil, ticket)
	raid.pass(2)
	return back
end

-- How many things on the ground this player was shown.
local function finds(raid: any, player: any): number
	local n = 0
	for _, args in raid.told(player, "LootNear") do
		for _ in args[1] do
			n += 1
		end
	end
	return n
end

-- To the lobby after the connection was gone. Returns the player there.
local function home(t: any): any
	t.lobby.now = t.raid.now
	local player = t.lobby.join(1)
	t.lobby.pass(1)
	return player
end

local function shoot(t: any, body: any, by: any)
	for _ = 1, 40 do
		t.health.damage(body, "thorax", {
			damage = 60,
			penetration = 60,
			armorDamage = 10,
			by = by and by.Character,
			weapon = "AR-556",
		})
	end
end

return {
	["bullets still meet a soldier whose player is gone"] = function()
		local t = start()
		local raid, body = t.raid, t.a.Character
		raid.quit(t.a)
		raid.pass(1)
		local chest = body:FindFirstChild("UpperTorso")
		-- From behind, whichever way they face: no arm in front.
		local look = body:FindFirstChild("HumanoidRootPart").CFrame.LookVector
		local from, move = chest.Position - look * 20, look * 40
		local hit = raid.load("Rewind").cast(t.b.Character, from, from, move, 0.2, {})
		assert(hit and hit.Instance == chest, "they go through them")
		for _ = 1, 40 do
			t.health.hit(
				hit.Instance,
				hit.Position,
				move.Unit,
				{ damage = 60, penetration = 60, armorDamage = 10 }
			)
		end
		assert(not t.health.alive(body), "pulling the plug saves nobody")
	end,
	["whoever loses the connection comes back to the same soldier"] = function()
		local t = start()
		local raid, a = t.raid, t.a
		local at = CFrame.new(120, 3, 40)
		a.Character:PivotTo(at)
		raid.load("Characters").moved(a, at.Position)
		t.health.damage(a.Character, "leftLeg", { damage = 30, penetration = 60, armorDamage = 1 })
		local before = t.health.condition(a.Character).health
		assert(before < 1)
		local body = a.Character
		raid.quit(a)
		raid.pass(1)
		assert(t.health.alive(body) and body.Parent == raid.workspace, "the soldier stays")
		assert(#t.health.sleepers() == 1)
		assert(raid.last(t.b, "ProgressNews") == nil, "another squad")
		local data = t.game.saved.player_1
		assert(data.away and not has(data.person, "found_chain"), "the save says they died")

		local waiting = home(t)
		assert(t.lobby.last(waiting, "RaidReturn")[1] > 0, "asked")
		assert(t.lobby.last(waiting, "InventoryRoot") == nil, "nothing to touch until it is answered")
		t.lobby.ask(waiting, "LobbyAsk", "start")
		assert(t.lobby.last(waiting, "LobbyNo")[1] == "Player1's gear is still loading")
		for _, bad in { 1, "yes", {} } :: { any } do
			t.lobby.ask(waiting, "RaidReturn", bad)
		end
		t.lobby.pass(1)
		local trips = #t.lobby.trips
		t.lobby.ask(waiting, "RaidReturn", true)
		t.lobby.pass(1)
		assert(#t.lobby.trips == trips + 1)
		local trip = t.lobby.trips[trips + 1]
		assert(trip.place == RAID and trip.options.data.raid == t.ticket.raid)
		assert(waiting.kicked == nil)
		t.lobby.quit(waiting)

		raid.now = math.max(raid.now, t.lobby.now)
		local back = raid.join(1, nil, trip.options.data)
		raid.pass(2)
		assert(back.Character and back.Character ~= body, "a new body")
		assert(#t.health.sleepers() == 0 and not t.health.alive(body))
		local place = back.Character:FindFirstChild("HumanoidRootPart").Position
		assert((place - at.Position).Magnitude < 2, tostring(place))
		assert(math.abs(t.health.condition(back.Character).health - before) < 0.05, "as hurt as before")
		local person = t.inventory.person(back)
		assert(has(person, "found_chain") and has(person, t.gun))
		assert(t.game.saved.player_1.away == nil)
		assert(#raid.trips == 0)

		-- And out with everything, once.
		back.Character:PivotTo(CFrame.new(800, 5, 0))
		raid.load("Characters").moved(back, Vector3.new(800, 5, 0))
		raid.pass(9)
		assert(raid.last(back, "RaidResult")[1].outcome == "extracted")
		assert(times(t, "found_chain") == 1 and times(t, t.gun) == 1)
	end,
	["the squad hears who lost the connection, came back or was killed meanwhile"] = function()
		local t = start(nil, true)
		local raid, b = t.raid, t.b
		local function news(): string?
			local message = raid.last(b, "ProgressNews")
			return message and message[1]
		end
		assert(news() == nil, "that they are there is no news")
		raid.quit(t.a)
		raid.pass(1)
		assert(news() == "Player1 lost the connection")
		local back = again(t, 1, raid)
		assert(back and news() == "Player1 is back", news())
		local body = back.Character
		raid.quit(back)
		raid.pass(1)
		shoot(t, body, nil)
		raid.pass(1)
		assert(news() == "Player1 lost the connection", "nobody tells them who died")
		b.humanoid.Health = 0
		local squad = raid.last(b, "RaidResult")[1].squad
		assert(#squad == 1 and squad[1].how == "died" and squad[1].name == "Player1")
	end,
	["a soldier without a player can be killed and searched, and then nobody comes back"] = function()
		local t = start()
		local raid, a, b = t.raid, t.a, t.b
		local body = a.Character
		raid.quit(a)
		raid.pass(1)
		local waiting = home(t)
		assert(t.lobby.last(waiting, "RaidReturn")[1])
		shoot(t, body, b)
		raid.pass(1)
		assert(not t.health.alive(body))
		b.Character:PivotTo(body:FindFirstChild("HumanoidRootPart").CFrame)
		raid.pass(1)
		t.lobby.pass(12)
		assert(t.lobby.last(waiting, "RaidReturn")[1] == nil, "the question goes away")
		assert(string.find(t.lobby.last(waiting, "LobbyNo")[1], "was killed", 1, true))
		assert(t.lobby.last(waiting, "InventoryRoot"), "their own gear is there")
		assert(times(t, "found_chain") == 0 and times(t, t.gun) == 0)
		-- Coming anyway gives nothing.
		t.lobby.quit(waiting)
		local again = raid.join(1, nil, t.ticket)
		raid.pass(2)
		assert(again.Character == nil and #raid.trips == 1 and raid.trips[1].place == LOBBY)
		assert(times(t, "found_chain") == 0)
		-- The one who shot them gets a soldier on the list.
		b.humanoid.Health = 0
		raid.pass(1)
		local result = raid.last(b, "RaidResult")[1]
		assert(result.players == 1 and result.kills[1].name == "Player1" and result.kills[1].xp > 0)
	end,
	["giving up loses it, and the lobby is open again"] = function()
		local t = start()
		t.raid.quit(t.a)
		local waiting = home(t)
		t.lobby.ask(waiting, "RaidReturn", false)
		t.lobby.pass(1)
		assert(t.lobby.last(waiting, "InventoryRoot") and t.game.saved.player_1.away == nil)
		assert(times(t, "found_chain") == 0)
		t.lobby.quit(waiting)
		-- With changed gear nothing can be taken back any more.
		local again = t.raid.join(1, nil, t.ticket)
		t.raid.pass(2)
		assert(again.Character == nil and times(t, "found_chain") == 0)
	end,
	["leaving the question open keeps the way back open, and so do failed trips"] = function()
		local t = start()
		t.raid.quit(t.a)
		t.lobby.quit(home(t))
		t.lobby.pass(1)
		assert(t.game.saved.player_1.away)
		for _ = 1, 4 do
			local waiting = home(t)
			assert(t.lobby.last(waiting, "RaidReturn")[1])
			t.lobby.stuck = true
			t.lobby.ask(waiting, "RaidReturn", true)
			t.lobby.pass(60)
			assert(waiting.kicked and t.game.saved.player_1.away)
			t.lobby.stuck = false
			t.lobby.quit(waiting)
		end
		-- Too late, and they are told.
		t.raid.now += 40 * 60
		local later = home(t)
		assert(t.lobby.last(later, "InventoryRoot") and t.game.saved.player_1.away == nil)
		assert(string.find(t.lobby.last(later, "LobbyNo")[1], "ended", 1, true))
	end,
	["pulling the plug is no way to be anywhere"] = function()
		for _, there in { Vector3.new(800, 5, 0), Vector3.new(0 / 0, 0 / 0, 0 / 0) } do
			local t = start()
			local from = t.a.Character:FindFirstChild("HumanoidRootPart").Position
			local body = t.a.Character
			body:PivotTo(CFrame.new(there))
			t.raid.quit(t.a)
			local stands = body:FindFirstChild("HumanoidRootPart").Position
			assert((stands - from).Magnitude < 3, `the soldier stands at {stands}`)
			local back = again(t, 1, t.raid)
			local place = back.Character:FindFirstChild("HumanoidRootPart").Position
			assert((place - from).Magnitude < 3, `{place}, not {from}`)
		end
	end,
	["leaving while the screen is still black keeps nobody safe"] = function()
		local t = start(true)
		local raid, body = t.raid, t.a.Character
		assert(t.health.sheltered(body))
		raid.quit(t.a)
		raid.pass(1)
		assert(not t.health.sheltered(body), "nobody can ever hurt them")
	end,
	["the soldier can't be hidden by leaving again at once"] = function()
		local t = start()
		local body = t.a.Character
		t.raid.quit(t.a)
		t.raid.noBodies = true
		local back = again(t, 1, t.raid)
		assert(back.Character == nil and #t.health.sleepers() == 0)
		shoot(t, body, t.b)
		assert(t.health.alive(body), "nothing happens to it while they come back")
		t.raid.quit(back)
		assert(#t.health.sleepers() == 1 and body.Parent == t.raid.workspace)
		shoot(t, body, t.b)
		t.raid.pass(1)
		t.raid.noBodies = false
		assert(not t.health.alive(body))
		local nobody, why = again(t, 1, t.raid)
		assert(nobody == nil and string.find(why :: string, "was killed", 1, true))
		assert(times(t, "found_chain") == 0)
	end,
	["what somebody else is out with isn't insured in the next server"] = function()
		local t = start()
		-- A's insured gun is in B's hands.
		local a, b = t.inventory.person(t.a), t.inventory.person(t.b)
		local gun = a.parts.primary
		gun.insured, gun.issued = 1, nil
		t.game.saved.player_1.person.parts.primary.insured = 1
		t.game.saved.player_1.person.parts.primary.issued = nil
		t.raid.load("Saves").data(t.a).person.parts.primary.insured = 1
		t.raid.load("Saves").data(t.a).person.parts.primary.issued = nil
		a.parts.primary, b.parts.primary = nil, gun
		t.b.Character:PivotTo(CFrame.new(800, 5, 0))
		t.raid.load("Characters").moved(t.b, Vector3.new(800, 5, 0))
		t.raid.pass(9)
		assert(times(t, gun.uid) == 1, "only with B, also if the server goes down now")
		t.raid.quit(t.b)
		t.raid.quit(t.a)
		down(t)
		local back = again(t)
		assert(back.Character)
		back.humanoid.Health = 0
		t.raid.pass(1)
		local parcels = t.game.saved.player_1.parcels
		for _, parcel in parcels do
			for _, item in parcel.items do
				assert(not has(item, gun.uid), "B has it")
			end
		end
		assert(times(t, gun.uid) == 1 and t.game.saved.player_1.taken == nil)
	end,
	["what somebody got out with meanwhile isn't in their save when they are back"] = function()
		local t = start()
		-- A's gun is in B's hands, and A loses the connection before B is out.
		local a, b = t.inventory.person(t.a), t.inventory.person(t.b)
		local gun = a.parts.primary
		a.parts.primary, b.parts.primary = nil, gun
		t.raid.quit(t.a)
		t.raid.pass(1)
		t.b.Character:PivotTo(CFrame.new(800, 5, 0))
		t.raid.load("Characters").moved(t.b, Vector3.new(800, 5, 0))
		t.raid.pass(9)
		assert(t.raid.last(t.b, "RaidResult")[1].outcome == "extracted")
		local back = again(t, 1, t.raid)
		assert(back and back.Character, "the same soldier")
		t.raid.pass(3)
		assert(has(t.game.saved.player_2.person, gun.uid))
		assert(times(t, gun.uid) == 1, "only with B, also if the server goes down now")
	end,
	["what was picked up for a quest is still there"] = function()
		local t = start()
		local quests = t.raid.load("Progress").of(t.a).quests
		local id = "ilse_letter"
		quests[id] = { counts = { 0 }, held = { 1 } }
		t.raid.quit(t.a)
		again(t, 1, t.raid)
		local now = t.raid.load("Progress")
		local player = t.raid.players[#t.raid.players]
		assert(now.of(player).quests[id].held[1] == 1)
	end,
	["the last one comes back into a new server, once"] = function()
		local t = start()
		local at = CFrame.new(120, 3, 40)
		t.b.humanoid.Health = 0
		t.raid.pass(1)
		t.raid.quit(t.b)
		t.a.Character:PivotTo(at)
		t.raid.load("Characters").moved(t.a, at.Position)
		t.raid.pass(2)
		assert(finds(t.raid, t.a) > 0, "there is something to find here")
		t.health.damage(t.a.Character, "leftLeg", { damage = 30, penetration = 60, armorDamage = 1 })
		local before = t.health.condition(t.a.Character).health
		local left = t.raid.load("RaidFlow").left()
		local kept: { [string]: string } = {}
		for _, slot in Inventory.KEPT do
			local item = t.inventory.person(t.a).parts[slot]
			kept[slot] = item and item.uid
		end
		assert(next(kept), "a secure box, say")
		t.raid.quit(t.a)
		down(t)
		assert(times(t, "found_chain") == 0, "dead until they are back")
		local gone = t.raid.now
		local back = again(t)
		assert(back.Character and has(t.inventory.person(back), "found_chain"))
		assert(has(t.inventory.person(back), t.gun) and t.game.saved.player_1.away == nil)
		local worn = t.inventory.person(back).parts
		for slot, uid in kept do
			assert(worn[slot] and worn[slot].uid == uid, `{slot} is gone`)
		end
		assert(worn.tag == nil, "they wear their own tag, as if dead")
		local place = back.Character:FindFirstChild("HumanoidRootPart").Position
		assert((place - at.Position).Magnitude < 2, tostring(place))
		assert(math.abs(t.health.condition(back.Character).health - before) < 0.05)
		local now = t.raid.load("RaidFlow").left()
		assert(math.abs(left - (t.raid.now - gone) - now) < 4, "the time went on")
		assert(finds(t.raid, back) == 0, "nothing new to find")
		-- A second time is one too many.
		t.raid.quit(back)
		down(t)
		local nobody, why = again(t)
		assert(nobody == nil and string.find(why :: string, "ended", 1, true))
		assert(times(t, "found_chain") == 0 and times(t, t.gun) == 0)
	end,
	["in the new server they still have their secure box and the knife, and no tag of their own"] = function()
		local t = start()
		local person = t.inventory.person(t.a)
		person.parts.secure = Inventory.new("secure_box_m", "my_box")
		person.parts.melee = Inventory.new("melee_k4", "my_knife")
		local coin = Inventory.new("gold_chain", "safe_chain")
		assert(Inventory.add(person.parts.secure, coin) == nil)
		t.raid.quit(t.a)
		t.raid.quit(t.b)
		t.raid.pass(1)
		down(t)
		local back = assert(again(t))
		local there = t.inventory.person(back)
		for slot, uid in { secure = "my_box", melee = "my_knife" } do
			assert(there.parts[slot] and there.parts[slot].uid == uid, `{slot} is gone`)
		end
		assert(has(there, "safe_chain"), "the secure box is empty")
		assert(there.parts.tag == nil, "they wear their own tag")
	end,
	["the new server may be a newer version than the one that went down"] = function()
		local t = start()
		t.b.humanoid.Health = 0
		t.raid.pass(1)
		t.raid.quit(t.b)
		t.raid.quit(t.a)
		down(t)
		local keep = t.game.saved.player_1.away.keep
		for _, name in { "builds", "lost", "unknown" } do
			keep.data[name] = nil
		end
		keep.data.hideout.stands = nil
		local back = again(t)
		assert(back and back.Character and has(t.inventory.person(back), t.gun))
		local data = t.game.saved.player_1
		assert(data.builds and data.unknown and data.hideout.stands)
	end,
	["they get out of the new server with everything, once"] = function()
		local t = start()
		t.raid.quit(t.b)
		t.raid.quit(t.a)
		down(t)
		local back = again(t)
		back.Character:PivotTo(CFrame.new(800, 5, 0))
		t.raid.load("Characters").moved(back, Vector3.new(800, 5, 0))
		t.raid.pass(9)
		assert(t.raid.last(back, "RaidResult")[1].outcome == "extracted")
		assert(times(t, "found_chain") == 1 and times(t, t.gun) == 1)
		-- The other one can still come, there or after that server is gone too.
		t.raid.quit(back)
		down(t)
		local other = again(t, 2)
		assert(other.Character and t.inventory.person(other))
		-- And whoever is out stays out, also with the old ticket.
		local old = t.raid.join(1, nil, t.ticket)
		t.raid.pass(2)
		assert(old.Character == nil and times(t, "found_chain") == 1)
	end,
	["killed while everybody was gone, or in the moment of coming back"] = function()
		local t = start()
		local body = t.a.Character
		t.raid.quit(t.a)
		t.raid.pass(1)
		shoot(t, body, t.b)
		t.raid.quit(t.b)
		down(t)
		local nobody, why = again(t)
		assert(nobody == nil and string.find(why :: string, "was killed", 1, true))
		assert(again(t, 2).Character, "the other one still stands")
		-- With the old ticket and nothing to come back to.
		local old = t.raid.join(1, nil, t.ticket)
		t.raid.pass(2)
		assert(old.Character == nil and times(t, "found_chain") == 0)
	end,
	["a crash, or a server that quits with somebody in it, brings nobody back"] = function()
		for _, crash in { true, false } do
			local t = start()
			t.raid.quit(t.a)
			if not crash then
				down(t) -- the other one is still in there
				t.raid.quit(t.b)
			end
			local back = again(t)
			assert(back == nil or back.Character == nil)
			assert(times(t, "found_chain") == 0)
			if crash then
				t.raid.quit(back)
				t.raid.quit((again(t)))
				local nobody, why = again(t)
				assert(nobody == nil and string.find(why :: string, "ended", 1, true), "not for ever")
			end
		end
	end,
	["only one server goes on with a raid"] = function()
		local t = start()
		t.raid.quit(t.a)
		t.raid.quit(t.b)
		down(t)
		assert(again(t).Character)
		local first = t.raid
		local other = again(t, 2)
		assert(other.Character == nil and t.game.saved.player_2.away, "the way back stays open")
		t.raid.quit(other)
		assert(again(t, 2, first).Character)
	end,
	["joining the lobby before the raid noticed works the same"] = function()
		local t = start()
		local body = t.a.Character
		local waiting = home(t) -- the lobby takes the save from the raid server
		assert(t.lobby.last(waiting, "RaidReturn")[1])
		assert(t.health.alive(body) and #t.health.sleepers() == 1)
		assert(t.a.kicked)
		t.raid.quit(t.a)
		assert(t.health.alive(body))
		t.lobby.ask(waiting, "RaidReturn", true)
		t.lobby.pass(1)
		t.lobby.quit(waiting)
		local back = t.raid.join(1, nil, t.ticket)
		t.raid.pass(2)
		assert(has(t.inventory.person(back), "found_chain"))
	end,
	["leaving twice, also before the soldier stands again"] = function()
		local t = start()
		t.raid.quit(t.a)
		for _ = 1, 2 do
			local waiting = home(t)
			t.lobby.ask(waiting, "RaidReturn", true)
			t.lobby.pass(1)
			t.lobby.quit(waiting)
			t.raid.noBodies = true
			local back = t.raid.join(1, nil, t.ticket)
			t.raid.pass(1)
			t.raid.noBodies = false
			assert(back.Character == nil)
			t.raid.quit(back)
			assert(t.game.saved.player_1.away and times(t, "found_chain") == 0)
		end
		local waiting = home(t)
		t.lobby.ask(waiting, "RaidReturn", true)
		t.lobby.pass(1)
		t.lobby.quit(waiting)
		local back = t.raid.join(1, nil, t.ticket)
		t.raid.pass(2)
		assert(back.Character and has(t.inventory.person(back), "found_chain"))
	end,
	["when the raid is over nobody waits any more"] = function()
		local t = start()
		local body = t.a.Character
		t.raid.quit(t.a)
		t.raid.pass(35 * 60)
		assert(#t.health.sleepers() == 0 and body.Parent == nil)
		local waiting = home(t)
		assert(t.lobby.last(waiting, "InventoryRoot") and times(t, "found_chain") == 0)
		assert(Queue.lost({ over = true }, 1) and Queue.lost({ fallen = { 2 } }, 1) == nil)
	end,
	["the question fits every screen"] = function()
		for _, size in { { 1920, 1080 }, { 1280, 720 }, { 844, 390 } } do
			for _, sure in { false, true } do
				local width, height = Zoom.page(size[1], size[2])
				local sheet = Return.solve({
					width = width,
					height = height,
					scale = Zoom.scale(width, height),
					left = 1500,
					sure = sure,
					going = false,
					place = "Halvard",
				})
				local buttons = 0
				for _, element in sheet do
					buttons += if element.action then 1 else 0
					assert(element.y + element.h <= height + 1, `{size[1]}: {element.text or "?"}`)
				end
				assert(buttons == 2)
			end
		end
	end,
}
