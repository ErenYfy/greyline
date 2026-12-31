--!strict
-- Saved gun builds: Shared/Gunsmith/Builds and server/Builds.
local harness = require("./harness")
local Builds = harness.shared("Gunsmith/Builds")
local Gunsmith = harness.shared("Gunsmith")
local Inventory = harness.shared("Inventory")
local Money = harness.shared("Economy/Money")
local PartShop = harness.shared("Traders/PartShop")
local Server = require("./server")
local Vector3 = harness.Vector3

local made = 0
local function uid(): string
	made += 1
	return `b{made}`
end

local function new(id: string): any
	return Inventory.new(id, uid())
end

local function rifle(): any
	local gun = new("ar556_sentry")
	Gunsmith.factory(gun, uid)
	return gun
end

local function fit(gun: any, slot: string, id: string?): any
	local old, problem = Gunsmith.swap(gun, gun.uid, slot, if id then new(id) else nil)
	assert(problem == nil, problem)
	return old
end

local function stashWith(things: { any }): any
	local stash = new("@stash")
	for _, item in things do
		assert(Inventory.add(stash, item) == nil)
	end
	return stash
end

-- Every single thing in there, to see that nothing appears or is lost.
local function all(...: any): { [string]: string }
	local list = {}
	for _, root in { ... } do
		Inventory.walk(root, function(item: any)
			assert(list[item.uid] == nil, "twice")
			list[item.uid] = item.id
			return false
		end)
	end
	return list
end

local function alike(a: { [string]: string }, b: { [string]: string })
	for id, what in a do
		assert(b[id] == what, `{what} is gone`)
	end
	for id, what in b do
		assert(a[id] == what, `{what} is new`)
	end
end

return {
	["what comes off goes into the stash in one certain order"] = function()
		-- A copy goes through its slots in another order. In a nearly full stash the
		-- try would find room for all of it, and then a part is lost.
		local gun, stash, person = rifle(), new("@stash"), new("@person")
		fit(gun, "optic", "optic_holo_mini")
		person.parts = { primary = gun }
		local bare = Builds.of(gun)
		for _, slot in { "optic", "muzzle", "stock", "irons" } do
			bare.parts[slot] = nil
		end
		assert(Builds.put(stash, person, gun.uid, bare) == nil)
		local list = stash.grids[1]
		assert(#list >= 4)
		for i = 2, #list do
			assert(list[i - 1].item.id <= list[i].item.id)
		end
	end,
	["a build goes back on, and what was on lies in the stash"] = function()
		for _, worn in { false, true } do
			local gun = rifle()
			local plain = Builds.of(gun)
			fit(gun, "optic", "optic_holo_mini")
			fit(gun, "muzzle", "supp_556")
			gun.parts.magazine = new("mag_ar556_30")
			local mag = gun.parts.magazine
			local build = Builds.of(gun)
			assert(build.parts.magazine == nil and not Builds.same(plain, build))
			local person = new("@person")
			local stash = stashWith({ new("optic_4x_tube"), new("fh_cage") })
			local root = if worn then person else stash
			if worn then
				person.parts = { primary = gun }
			else
				assert(Inventory.add(stash, gun) == nil)
			end
			local before = all(person, stash)
			-- Off again by hand, and something else on.
			local sight = Inventory.find(stash, stash.grids[1][1].item.uid).item
			assert(sight.id == "optic_4x_tube")
			assert(Inventory.fit(stash, sight.uid, root, gun.uid, "optic") == nil)
			assert(Inventory.fit(stash, nil, root, gun.uid, "muzzle") == nil)
			local plan = Builds.plan(gun, stash, build, {})
			assert(not plan.same and #plan.lacking == 0 and plan.why == nil)
			assert(Builds.put(stash, root, gun.uid, build) == nil)
			assert(Builds.same(Builds.of(gun), build) and gun.parts.magazine == mag)
			assert(Builds.plan(gun, stash, build, {}).same)
			alike(before, all(person, stash))
		end
	end,

	["with a part missing nothing changes, and the plan says what it costs"] = function()
		local gun = rifle()
		fit(gun, "optic", "optic_holo_mini")
		local build = Builds.of(gun)
		fit(gun, "optic", nil)
		local stash = stashWith({ gun })
		local before = all(stash)
		assert(Builds.put(stash, stash, gun.uid, build) == "gone")
		alike(before, all(stash))
		assert(Builds.plan(gun, stash, build, {}).why ~= nil)
		local sold = { trader = "tinker", offer = "x", price = 900, can = true, rich = false, why = "" }
		local plan = Builds.plan(gun, stash, build, { optic_holo_mini = sold })
		assert(plan.why == nil and plan.price == 900 and plan.lacking[1] == "optic_holo_mini")
		assert(Builds.put(stash, stash, gun.uid, Builds.of(new("vk47_bastion"))) == "gone", "another gun")
	end,

	["without room in the stash everything stays as it was"] = function()
		local gun = rifle()
		local plain = Builds.of(gun)
		fit(gun, "optic", "optic_holo_mini")
		local person = new("@person")
		person.parts = { primary = gun }
		local stash = new("@stash")
		while Inventory.add(stash, new("bandage")) == nil do
		end
		local before, was = all(person, stash), Builds.of(gun)
		assert(Builds.put(stash, person, gun.uid, plain) == "space")
		alike(before, all(person, stash))
		assert(Builds.same(was, Builds.of(gun)))
	end,

	["the server saves, buys what's missing, puts on and forgets"] = function()
		local world = Server.new()
		for _, name in { "InventoryServer", "Saves", "Builds" } do
			world.load(name).start()
		end
		local player = world.join(1, Vector3.new(0, 3, 0))
		world.load("InventoryServer").lobby(player)
		local data = world.load("Saves").data(player)
		local gun = rifle()
		assert(Inventory.add(data.stash, gun) == nil)
		-- Something the shop has for a new player.
		local shop, part = PartShop.list(data.stash, {}, data.progress, os.time()), nil :: string?
		for _, choice in Gunsmith.choices(gun, gun.uid, "optic") do
			local sold = shop[choice.part.id]
			if sold and sold.can and sold.rich and choice.problem == nil then
				part = choice.part.id
			end
		end
		local function ask(...: any): (any, any)
			world.pass(1)
			world.ask(player, "GunBuilds", ...)
			local sent = world.last(player, "GunBuilds")
			return sent[1], sent[2]
		end
		fit(gun, "optic", assert(part))
		assert(#(ask("save", gun.uid)) == 1 and data.builds[1].id == gun.id)
		fit(gun, "optic", nil)
		local money = Money.has(data.stash)
		local _, why = ask("put", 1, gun.uid)
		assert(why == "missing" and Money.has(data.stash) == money, "not bought without asking")
		_, why = ask("put", 1, gun.uid, true)
		assert(why == nil, why)
		local now = Inventory.find(data.stash, gun.uid).item
		assert(now.parts.optic.id == part)
		assert(Money.has(data.stash) == money - shop[part :: string].price)
		-- Nonsense from a cheat does nothing.
		for _, bad in { { "put", 1.5, "x" }, { "put", 99, gun.uid }, { "save", {} }, { "put", 1, {} }, { 5 } } do
			world.pass(1)
			world.ask(player, "GunBuilds", table.unpack(bad :: any))
		end
		assert(#data.builds == 1)
		for _ = 1, 20 do
			ask("save", gun.uid)
		end
		assert(#data.builds == Builds.MOST)
		assert(#(ask("forget", 1)) == Builds.MOST - 1)
	end,
}
