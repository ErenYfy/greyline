--!strict
local harness = require("./harness")
local street = require("./street")
local Inventory = harness.shared("Inventory")
local InventoryLayout = harness.shared("Menu/InventoryLayout")
local Items = harness.shared("Items")
local LootRoll = harness.shared("Inventory/LootRoll")
local Roots = harness.shared("Inventory/Roots")
local Sizes = harness.shared("View/Sizes")
local sizes = require("./sizes")

local made = 0
local function uid(): string
	made += 1
	return `l{made}`
end

local dice = street.dice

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
				possible = possible or (def.price > 0 and place.sorts[LootRoll.heap(def)] ~= nil)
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
	["every container has its inside, its places and a name"] = function()
		for name, kind in street.kinds do
			local root = Roots[kind.root]
			assert(root, `no inside for {name}`)
			assert(#root.grids == #kind.loot, `{name} has {#root.grids} spaces and {#kind.loot} places`)
			for _, place in kind.loot do
				assert(LootRoll.places[place], `{name}: no place {place}`)
			end
			assert(InventoryLayout.title({ id = kind.root, uid = "" }) ~= "Stash", `{name} has no name`)
		end
		for kind, place in LootRoll.places do
			for id in place.also or {} do
				assert(Items.get(id), `{kind}: no item {id}`)
			end
		end
	end,
	["on a small spot lies only what fits there, and each raid something else"] = function()
		local random, seen, kinds = dice(21), {}, 0
		local space = harness.Vector3.new(1.05, 0.85, 1)
		for _, kind in { "table", "bed", "floor", "counter", "post", "kitchen", "tools", "medical", "weapon" } do
			local nothing = 0
			for _ = 1, 200 do
				local item = LootRoll.at(kind, uid, random, space)
				if item then
					local size = Sizes[item.id]
					assert(size[1] <= 1.05 and size[2] <= 0.85 and size[3] <= 1, item.id)
					kinds += if seen[item.id] then 0 else 1
					seen[item.id] = true
				else
					nothing += 1
				end
			end
			assert(nothing > 20 and nothing < 150, `{kind}: {nothing} of 200 times nothing`)
		end
		assert(kinds > 80, `only {kinds} different things`)
	end,
	["the sizes of the models are the ones written down"] = function()
		local count = 0
		for i, def in Items.list do
			if i % 5 == 0 then
				local real, known = sizes.of(def), Sizes[def.id]
				assert((real == nil) == (known == nil), `{def.id}: run tools/sizes`)
				for side, value in real or {} do
					count += 1
					assert(math.abs(value - (known :: any)[side]) < 0.011, `{def.id}: run tools/sizes`)
				end
			end
		end
		assert(count > 500)
	end,
	["the longest guns and the biggest bags have places of their own"] = function()
		local random = dice(8)
		local spaces = { longgun = { 7.2, 1.25, 2.6 }, pack = { 3.2, 2.15, 2.6 } }
		for kind, space in spaces do
			local there: { [string]: boolean } = {}
			for _ = 1, 4000 do
				local item = LootRoll.at(kind, uid, random, harness.Vector3.new(table.unpack(space)))
				if item then
					there[item.id] = true
				end
			end
			for _, def in Items.list do
				local big = def.size.w * def.size.h >= LootRoll.places[kind].least
				local own = LootRoll.heap(def) == (if kind == "pack" then "bag" else "gun")
				if there[def.id] then
					assert(big and own, `{def.id} lies in a place for the biggest`)
				elseif big and own and Sizes[def.id] and def.price > 0 and not def.trophy then
					error(`{def.id} turns up nowhere`)
				end
			end
		end
	end,
	["what is looked for in a space fits into it"] = function()
		local random = street.dice(11)
		for name, kind in street.kinds do
			local there = 0
			for _ = 1, 600 do
				there += #street.things(street.fill(name, random))
			end
			local lost = 1 - there / 600 / street.tries(name)
			assert(lost < 0.12, `{name}: {math.floor(lost * 100)} of 100 things don't get in`)
			for grid, place in kind.loot do
				local room = Roots[kind.root].grids[grid]
				for id in LootRoll.chances(LootRoll.places[place], room) do
					local size = Items.get(id).size
					local across, along = math.max(size.w, size.h), math.min(size.w, size.h)
					assert(
						across <= math.max(room.w, room.h) and along <= math.min(room.w, room.h),
						`{id} in a {name}`
					)
				end
			end
		end
	end,
	["what opens nothing here and what only quests need turns up nowhere"] = function()
		local Here, Features = harness.shared("Map/Here"), harness.shared("Features")
		local function found(): { [string]: boolean }
			local all = {}
			for _, place in LootRoll.places do
				for id in LootRoll.chances(place) do
					all[id] = true
				end
			end
			return all
		end
		local function map(parts: string?)
			Here.set(function(name)
				return if name == "Places" then parts else nil
			end)
		end
		map("station_street,miners_flats,station")
		local before = Features.quests
		Features.quests = false
		local town = found()
		Features.quests = true
		local story = found()
		Features.quests = before
		map(nil)
		local old = found()
		assert(town.key_n9_workroom and town.key_flat_1_right and town.key_freight_gate)
		assert(not town.key_factory_lab and not town.key_garage_locker, "a key to a door of the old map")
		assert(old.key_factory_lab and not old.key_n9_workroom)
		assert(not town.signal_beacon and story.signal_beacon, "only for quests")
		assert(town.trail_camera and town.field_camera, "the hideout needs these too")
	end,
	["a storage case is a great find, and workshops have what the hideout asks for"] = function()
		local many = street.expected(street.station)
		local cases = 0
		for id, count in many do
			cases += if Items.get(id).keeps then count else 0
		end
		assert(cases > 0.02 and cases < 0.25, `{cases} cases in a street`)
		local tools = LootRoll.chances(LootRoll.places.tools)
		for _, id in { "car_battery", "electric_motor", "relay_board", "copper_wire" } do
			assert(tools[id] > 0.02, `{id}: {tools[id]} of what lies in a workshop`)
		end
	end,
	["keys are in jackets, but seldom, and mostly the cheap ones"] = function()
		local many = street.expected({ jacket = 1 })
		local all, cheap, dear = 0, 0, 0
		for _, def in Items.list do
			if def.key and harness.shared("Items/There").is(def) then
				local here = many[def.id]
				assert(here, `{def.id} is never in a jacket`)
				all += here
				cheap = math.max(cheap, if def.price <= 20000 then here else 0)
				dear = math.max(dear, if def.price >= 60000 then here else 0)
			end
		end
		assert(all > 0.03 and all < 0.15, `{all} keys in a jacket`)
		assert(cheap > dear * 5 and dear > 0, `{cheap} against {dear}`)
	end,
	["nothing lies where nobody would leave it"] = function()
		for kind, heaps in
			{
				kitchen = { "key", "grenade", "case", "device", "gun" },
				pantry = { "key", "grenade", "tool", "gun" },
				clothes = { "tool", "blade", "food" },
				medbox = { "tool", "key", "food", "ammo" },
				toolbox = { "key", "food", "clothes", "gun" },
				till = { "gun", "tool", "armor" },
				jacket = { "gun", "armor", "bag", "magazine" },
			} :: { [string]: { string } }
		do
			local place = LootRoll.places[kind]
			for id in LootRoll.chances(place) do
				local heap = LootRoll.heap(Items.get(id))
				local named = (place.also or {})[id] ~= nil
				assert(named or table.find(heaps, heap) == nil, `{id} in {kind}`)
			end
		end
	end,
	["no container is pointless, and none is the only one worth going to"] = function()
		local random = street.dice(21)
		local total, most, best = 0, 0, ""
		for name, count in street.station do
			local worth, empty = 0, 0
			for _ = 1, 500 do
				local things = street.things(street.fill(name, random))
				empty += if #things == 0 then 1 else 0
				for _, item in things do
					worth += street.worth(item) / 500
				end
			end
			local limit = if name == "bin" then 0.65 else 0.42
			assert(empty / 500 < limit, `{name}: {empty} of 500 are empty`)
			assert(worth > 1000, `{name}: worth {worth}`)
			total += worth * count
			if worth > most then
				most, best = worth, name
			end
		end
		assert(most < total * 0.2, `{best} is {most} of {total}`)
	end,
	["a raid through a street is worth it, and sometimes makes the evening"] = function()
		local random = street.dice(31)
		local kit = street.price(street.gear.cheap)
		local worth, best = {}, {}
		for _ = 1, 500 do
			local one = street.raid(street.station, random, 1, 3600, 12)[1]
			table.insert(worth, one.worth)
			table.insert(best, one.best)
		end
		local half = street.at(worth, 0.5)
		assert(half > kit * 0.4 and half < kit * 0.85, `a careful raid brings {half / kit} of cheap gear`)
		local great = 0
		for _, value in best do
			great += if value > half then 1 / #best else 0
		end
		assert(great > 0.01 and great < 0.2, `{great} of all raids have a great find`)
		local whole = {}
		for _ = 1, 100 do
			table.insert(whole, street.raid(street.station, random, 1, 3600)[1].worth)
		end
		local all = street.at(whole, 0.5)
		assert(all > kit and all < kit * 3, `the whole street brings {all / kit} of cheap gear`)
	end,
	["what is hidden in a raid is nobody's own stash"] = function()
		assert(Inventory.home({ id = "@stash_2", uid = "" }) and Inventory.home({ id = "@stash", uid = "" }))
		assert(not Inventory.home({ id = "@stash_ground", uid = "" }))
	end,
}
