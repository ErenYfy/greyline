--!strict
-- Gear sets: Shared/Inventory/Outfits, Shared/Traders/OutfitShop and server/Outfits.
local harness = require("./harness")
local Deals = harness.shared("Traders/Deals")
local Gunsmith = harness.shared("Gunsmith")
local Inventory = harness.shared("Inventory")
local Items = harness.shared("Items")
local OutfitShop = harness.shared("Traders/OutfitShop")
local Outfits = harness.shared("Inventory/Outfits")
local Quests = harness.shared("Progress/Quests")
local Refill = harness.shared("Traders/Refill")
local Server = require("./server")
local Vector3 = harness.Vector3

local made = 0
local function uid(): string
	made += 1
	return `o{made}`
end

local function new(id: string, count: number?): any
	local item = Inventory.new(id, uid())
	item.count = count or item.count
	return item
end

local function magazine(rounds: number): any
	local mag = new("mag_ar556_30")
	mag.rounds = table.create(rounds, "ammo_556_fmj")
	return mag
end

local function put(person: any, item: any)
	local spot = assert(Inventory.quickSpot(person, item), `no place for {item.id}`)
	assert(Inventory.put(person, item, spot) == nil)
end

-- Somebody ready to go: a gun with a sight and a suppressor, rig, bag, medicine.
local function ready(): any
	local person = new("@person")
	local gun = new("ar556_sentry")
	Gunsmith.factory(gun, uid)
	for slot, id in { optic = "optic_holo_mini", muzzle = "supp_556" } do
		local _, problem = Gunsmith.swap(gun, gun.uid, slot, new(id))
		assert(problem == nil, problem)
	end
	gun.parts.magazine = magazine(30)
	for _, item in
		{
			gun,
			new("rig_grimwald_t56"),
			new("vest_soft"),
			new("daypack"),
			new("melee_k4"),
			magazine(30),
			magazine(30),
			new("ammo_556_fmj", 60),
			new("bandage"),
			new("medkit_pocket"),
		}
	do
		put(person, item)
	end
	return person
end

-- Every thing with how many of it there are, rounds too.
local function census(...: any): { [string]: number }
	local list: { [string]: number } = {}
	local seen = {}
	for _, root in { ... } do
		Inventory.walk(root, function(item: any)
			assert(seen[item.uid] == nil, "twice")
			seen[item.uid] = true
			list[item.id] = (list[item.id] or 0) + Inventory.count(item)
			for _, id in item.rounds or {} do
				list[id] = (list[id] or 0) + 1
			end
			return false
		end)
	end
	return list
end

local function alike(a: { [string]: number }, b: { [string]: number })
	for id, count in a do
		assert(b[id] == count, `{id}: {count} before, {b[id]} now`)
	end
	for id in b do
		assert(a[id], `{id} is new`)
	end
end

local function account(stash: any): any
	return { stash = stash, traders = {}, progress = Quests.new() }
end

