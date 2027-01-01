--!strict
-- Every page of the lobby, played: the real client on the real server.
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")

local harness = require("./harness")
local Player = require("./player")
local Server = require("./server")

local Deals = harness.shared("Traders/Deals")
local Vector2 = roblox.Vector2
local KEYS = { "Escape", "Tab", "R", "Return", "Delete", "M", "F", "Four" }

local SIZES = { { 1920, 1080 }, { 1366, 768 }, { 1024, 768 }, { 844, 390 }, { 2560, 1080 } }
local GEAR = {
	"ar556_sentry",
	"k45p_thorn",
	"mag_ar556_30",
	"mag_ar556_30",
	"rig_grimwald_t56",
	"daypack",
	"helmet_varrow_hc",
	"carrier_strake_op6",
	"bandage",
	"duct_tape",
	"cable_ties",
	"electric_motor",
	"car_battery",
}

local uids = 0
local function newUid(): string
	uids += 1
	return `new{uids}`
end

local function start(width: number?, height: number?): (any, any, any)
	local world = Server.new()
	world.boot({}, "hideout")
	local player = world.join(1)
	world.pass(0.5)
	local me = Player.new(world, player, width or 1920, height or 1080)
	-- They made their soldier before; clicker.spec has that page.
	local Looks = harness.shared("Wear/Looks")
	world.ask(player, "Soldier", "Karl Brandt", Looks.write(Looks.DEFAULT))
	world.pass(0.5)
	-- What was sent before the client was there comes again when it asks.
	me.pass(0.5)
	return me, world, player
end

local function names(me: any): string
	local list = {}
	for _, button in me.buttons() do
		table.insert(list, `{button.action.name} {button.action.arg}`)
	end
	return table.concat(list, ", ")
end

