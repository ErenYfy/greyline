--!strict
-- What the dead have on them: who they were shows in their pockets.
local arena = require("./arena")
local harness = require("./harness")
local Inventory = harness.shared("Inventory")
local Items = harness.shared("Items")
local Kinds = harness.shared("Ai/Kinds")
local Kit = harness.shared("Ai/Kit")

local made = 0
local function uid(): string
	made += 1
	return `p{made}`
end

local BODIES = 400

-- Everything loose on many of one kind, but magazines and grenades.
local function search(id: string, visit: (item: any, def: any, person: any) -> ()): { any }
	local people = {}
	local random = arena.random(11)
	for i = 1, BODIES do
		local person = Kit.make(Kinds.get(id), i / BODIES, random, uid)
		table.insert(people, person)
		local parts = person.parts or {}
		for _, holder in { person, parts.rig or false, parts.backpack or false } :: { any } do
			for _, grid in if holder then holder.grids or {} else {} do
				for _, placed in grid do
					local def = Items.get(placed.item.id)
					if not def.magazine and not def.grenade then
						visit(placed.item, def, person)
					end
				end
			end
		end
	end
	return people
end

local function share(id: string, is: (def: any) -> boolean): number
	local count, all = 0, 0
	search(id, function(_, def)
		if def.id == Kit.BANDAGE then
			return -- everybody has those
		end
		all += 1
		count += if is(def) then 1 else 0
	end)
	return count / all
end

return {
	["a drifter has food, bandages, rounds and small change, seldom a key"] = function()
		local kinds, keys, most = {}, 0, 0
		local all = 0
		search("drifter", function(item, def)
			all += 1
			kinds[def.id] = true
			keys += if def.key then 1 else 0
			if def.money then
				most = math.max(most, item.count * def.price)
			end
			assert(not def.keeps and not def.trophy, def.id)
		end)
		assert(all > BODIES and all < BODIES * 4, `{all} things on {BODIES}`)
		assert(keys > 0 and keys < BODIES * 0.08, `{keys} keys on {BODIES}`)
		assert(most > 200 and most <= 2500, `{most} Marks in one pocket`)
		assert(share("drifter", function(def)
			return def.food ~= nil
		end) > 0.2)
		assert(share("drifter", function(def)
			return def.part ~= nil
		end) < 0.06, "pockets full of gun parts")
		-- Nobody lists them: whatever small food there is turns up on somebody.
		for _, def in Items.list do
			if def.food and def.size.w * def.size.h == 1 then
				assert(kinds[def.id], `nobody ever has {def.id}`)
			end
		end
	end,
	["soldiers and guards have medicine and rounds for their own gun"] = function()
		local function useful(def: any): boolean
			return def.medical ~= nil or def.ammo ~= nil
		end
		local drifter = share("drifter", useful)
		for _, id in { "cordon", "guard", "signalman", "deckhand" } do
			assert(share(id, useful) > drifter + 0.1, `{id}: {share(id, useful)}, a drifter {drifter}`)
		end
		local caliber = Items.get("ammo_556_fmj").ammo.caliber
		local function good(id: string): number
			local sum, count = 0, 0
			search(id, function(_, def, person)
				local gun = person.parts.primary and Items.get(person.parts.primary.id)
				if def.ammo and gun and gun.id == "ar556_sentry" and def.ammo.caliber == caliber then
					sum, count = sum + def.price, count + 1
				end
			end)
			return if count > 0 then sum / count else 0
		end
		assert(good("guard") > 0 and good("cordon") >= good("guard"))
	end,
	["food and tools are on the back, and only somebody with a bag has much of it"] = function()
		local packed, loose = 0, 0
		search("drifter", function(item, def, person)
			local pack = person.parts.backpack
			if pack and (def.food or def.goods == "tool") then
				if Inventory.contains(pack, item.uid) then
					packed += 1
				else
					loose += 1
				end
			end
		end)
		assert(packed > 20 and loose < packed * 0.2, `{packed} packed, {loose} loose`)
	end,
	["gear was worn before, a boss looks after his"] = function()
		local function condition(id: string): (number, number)
			local least, most = 1, 0
			for _, person in search(id, function() end) do
				Inventory.walk(person, function(item)
					local def = Items.get(item.id)
					if def and def.armor then
						local left = item.durability / def.armor.durability
						least, most = math.min(least, left), math.max(most, left)
					end
					return false
				end)
			end
			return least, most
		end
		local least, most = condition("drifter")
		assert(least >= 0.55 and least < 0.65 and most > 0.95, `{least} to {most}`)
		least = condition("foreman")
		assert(least >= 0.8 and least < 0.9, `{least}`)
	end,
	["clothes from the mine come with the pockets of a miner"] = function()
		local function tools(): number
			return share("lookout", function(def)
				return def.goods == "tool" or def.id == "lamp_fuel"
			end)
		end
		local usual = tools()
		for _, id in Kinds.get("lookout").wears.rig do
			Kinds.dressed[id] = Kinds.dressed.rig_miner
		end
		local down = tools()
		for _, id in Kinds.get("lookout").wears.rig do
			Kinds.dressed[id] = nil
		end
		assert(down > usual + 0.15, `{down}, usually {usual}`)
	end,
	["what one is known for isn't there twice"] = function()
		for _, id in { "nils", "arvid", "undertaker" } do
			local count = {}
			search(id, function(_, def, person)
				if def.goods == "valuable" then
					count[person] = count[person] or {}
					assert(not count[person][def.id], `two {def.id} on {id}`)
					count[person][def.id] = true
				end
			end)
		end
	end,
}