return {
	["a spare magazine and a bandage come from the stash, or are bought"] = function()
		local person, stash = ready(), new("@stash")
		person.grids = new("@person").grids
		person.parts.rig = new(person.parts.rig.id)
		person.parts.backpack = nil
		local mine = account(stash)
		local fixes = Refill.fixes(person, mine, 0)
		assert(fixes.care > 0 and fixes.spare > 0, "nobody sells it")
		assert(Refill.fix(person, mine, 0, uid, "care") == "money")
		assert(Inventory.add(stash, new("marks", 50000)) == nil)
		local own, locked = new("bandage_elastic"), new("bandage")
		locked.locked = true
		assert(Inventory.add(stash, own) == nil and Inventory.add(stash, locked) == nil)
		local half, full = new("mag_ar556_30"), new("mag_ar556_30")
		half.rounds, full.rounds = table.create(4, "ammo_556_fmj"), table.create(30, "ammo_556_fmj")
		assert(Inventory.add(stash, half) == nil and Inventory.add(stash, full) == nil)
		local before = census(person, stash)
		fixes = Refill.fixes(person, mine, 0)
		assert(fixes.care == 0 and fixes.spare == 0)
		assert(
			Refill.fix(person, mine, 0, uid, "care") == nil
				and Refill.fix(person, mine, 0, uid, "spare") == nil
		)
		alike(before, census(person, stash))
		assert(Inventory.find(person, own.uid) and Inventory.find(person, full.uid))
		assert(next(Refill.fixes(person, mine, 0)) == nil, "something is still missing")
		-- Bought: a full one, for what was said.
		Inventory.remove(person, full.uid)
		Inventory.remove(stash, half.uid)
		local price = Refill.fixes(person, mine, 0).spare
		assert(price > 0 and Refill.fix(person, mine, 0, uid, "spare") == nil)
		assert(Deals.has(stash, "marks") == 50000 - price)
		assert(next(Refill.fixes(person, mine, 0)) == nil)
		-- A gun loaded round by round gets loose ones.
		local pump
		for _, def in Items.list do
			pump = pump or def.gun and def.holds and def.id
		end
		person.parts = { primary = new(pump) }
		person.grids = new("@person").grids
		local size, id = Items.get(pump).holds.size, nil
		for _, def in Items.list do
			id = id or def.ammo and def.ammo.caliber == Items.get(pump).holds.caliber and def.id
		end
		person.parts.primary.rounds = { id }
		local stack = new(id, size * 2 + 3)
		stash.grids[1] = {}
		assert(Inventory.add(stash, stack) == nil)
		before = census(person, stash)
		assert(Refill.fix(person, mine, 0, uid, "spare") == nil)
		alike(before, census(person, stash))
		assert(Deals.has(stash, id) == 3)
	end,
	["magazines are filled from the stash first, and the rest is bought"] = function()
		local person, stash = ready(), new("@stash")
		assert(Refill.plan(person, account(stash), 0).open == 0, "they are full")
		local mags = {}
		Inventory.walk(person, function(item: any)
			if item.id == "mag_ar556_30" then
				table.insert(mags, item)
			end
			return false
		end)
		mags[1].rounds = {}
		mags[2].rounds = table.create(10, "ammo_556_fmj")
		local other = new("mag_ar556_30")
		other.rounds = table.create(5, "ammo_556_fmj")
		assert(Inventory.add(stash, other) == nil)
		local locked, loose = new("ammo_556_fmj", 60), new("ammo_556_fmj", 12)
		locked.locked = true
		assert(Inventory.add(stash, locked) == nil and Inventory.add(stash, loose) == nil)
		local mine = account(stash)
		local before = census(person, stash)
		local plan = Refill.plan(person, mine, 0)
		assert(plan.open == 2 and plan.rounds == 50 and plan.lacks == 0 and plan.bought == 38)
		assert(plan.price > 0)
		alike(before, census(person, stash))
		assert(Refill.go(person, mine, 0, uid) == "money")
		alike(before, census(person, stash))
		local marks = new("marks", 9000)
		assert(Inventory.add(stash, marks) == nil)
		assert(Refill.go(person, mine, 0, uid) == nil)
		for _, mag in mags do
			assert(#mag.rounds == 30)
		end
		assert(#other.rounds == 5 and locked.count == 60, "what isn't on them, or is locked, was touched")
		assert(Deals.has(stash, "marks") == 9000 - plan.price and mine.traders.quartermaster.traded > 0)
		local after = census(person, stash)
		assert(after.ammo_556_fmj == before.ammo_556_fmj + 38)
		-- What nobody sells yet: the same kind from the stash, else it says so.
		mags[1].rounds = table.create(3, "ammo_556_ap")
		plan = Refill.plan(person, mine, 0)
		assert(plan.open == 1 and plan.rounds + plan.lacks == 27)
	end,
	["what filling costs doesn't depend on the order the slots are gone through"] = function()
		local guns = {}
		for slot, round in { primary = "ammo_556_fmj", secondary = "ammo_556_sp" } do
			local gun = new("ar556_sentry")
			Gunsmith.factory(gun, uid)
			gun.parts.magazine = magazine(0)
			gun.parts.magazine.rounds = table.create(5, round)
			guns[slot] = gun
		end
		local empty = magazine(0)
		local prices = {}
		for _, order in { { "primary", "secondary" }, { "secondary", "primary" } } do
			local person, stash = new("@person"), new("@stash")
			person.parts = {}
			person.parts.primary = Inventory.copy(guns[order[1]])
			person.parts.secondary = Inventory.copy(guns[order[2]])
			put(person, new("rig_grimwald_t56"))
			put(person, Inventory.copy(empty))
			assert(Inventory.add(stash, new("ammo_556_sp", 20)) == nil)
			table.insert(prices, Refill.plan(person, account(stash), 0).price)
		end
		assert(prices[1] > 0 and prices[1] == prices[2], `{prices[1]} and {prices[2]}`)
	end,
	["a set comes back from the stash just as it was"] = function()
		local person, stash = ready(), new("@stash")
		local set = assert(Outfits.of(person))
		assert(set.parts.melee == nil, "what is never lost is in it")
		assert(Outfits.worn(set, person))
		assert(Outfits.size(set) == 9, `{Outfits.size(set)} things`)
		-- All of it off, the parts too, and half the rounds out.
		local off = {}
		for slot, item in table.clone(person.parts) do
			if slot ~= "melee" then
				person.parts[slot] = nil
				table.insert(off, item)
				for _, grid in item.grids or {} do
					for _, placed in grid do
						table.insert(off, placed.item)
					end
					table.clear(grid)
				end
			end
		end
		for _, grid in person.grids do
			for _, placed in grid do
				table.insert(off, placed.item)
			end
			table.clear(grid)
		end
		for _, item in off do
			if item.id == "ar556_sentry" then
				local mag = item.parts.magazine
				item.parts.magazine = nil
				local sight = Gunsmith.swap(item, item.uid, "optic", nil)
				assert(Inventory.add(stash, mag) == nil and Inventory.add(stash, sight) == nil)
				local loose = new("ammo_556_fmj", 20)
				for _ = 1, 20 do
					table.remove(mag.rounds)
				end
				assert(Inventory.add(stash, loose) == nil)
			end
			assert(Inventory.add(stash, item) == nil)
		end
		-- Something else on, that has to go.
		put(person, new("vest_soft"))
		local before = census(person, stash)
		assert(not Outfits.worn(set, person))
		local result = Outfits.wear(person, stash, Outfits.make(set), uid)
		assert(result.problem == nil and #result.lacking == 0, result.problem or result.lacking[1])
		alike(before, census(person, stash))
		assert(Outfits.worn(set, person), "it isn't on")
		assert(person.parts.melee, "the blade is gone")
		assert(
			#Inventory.repair(Inventory.copy(person)) == 0 and #Inventory.repair(Inventory.copy(stash)) == 0
		)
	end,

	["what is missing is said and marked, and the rest goes on"] = function()
		local person, stash = ready(), new("@stash")
		local set = assert(Outfits.of(person))
		local gun = person.parts.primary
		person.parts.primary = nil
		person.parts.rig = nil
		local plain = new("ar556_sentry")
		Gunsmith.factory(plain, uid)
		assert(Inventory.add(stash, plain) == nil)
		local like = Outfits.make(set)
		local before = census(person, stash)
		local result = Outfits.wear(person, stash, like, uid)
		assert(result.problem == nil, result.problem)
		alike(before, census(person, stash))
		local lacks = {}
		for _, one in result.lacking do
			lacks[one.id] = one.count
		end
		assert(lacks.optic_holo_mini == 1 and lacks.supp_556 == 1 and lacks.rig_grimwald_t56 == 1)
		assert(result.marks[like.parts.rig.uid] == 1)
		assert(person.parts.primary == plain, "the plain gun isn't on")
		assert(plain.parts.optic == nil, "half a gun")
		assert(gun ~= plain)
	end,

	["free things and things from a raid keep what they are"] = function()
		local person, stash = new("@person"), new("@stash")
		put(person, new("ammo_556_fmj", 60))
		local set = assert(Outfits.of(person))
		person.grids[1][1].item.issued = true
		person.grids[1][1].item.count = 25
		local found = new("ammo_556_fmj", 60)
		found.found = true
		assert(Inventory.add(stash, found) == nil)
		Outfits.wear(person, stash, Outfits.make(set), uid)
		local on = person.grids[1][1].item
		assert(on.count == 60 and on.found and not on.issued)
		assert(stash.grids[1][1].item.issued and stash.grids[1][1].item.count == 25)
	end,

	["with a full stash nothing changes"] = function()
		local person, stash = ready(), new("@stash")
		local set = assert(Outfits.of(person))
		person.parts.backpack = nil
		put(person, new("pack_miner_sack"))
		while Inventory.add(stash, new("daypack")) == nil do
		end
		while Inventory.add(stash, new("bandage")) == nil do
		end
		Inventory.walk(stash, function(item: any)
			item.found = true
			return false
		end)
		local before = census(person, stash)
		local problem = OutfitShop.wear(person, account(stash), set, false, 1000, uid)
		assert(problem == nil or problem == "space")
		alike(before, census(person, stash))
	end,

	["whatever is saved and put on, nothing is lost and all of it still fits"] = function()
		math.randomseed(7)
		local function any(): any
			local def = Items.list[math.random(1, #Items.list)]
			local item = harness.shared("Traders").make(def.id, uid)
			if def.stack > 1 then
				item.count = math.random(1, def.stack)
			end
			local takes = def.magazine or def.holds
			if takes then
				local rounds = {}
				for _, round in Items.list do
					if round.ammo and round.ammo.caliber == takes.caliber and #rounds < 3 then
						for _ = 1, math.random(0, takes.size // 3) do
							table.insert(rounds, round.id)
						end
					end
				end
				item.rounds = rounds
			end
			item.issued = if math.random() < 0.1 then true else nil
			return item
		end
		for round = 1, 40 do
			local person, stash, other = new("@person"), new("@stash"), new("@person")
			for _ = 1, 150 do
				for _, root in { person, other } do
					local item = any()
					local spot = Inventory.quickSpot(root, item)
					if spot then
						Inventory.put(root, item, spot)
					end
				end
			end
			local set = assert(Outfits.of(person))
			-- Half of it goes into the stash, the rest is gone.
			local parts: { [string]: any } = person.parts
			for slot, item in table.clone(parts) do
				if math.random() < 0.7 and Inventory.add(stash, item) == nil then
					parts[slot] = nil
				end
			end
			for _ = 1, 15 do
				Inventory.add(stash, any())
			end
			for _, who in { person, other } do
				local before = census(who, stash)
				local plan = OutfitShop.plan(who, account(stash), set, 1000)
				local problem = OutfitShop.wear(who, account(stash), set, false, 1000, uid)
				if problem == nil and #plan.lacking == 0 then
					assert(Outfits.worn(set, who), `{round}: all was there, but it isn't on`)
				end
				alike(before, census(who, stash))
				for _, root in { who, stash } do
					local loose = Inventory.repair(Inventory.copy(root))
					assert(#loose == 0, `{round}: {loose[1] and loose[1].id} doesn't fit there`)
				end
				assert(problem == nil or problem == "space", `{round}: {problem}`)
			end
		end
	end,

	["missing things are bought for the price that was shown"] = function()
		local person, stash = ready(), new("@stash")
		local set = assert(Outfits.of(person))
		local bare = new("@person")
		assert(Inventory.add(stash, new("marks", 5000)) == nil)
		local mine = account(stash)
		local plan = OutfitShop.plan(bare, mine, set, 1000)
		assert(#plan.lacking > 5 and not plan.worn)
		assert(plan.price > 5000 and #plan.buys > 0, `{plan.price} Marks`)
		assert(OutfitShop.wear(bare, mine, set, true, 1000, uid) == "money")
		assert(next(bare.parts or {}) == nil and next(mine.traders) == nil)
		for _ = 1, 40 do
			assert(Inventory.add(stash, new("marks", 5000)) == nil)
		end
		local had = Deals.has(stash, "marks")
		assert(OutfitShop.wear(bare, mine, set, true, 1000, uid) == nil)
		assert(had - Deals.has(stash, "marks") == plan.price, "another price")
		assert(next(mine.traders), "the trader forgot it")
		local after = OutfitShop.plan(bare, mine, set, 1000)
		assert(#after.lacking == #plan.never, `{#after.lacking} still missing`)
		assert(after.worn == (#plan.never == 0))
		for _, one in plan.never do
			assert(Items.get(one.id) and #one.why > 3)
		end
	end,

	["a player saves what they wear, puts it on again and forgets it"] = function()
		local world = Server.new()
		for _, name in { "InventoryServer", "Saves", "Outfits" } do
			world.load(name).start()
		end
		local player = world.join(1, Vector3.new(0, 3, 0))
		world.load("InventoryServer").lobby(player)
		local data = world.load("Saves").data(player)
		local function ask(...: any): (any, any)
			world.pass(3)
			world.ask(player, "Outfits", ...)
			local sent = world.last(player, "Outfits")
			return sent[1], sent[2]
		end
		local grown = ready()
		data.person.parts, data.person.grids = grown.parts, grown.grids
		assert(#(ask("save")) == 1)
		local before = census(data.person, data.stash)
		local rig = Inventory.remove(data.person, data.person.parts.rig.uid)
		assert(Inventory.add(data.stash, rig) == nil)
		local _, why = ask("wear", 1)
		assert(why == nil and data.person.parts.rig.uid == rig.uid, why)
		alike(before, census(data.person, data.stash))
		-- Nonsense from a cheat does nothing.
		for _, bad in { { "wear", 1.5 }, { "wear", 99 }, { "over", {} }, { "forget", "x" }, { 5 } } do
			world.pass(3)
			world.ask(player, "Outfits", table.unpack(bad :: any))
		end
		alike(before, census(data.person, data.stash))
		for _ = 1, 12 do
			_, why = ask("save")
		end
		assert(#data.outfits == Outfits.MOST and why == "full")
		data.person.parts.rig = nil
		assert(ask("over", 2)[2].parts.rig == nil)
		assert(#(ask("forget", 1)) == Outfits.MOST - 1)
		-- Dead, and the same again with one click.
		world.load("Saves").enter(player)
		data.stash.grids[1] = {}
		data.person.parts, data.person.grids = {}, new("@person").grids
		assert(Inventory.add(data.stash, new("marks", 1000)) == nil)
		_, why = ask("again")
		assert(why == "money" and not Outfits.armed(data.person))
		for _ = 1, 9 do
			assert(Inventory.add(data.stash, new("marks", 50000)) == nil)
		end
		data.progress.level = 40
		_, why = ask("again")
		assert(why == nil and Outfits.armed(data.person), why)
		-- Going in with bare hands isn't worth remembering.
		local went = data.went
		data.person.parts = {}
		world.load("Saves").enter(player)
		assert(data.went == went)
	end,
}
