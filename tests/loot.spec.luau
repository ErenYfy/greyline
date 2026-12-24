--!strict
local harness = require("./harness")
local Inventory = harness.shared("Inventory")
local Items = harness.shared("Items")
local LootRoll = harness.shared("Inventory/LootRoll")

local made = 0
local function uid(): string
	made += 1
	return `l{made}`
end

local function dice(seed: number): () -> number
	return function()
		seed = (seed * 1103515245 + 12345) % 2147483648
		return math.floor(seed / 256) / 8388608
	end
end

return {
	["every place gives sound items, and nothing for free from nowhere"] = function()
		for kind, place in LootRoll.places do
			local random = dice(5)
			local some = 0
			for _ = 1, 300 do
				local item = LootRoll.at(kind, uid, random)
				if item then
					some += 1
					assert((place.rolls ~= nil) == (item.id == "@crate"), kind)
					Inventory.walk(item, function(inner: any)
						local def = Items.get(inner.id)
						if def then
							assert(inner.found, `{inner.id} isn't marked as found`)
							assert((inner.count or 1) <= def.stack and (inner.count or 1) >= 1)
							assert(#(inner.rounds or {}) <= (def.magazine or def.holds or { size = 0 }).size)
						end
						return false
					end)
					if item.id == "@crate" then
						local broken = Inventory.repair(item)
						assert(#broken == 0, `{kind}: broken container, {broken[1] and broken[1].id}`)
					end
				end
			end
			-- Only while the lists have something for it.
			local possible = false
			for _, def in Items.list do
				possible = possible or (def.price > 0 and place.sorts[LootRoll.sort(def)] ~= nil)
			end
			assert(some > 0 or not possible, `{kind} never has anything`)
		end
	end,
	["cheap things are common and dear things are rare"] = function()
		local random, count = dice(9), { cheap = 0, dear = 0 }
		local kinds = { cheap = 0, dear = 0 }
		for _, def in Items.list do
			if def.gun then
				kinds[if def.price < 25000 then "cheap" else "dear"] += 1
			end
		end
		for _ = 1, 4000 do
			local item = LootRoll.one(
				{ empty = 0, rarity = 1, sorts = { gun = 1, magazine = 1, ammo = 1 } },
				uid,
				random
			)
			count[item.id] = (count[item.id] or 0) + 1
			local def = Items.get(item.id)
			if def.gun then
				count[if def.price < 25000 then "cheap" else "dear"] += 1
			end
		end
		assert(count.ammo_556_fmj, "no common rounds")
		assert(count.cheap / kinds.cheap > 1.5 * count.dear / kinds.dear, "dear guns are too common")
	end,
	["a found gun has a magazine with ordinary rounds"] = function()
		local item = LootRoll.make(Items.get("ar556_sentry"), uid, dice(3))
		assert(item.parts.magazine.id == "mag_ar556_30")
		assert(item.parts.handguard.found and item.parts.stock, "and the parts it was made with")
	end,
	["the same seed gives the same loot"] = function()
		local function names(): string
			local random, list = dice(77), {}
			for _ = 1, 40 do
				local item = LootRoll.at("crate", uid, random)
				Inventory.walk(item, function(inner: any)
					table.insert(list, inner.id)
					return false
				end)
			end
			return table.concat(list, " ")
		end
		assert(names() == names())
	end,
}