return {
	["a new player reads the welcome page and finds the first raid"] = function()
		local me = start()
		assert(me.press("back"), names(me))
		assert(me.press("first"), names(me))
	end,
	["the main menu says what a drifter brought and why there is gear again"] = function()
		local me, world, player = start()
		assert(me.press("back"), names(me))
		assert(string.find(me.words(), "Your first raid"), me.words())
		local record = me.load("ProgressClient").get().record
		record.last[1] = { outcome = "died", time = 60, kills = 0, found = 0 }
		me.pass(0.2)
		assert(string.find(me.words(), "You have gear again"), me.words())
		record.last[1].outcome = "extracted"
		me.pass(0.2)
		assert(string.find(me.words(), "You have gear again") == nil, me.words())
		local parcel = harness.shared("Economy/Parcels").new(
			"drifter",
			{ harness.shared("Inventory").new("old_watch", "watch") },
			world.workspace:GetServerTimeNow(),
			"parcel"
		)
		table.insert(world.saved.player_1.parcels, parcel)
		world.load("Post").send(player)
		me.pass(0.5)
		assert(string.find(me.words(), "Your drifter got out"), me.words())
		assert(me.press("letter", "drifter"), names(me))
		me.pass(0.5)
		assert(
			string.find(me.words(), "Your drifter") and not string.find(me.words(), "ENTER THE RAID"),
			me.words()
		)
	end,
	["whatever is clicked on any page, nothing breaks"] = function()
		math.randomseed(tonumber(process.env.SEED) or 7)
		local clicks = tonumber(process.env.CLICKS) or 300
		local empty = 0
		local seen: { [string]: number } = {}
		local size = SIZES[math.random(1, #SIZES)]
		local me, world = start(size[1], size[2])
		local function anywhere(): any
			return Vector2.new(math.random(0, size[1] - 1), math.random(0, size[2] - 1))
		end
		local saved = world.saved.player_1
		local open = math.random() < 0.5
		world.places = if open then { lobby = 1, raid = 2 } else world.places
		Deals.receive(saved.stash, "marks", 400000, newUid)
		for _, id in GEAR do
			Deals.receive(saved.stash, id, 1, newUid)
		end
		for _, id in { "ammo_556_fmj", "ammo_9mm_fmj" } do
			Deals.receive(saved.stash, id, 90, newUid)
		end
		-- Somebody else, who asks again and again.
		local other = world.join(2)
		world.pass(0.5)
		for i = 1, clicks do
			if #world.trips > 0 then
				break -- on the way to a raid
			end
			local buttons = me.buttons()
			local walking = me.load("HideoutScreen").free()
			if walking and math.random() < 0.3 then
				me.key("Backspace")
				assert(not me.load("HideoutScreen").free(), "no way out of walking")
			end
			if #buttons == 0 and not walking then
				-- To the edges of the window, where the page comes along.
				me.input.mouse =
					Vector2.new(math.random(0, 1) * (size[1] - 1), math.random(0, 1) * (size[2] - 1))
				me.pass(0.5)
			end
			empty = if #buttons > 0 or walking then 0 else empty + 1
			assert(empty < 25, `nothing to click for long, at {i} on {size[1]} x {size[2]}`)
			-- Kinds first: most of the buttons of a page are the same one.
			local kinds, by = {}, {} :: { [string]: { any } }
			for _, button in buttons do
				local name = button.action.name
				if by[name] == nil then
					by[name] = {}
					table.insert(kinds, name)
				end
				table.insert(by[name], button)
			end
			local dice = math.random()
			local did = "somewhere"
			local ok, problem = pcall(function()
				if #kinds > 0 and dice < 0.6 then
					local kind = kinds[math.random(1, #kinds)]
					local button = by[kind][math.random(1, #by[kind])]
					did = `{kind} {button.action.arg}`
					seen[kind] = (seen[kind] or 0) + 1
					me.click(button.at)
				elseif dice < 0.75 then
					local from = if #buttons > 0 then buttons[math.random(1, #buttons)].at else anywhere()
					local to = if #buttons > 0 and math.random() < 0.5
						then buttons[math.random(1, #buttons)].at
						else anywhere()
					did = `{from} to {to}`
					me.input.down = if math.random() < 0.2 then { LeftShift = true } else {}
					me.drag(from, to, if math.random() < 0.2 then "R" else nil)
					me.input.down = {}
				elseif dice < 0.8 then
					did = "the wheel"
					me.wheel(anywhere(), math.random(-3, 3))
				elseif dice < 0.95 then
					local at = anywhere()
					did = `{at}`
					me.click(at, math.random() < 0.5)
				else
					local key = KEYS[math.random(1, #KEYS)]
					did = `[{key}]`
					me.key(key)
				end
			end)
			if i % 20 == 0 then
				world.ask(other, "LobbyAsk", "invite", 1)
			end
			if process.env.TALK then
				print(i, did)
			end
			assert(ok, `after click {i}, {did}: {problem}`)
			world.pass(math.random() * 0.3)
		end
		if process.env.TALK then
			print(seen, me.said, world.trips[1] ~= nil)
		end
	end,
	["a stash is packed by hand: turned, dragged, split, and scrolled on the way"] = function()
		local me, world = start()
		local Inventory = harness.shared("Inventory")
		local stash = world.saved.player_1.stash
		table.clear(stash.grids[1])
		local function lay(id: string, x: number, y: number, count: number?): any
			local item = Inventory.new(id, newUid())
			item.count = count or item.count
			table.insert(stash.grids[1], { item = item, x = x, y = y, turned = false })
			return item
		end
		local bottle, rounds = lay("water_bottle", 0, 0), lay("ammo_556_fmj", 4, 0, 60)
		me.press("back")
		assert(me.press("go", "stash"), names(me))
		world.ask(world.players[1], "InventoryAsk", "look", stash.uid)
		me.pass(0.5)
		local first = me.picture("water_bottle")
		local cell = (me.picture("ammo_556_fmj").x - first.x) / 4
		local top = first.y + first.h - cell * 2 -- its picture starts under the name
		local function at(x: number, y: number): any -- on the cells, from the corner of the first
			return Vector2.new(first.x + x * cell, top + y * cell)
		end
		local function lies(item: any): any
			for _, placed in stash.grids[1] do
				if placed.item == item then
					return placed
				end
			end
			return nil
		end
		-- One down, onto a cell it has itself, then lying down beside the rounds.
		me.drag(at(0.5, 1), at(0.5, 2))
		me.pass(0.3)
		assert(lies(bottle).x == 0 and lies(bottle).y == 1 and not lies(bottle).turned)
		me.drag(at(0.5, 2), at(6, 0.5), "R")
		me.pass(0.3)
		assert(lies(bottle).x == 5 and lies(bottle).y == 0 and lies(bottle).turned)
		-- On something else it stays where it was.
		me.drag(at(6, 0.5), at(4.5, 0.5))
		me.pass(0.3)
		assert(lies(bottle).x == 5 and lies(bottle).turned)
		-- A part of the rounds, onto a cell of its own choice.
		me.input.down = { LeftShift = true }
		me.drag(at(4.5, 0.5), at(2.5, 3.5))
		me.input.down = {}
		me.key("Return")
		me.pass(0.3)
		assert(#stash.grids[1] == 3 and rounds.count < 60, rounds.count)
		local part = stash.grids[1][3]
		assert(part.x == 2 and part.y == 3 and part.item.count == 60 - rounds.count)
		-- And together again.
		me.drag(at(2.5, 3.5), at(4.5, 0.5))
		me.pass(0.3)
		assert(#stash.grids[1] == 2 and rounds.count == 60)
		-- Held at the lower end the stash comes up, so it gets to the last row.
		local low = Vector2.new(at(0.5, 0).X, 1080 - 90)
		me.drag(at(4.5, 0.5), low, nil, 6)
		me.pass(0.3)
		assert(lies(rounds).x == 0 and lies(rounds).y == 29, lies(rounds).y)
	end,
	["a gun's picture loses the magazine as soon as it is taken out"] = function()
		local me, world = start()
		local Inventory = harness.shared("Inventory")
		local stash = world.saved.player_1.stash
		table.clear(stash.grids[1])
		local gun = harness.shared("Traders").make("ar556_sentry", newUid)
		local mag = Inventory.new("mag_ar556_30", newUid())
		table.insert(stash.grids[1], { item = gun, x = 0, y = 0, turned = false })
		table.insert(stash.grids[1], { item = mag, x = 0, y = 3, turned = false })
		me.press("back")
		assert(me.press("go", "stash"), names(me))
		world.ask(world.players[1], "InventoryAsk", "look", stash.uid)
		me.pass(0.5)
		local function middle(id: string): any
			local at = me.picture(id)
			return Vector2.new(at.x + at.w / 2, at.y + at.h / 2)
		end
		local bare = me.picture("ar556_sentry").gun
		assert(bare and not string.find(bare, "magazine"), "a gun without a magazine shows one")
		me.drag(middle("mag_ar556_30"), middle("ar556_sentry"))
		me.pass(0.3)
		assert(gun.parts.magazine == mag, "the magazine didn't go in")
		assert(me.picture("ar556_sentry").gun == nil, "it doesn't show its magazine")
		-- The still picture is right now; with a sight on it isn't.
		gun.parts.optic = Inventory.new("optic_holo_mini", newUid())
		world.ask(world.players[1], "InventoryAsk", "look", stash.uid)
		me.pass(0.5)
		assert(
			string.find(me.picture("ar556_sentry").gun or "", "optic_holo_mini"),
			"the sight can't be seen"
		)
	end,
	["a gun goes from the gunsmith to the range and back, and nothing is used up"] = function()
		local me, world = start()
		assert(me.press("back"), names(me))
		local saved = world.saved.player_1
		local gun = harness
			.shared("Inventory/LootRoll")
			.make(harness.shared("Items").get("ar556_sentry"), newUid, math.random)
		local bare = harness.shared("Inventory").new("k45p_thorn", newUid())
		for _, item in { gun, bare } do
			assert(harness.shared("Inventory").add(saved.stash, item) == nil)
		end
		world.ask(world.players[1], "InventoryAsk", "look", saved.stash.uid)
		me.pass(0.5)
		assert(me.press("go", "guns"), names(me))
		me.pass(0.5)
		local function choose(uid: string)
			me.press("gun", uid) -- it may be there already
			me.pass(0.3)
		end
		choose(gun.uid)
		assert(me.press("try", gun.uid), names(me))
		me.pass(0.5)
		local Screen = me.load("HideoutScreen")
		assert(Screen.tried() == nil and string.find(me.words(), "Build the shooting range"), me.words())

		saved.hideout.work.range = 0
		world.ask(world.players[1], "HideoutAsk", "finish", "range")
		assert(saved.hideout.rooms.range == 1)
		me.pass(0.5)
		choose(bare.uid)
		assert(me.press("try", bare.uid), names(me))
		me.pass(0.5)
		assert(Screen.tried() == nil and string.find(me.words(), "parts are missing"), me.words())
		choose(gun.uid)
		local before = serde.encode("json", saved.stash)
		assert(me.press("try", gun.uid), names(me))
		me.pass(1)
		assert(Screen.tried() == gun.uid and Screen.free(), `not at the range: {Screen.tried()} {me.words()}`)
		assert(me.load("HideoutRange").holding(), "no gun in the hands")
		me.key("Backspace")
		me.pass(0.5)
		assert(Screen.tried() == nil and not Screen.free(), "still at the range")
		assert(me.press("try", gun.uid), `not at the gunsmith: {names(me)}`)
		assert(serde.encode("json", saved.stash) == before, "the stash changed")
	end,
	["a magazine in the stash is emptied where it lies"] = function()
		local world = Server.new()
		world.boot({}, "hideout")
		local player = world.join(1)
		world.pass(0.5)
		local stash = world.saved.player_1.stash
		local mag = harness.shared("Inventory").new("mag_ar556_30", "mag")
		mag.rounds = { "ammo_556_fmj", "ammo_556_fmj", "ammo_556_ap" }
		assert(harness.shared("Inventory").add(stash, mag) == nil)
		local before = Deals.has(stash, "ammo_556_fmj")
		world.ask(player, "InventoryAsk", "unload", "mag", stash.uid)
		world.pass(10)
		assert(#(mag.rounds or {}) == 0, #mag.rounds)
		assert(Deals.has(stash, "ammo_556_fmj") == before + 2 and Deals.has(stash, "ammo_556_ap") == 1)
		-- Not in what is somebody else's.
		world.ask(player, "InventoryAsk", "unload", "mag", "nobody")
		world.pass(1)
		assert(world.last(player, "InventoryNo")[2] == "gone")
	end,
}
