--!strict
-- The bad days of a real server, one by one, with the real ProfileStore: storage
-- down for minutes, servers that close or crash, trips that fail, and saves from
-- another version. Nothing may be lost, doubled or stuck, and it must be said.
local cloud = require("./cloud")
local harness = require("./harness")
local instances = require("./instances")
local Server = require("./server")
local Inventory = harness.shared("Inventory")
local CFrame, Vector3 = harness.CFrame, harness.Vector3
local Enum = require("@lune/roblox").Enum

local RANGE = { build = function() end, hit = function() end }
local LOBBY, RAID = 11, 22
local STORE = "Players_1"
local OUT = Vector3.new(800, 5, 0)

local function server(game: any, place: string?, now: number?): any
	local world = Server.new(game)
	world.places = { lobby = LOBBY, raid = RAID }
	world.now = now or world.now
	world.frame = 0.05
	if place == nil then
		for i = 1, 8 do
			local part = instances.new("Part", "PlayerSpawn", world.workspace)
			local at = CFrame.Angles(0, i * math.pi / 4, 0) * CFrame.new(0, 0, -700)
			part.CFrame, part.Position, part.Size = at, at.Position, Vector3.new(20, 14, 20)
			part:AddTag("PlayerSpawn")
		end
		local out = instances.new("Part", "Extract", world.workspace)
		out.CFrame, out.Position, out.Size = CFrame.new(OUT), OUT, Vector3.new(20, 14, 20)
		out:AddTag("Extract")
		out:SetAttribute("Id", "rail_tunnel")
	end
	world.boot(if place then {} else { Range = RANGE }, place)
	return world
end

local function stored(t: any, id: number): any
	local found = cloud.read(t.sky, STORE, `player_{id}`)
	return found and found.Data
end

local function marksOf(data: any): number
	local all = 0
	Inventory.walk(data.stash, function(item)
		all += if item.id == "marks" then Inventory.count(item) else 0
		return false
	end)
	return all
end

-- Two strangers on their way into one raid. `gone` is where the raid will be.
local function leave(third: boolean?): any
	local game = Server.shared()
	game.cloud = cloud.new(7)
	local lobby = server(game, "hideout")
	local a, b = lobby.join(1), lobby.join(2)
	lobby.pass(3)
	lobby.ask(a, "LobbyAsk", "start")
	lobby.ask(b, "LobbyAsk", "start")
	local c = if third then lobby.join(3) else nil
	if c then
		lobby.pass(3)
		lobby.ask(c, "LobbyAsk", "start")
	end
	return { game = game, sky = game.cloud, lobby = lobby, a = a, b = b, c = c }
end

local function chain(t: any, player: any, uid: string)
	local person = t.raid.load("InventoryServer").person(player)
	local item = Inventory.new("gold_chain", uid)
	item.found = true
	table.clear(person.grids[1])
	table.insert(person.grids[1], { x = 0, y = 0, turned = false, item = item })
end

