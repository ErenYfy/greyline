--!strict
-- Runs the real server files with fake players, honest ones and cheaters.
local harness = require("./harness")
local Server = require("./server")
local Gunsmith = harness.shared("Gunsmith")
local Inventory = harness.shared("Inventory")
local Vector3 = harness.Vector3

local HERE = Vector3.new(0, 3, 0)

local function start(): (any, any, any, any)
	local world = Server.new()
	local guns, inventory, saves = world.load("GunServer"), world.load("InventoryServer"), world.load("Saves")
	guns.start()
	inventory.start()
	saves.start()
	world.drops = {}
	inventory.onDrop(function(item: any, at: any)
		local root = Inventory.new("@ground", saves.newUid())
		assert(Inventory.add(root, item) == nil)
		inventory.open(root, function()
			return at.Position
		end)
		table.insert(world.drops, root)
	end)
	return world, inventory, saves, guns
end

local function spawnIn(world: any, id: number, at: any): (any, any)
	local player = world.join(id, at)
	local inventory, saves = world.load("InventoryServer"), world.load("Saves")
	inventory.wear(player, saves.enter(player))
	world.pass(0.3) -- the gun comes up
	return player, inventory.person(player)
end

local function rounds(root: any): number
	local n = 0
	Inventory.walk(root, function(item: any)
		n += #(item.rounds or {}) + (if item.chamber then 1 else 0) + (if item.id == "ammo_556_fmj"
			then item.count
			else 0)
		return false
	end)
	return n
end

local function first(root: any, id: string): any
	local found: any = nil
	Inventory.walk(root, function(item: any)
		found = found or (if item.id == id then item else nil)
		return found ~= nil
	end)
	return found
end

-- A crate stands in for a rig: the start kit has none yet.
local function rig(world: any, player: any, person: any, magazines: number)
	local saves, inventory = world.load("Saves"), world.load("InventoryServer")
	person.parts.rig = Inventory.new("@crate", saves.newUid())
	for _ = 1, magazines do
		local mag = Inventory.new("mag_ar556_30", saves.newUid())
		mag.rounds = table.create(30, "ammo_556_fmj")
		assert(Inventory.add(person.parts.rig, mag) == nil)
	end
	inventory.touched(player)
end

-- A dead one with things in pockets, rig and backpack, and a player next to it.
local function fallen(): (any, any, any, any)
	local world, inventory = start()
	local player = spawnIn(world, 1, HERE)
	inventory.person(player).grids = { {}, {}, {}, {} }
	local body = Inventory.new("@person", "body")
	local rig, bag = Inventory.new("rig_grimwald_t56", "rig"), Inventory.new("daypack", "bag")
	body.parts = { rig = rig, backpack = bag, helmet = Inventory.new("hat_watchcap", "cap") }
	for _, thing in
		{ { body, "bandage", "p1" }, { body, "chocolate_bar", "p2" }, { rig, "mag_ar556_30", "r1" } }
	do
		assert(Inventory.add(thing[1], Inventory.new(thing[2], thing[3])) == nil)
	end
	local rounds = Inventory.new("ammo_545_fmj", "b1")
	rounds.count = 40
	assert(Inventory.add(bag, rounds) == nil and Inventory.add(bag, Inventory.new("tea_tin", "b2")) == nil)
	inventory.open(body, function()
		return HERE
	end)
	return world, inventory, player, body
end

local function shoot(world: any, player: any)
	world.ask(player, "GunFire", player.humanoid.RootPart.Position, Vector3.new(0, 0, -1))
	world.pass(0.1)
end

