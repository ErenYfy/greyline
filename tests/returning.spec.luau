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
	world.now, world.roll = now or world.now, 0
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
	end
	world.boot(if place then {} else { Range = RANGE }, place)
	return world
end

-- Two strangers in one raid that runs.
local function start(): any
	local game = Server.shared()
	local lobby = server(game, "hideout")
	local a, b = lobby.join(1), lobby.join(2)
	lobby.pass(0.2)
	lobby.ask(a, "LobbyAsk", "start")
	lobby.ask(b, "LobbyAsk", "start")
	lobby.pass(63)
	local ticket = lobby.trips[1].options.data
	lobby.quit(a)
	lobby.quit(b)
	local raid = server(game, nil, lobby.now)
	local t: any = { game = game, lobby = lobby, raid = raid, ticket = ticket }
	t.a, t.b = raid.join(1, nil, ticket), raid.join(2, nil, ticket)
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
	["leaving the question open keeps the way back open, a failed trip closes it"] = function()
		local t = start()
		t.raid.quit(t.a)
		t.lobby.quit(home(t))
		t.lobby.pass(1)
		assert(t.game.saved.player_1.away and not t.game.saved.player_1.away.tried)
		local waiting = home(t)
		t.lobby.stuck = true
		t.lobby.ask(waiting, "RaidReturn", true)
		t.lobby.pass(60)
		assert(waiting.kicked and t.game.saved.player_1.away.tried)
		t.lobby.stuck = false
		t.lobby.quit(waiting)
		local later = home(t)
		assert(t.lobby.last(later, "InventoryRoot") and t.game.saved.player_1.away == nil)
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