-- And in it, each with something they found there.
local function start(third: boolean?): any
	local t = leave(third)
	t.lobby.pass(36)
	assert(#t.lobby.trips == (if third then 3 else 2), `{#t.lobby.trips} trips`)
	t.ticket = t.lobby.trips[1].options.data
	t.lobby.quit(t.a)
	t.lobby.quit(t.b)
	t.lobby.pass(3)
	t.raid = server(t.game, nil, t.lobby.now)
	t.a, t.b = t.raid.join(1, nil, t.ticket), t.raid.join(2, nil, t.ticket)
	t.raid.pass(5)
	if t.c then
		t.lobby.quit(t.c)
		t.lobby.pass(3)
		t.c = t.raid.join(3, nil, t.ticket)
		t.raid.pass(5)
	end
	assert(t.a.Character and t.b.Character, "they are in")
	chain(t, t.a, "chain_a")
	chain(t, t.b, "chain_b")
	t.gun = t.raid.load("InventoryServer").person(t.a).parts.primary.uid
	return t
end

local function walkOut(t: any, player: any)
	player.Character:PivotTo(CFrame.new(OUT))
	t.raid.load("Characters").moved(player, OUT)
	t.raid.pass(9)
	local result = t.raid.last(player, "RaidResult")
	assert(result and result[1].outcome == "extracted", "they got out")
end

local function kill(t: any, player: any)
	for _ = 1, 40 do
		t.raid.load("Health").damage(player.Character, "thorax", {
			damage = 60,
			penetration = 60,
			armorDamage = 10,
			by = nil,
			weapon = "AR-556",
		})
	end
end

local function times(data: any, uid: string): number
	local n = 0
	local function look(root: any)
		Inventory.walk(root, function(item)
			n += if item.uid == uid then 1 else 0
			return false
		end)
	end
	look(data.person)
	look(data.stash)
	for _, parcel in data.parcels do
		for _, item in parcel.items do
			look(item)
		end
	end
	return n
end

-- Roblox waits half a minute for a closing server, and throws everybody out.
local function close(t: any)
	t.raid.close()
	t.raid.pass(1)
	for _, player in table.clone(t.raid.players) do
		t.raid.quit(player)
	end
	t.raid.pass(29)
end

-- In the lobby, `later` seconds after the raid.
local function home(t: any, id: number, later: number?, with: any?): (any, any)
	t.lobby.now = math.max(t.lobby.now, t.raid and t.raid.now or 0) + (later or 0)
	local player = t.lobby.join(id, nil, with)
	t.lobby.pass(20)
	return player, t.lobby.load("Saves").data(player)
end

local function says(world: any, player: any, name: string, what: string): boolean
	for _, args in world.told(player, name) do
		local text = if type(args[1]) == "table" then args[1].text else args[1]
		if type(text) == "string" and string.find(text, what, 1, true) then
			return true
		end
	end
	return false
end

return {
	["nobody leaves a raid before it is stored how it ended"] = function()
		local t = start()
		t.sky.down = true
		walkOut(t, t.a)
		t.raid.pass(3)
		t.raid.ask(t.a, "RaidLeave")
		t.raid.pass(240)
		assert(#t.raid.trips == 0 and t.a.kicked == nil, "they have to wait here")
		assert(says(t.raid, t.a, "TravelNews", "storage is slow"), "and are told why")
		t.sky.down = false
		t.raid.pass(25)
		assert(#t.raid.trips == 1, "now they go")
		assert(#t.raid.last(t.a, "TravelNews") == 0, "the line is gone")
		t.raid.quit(t.a)
		t.raid.pass(3)
		local _, data = home(t, 1)
		assert(times(data, "chain_a") == 1, "with what they found")
		assert(times(data, t.gun) == 1)
	end,
	["storage is down and the server closes too"] = function()
		for _, dead in { false, true } do
			local t = start()
			t.raid.quit(t.b)
			t.raid.pass(3)
			-- A stash so full that it doesn't fit into one entry of the second place.
			local stash = t.raid.load("Saves").data(t.a).stash
			local n = 0
			repeat
				n += 1
			until n > 400 or Inventory.add(stash, Inventory.new("bandage", string.rep("x", 90) .. n))
			t.sky.down = true
			if dead then
				kill(t, t.a)
			else
				walkOut(t, t.a)
			end
			t.raid.pass(1)
			t.raid.quit(t.a)
			close(t)
			assert(times(stored(t, 1), t.gun) == 1 and times(stored(t, 1), "chain_a") == 0, "not stored")
			t.sky.down = false
			local player, data = home(t, 1, 700)
			assert(times(data, t.gun) == (if dead then 0 else 1), "the gun")
			assert(times(data, "chain_a") == (if dead then 0 else 1), "what they found")
			assert(not says(t.lobby, player, "LobbyNo", "went down"), "it was over already")
			-- Gone for good from here on, and not back with the next visit.
			Inventory.remove(data.stash, "chain_a")
			Inventory.remove(data.person, "chain_a")
			t.lobby.quit(player)
			t.lobby.pass(5)
			local _, again = home(t, 1)
			assert(times(again, "chain_a") == 0, "an old save came back")
		end
	end,
	["the server closes in the middle of a raid"] = function()
		local t = start()
		-- They gave their gun away, and it is out already.
		local inventory = t.raid.load("InventoryServer")
		local gun = Inventory.remove(inventory.person(t.a), t.gun)
		table.clear(inventory.person(t.b).grids[1])
		inventory.person(t.b).parts.primary = gun
		walkOut(t, t.b)
		t.raid.pass(5)
		close(t)
		assert(string.find(t.a.kicked, "went down"), t.a.kicked)
		local player, mine = home(t, 1)
		local _, theirs = home(t, 2)
		assert(says(t.lobby, player, "LobbyNo", "server went down"), "they are told")
		assert(times(mine, t.gun) == 0 and times(theirs, t.gun) == 1, "the gun is there once")
		assert(times(mine, "chain_a") == 0, "found in a raid that never ended")
		assert(mine.person.parts.backpack or mine.person.parts.rig, "the rest is theirs")
		t.lobby.quit(player)
		t.lobby.pass(5)
		player = home(t, 1)
		assert(not says(t.lobby, player, "LobbyNo", "went down"), "once is enough")
	end,
	["money and rounds handed over are there once, also in a crash"] = function()
		for _, dead in { false, true } do
			local t = start()
			local inventory, saves = t.raid.load("InventoryServer"), t.raid.load("Saves")
			local a, b = inventory.person(t.a), inventory.person(t.b)
			local function money(root: any, id: string): number
				local n = 0
				Inventory.walk(root, function(item)
					n += if item.id == id then item.count or 1 else 0
					for _, round in item.rounds or {} do
						n += if round == id then 1 else 0
					end
					return false
				end)
				return n
			end
			local function some(id: string, count: number, uid: string): any
				local item = Inventory.new(id, uid)
				item.count = count
				return item
			end
			-- A came with 500 Marks and a full magazine, and gave 300 and 10 rounds away.
			local saved = saves.data(t.a).person
			table.clear(saved.grids[1])
			table.clear(a.grids[1])
			local mag = nil
			Inventory.walk(a, function(item)
				mag = mag or (if item.rounds and #item.rounds > 10 then item else nil)
				return false
			end)
			local round = mag.rounds[1]
			table.insert(saved.grids[1], { x = 0, y = 0, turned = false, item = some("marks", 500, "m") })
			table.insert(a.grids[1], { x = 0, y = 0, turned = false, item = some("marks", 200, "m") })
			for _ = 1, 10 do
				table.remove(mag.rounds)
			end
			local had, left = money(saved, round), money(a, round)
			assert(had >= left + 10, "they have less than they came with")
			-- B has them in the box that stays with the dead.
			local box = nil
			Inventory.walk(b, function(item)
				box = box or (if string.find(item.id, "^secure_") then item else nil)
				return false
			end)
			table.clear(box.grids[1])
			table.insert(box.grids[1], { x = 0, y = 0, turned = false, item = some("marks", 300, "n") })
			table.insert(box.grids[1], { x = 1, y = 0, turned = false, item = some(round, 10, "r") })
			if dead then
				kill(t, t.b)
			else
				walkOut(t, t.b)
			end
			t.raid.pass(5)
			local _, mine = home(t, 1, 700)
			assert(money(mine.person, "marks") == 200, `{money(mine.person, "marks")} Marks`)
			assert(
				money(mine.person, round) == had - 10,
				`{money(mine.person, round)} of {had}, dead: {dead}`
			)
		end
	end,
	["a backpack handed over empty: what was in it is there once"] = function()
		for _, how in { "crash", "out", "dead", "other", "other, then crash" } do
			local other = string.find(how, "other") ~= nil
			local t = start(other)
			local inventory, saves = t.raid.load("InventoryServer"), t.raid.load("Saves")
			local c = t.c
			local a, b = inventory.person(t.a), inventory.person(t.b)
			local function bag(): any
				return Inventory.new("daypack", "BAG")
			end
			local function put(root: any, item: any)
				table.insert(root.grids[1], { x = 0, y = 0, turned = false, item = item })
			end
			-- B came with a gold chain in a backpack.
			local saved = saves.data(t.b).person
			table.clear(saved.grids[1])
			table.clear(b.grids[1])
			table.clear(a.grids[1])
			local full = bag()
			put(full, Inventory.new("gold_chain", "KIT"))
			put(saved, full)
			put(a, bag())
			if other then
				local third = inventory.person(c)
				table.clear(third.grids[1])
				put(third, Inventory.new("gold_chain", "KIT"))
			else
				put(b, Inventory.new("gold_chain", "KIT"))
			end
			walkOut(t, t.a)
			t.raid.pass(3)
			assert(times(saves.data(t.b), "KIT") == 0, `{how}: not theirs for good while they are in there`)
			if other then
				walkOut(t, c)
			end
			if how == "out" then
				walkOut(t, t.b)
			elseif how == "dead" or how == "other" then
				kill(t, t.b)
			end
			t.raid.pass(5)
			local _, mine = home(t, 2, 700)
			local want = if how == "crash" or how == "out" then 1 else 0
			assert(times(mine, "KIT") == want, `{how}: {times(mine, "KIT")} times`)
			assert(mine.aside == nil and times(mine, "BAG") == 0, `{how}: nothing is left over`)
			local _, theirs = home(t, 1)
			assert(times(theirs, "BAG") == 1 and times(theirs, "KIT") == 0, `{how}: A has the bag`)
			if other then
				local _, last = home(t, 3)
				assert(times(last, "KIT") == 1, `{how}: who carried it out has it`)
			end
		end
	end,
	["a server that crashes takes nothing with it"] = function()
		local t = start()
		walkOut(t, t.b)
		t.raid.pass(5)
		local player, mine = home(t, 1, 700)
		local _, theirs = home(t, 2)
		assert(times(mine, t.gun) == 1 and times(mine, "chain_a") == 0, "as they went in")
		assert(times(theirs, "chain_b") == 1, "who was out has it")
		assert(says(t.lobby, player, "LobbyNo", "server went down"))
	end,
	["gone in the same second as getting out or dying"] = function()
		for _, bad in { false, true } do
			for _, how in { "out", "dead", "both" } do
				local t = start()
				t.sky.fails = if bad then 0.6 else 0
				if how == "out" then
					walkOut(t, t.a)
				else
					if how == "both" then
						t.raid.load("InventoryServer").extract(t.a)
					end
					kill(t, t.a)
				end
				t.raid.quit(t.a)
				t.raid.pass(60)
				t.sky.fails = 0
				t.raid.pass(25)
				local player, data = home(t, 1)
				local kept = if how == "dead" then 0 else 1
				assert(t.lobby.last(player, "RaidReturn") == nil, "nobody waits there")
				assert(times(data, t.gun) == kept, `{how}: the gun`)
				assert(times(data, "chain_a") == kept, `{how}: what they found`)
			end
		end
	end,
	["storage that doesn't answer at the door"] = function()
		local t = leave()
		t.lobby.pass(1)
		t.sky.down = true
		local late = t.lobby.join(3)
		t.lobby.pass(300)
		assert(late.kicked == nil and t.lobby.load("Saves").data(late) == nil)
		assert(says(t.lobby, late, "TravelNews", "storage is slow"), "they are told")
		t.sky.down = false
		t.lobby.pass(25)
		assert(t.lobby.load("Saves").data(late), "and get in as soon as it works")
		assert(#t.lobby.last(late, "TravelNews") == 0)
		t.sky.down = true
		t.lobby.ask(late, "LobbyAsk", "start")
		t.lobby.pass(25)
		assert(says(t.lobby, late, "LobbyNo", "storage is slow"), "no raid without a stored save")
		t.sky.down = false
		t.lobby.pass(25)
		t.lobby.ask(late, "LobbyAsk", "start")
		t.lobby.pass(3)
		assert(t.lobby.last(late, "LobbyState")[1].queue, "afterwards they can")
	end,
	["a trip that comes to nothing"] = function()
		-- Roblox takes it and never says another word.
		local t = leave()
		t.lobby.silent = true
		t.lobby.pass(36)
		assert(#t.lobby.trips == 0)
		t.lobby.silent = false
		t.lobby.pass(45)
		assert(#t.lobby.trips == 2, "tried again")
		assert(says(t.lobby, t.a, "TravelNews", "Trying again"))

		-- It says so twice, or that an earlier one is still going on.
		t = leave()
		t.lobby.pass(36)
		local failed = t.lobby.teleport.TeleportInitFailed
		failed.fire(t.a, Enum.TeleportResult.Failure, "no")
		failed.fire(t.a, Enum.TeleportResult.Failure, "no")
		failed.fire(t.b, Enum.TeleportResult.IsTeleporting, "busy")
		t.lobby.pass(10)
		assert(#t.lobby.trips == 3, `{#t.lobby.trips}: one more try for one of them`)
		assert(t.lobby.last(t.a, "TravelNews")[1].try == 2)

		-- It never works: they can go on in the lobby.
		t = leave()
		t.lobby.stuck = true
		t.lobby.pass(120)
		assert(says(t.lobby, t.a, "LobbyNo", "Your gear is safe"))
		t.lobby.stuck = false
		t.lobby.ask(t.a, "LobbyAsk", "start")
		t.lobby.pass(3)
		assert(t.lobby.last(t.a, "LobbyState")[1].queue, "they can start again")
	end,
	["the lists of the raids can't be reached on arrival"] = function()
		for _, long in { false, true } do
			local t = leave()
			t.lobby.pass(36)
			local ticket = t.lobby.trips[1].options.data
			t.lobby.quit(t.a)
			t.lobby.pass(3)
			local raid = server(t.game, nil, t.lobby.now)
			t.raid, raid.noMemory = raid, true
			local player = raid.join(1, nil, ticket)
			raid.pass(if long then 60 else 8)
			raid.noMemory = false
			raid.pass(60)
			if not long then
				assert(player.Character and #raid.trips == 0, "in after all")
				continue
			end
			assert(#raid.trips >= 1, "sent back")
			raid.quit(player)
			raid.pass(3)
			local back = home(t, 1, 0, raid.trips[1].options.data)
			assert(says(t.lobby, back, "LobbyNo", "couldn't be reached"), "and told why")
		end
	end,
	["whoever quits at the question about their soldier and comes right back is asked again"] = function()
		local t = start()
		t.raid.quit(t.a)
		t.raid.pass(3)
		t.lobby.pass(5)
		local first = t.lobby.join(1)
		t.lobby.pass(3)
		assert(t.lobby.last(first, "RaidReturn")[1])
		-- This server still has the save open for the one who is gone.
		t.lobby.quit(first)
		local second = t.lobby.join(1)
		t.lobby.pass(20)
		assert(t.lobby.last(second, "RaidReturn"), "no gear, no question and no word about it")
		t.lobby.ask(second, "RaidReturn", false)
		t.lobby.pass(3)
		assert(t.lobby.load("Saves").data(second))
	end,
	["saves of any age"] = function()
		local t = leave()
		t.lobby.pass(3)
		t.lobby.quit(t.a)
		t.lobby.pass(3)
		local whole = cloud.read(t.sky, STORE, "player_1")
		local serde = require("@lune/serde")
		local function try(name: string, change: (data: any) -> ())
			local old = serde.decode("json", serde.encode("json", whole))
			change(old.Data)
			t.sky.raw[STORE].player_1 = serde.encode("json", old)
			local player, data = home(t, 1)
			assert(data and player.kicked == nil, `{name}: {player.kicked}`)
			assert(t.lobby.last(player, "LobbyState"), name)
			assert(data.stash and data.person and #data.lost == 0, name)
			t.lobby.quit(player)
			t.lobby.pass(3)
		end
		for key, value in whole.Data do
			if key ~= "person" and key ~= "stash" then
				try(`no {key}`, function(data)
					data[key] = nil
				end)
			end
			if type(value) == "table" and key ~= "person" and key ~= "stash" and #value == 0 then
				for inner in value do
					try(`no {key}.{inner}`, function(data)
						data[key][inner] = nil
					end)
				end
			end
		end
	end,
	["a save that is newer than its server"] = function()
		local t = leave()
		t.lobby.pass(3)
		t.lobby.quit(t.a)
		t.lobby.pass(3)
		local serde = require("@lune/serde")
		local function change(how: (data: any) -> ())
			local save = cloud.read(t.sky, STORE, "player_1")
			how(save.Data)
			t.sky.raw[STORE].player_1 = serde.encode("json", save)
		end
		-- A thing this server doesn't have yet.
		change(function(data)
			Inventory.add(data.stash, Inventory.new("gold_chain", "new"))
			Inventory.find(data.stash, "new").item.id = "thing_of_tomorrow"
		end)
		local player, data = home(t, 1)
		assert(times(data, "new") == 0 and #data.unknown == 1, "put aside")
		t.lobby.quit(player)
		t.lobby.pass(3)
		change(function(new)
			new.unknown[1].id = "gold_chain" -- now it has
		end)
		player, data = home(t, 1)
		assert(times(data, "new") == 1 and #data.unknown == 0, "back in the stash")
		t.lobby.quit(player)
		t.lobby.pass(3)
		change(function(new)
			new.version = 99
		end)
		player, data = home(t, 1)
		assert(data == nil and string.find(player.kicked, "updated"), "sent to a newer server")
		assert(stored(t, 1).version == 99, "untouched")
	end,
	["a save that can't be read stays as it is"] = function()
		local t = leave()
		t.lobby.pass(3)
		t.lobby.quit(t.a)
		t.lobby.pass(3)
		local serde = require("@lune/serde")
		local save = cloud.read(t.sky, STORE, "player_1")
		save.Data.stash.grids = "broken"
		save.Data.person.grids = nil
		t.sky.raw[STORE].player_1 = serde.encode("json", save)
		local player = home(t, 1)
		assert(player.kicked and string.find(player.kicked, "can't be read"), player.kicked)
		assert(stored(t, 1).stash.grids == "broken")
		assert(cloud.read(t.sky, STORE, "player_1").MetaData.ActiveSession == nil, "nobody has it open")
	end,
	["letters or settings that can't be read keep nobody out"] = function()
		local t = leave()
		t.lobby.pass(3)
		t.lobby.quit(t.a)
		t.lobby.pass(3)
		local serde = require("@lune/serde")
		local save = cloud.read(t.sky, STORE, "player_1")
		local marks = marksOf(save.Data)
		save.Data.mail = "broken"
		save.Data.drawn = 5
		save.Data.uniform = { "no name" }
		save.Data.injuries = { at = "never" }
		save.Data.traders.ilse = -1
		t.sky.raw[STORE].player_1 = serde.encode("json", save)
		local player, data = home(t, 1)
		assert(player.kicked == nil and data, player.kicked)
		assert(type(data.mail.list) == "table" and next(data.drawn) == nil and data.uniform == nil)
		assert(data.traders.ilse == nil or type(data.traders.ilse) == "table")
		assert(data.odd.mail == "broken" and data.odd["traders.ilse"] == -1, "kept to look at")
		assert(marksOf(data) == marks, "nothing of value changed")
		t.lobby.pass(60)
	end,
}