return {
	["a new player gets a loaded gun and it uses real rounds"] = function()
		local world = start()
		local player, person = spawnIn(world, 1, HERE)
		assert(player.Character.attributes.Holding == "ar556_sentry")
		local before = rounds(person)
		for _ = 1, 5 do
			shoot(world, player)
		end
		assert(rounds(person) == before - 5, `{before} to {rounds(person)}`)
	end,
	["others see a reload for as long as it takes"] = function()
		local world = start()
		local player, person = spawnIn(world, 1, HERE)
		rig(world, player, person, 1)
		local seen = player.Character.attributes
		shoot(world, player)
		assert(seen.Reloading == nil)
		world.ask(player, "GunReload")
		world.pass(0.2)
		assert(type(seen.Reloading) == "string")
		world.pass(6)
		assert(seen.Reloading == nil)
	end,
	["a worn gun jams, and racking it drops the stuck round"] = function()
		local world, inventory, _, guns = start()
		local player, person = spawnIn(world, 1, HERE)
		local gun = person.parts.primary
		gun.durability = 0
		inventory.touched(player)
		local before, shots = rounds(person), 0
		local function state()
			return world.last(player, "GunState")[2]
		end
		while not state().wear.jammed do
			table.insert(gun.parts.magazine.rounds, "ammo_556_fmj")
			before += 1
			inventory.touched(player)
			shoot(world, player)
			shots += 1
			assert(shots < 1000, "never jams")
		end
		assert(rounds(person) == before - shots)
		shoot(world, player)
		assert(rounds(person) == before - shots, "still stuck")
		local jam = state().wear.jammed
		world.ask(player, "GunReload", false)
		assert(player.Character.attributes.Reloading == nil and state().wear.jammed)
		world.ask(player, "GunReload", true)
		world.pass(5)
		assert(not state().wear.jammed or guns.held(player) == gun)
		local lost = harness.shared("Guns/Wear").lost(jam)
		assert(rounds(person) == before - shots - lost, `{jam}: {rounds(person)}`)
		assert(#world.drops == lost, `{#world.drops} on the ground`)
		shoot(world, player)
		assert(rounds(person) == before - shots - lost - 1, "shoots again")
	end,
	["a second press lets the old magazine fall, and it can be picked up"] = function()
		local world, _, _, guns = start()
		local player, person = spawnIn(world, 1, HERE)
		rig(world, player, person, 2)
		local gun = guns.held(player)
		shoot(world, player)
		local before, old = rounds(person), gun.parts.magazine
		world.ask(player, "GunReload", "fast")
		assert(player.Character.attributes.Reloading == nil, "nothing to hurry yet")
		world.ask(player, "GunReload")
		world.pass(0.2)
		assert(player.Character.attributes.Reloading == "loaded")
		local usual = player.Character.attributes.ReloadTime
		world.ask(player, "GunReload", "fast")
		world.pass(0.1)
		assert(player.Character.attributes.Reloading == "fast")
		assert(player.Character.attributes.ReloadTime < usual * 0.8)
		assert(#world.drops == 0 and gun.parts.magazine == old, "nothing falls before it's done")
		world.pass(1)
		assert(player.Character.attributes.Reloading ~= nil, "not that fast")
		world.pass(1)
		assert(#world.drops == 1 and first(world.drops[1], old.id) == old and gun.parts.magazine ~= old)
		assert(rounds(person) + rounds(world.drops[1]) == before)
		-- Asked too late it's an ordinary one.
		shoot(world, player)
		world.ask(player, "GunReload")
		world.pass(0.9)
		world.ask(player, "GunReload", "fast")
		world.pass(3)
		assert(#world.drops == 1, "too late to let go")
	end,
	["a magazine from the inventory takes as long as a reload"] = function()
		local world, _, _, guns = start()
		local player, person = spawnIn(world, 1, HERE)
		rig(world, player, person, 2)
		local gun = guns.held(player)
		local old = gun.parts.magazine
		local new = first(person.parts.rig, "mag_ar556_30")
		local target = { holder = gun.uid, slot = "magazine" }
		world.ask(player, "InventoryAsk", "swap", person.uid, new.uid, person.uid, gun.uid, "magazine")
		assert(gun.parts.magazine == new)
		world.pass(0.4)
		local wait = world.last(player, "GunState")[2].nextShotAt
		assert(wait > 1, "the player is told how long")
		local before = rounds(person)
		shoot(world, player)
		assert(rounds(person) == before, "not in yet")
		world.pass(wait)
		shoot(world, player)
		assert(rounds(person) == before - 1)
		-- Out and in again is no way round it.
		world.ask(player, "InventoryAsk", "pick", person.uid, new.uid)
		assert(gun.parts.magazine == nil)
		world.pass(0.3)
		world.ask(player, "InventoryAsk", "move", person.uid, new.uid, person.uid, target)
		assert(gun.parts.magazine == new and new ~= old)
		world.pass(0.4)
		before = rounds(person)
		shoot(world, player)
		assert(rounds(person) == before)
		-- A reload with the key waits only once.
		world.pass(wait)
		world.ask(player, "GunReload")
		world.pass(wait + 0.5)
		assert(gun.parts.magazine ~= new)
		shoot(world, player)
		assert(rounds(person) == before - 1)
	end,

	["gun parts don't come off or go on at once in a raid"] = function()
		local world, inventory, saves, guns = start()
		local player, person = spawnIn(world, 1, HERE)
		rig(world, player, person, 0)
		local gun = guns.held(player)
		local slot, part
		for name, item in gun.parts do
			if name ~= "magazine" then
				slot, part = name, item
			end
		end
		local target = { holder = person.parts.rig.uid, grid = 1, x = 0, y = 0, turned = false }
		local place = { holder = gun.uid, slot = slot }
		world.ask(player, "InventoryAsk", "move", person.uid, part.uid, person.uid, target)
		world.ask(player, "InventoryAsk", "pick", person.uid, part.uid)
		world.ask(player, "InventoryAsk", "send", person.uid, part.uid, person.uid)
		world.ask(player, "InventoryAsk", "drop", part.uid)
		assert(gun.parts[slot] == part and #world.drops == 0)
		local other = Inventory.new(part.id, saves.newUid())
		assert(Inventory.add(person.parts.rig, other) == nil)
		inventory.touched(player)
		world.pass(1)
		world.ask(player, "InventoryAsk", "swap", person.uid, other.uid, person.uid, gun.uid, slot)
		assert(gun.parts[slot] == part)
		gun.parts[slot] = nil
		world.ask(player, "InventoryAsk", "move", person.uid, other.uid, person.uid, place)
		assert(gun.parts[slot] == nil)
	end,

	["only lamps that are on the gun can be switched on"] = function()
		local world, inventory = start()
		local player, person = spawnIn(world, 1, HERE)
		local seen = player.Character.attributes
		world.ask(player, "GunLamps", "light")
		assert(seen.Lamps == nil, "a bare gun")
		local part = Gunsmith.part("tac_combo")
		local before = part.points
		part.points = { Light = Vector3.new(0, 0, -0.1) }
		for _, spot in Gunsmith.spots(person.parts.primary) do
			if spot.item == nil and table.find(spot.slot.kinds, "tactical") then
				spot.holder.parts = spot.holder.parts or {}
				spot.holder.parts[spot.slot.name] = { uid = "lamp", id = "tac_combo" }
				break
			end
		end
		inventory.touched(player)
		world.pass(1)
		for _, step in
			{ { "light", "light" }, { "both", nil }, { "light", "light" }, { "off", nil }, { 4, nil } }
		do
			world.ask(player, "GunLamps", step[1])
			assert(seen.Lamps == step[2], `{step[1]}: {seen.Lamps}`)
		end
		part.points = before
	end,
	["changing guns takes a moment and keeps each gun's own rounds"] = function()
		local world, inventory, saves, guns = start()
		local player, person = spawnIn(world, 1, HERE)
		rig(world, player, person, 2)
		local first = person.parts.primary
		local second = Inventory.new("ar556_sentry", saves.newUid())
		local mag = Inventory.new("mag_ar556_30", saves.newUid())
		mag.rounds = table.create(10, "ammo_556_fmj")
		second.parts = { magazine = mag }
		Gunsmith.factory(second, saves.newUid)
		person.parts.secondary = second
		inventory.touched(player)
		assert(guns.held(player) == first)
		world.ask(player, "GunMode")
		local mode = world.last(player, "GunState")[2].mode
		world.ask(player, "GunReload")
		world.pass(0.1)
		world.ask(player, "InventoryAsk", "hold", "secondary")
		assert(guns.held(player) == second and world.last(player, "GunState")[4] == second.uid)
		shoot(world, player)
		assert(#mag.rounds == 9 and second.chamber, "not up yet")
		world.pass(0.3)
		assert(player.Character.attributes.Reloading == nil)
		shoot(world, player)
		assert(#mag.rounds == 8)
		-- Moving things about doesn't bring the first one back.
		inventory.touched(player)
		assert(guns.held(player) == second)
		world.pass(1)
		world.ask(player, "InventoryAsk", "hold", "primary")
		assert(guns.held(player) == first)
		assert(world.last(player, "GunState")[2].mode ~= mode, "the selector stays where it was left")
		for _, bad in { "holster", "rig", "nothing", 4 } do
			world.ask(player, "InventoryAsk", "hold", bad)
			assert(guns.held(player) == first)
		end
		guns.lower(player, true)
		world.ask(player, "InventoryAsk", "hold", "secondary")
		assert(guns.held(player) == first, "the hands are busy")
	end,
	["every hit knows which round it was and who fired"] = function()
		local world, _, _, guns = start()
		local player = spawnIn(world, 1, HERE)
		local hit: any = nil
		guns.onHit(function(got: any)
			hit = got
		end)
		world.wall = function(from: any, move: any)
			return if from.Z + move.Z < -100 then { Position = from } else nil
		end
		shoot(world, player)
		world.pass(0.2)
		assert(hit and hit.ammo.id == "ammo_556_fmj" and hit.shooter == player and hit.by == player.Character)
		hit = nil
		guns.shoot(
			{ enemy = true },
			harness.shared("Guns").get("ar556_sentry"),
			"ammo_556_fmj",
			HERE,
			Vector3.new(0, 0, -1)
		)
		world.pass(0.2)
		assert(hit and hit.by.enemy and hit.shooter == nil)
	end,
	["a shotgun sends off its pellets and is loaded shell by shell"] = function()
		local world, inventory, saves, guns = start()
		local player, person = spawnIn(world, 1, HERE)
		local function shells(): number
			local n = 0
			Inventory.walk(person, function(item: any)
				n += if item.id == "ammo_12_buck" then item.count else 0
				for _, id in item.rounds or {} do
					n += if id == "ammo_12_buck" then 1 else 0
				end
				n += if item.chamber == "ammo_12_buck" then 1 else 0
				return false
			end)
			return n
		end
		local gun = Inventory.new("m12_harrow", saves.newUid())
		Gunsmith.factory(gun, saves.newUid)
		person.parts.primary = gun
		rig(world, player, person, 0)
		local stack = Inventory.new("ammo_12_buck", saves.newUid())
		stack.count = 12
		assert(Inventory.add(person.parts.rig, stack) == nil)
		inventory.touched(player)
		world.pass(3)
		assert(guns.held(player) == gun)
		world.ask(player, "GunReload")
		world.pass(2.3) -- the first goes straight into the chamber
		world.ask(player, "GunReload", "stop")
		world.pass(1.5)
		local loaded = #(gun.rounds or {}) + (if gun.chamber then 1 else 0)
		assert(loaded >= 1 and loaded <= 4 and shells() == 12, `{loaded} loaded, {shells()} left`)
		local hits: { any } = {}
		guns.onHit(function(got: any)
			table.insert(hits, got.result)
		end)
		world.wall = function(from: any, move: any)
			return if from.Z + move.Z < -60 then { Position = from } else nil
		end
		shoot(world, player)
		world.pass(0.4)
		local pellets = harness.shared("Items").get("ammo_12_buck").ammo.pellets
		assert(#hits == pellets and shells() == 11, `{#hits} hits, {shells()} shells`)
		shoot(world, player)
		world.pass(0.1)
		assert(shells() == 11 or loaded > 1)
		world.pass(1)
		world.ask(player, "GunReload")
		world.pass(20)
		assert(#gun.rounds + 1 == math.min(9, shells()) and gun.chamber, `{#gun.rounds} in the tube`)
	end,
	["you can't touch another player's things or anything far away"] = function()
		local world, inventory = start()
		local thief = spawnIn(world, 1, HERE)
		local _, owned = spawnIn(world, 2, Vector3.new(3, 3, 0))
		local mine = inventory.person(thief)
		local gun = owned.parts.primary
		local pocket = { holder = mine.uid, slot = "secondary" }
		world.ask(thief, "InventoryAsk", "move", owned.uid, gun.uid, mine.uid, pocket)
		assert(owned.parts.primary == gun and mine.parts.secondary == nil)
		local crate = Inventory.new("@crate", "far")
		local rifle = Inventory.new("ar556_sentry", "far_gun")
		Inventory.add(crate, rifle)
		inventory.open(crate, function()
			return Vector3.new(60, 0, 0)
		end)
		world.ask(thief, "InventoryAsk", "look", "far")
		world.ask(thief, "InventoryAsk", "pick", "far", "far_gun")
		assert(mine.parts.secondary == nil and world.last(thief, "InventoryNo")[2] == "gone")
		world.stand(thief, Vector3.new(58, 3, 0))
		world.ask(thief, "InventoryAsk", "look", "far")
		world.pass(3)
		world.ask(thief, "InventoryAsk", "pick", "far", "far_gun")
		assert(mine.parts.secondary == rifle)
	end,
	["nonsense messages do nothing and break nothing"] = function()
		local world, inventory = start()
		local player, person = spawnIn(world, 1, HERE)
		local before = rounds(person)
		local junk: { any } =
			{ 0 / 0, -1, "", "x", {}, { holder = 5 }, { holder = person.uid }, true, math.huge }
		for _, name in
			{ "move", "merge", "pick", "drop", "load", "unload", "look", "leave", "nothing", 5 } :: { any }
		do
			for _, a in junk do
				for _, b in junk do
					world.pass(0.1)
					world.ask(player, "InventoryAsk", name, a, b, a, b, a)
					world.ask(
						player,
						"InventoryAsk",
						name,
						person.uid,
						person.parts.primary.uid,
						person.uid,
						a,
						b
					)
				end
			end
		end
		world.pass(20)
		local now = rounds(inventory.person(player))
		for _, root in world.drops do
			now += rounds(root)
		end
		assert(now == before, `{before} to {now}`)
	end,
	["loading by hand takes time and stops when told"] = function()
		local world = start()
		local player, person = spawnIn(world, 1, HERE)
		local mag = Inventory.new("mag_ar556_30", "mag")
		-- No rig in the start kit yet, so put it on the ground next to them.
		world.load("InventoryServer").open(
			(function()
				local crate = Inventory.new("@crate", "crate")
				Inventory.add(crate, mag)
				local ammo = Inventory.new("ammo_556_fmj", "ammo")
				ammo.count = 30
				Inventory.add(crate, ammo)
				return crate
			end)(),
			function()
				return HERE
			end
		)
		assert(person)
		world.ask(player, "InventoryAsk", "look", "crate")
		world.pass(4)
		world.ask(player, "InventoryAsk", "load", "crate", "mag", "ammo", 30)
		assert(#mag.rounds == 0)
		world.pass(3.3)
		local loaded = #mag.rounds
		assert(loaded == 9 or loaded == 10, `{loaded}`)
		world.ask(player, "InventoryAsk", "stop")
		world.pass(3)
		assert(#mag.rounds == loaded)
		-- Asking twice at once doesn't load twice as fast.
		world.ask(player, "InventoryAsk", "load", "crate", "mag", "ammo", 20)
		world.ask(player, "InventoryAsk", "load", "crate", "mag", "ammo", 20)
		world.pass(3.3)
		assert(#mag.rounds <= loaded + 10, `{#mag.rounds}`)
	end,
	["a dropped gun leaves the hands and can be picked up by someone else"] = function()
		local world, inventory = start()
		local a, mine = spawnIn(world, 1, HERE)
		local b = spawnIn(world, 2, Vector3.new(4, 3, 0))
		local gun = mine.parts.primary
		world.ask(a, "InventoryAsk", "drop", gun.uid)
		assert(mine.parts.primary == nil and a.Character.attributes.Holding == nil)
		local before = rounds(gun)
		shoot(world, a)
		assert(rounds(gun) == before, "a gun on the ground doesn't fire")
		world.ask(b, "InventoryAsk", "pick", world.drops[1].uid, gun.uid)
		world.ask(a, "InventoryAsk", "pick", world.drops[1].uid, gun.uid)
		assert(inventory.person(b).parts.secondary == gun and mine.parts.primary == nil)
	end,
	["dying leaves a body to loot, and a fresh kit only when there is no gun left"] = function()
		local world, inventory, saves = start()
		local a, mine = spawnIn(world, 1, HERE)
		local b = spawnIn(world, 2, Vector3.new(4, 3, 0))
		local gun = mine.parts.primary
		local body = inventory.die(a, function()
			return HERE
		end)
		assert(body == mine and inventory.person(a) == nil and saves.enter(a).parts.primary.uid ~= gun.uid)
		world.ask(b, "InventoryAsk", "look", body.uid)
		local first = world.last(b, "InventoryRoot")[2]
		assert(first.uid == body.uid and first.parts.primary.uid == gun.uid, "a gun is there to see")
		assert(#(first.grids[1] or {}) == 0 and first.parts.rig.searching)
		world.pass(30)
		local all = world.last(b, "InventoryRoot")[2]
		assert(not all.searching and all.parts.primary.uid == gun.uid)
		assert(all.parts.tag.tag.level == 1 and inventory.person(b).parts.tag == nil)
		world.ask(b, "InventoryAsk", "pick", body.uid, gun.uid)
		assert(inventory.person(b).parts.secondary == gun)
	end,
	["pockets, rig and bag are gone through one by one, in the order one asks for"] = function()
		local world, inventory, player, body = fallen()
		world.ask(player, "InventoryAsk", "look", "body")
		local function view(): any
			return world.last(player, "InventoryRoot")[2]
		end
		local function has(uid: string): boolean
			return Inventory.contains(view(), uid)
		end
		assert(has("rig") and has("bag") and has("cap") and not (has("p1") or has("r1") or has("b1")))
		assert(view().finding.holder == "body", "pockets first")
		-- What isn't found can't be asked for, and nonsense neither.
		for _, bad in { "b1", "nobody", 5, {}, 0 / 0 } :: { any } do
			world.ask(player, "InventoryAsk", "search", "body", bad)
			assert(view().finding.holder == "body")
		end
		world.ask(player, "InventoryAsk", "search", "body", "bag")
		assert(view().finding.holder == "bag")
		local till = view().finding.till
		world.pass(0.2)
		world.ask(player, "InventoryAsk", "search", "body", "bag")
		assert(view().finding.till == till, "asking again starts it over")
		while not has("b2") do
			world.pass(0.1)
		end
		assert(has("b1") and not has("p1") and not has("r1"))
		assert(not Inventory.find(view(), "bag").item.searching and view().parts.rig.searching)
		assert(view().finding.holder == "body", "goes on with the pockets")
		world.pass(10)
		assert(has("p1") and has("p2") and has("r1") and not view().searching and view().finding == nil)
		assert(#body.parts.backpack.grids[1] == 2 and inventory)
	end,
	["changing one's mind all the time finds nothing sooner"] = function()
		local world, _, player = fallen()
		world.ask(player, "InventoryAsk", "look", "body")
		for i = 1, 40 do
			world.ask(player, "InventoryAsk", "search", "body", if i % 2 == 0 then "bag" else "rig")
			world.pass(0.1)
		end
		local view = world.last(player, "InventoryRoot")[2]
		for _, uid in { "p1", "p2", "r1", "b1", "b2" } do
			assert(not Inventory.contains(view, uid), uid)
		end
	end,
	["a body goes on where one stopped, and two bodies aren't searched at once"] = function()
		local world, inventory, player = fallen()
		local other = Inventory.new("@person", "other")
		assert(Inventory.stow(other, Inventory.new("bandage", "o1")) == nil)
		inventory.open(other, function()
			return HERE
		end)
		local function last(uid: string): any
			local got: any = nil
			for _, told in world.told(player, "InventoryRoot") do
				got = if told[1] == uid then told[2] else got
			end
			return got
		end
		world.ask(player, "InventoryAsk", "look", "body")
		world.ask(player, "InventoryAsk", "look", "other")
		world.pass(1)
		assert(Inventory.contains(last("body"), "p1") and last("other").finding == nil)
		world.ask(player, "InventoryAsk", "leave", "body")
		assert(last("other").finding, "the hands are free")
		world.pass(10)
		assert(Inventory.contains(last("other"), "o1") and not last("other").searching)
		assert(not Inventory.contains(last("body"), "b2"), "searched without looking")
		world.ask(player, "InventoryAsk", "look", "body")
		assert(Inventory.contains(last("body"), "p1") and last("body").searching)
		world.pass(10)
		assert(Inventory.contains(last("body"), "b2") and not last("body").searching)
	end,
	["two at one body see what the other takes, also while they get it out"] = function()
		local world, inventory, a = fallen()
		local b = spawnIn(world, 2, Vector3.new(4, 3, 0))
		inventory.person(b).grids = { {}, {}, {}, {} }
		world.ask(a, "InventoryAsk", "look", "body")
		world.pass(10)
		world.ask(b, "InventoryAsk", "look", "body")
		local first = world.last(b, "InventoryRoot")[2]
		assert(not Inventory.contains(first, "p1") and first.finding.x == 0 and first.finding.grid == 1)
		world.ask(a, "InventoryAsk", "pick", "body", "p1")
		assert(Inventory.contains(inventory.person(a), "p1"))
		local now = world.last(b, "InventoryRoot")[2]
		assert(now.finding.grid == 2, "still digs for what is gone")
		world.ask(a, "InventoryAsk", "pick", "body", "cap")
		assert(world.last(b, "InventoryRoot")[2].parts.helmet == nil)
		world.ask(b, "InventoryAsk", "pick", "body", "cap")
		assert(world.last(b, "InventoryNo")[2] == "gone")
	end,
	["a bag taken along unsearched still has to be gone through"] = function()
		local world, inventory, player, body = fallen()
		local person = inventory.person(player)
		person.parts.backpack = nil
		local function mine(): any
			local got: any = nil
			for _, told in world.told(player, "InventoryRoot") do
				got = if told[1] == person.uid then told[2] else got
			end
			return got
		end
		world.ask(player, "InventoryAsk", "look", "body")
		world.ask(player, "InventoryAsk", "search", "body", "bag")
		while not Inventory.contains(world.last(player, "InventoryRoot")[2], "b1") do
			world.pass(0.1)
		end
		world.ask(player, "InventoryAsk", "pick", "body", "bag")
		assert(person.parts.backpack.uid == "bag" and body.parts.backpack == nil)
		assert(Inventory.contains(mine(), "b1") and not Inventory.contains(mine(), "b2"))
		assert(mine().parts.backpack.searching)
		world.ask(player, "InventoryAsk", "leave", "body")
		world.pass(10)
		assert(not Inventory.contains(mine(), "b2"), "it searches itself")
		-- Closing the screen stops it, and nothing is lost.
		world.ask(player, "InventoryAsk", "search", person.uid, "bag")
		assert(mine().finding.holder == "bag")
		world.ask(player, "InventoryAsk", "stop")
		world.pass(10)
		assert(mine().finding == nil and not Inventory.contains(mine(), "b2"))
		-- Putting it down and taking it up again shows nothing either.
		world.ask(player, "InventoryAsk", "drop", "bag")
		local ground = world.drops[1]
		world.ask(player, "InventoryAsk", "look", ground.uid)
		local seen = world.last(player, "InventoryRoot")[2]
		assert(Inventory.contains(seen, "b1") and not Inventory.contains(seen, "b2"))
		world.ask(player, "InventoryAsk", "pick", ground.uid, "bag")
		assert(not Inventory.contains(mine(), "b2"))
		world.ask(player, "InventoryAsk", "search", person.uid, "bag")
		world.pass(5)
		assert(Inventory.contains(mine(), "b2") and not mine().parts.backpack.searching)
		assert(mine() == person, "from now on they see their own things as they are")
	end,
	["a magazine out of an unsearched rig isn't hidden again after a reload"] = function()
		local world, inventory, player, body = fallen()
		local person = inventory.person(player)
		person.parts.rig, person.parts.backpack = nil, nil
		local mag = body.parts.rig.grids[1][1].item
		mag.rounds = table.create(30, "ammo_556_fmj")
		world.ask(player, "InventoryAsk", "look", "body")
		world.ask(player, "InventoryAsk", "pick", "body", "rig")
		world.ask(player, "InventoryAsk", "leave", "body")
		assert(person.parts.rig.uid == "rig")
		assert(not Inventory.contains(world.last(player, "InventoryRoot")[2], "r1"))
		shoot(world, player)
		world.ask(player, "GunReload")
		world.pass(6)
		assert(person.parts.primary.parts.magazine == mag, "the hands find it anyway")
		inventory.touched(player)
		assert(world.last(player, "InventoryRoot")[2] == person, "nothing left to look for")
	end,
	["a bag somebody put down shows itself at once, not what is in it"] = function()
		local world, inventory, player, body = fallen()
		local other = spawnIn(world, 2, Vector3.new(4, 3, 0))
		inventory.person(player).parts.backpack = body.parts.backpack
		body.parts.backpack = nil
		inventory.touched(player)
		world.ask(player, "InventoryAsk", "drop", "bag")
		local ground = world.drops[1]
		world.ask(player, "InventoryAsk", "look", ground.uid)
		assert(Inventory.contains(world.last(player, "InventoryRoot")[2], "b2"), "it was theirs")
		world.ask(other, "InventoryAsk", "look", ground.uid)
		local seen = world.last(other, "InventoryRoot")[2]
		assert(Inventory.contains(seen, "bag") and not Inventory.contains(seen, "b1"))
		world.pass(10)
		assert(Inventory.contains(world.last(other, "InventoryRoot")[2], "b2"))
	end,
	["half a stack one splits on a body isn't lost out of sight"] = function()
		local world, _, player, body = fallen()
		world.ask(player, "InventoryAsk", "look", "body")
		world.pass(10)
		local bag = body.parts.backpack
		local spot = { holder = "bag", grid = 1, x = 3, y = 3, turned = false }
		world.ask(player, "InventoryAsk", "move", "body", "b1", "body", spot, 10)
		assert(#bag.grids[1] == 3)
		local seen = world.last(player, "InventoryRoot")[2]
		assert(#seen.parts.backpack.grids[1] == 3 and not seen.parts.backpack.searching)
	end,
	["extracting saves the raid, a crash keeps what you had before"] = function()
		local world, inventory, saves = start()
		local a, mine = spawnIn(world, 1, HERE)
		local before = rounds(saves.data(a).person)
		shoot(world, a)
		assert(rounds(saves.data(a).person) == before, "the save doesn't change during a raid")
		inventory.extract(a)
		assert(saves.data(a).person == mine and rounds(mine) == before - 1)
		world.stand(a, HERE)
		inventory.wear(a, saves.enter(a))
		shoot(world, a)
		world.profileStore.IsClosing = true
		world.quit(a)
		assert(rounds(world.saved.player_1.person) == before - 1)
	end,
	["quitting in a raid leaves the body behind"] = function()
		local world, inventory = start()
		local a, mine = spawnIn(world, 1, HERE)
		local b = spawnIn(world, 2, Vector3.new(4, 3, 0))
		local gun = mine.parts.primary
		world.quit(a)
		assert(not Inventory.contains(world.saved.player_1.person, gun.uid))
		world.ask(b, "InventoryAsk", "look", mine.uid)
		world.pass(3)
		world.ask(b, "InventoryAsk", "pick", mine.uid, gun.uid)
		assert(inventory.person(b).parts.secondary == gun)
		local again = world.join(1, HERE)
		assert(again.kicked == nil and world.load("Saves").data(again).person.parts.primary)
	end,
	["in the lobby you sort your real gear and stash"] = function()
		local world, inventory, saves = start()
		local player = world.join(1, HERE)
		player.Character = nil -- nobody has a body in the lobby
		inventory.lobby(player)
		local data = saves.data(player)
		local gun = data.person.parts.primary
		local spot = { holder = data.stash.uid, grid = 1, x = 0, y = 20, turned = false }
		world.ask(player, "InventoryAsk", "move", data.person.uid, gun.uid, data.stash.uid, spot)
		assert(data.person.parts.primary == nil and Inventory.contains(data.stash, gun.uid))
		assert(world.last(player, "GunState") == nil, "no gun in the hands")
		world.ask(player, "InventoryAsk", "pick", data.stash.uid, gun.uid)
		assert(data.person.parts.primary == gun)
		world.ask(player, "InventoryAsk", "drop", gun.uid)
		assert(data.person.parts.primary == gun and #world.drops == 0, "nothing gets thrown away")
		-- A stash is packed by hand: turned, and onto cells it has itself.
		local x = 2
		for i, turned in { true, false, true, true } do
			local from = if i == 1 then data.person.uid else data.stash.uid
			local to = { holder = data.stash.uid, grid = 1, x = x, y = 20 + i, turned = turned }
			world.ask(player, "InventoryAsk", "move", from, gun.uid, data.stash.uid, to)
			local at = data.stash.grids[1][#data.stash.grids[1]]
			assert(at.item == gun and at.y == 20 + i and at.turned == turned, i)
			assert(#Inventory.repair(data.stash) == 0, "it lies on something")
		end
		world.ask(player, "InventoryAsk", "pick", data.stash.uid, gun.uid)
		local thief = world.join(2, HERE)
		inventory.lobby(thief)
		world.ask(thief, "InventoryAsk", "pick", data.person.uid, gun.uid)
		assert(data.person.parts.primary == gun)
		world.quit(player)
		assert(world.saved.player_1.person.parts.primary == gun)
		-- And straight into a raid with it.
		local again, person = spawnIn(world, 1, HERE)
		assert(person.parts.primary.uid == gun.uid and person ~= world.saved.player_1.person and again)
	end,
	["parts go on in the lobby at once, and the gun in a raid shoots with them"] = function()
		local world, inventory, saves, guns = start()
		local player = world.join(1, HERE)
		player.Character = nil
		inventory.lobby(player)
		local data = saves.data(player)
		local person, stash = data.person, data.stash
		local gun = person.parts.primary
		local function give(id: string): string
			local item = Inventory.new(id, saves.newUid())
			assert(Inventory.add(stash, item) == nil)
			return item.uid
		end
		local can = give("supp_556")
		local old = gun.parts.muzzle.uid
		world.ask(player, "InventoryAsk", "fit", stash.uid, can, person.uid, gun.uid, "muzzle")
		assert(gun.parts.muzzle.uid == can and Inventory.contains(stash, old))
		world.ask(player, "InventoryAsk", "fit", stash.uid, nil, person.uid, gun.uid, "stock")
		assert(gun.parts.stock == nil, "nil takes it off")
		local wrong = give("grip_vert_tread")
		world.ask(player, "InventoryAsk", "fit", stash.uid, wrong, person.uid, gun.uid, "stock")
		assert(gun.parts.stock == nil and world.last(player, "InventoryNo")[2] == "slot")
		for _, junk in { 5, {}, "x", 0 / 0 } do
			world.ask(player, "InventoryAsk", "fit", junk, junk, junk, junk, junk)
			world.ask(player, "InventoryAsk", "fit", stash.uid, junk, person.uid, gun.uid, "stock")
		end
		assert(gun.parts.stock == nil)
		world.quit(player)

		local again, inRaid = spawnIn(world, 1, HERE)
		local rifle = inRaid.parts.primary
		assert(rifle.parts.muzzle.id == "supp_556")
		local loud
		guns.onShot(function(_, fired)
			loud = fired.loud
		end)
		world.pass(0.5)
		shoot(world, again)
		assert(loud and loud < 0.5, "enemies hear less of it")
		-- In a raid it takes time, and some things need a bench.
		local stock = Inventory.new("stock_ar_defender", "a_stock")
		inRaid.parts.rig = nil
		table.clear(inRaid.grids[1])
		table.clear(inRaid.grids[2])
		inRaid.parts.backpack = Inventory.new("@crate", "a_bag")
		assert(Inventory.stow(inRaid, stock) == nil)
		world.ask(again, "InventoryAsk", "fit", inRaid.uid, "a_stock", inRaid.uid, rifle.uid, "stock")
		assert(rifle.parts.stock == nil)
		world.pass(4)
		assert(rifle.parts.stock.uid == "a_stock")
		world.ask(again, "InventoryAsk", "fit", inRaid.uid, nil, inRaid.uid, rifle.uid, "handguard")
		assert(world.last(again, "InventoryNo")[2] == "bench")
		world.pass(4)
		assert(rifle.parts.handguard)
		-- Without a grip it won't fire.
		world.ask(again, "InventoryAsk", "fit", inRaid.uid, nil, inRaid.uid, rifle.uid, "pistolgrip")
		world.pass(4)
		assert(rifle.parts.pistolgrip == nil)
		loud = nil
		shoot(world, again)
		assert(loud == nil)
	end,
	["busy hands can't shoot"] = function()
		local world, _, _, guns = start()
		local player, person = spawnIn(world, 1, HERE)
		local before = rounds(person)
		guns.lower(player, true)
		shoot(world, player)
		assert(rounds(person) == before)
		guns.lower(player, false)
		shoot(world, player)
		assert(rounds(person) == before - 1)
	end,
}
