--!strict
-- Bugs that sit where two systems meet, found by the crowd (see crowd.luau).
local field = require("./field")
local harness = require("./harness")
local instances = require("./instances")
local Server = require("./server")
local Inventory = harness.shared("Inventory")
local CFrame, Vector3 = harness.CFrame, harness.Vector3

local HERE = Vector3.new(0, 3, 0)
local RANGE = { build = function() end, hit = function() end }

local function raid(together: any?): any
	local world = Server.new(together)
	world.boot({ Range = RANGE })
	return world
end

local function carry(person: any, id: string, count: number?): any
	table.clear(person.grids[1])
	local item = Inventory.new(id, `seam_{id}`)
	item.count = count or item.count
	table.insert(person.grids[1], { x = 0, y = 0, turned = false, item = item })
	return item
end

local function last(world: any, player: any, name: string): any
	local message = world.last(player, name)
	return message and message[1]
end

return {
	["a big stack of money can be moved, split and picked up"] = function()
		local from, to = Inventory.new("@crate", "a"), Inventory.new("@crate", "b")
		local money = Inventory.new("marks", "m")
		money.count = 7000
		assert(Inventory.add(from, money) == nil)
		local uid = 0
		local function newUid(): string
			uid += 1
			return `n{uid}`
		end
		local spot = { holder = "b", grid = 1, x = 0, y = 0, turned = false }
		assert(Inventory.move(from, "m", to, spot, 2500, newUid) == nil)
		assert(money.count == 4500 and to.grids[1][1].item.count == 2500)
		spot.x = 1
		assert(Inventory.move(from, "m", to, spot, nil, newUid) == nil)
		assert(Inventory.merge(to, "n1", to, "m", nil) == nil and money.count == 7000)
		for _, bad in { 0 / 0, math.huge, 0.5, -3 } do
			assert(Inventory.move(to, "m", to, spot, bad, newUid) == "count")
		end
	end,
	["whoever has another gun doesn't get a free one every raid"] = function()
		local Kit = harness.shared("Inventory/Kit")
		local Guns = harness.shared("Guns")
		local Items = harness.shared("Items")
		local person, stash = Inventory.new("@person", "p"), Inventory.new("@stash", "s")
		assert(Kit.needed(person, stash))
		-- Rounds of every caliber and every magazine: what is missing is only the gun.
		local n = 0
		for _, def in Items.list do
			if def.ammo or def.magazine then
				n += 1
				table.insert(
					stash.grids[1],
					{ x = 0, y = n, turned = false, item = Inventory.new(def.id, `s{n}`) }
				)
			end
		end
		assert(Kit.needed(person, stash))
		for _, def in Items.list do
			if def.gun then
				local caliber = (Guns.get(def.gun) :: any).caliber
				local owned = Inventory.new(def.id, "g")
				person.parts, stash.grids = { primary = owned }, Inventory.new("@stash", "s").grids
				assert(Kit.needed(person, stash), `{def.id} with nothing to shoot`)
				for _, other in Items.list do
					local mag = other.magazine
					if mag and not def.holds and table.find(mag.fits, def.gun) then
						Inventory.add(stash, Inventory.new(other.id, "m"))
						break
					end
				end
				for _, other in Items.list do
					if other.ammo and other.ammo.caliber == caliber then
						owned.chamber = other.id
						break
					end
				end
				assert(not Kit.needed(person, stash), def.id)
			end
		end
	end,
	["busy hands in one life don't stay busy in the next"] = function()
		local world = raid()
		local player = world.join(1, HERE)
		world.pass(0.5)
		local inventory, guns = world.load("InventoryServer"), world.load("GunServer")
		carry(inventory.person(player), "grenade_frag")
		world.ask(player, "GrenadePull")
		assert(guns.busy(player))
		-- Out of the raid with the pin pulled, then in again.
		inventory.extract(player)
		world.load("Characters").remove(player)
		world.load("Characters").spawn(player, CFrame.new())
		inventory.wear(player, world.load("Saves").enter(player))
		assert(not guns.busy(player), "the gun stays down")
		world.pass(0.5)
		world.load("Health").damage(player.Character, "head", {
			damage = 999,
			penetration = 99,
			armorDamage = 1,
		})
		assert(#world.load("Grenades").live() == 0, "a grenade from the life before")
	end,
	["time running out while someone is still being put in leaves nothing behind"] = function()
		local world = raid()
		local flow = world.load("RaidFlow")
		local player = world.join(1, HERE)
		local load = player.LoadCharacterWithHumanoidDescriptionAsync
		-- A very slow connection: the character comes after the end.
		local slow = true
		player.LoadCharacterWithHumanoidDescriptionAsync = function()
			while slow do
				coroutine.yield(
					table.insert(world.tasks, { at = world.now + 1, thread = coroutine.running() })
				)
			end
			load()
		end
		world.frame = 1
		world.pass(5)
		assert(flow.left())
		world.pass(flow.left() + 2)
		assert(last(world, player, "RaidResult").outcome == "missing")
		slow = false
		world.pass(3)
		assert(player.Character == nil and world.load("InventoryServer").person(player) == nil)
	end,
	["nobody can jump across the map in the moment they appear"] = function()
		local world = field.new({}, 1)
		field.marker(world, "PlayerSpawn", Vector3.zero, {})
		world.boot({ Range = RANGE })
		local player = world.join(1)
		for _ = 1, 100 do
			world.pass(1 / 60)
			if player.Character then
				break
			end
		end
		local before = player.Character.PrimaryPart.Position
		instances.move(player.Character, CFrame.new(before + Vector3.new(400, 0, 0)))
		world.pass(1)
		assert((player.Character.PrimaryPart.Position - before).Magnitude < 10, "they got away with it")
	end,
	["joining from another device in a raid is quitting, not a way to double gear"] = function()
		local game = Server.shared()
		local world = raid(game)
		local player = world.join(1, HERE)
		world.pass(0.5)
		local rifle = world.load("InventoryServer").person(player).parts.primary.uid
		local elsewhere = Server.new(game)
		elsewhere.boot({}, "hideout")
		local again = elsewhere.join(1)
		elsewhere.pass(0.5)
		assert(player.kicked)
		local data = elsewhere.load("Saves").data(again)
		assert(not Inventory.contains(data.person, rifle) and not Inventory.contains(data.stash, rifle))
		local middle = world.tagged("Loot")[1]
		assert(middle, "the gear should lie where they stood")
	end,
	["whoever walks away from a body stops seeing what's in it"] = function()
		local world = raid()
		local a, b = world.join(1, HERE), world.join(2, HERE + Vector3.new(3, 0, 0))
		world.pass(0.5)
		local inventory = world.load("InventoryServer")
		local crate = Inventory.new("@crate", "crate")
		assert(Inventory.add(crate, Inventory.new("bandage", "one")) == nil)
		assert(Inventory.add(crate, Inventory.new("bandage", "two")) == nil)
		inventory.open(crate, function()
			return HERE
		end)
		world.ask(a, "InventoryAsk", "look", "crate")
		assert(world.last(a, "InventoryRoot")[2].uid == "crate")
		instances.move(a.Character, CFrame.new(60, 3, 0))
		world.load("Characters").moved(a, Vector3.new(60, 3, 0))
		world.ask(b, "InventoryAsk", "look", "crate")
		world.pass(3)
		local spot = { holder = "crate", grid = 1, x = 3, y = 3, turned = false }
		world.ask(b, "InventoryAsk", "move", "crate", crate.grids[1][1].item.uid, "crate", spot)
		local got = world.last(a, "InventoryRoot")
		assert(got[1] == "crate" and got[2] == nil, "it still sees inside")
	end,
	["enemies don't look for a way to somebody on a roof all the time"] = function()
		local world = raid()
		local Walker = world.load("Ai/Walker")
		local asked, there = 0, false
		world.path = function(_, to: any): any
			asked += 1
			return if there then { to } else nil
		end
		local body = instances.fresh(world.workspace, HERE)
		local walker = Walker.new(body:FindFirstChildOfClass("Humanoid"), body.PrimaryPart)
		local function follow(seconds: number)
			for i = 1, seconds * 10 do
				Walker.step(walker, Vector3.new(50 + i % 2 * 5, 10, 0), world.now)
				world.pass(0.1)
			end
		end
		follow(20)
		assert(asked >= 8 and asked <= 14, `asked {asked} times`)
		there = true
		follow(3)
		assert(#walker.points > 0 and walker.failed == 0, "never went there again")
	end,
	["nothing in a crate can be taken before it was found"] = function()
		local world = raid()
		local player = world.join(1, HERE)
		world.pass(0.5)
		local inventory = world.load("InventoryServer")
		local me = inventory.person(player)
		me.parts, me.grids = {}, { {}, {}, {}, {} }
		local bandage = carry(me, "bandage")
		local crate = Inventory.new("@crate", "crate")
		for i, uid in { "one", "two" } do
			local spot = { holder = "crate", grid = 1, x = i, y = 0, turned = false }
			assert(Inventory.put(crate, Inventory.new("marks", uid), spot) == nil)
		end
		inventory.open(crate, function()
			return HERE
		end)
		local function tries()
			local spot = { holder = me.uid, grid = 2, x = 0, y = 0, turned = false }
			world.ask(player, "InventoryAsk", "pick", "crate", "two")
			world.ask(player, "InventoryAsk", "move", "crate", "two", me.uid, spot)
			world.ask(player, "InventoryAsk", "move", "crate", "two", me.uid, spot, 1)
			world.ask(player, "InventoryAsk", "merge", "crate", "two", "crate", "one")
			assert(Inventory.contains(crate, "one") and Inventory.contains(crate, "two"))
		end
		tries() -- without a look
		world.ask(player, "InventoryAsk", "look", "crate")
		tries()
		world.pass(0.5) -- so many asks at once aren't listened to
		-- Putting something in needs no search, and what they put there they know.
		local spot = { holder = "crate", grid = 1, x = 4, y = 4, turned = false }
		world.ask(player, "InventoryAsk", "move", me.uid, bandage.uid, "crate", spot)
		assert(Inventory.contains(crate, bandage.uid))
		world.ask(player, "InventoryAsk", "pick", "crate", bandage.uid)
		assert(Inventory.contains(me, bandage.uid))
		world.pass(5)
		world.ask(player, "InventoryAsk", "pick", "crate", "two")
		assert(Inventory.contains(me, "two"), "found, and still can't be taken")
	end,
	["insured gear someone fetches from their own body isn't sent back too"] = function()
		local game = Server.shared()
		local world = raid(game)
		local player = world.join(1, HERE)
		world.pass(0.5)
		local inventory = world.load("InventoryServer")
		local body = inventory.person(player)
		local rifle = body.parts.primary
		rifle.issued, rifle.insured = nil, 1
		inventory.extract(player)
		body = world.load("Saves").enter(player)
		inventory.wear(player, body)
		inventory.die(player, function()
			return HERE
		end)
		local parcels = game.saved.player_1.parcels
		assert(#parcels == 1 and Inventory.contains(parcels[1].items[1], rifle.uid), "no insurance")
		local again = world.load("Saves").enter(player)
		inventory.wear(player, again)
		again.parts.primary = Inventory.remove(body, rifle.uid)
		inventory.extract(player)
		for _, parcel in parcels do
			for _, item in parcel.items do
				assert(not Inventory.contains(item, rifle.uid), "the rifle is there twice")
			end
		end
	end,
	["whoever steps back while searching is told that it's over"] = function()
		local world = raid()
		local player = world.join(1, HERE)
		world.pass(0.5)
		local crate = Inventory.new("@crate", "crate")
		assert(Inventory.add(crate, Inventory.new("bandage", "one")) == nil)
		world.load("InventoryServer").open(crate, function()
			return HERE
		end)
		world.ask(player, "InventoryAsk", "look", "crate")
		assert(world.last(player, "InventoryRoot")[2].finding, "nothing is being found")
		instances.move(player.Character, CFrame.new(20, 3, 0))
		world.load("Characters").moved(player, Vector3.new(20, 3, 0))
		world.pass(3)
		assert(world.last(player, "InventoryRoot")[2] == nil, "the screen waits for ever")
		-- And back again.
		instances.move(player.Character, CFrame.new(HERE))
		world.load("Characters").moved(player, HERE)
		world.ask(player, "InventoryAsk", "look", "crate")
		world.pass(3)
		assert(not world.last(player, "InventoryRoot")[2].searching)
	end,
}
