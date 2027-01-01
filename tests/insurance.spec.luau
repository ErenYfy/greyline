--!strict
-- Insurance, money and parcels: the rules, then real servers with fake players.
local harness = require("./harness")
local instances = require("./instances")
local Server = require("./server")
local Insurance = harness.shared("Economy/Insurance")
local InsuranceLayout = harness.shared("Economy/InsuranceLayout")
local Inventory = harness.shared("Inventory")
local Kit = harness.shared("Inventory/Kit")
local Money = harness.shared("Economy/Money")
local Parcels = harness.shared("Economy/Parcels")
local Sheet = harness.shared("Menu/Sheet")
local Traders = harness.shared("Traders")
local CFrame, Vector3 = harness.CFrame, harness.Vector3

local ME = 1
local EXIT = Vector3.new(800, 5, 0)

local uids = 0
local function newUid(): string
	uids += 1
	return `n{uids}`
end

-- As if they had paid for it: the free start gear can't be insured.
local function bought(person: any)
	Inventory.walk(person, function(item: any)
		item.issued = nil
		return false
	end)
end

local function dressed(): (any, any)
	local person, stash = Inventory.new("@person", newUid()), Inventory.new("@stash", newUid())
	Kit.give(person, stash, newUid)
	assert(#(Insurance.open(person, ME)) == 0, "free gear is insured")
	bought(person)
	return person, stash
end

local function insureAll(person: any, owner: number)
	bought(person)
	for _, item in Insurance.open(person, owner) do
		item.insured = owner
	end
end

local function pay(root: any, amount: number)
	for _, stack in Money.make(amount, newUid) do
		assert(Inventory.add(root, stack) == nil)
	end
end

-- One raid server where people join as they like.
local function raid(game: any): any
	local world = Server.new(game)
	local spawn = instances.new("Part", "PlayerSpawn", world.workspace)
	spawn.CFrame, spawn.Position = CFrame.new(0, 0, -700), Vector3.new(0, 0, -700)
	spawn:AddTag("PlayerSpawn")
	local exit = instances.new("Part", "Extract", world.workspace)
	exit.CFrame, exit.Position, exit.Size = CFrame.new(EXIT), EXIT, Vector3.new(20, 14, 20)
	exit:AddTag("Extract")
	exit:SetAttribute("Id", "rail_tunnel")
	world.boot({ Range = { build = function() end, hit = function() end }, Map = { start = function() end } })
	return world
end

local function getOut(world: any, player: any)
	player.Character:PivotTo(CFrame.new(EXIT))
	world.load("Characters").moved(player, EXIT)
	world.pass(8)
	assert(world.last(player, "RaidResult")[1].outcome == "extracted")
end

return {
	["free gear is listed once per kind, and never with a price"] = function()
		local person, stash = Inventory.new("@person", newUid()), Inventory.new("@stash", newUid())
		Kit.give(person, stash, newUid)
		local free = Insurance.free(person)
		assert(#Insurance.rows(person, ME) == 0 and #free > 2)
		local seen = {}
		for _, one in free do
			assert(not seen[one.id] and one.count > 0)
			seen[one.id] = true
		end
		bought(person)
		assert(#Insurance.free(person) == 0 and #Insurance.rows(person, ME) >= #free)
	end,
	["money is taken whole or not at all"] = function()
		local stash = Inventory.new("@stash", "s")
		pay(stash, 700000) -- more than one stack
		assert(Money.has(stash) == 700000)
		assert(not Money.take(stash, 700001) and Money.has(stash) == 700000)
		assert(not Money.take(stash, -5) and not Money.take(stash, 0 / 0))
		assert(Money.take(stash, 600000) and Money.has(stash) == 100000)
		assert(Money.take(stash, 100000) and Money.has(stash) == 0)
	end,
	["what is worn can be insured, the secure container can't"] = function()
		local person = dressed()
		local rows = Insurance.rows(person, ME)
		assert(rows[1].id == "ar556_sentry" and rows[1].open == 1)
		for _, row in rows do
			assert(row.id ~= "bandage" and row.id ~= "ammo_556_fmj")
		end
		insureAll(person, ME)
		local list, price = Insurance.open(person, ME)
		assert(#list == 0 and price == 0)
		-- Somebody else's insurance is worth nothing to a new owner.
		assert(#(Insurance.open(person, 2)) > 0)
	end,
	["lost gear comes back empty, with only the insured parts"] = function()
		local person = dressed()
		insureAll(person, ME)
		local rifle = person.parts.primary
		local mag = rifle.parts.magazine
		local covered = Insurance.covered(person, ME)
		local bare = Inventory.new("@person", "bare")
		local all = Insurance.lost(covered, bare, {})
		local gun = nil
		for _, item in all do
			gun = if item.id == "ar556_sentry" then item else gun
			assert(item.uid ~= mag.uid, "the magazine came twice")
		end
		assert(gun and #gun.parts.magazine.rounds == 0 and #mag.rounds == 30)
		assert(gun.insured == nil)
		-- Somebody took the magazine; it isn't on the gun that comes back.
		for _, item in Insurance.lost(covered, bare, { [mag.uid] = true }) do
			assert(item.uid ~= mag.uid and (item.parts == nil or item.parts.magazine == nil))
		end
		-- What came home isn't lost.
		assert(#Insurance.lost(covered, person, {}) == 0)
	end,
	["a gun is one line with all its parts, and comes back with them"] = function()
		local person = Inventory.new("@person", "me")
		local gun = Traders.make("ar556_sentry", newUid)
		person.parts = { primary = gun }
		local parts = 0
		Inventory.walk(gun, function()
			parts += 1
			return false
		end)
		local rows = Insurance.rows(person, ME)
		assert(#rows == 1 and rows[1].open == 1 and rows[1].worth == Traders.value(gun), "what a trader asks")
		local list, price = Insurance.open(person, ME, { "ar556_sentry" })
		assert(#list == parts and price == rows[1].price)
		gun.insured = ME
		assert(Insurance.rows(person, ME)[1].open == 1, "only partly insured")
		insureAll(person, ME)
		local row = Insurance.rows(person, ME)[1]
		assert(row.open == 0 and row.insured == 1 and row.price == 0)
		local back = Insurance.lost(Insurance.covered(person, ME), Inventory.new("@person", "bare"), {})
		local left = 0
		Inventory.walk(back[1], function()
			left += 1
			return false
		end)
		assert(#back == 1 and left == parts, `{left} of {parts}`)
	end,
	["a parcel waits for its time and for room"] = function()
		local parcels = {
			Parcels.new(
				"insurance",
				{ Inventory.new("melee_ring7", "a"), Inventory.new("bandage", "b") },
				100,
				"p"
			),
		}
		local stash = Inventory.new("@stash", "s")
		assert(Parcels.collect(parcels, "p", stash, 99, newUid) == nil)
		assert(Parcels.collect(parcels, "x", stash, 100, newUid) == nil)
		local full = Inventory.new("@stash", "f")
		while Inventory.add(full, Inventory.new("splint_alu", newUid())) == nil do
		end
		while Inventory.add(full, Inventory.new("bandage", newUid())) == nil do
		end
		assert(Parcels.collect(parcels, "p", full, 100, newUid) == 2 and #parcels[1].items == 2)
		assert(Parcels.collect(parcels, "p", stash, 100, newUid) == 0 and #parcels == 0)
		assert(not Inventory.contains(stash, "a"), "kept the old id")
		parcels = { Parcels.new("market", { Inventory.new("bandage", "c") }, 100, "q") }
		Parcels.tidy(parcels, 100 + 2 * 86400)
		assert(#parcels == 1)
		Parcels.tidy(parcels, 100 + 4 * 86400)
		assert(#parcels == 0)
	end,
	["taking the gun leaves the parts that weren't on it any more"] = function()
		local gun = Inventory.new("ar556_sentry", "gun")
		gun.parts = { magazine = Inventory.new("mag_ar556_30", "mag") }
		local parcels = { Parcels.new("insurance", { gun, Inventory.new("melee_ring7", "knife") }, 0, "p") }
		Parcels.without(parcels, { gun = true })
		assert(#parcels[1].items == 2)
		Parcels.without(parcels, { mag = true, knife = true })
		Parcels.tidy(parcels, 1)
		assert(#parcels == 0)
	end,
	["nothing goes missing with what it was fitted to"] = function()
		for _, taken in { "gun", "guard", "grip" } do
			local gun = Inventory.new("ar556_sentry", "gun")
			local guard, grip = Inventory.new("hg_sentry_std", "guard"), Inventory.new("melee_ring7", "grip")
			local light = Inventory.new("melee_ring7", "light")
			gun.parts, guard.parts, grip.parts = { handguard = guard }, { foregrip = grip }, { light = light }
			local parcels = { Parcels.new("insurance", { gun }, 0, "p") }
			-- The gun as well, so there is one thing below another in both ways.
			local uids = { [taken] = true, gun = true }
			Parcels.without(parcels, uids)
			local left: { [string]: boolean } = {}
			for _, item in parcels[1].items do
				Inventory.walk(item, function(inner)
					assert(not left[inner.uid], "twice")
					left[inner.uid] = true
					return false
				end)
			end
			for _, uid in { "gun", "guard", "grip", "light" } do
				assert((left[uid] == true) == not uids[uid], `{uid} without {taken}`)
			end
		end
	end,
	["dying brings insured gear back, unless someone carries it out"] = function()
		local game = Server.shared()
		local world = raid(game)
		local victim, thief = world.join(1), world.join(2)
		world.pass(0.5)
		-- Nothing is insured yet, so nothing comes back.
		victim.humanoid.Health = 0
		world.pass(3)
		assert(#game.saved.player_1.parcels == 0)
		insureAll(game.saved.player_1.person, 1)
		world.ask(victim, "RaidLeave")
		world.pass(1)

		local inventory = world.load("InventoryServer")
		local person = inventory.person(victim)
		local rifle = person.parts.primary
		rifle.durability = 63
		victim.humanoid.Health = 0
		world.pass(1)
		local parcels = game.saved.player_1.parcels
		assert(#parcels == 1 and parcels[1].at > world.now + 3600)
		local function has(uid: string): boolean
			for _, item in if parcels[1] then parcels[1].items else {} do
				if Inventory.contains(item, uid) then
					return true
				end
			end
			return false
		end
		assert(has(rifle.uid))
		for _, item in parcels[1].items do
			assert(item.uid ~= rifle.uid or item.durability == 63)
		end
		local count = #parcels[1].items

		-- The thief takes the rifle. It counts once they are out.
		local loot = inventory.person(thief)
		loot.parts.secondary = Inventory.remove(person, rifle.uid)
		assert(has(rifle.uid))
		getOut(world, thief)
		assert(not has(rifle.uid) and #parcels[1].items == count - 1)
		assert(Inventory.find(game.saved.player_2.person, rifle.uid).item.insured == nil)
	end,
	["who fetches their own lost gear doesn't get it a second time"] = function()
		local game = Server.shared()
		local world = raid(game)
		local player = world.join(1)
		world.pass(0.5)
		player.humanoid.Health = 0
		world.pass(3)
		insureAll(game.saved.player_1.person, 1)
		world.ask(player, "RaidLeave")
		world.pass(1)
		local inventory = world.load("InventoryServer")
		local body = inventory.person(player)
		local rifle = body.parts.primary
		player.humanoid.Health = 0
		world.pass(3)
		local function coming(): boolean
			for _, parcel in game.saved.player_1.parcels do
				for _, item in parcel.items do
					if Inventory.contains(item, rifle.uid) then
						return true
					end
				end
			end
			return false
		end
		assert(coming())
		world.ask(player, "RaidLeave")
		world.pass(1)
		inventory.person(player).parts.primary = Inventory.remove(body, rifle.uid)
		getOut(world, player)
		assert(Inventory.contains(game.saved.player_1.person, rifle.uid))
		assert(not coming(), "the rifle is there twice")
	end,
	["it also works when the owner is away, and when a friend gets out first"] = function()
		local game = Server.shared()
		local world = raid(game)
		local owner, friend = world.join(1), world.join(2)
		world.pass(0.5)
		owner.humanoid.Health = 0
		world.pass(3)
		insureAll(game.saved.player_1.person, 1)
		world.ask(owner, "RaidLeave")
		world.pass(1)
		local inventory = world.load("InventoryServer")
		local mine, theirs = inventory.person(owner), inventory.person(friend)
		local rifle = Inventory.remove(mine, mine.parts.primary.uid)
		theirs.parts.secondary = rifle
		getOut(world, friend)
		world.quit(owner)
		for _, parcel in game.saved.player_1.parcels do
			for _, item in parcel.items do
				assert(item.uid ~= rifle.uid, "the rifle is there twice")
			end
		end
	end,
	["in the lobby: pay, and collect later"] = function()
		local world = Server.new()
		world.boot({}, "hideout")
		local player = world.join(1)
		world.pass(0.5)
		local saved = world.saved.player_1
		bought(saved.person)
		Money.take(saved.stash, Money.has(saved.stash))
		pay(saved.stash, 1000)
		local _, all = Insurance.open(saved.person, 1)
		world.ask(player, "InsuranceAsk", "insure")
		assert(Money.has(saved.stash) == 1000 and saved.person.parts.primary.insured == nil)
		pay(saved.stash, all)
		world.ask(player, "InsuranceAsk", "insure", { "ar556_sentry", "ar556_sentry", "nothing" })
		assert(saved.person.parts.primary.insured == 1)
		world.ask(player, "InsuranceAsk", "insure")
		assert(Money.has(saved.stash) == 1000 and #(Insurance.open(saved.person, 1)) == 0)

		local parcel =
			Parcels.new("insurance", { Inventory.new("melee_ring7", "knife") }, 1_800_000_000 + 200, "p")
		world.load("Post").note(1, { kind = "parcel", parcel = parcel })
		world.load("Post").note(1, { kind = "parcel", parcel = parcel })
		assert(#world.last(player, "ParcelState")[1] == 1, "delivered twice")
		world.ask(player, "InsuranceAsk", "collect", "p")
		assert(#saved.parcels == 1, "too early")
		world.pass(120)
		world.ask(player, "InsuranceAsk", "collect", "p")
		assert(#saved.parcels == 0)
		for _, bad in { 0 / 0, {}, true, "x", string.rep("a", 99) } :: { any } do
			world.pass(1)
			world.ask(player, "InsuranceAsk", "collect", bad)
			world.ask(player, "InsuranceAsk", "insure", bad)
			world.ask(player, "InsuranceAsk", "insure", { bad })
			world.ask(player, "InsuranceAsk", bad, bad)
		end
		assert(Money.has(saved.stash) == 1000)
	end,
	["the page fits on every window"] = function()
		local person, stash = dressed()
		pay(stash, 100000)
		local parcels = {}
		for i = 1, 12 do
			parcels[i] = Parcels.new("market", Money.make(500, newUid), if i < 4 then 0 else 5000, `p{i}`)
		end
		local _, all = Insurance.open(person, ME)
		local rows = Insurance.rows(person, ME)
		for _, size in { { 1920, 1080 }, { 1366, 768 }, { 1024, 768 }, { 1280, 720 }, { 3840, 2160 } } do
			local function solve(off: any): ({ [string]: any }, string)
				local actions, words = {}, ""
				for _, e in
					InsuranceLayout.solve({
						width = size[1],
						height = size[2],
						unix = 100,
						me = ME,
						person = person,
						stash = stash,
						parcels = parcels,
						off = off,
						page = 1,
						news = { "a", "b", "c", "d" },
					})
				do
					assert(e.x >= 0 and e.y >= 0 and e.x + e.w <= size[1] and e.y + e.h <= size[2], e.text)
					words ..= (e.text or "") .. "\n"
					if e.action then
						actions[e.action.name] = e.action
					end
				end
				return actions, words
			end
			local actions, words = solve({})
			assert(actions.collect and actions.go and actions.tick and actions.tickAll.arg == false)
			assert(
				actions.insure
					and actions.insure.arg == nil
					and string.find(words, `{Sheet.number(all)} Marks`, 1, true)
			)
			-- Without its tick a thing isn't insured, and with none at all nothing is.
			actions = solve({ ar556_sentry = true })
			assert(#actions.insure.arg == #rows - 1 and not table.find(actions.insure.arg, "ar556_sentry"))
			assert(actions.tickAll.arg == true)
			local off = {}
			for _, row in rows do
				off[row.id] = true
			end
			assert(solve(off).insure == nil)
		end
	end,
}
