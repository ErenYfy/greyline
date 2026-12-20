--!strict
-- Where gear comes from: loot tables, AI loadouts (dropped on death) and
-- traders. Every id they name must exist, every helmet, armor and rig must be
-- obtainable somewhere, and nothing may break the armor/rig slot rule.
local AILoadouts = require("../src/shared/AILoadouts")
local ArmorSlots = require("../src/shared/ArmorSlots")
local GearParts = require("../src/shared/GearParts")
local Items = require("../src/shared/Items")
local LootTables = require("../src/shared/LootTables")
local TraderStock = require("../src/shared/TraderStock")
local T = require("./TestKit")

local GEAR = {
	Helmet = true,
	Armor = true,
	Rig = true,
	Backpack = true,
	Headset = true,
	FaceCover = true,
	Eyewear = true,
	Armband = true,
	Melee = true,
	GearPart = true,
}

-- Every item id an AI spec names (gear, weapons, mags, ammo, mods, pockets).
local function specIds(spec: AILoadouts.Spec): { string }
	local ids: { string } = {}
	for _, id in { spec.helmet, spec.armor, spec.rig, spec.backpack } do
		if id ~= nil then
			table.insert(ids, id)
		end
	end
	for _, w in { spec.primary, spec.holster } do
		if w ~= nil then
			table.insert(ids, w.weapon)
			table.insert(ids, w.mag)
			table.insert(ids, w.ammo)
			for _, part in w.mods or {} do
				table.insert(ids, part)
			end
		end
	end
	for _, p in spec.pockets do
		table.insert(ids, p.id)
	end
	return ids
end

local function aiIds(): { string }
	local ids: { string } = {}
	for _, specs in AILoadouts.all() do
		for _, spec in specs do
			for _, id in specIds(spec) do
				table.insert(ids, id)
			end
		end
	end
	return ids
end

local function classOf(id: string): number
	local armor = Items.getOrError(id).armor
	return if armor ~= nil then armor.class else 0
end

-- Ids that one loot table hands out, found by rolling it 4000 times with a
-- deterministic generator (enough for every entry of the tables used here).
local function lootIdsIn(name: string): { [string]: boolean }
	local s = 3
	local rng = {
		NextInteger = function(_self: any, min: number, max: number): number
			s = (s * 1103515245 + 12345) % 2147483648
			return min + math.floor(s / 2147483648 * (max - min + 1))
		end,
	}
	local seen: { [string]: boolean } = {}
	for _ = 1, 4000 do
		for _, r in LootTables.roll(name, rng) do
			seen[r.id] = true
		end
	end
	return seen
end

return {
	{
		name = "every id named by loot tables, AI loadouts and traders exists",
		run = function()
			for _, id in LootTables.allItemIds() do
				T.truthy(Items.get(id) ~= nil, `loot {id}`)
			end
			for _, id in aiIds() do
				T.truthy(Items.get(id) ~= nil, `AI {id}`)
			end
			for _, id in TraderStock.allItemIds() do
				T.truthy(Items.get(id) ~= nil, `trader {id}`)
			end
		end,
	},
	{
		name = "every helmet, armor, rig, backpack and worn-kit item can be obtained",
		run = function()
			local sources: { [string]: { string } } = {}
			local function mark(id: string, from: string)
				local list = sources[id] or {}
				table.insert(list, from)
				sources[id] = list
			end
			for _, id in LootTables.allItemIds() do
				mark(id, "loot")
			end
			for _, id in aiIds() do
				mark(id, "ai")
			end
			for _, id in TraderStock.allItemIds() do
				mark(id, "trader")
			end
			local gear = 0
			for _, def in Items.all() do
				if GEAR[def.category] then
					gear += 1
					-- Retired parts (cut as items) have no source; everything else does.
					if GearParts.RETIRED[def.id] then
						T.falsy(sources[def.id] ~= nil, `{def.id} is retired but still has a source`)
					else
						T.truthy(sources[def.id] ~= nil, `{def.id} has no source`)
					end
				end
			end
			T.truthy(gear >= 50, `gear count {gear}`)
			-- Every armored rig shows up in raids, not only at a trader.
			for _, def in Items.all() do
				if ArmorSlots.isArmoredRig(def) then
					local raid = false
					for _, from in sources[def.id] or {} do
						raid = raid or from ~= "trader"
					end
					T.truthy(raid, `{def.id} found in raids`)
				end
			end
		end,
	},
	{
		name = "AI loadouts never wear body armor under an armored rig",
		run = function()
			for key, specs in AILoadouts.all() do
				for i, spec in specs do
					if spec.rig ~= nil then
						local rig = Items.getOrError(spec.rig)
						T.eq(rig.category, "Rig", `{key}#{i} rig`)
						if ArmorSlots.isArmoredRig(rig) then
							T.eq(spec.armor, nil, `{key}#{i} armor with {spec.rig}`)
						end
					end
					if spec.armor ~= nil then
						local def = Items.getOrError(spec.armor)
						local ok = ArmorSlots.canEquip("armor", def, {})
						T.truthy(ok, `{key}#{i} armor equips`)
					end
				end
			end
		end,
	},
	{
		name = "drifters wear cheap gear; the Foreman and his crew wear the best",
		run = function()
			local function torso(spec: AILoadouts.Spec): number
				local c = if spec.armor ~= nil then classOf(spec.armor) else 0
				if spec.rig ~= nil then
					c = math.max(c, classOf(spec.rig))
				end
				return c
			end
			for _, spec in AILoadouts.variants("drifter", "rookie") do
				T.truthy(torso(spec) <= 2, "rookie torso class")
				T.truthy(spec.helmet == nil or classOf(spec.helmet) <= 2, "rookie helmet class")
			end
			for _, spec in AILoadouts.variants("drifter", "regular") do
				T.truthy(torso(spec) <= 3, "regular torso class")
			end
			for _, tier in AILoadouts.DRIFTER_TIERS do
				for _, spec in AILoadouts.variants("drifter", tier) do
					T.truthy(torso(spec) <= 4, `{tier} torso at most class 4`)
				end
			end
			for _, spec in AILoadouts.variants("foreman") do
				T.truthy(torso(spec) >= 5, "Foreman torso class")
				T.truthy(spec.helmet ~= nil and classOf(spec.helmet) >= 5, "Foreman helmet class")
			end
			for _, spec in AILoadouts.variants("guard") do
				T.truthy(torso(spec) >= 4, "guard torso class")
			end
		end,
	},
	{
		name = "class 5-6 gear drops only from the boss stash",
		run = function()
			for _, name in { "loose", "crate", "lab", "drifter_pockets", "drifter_pack" } do
				for id in lootIdsIn(name) do
					T.truthy(classOf(id) <= 4, `{id} (class {classOf(id)}) in {name}`)
				end
			end
			for id in lootIdsIn("loose") do
				T.truthy(classOf(id) <= 1, `{id} in loose`)
			end
			local boss = lootIdsIn("boss_loot")
			T.truthy(
				boss.carrier_hold6 and boss.helmet_anvil and boss.armor_citadel,
				"boss stash has class 6"
			)
		end,
	},
	{
		name = "trader stock: levels, prices, class 6 never sold",
		run = function()
			for _, id in TraderStock.IDS do
				local t = TraderStock.get(id)
				T.eq(t.id, id)
				T.truthy(t.markup >= 1, `{id} markup`)
				local seen: { [string]: boolean } = {}
				for _, o in t.offers do
					T.falsy(seen[o.id], `{id} sells {o.id} twice`)
					seen[o.id] = true
					T.truthy(o.level >= 1 and o.level <= TraderStock.MAX_LEVEL, `{o.id} level`)
					T.truthy(o.stock == nil or o.stock >= 1, `{o.id} stock`)
					T.truthy(TraderStock.price(id, o) >= Items.getOrError(o.id).basePrice, `{o.id} price`)
					local class = classOf(o.id)
					T.truthy(class <= 5, `{o.id} class 6 is not sold`)
					if class >= 5 then
						T.eq(o.level, 4, `{o.id} needs level 4`)
					end
				end
				local last = 0
				for level = 1, TraderStock.MAX_LEVEL do
					local n = #TraderStock.offersAt(id, level)
					T.truthy(n >= last, `{id} level {level} keeps lower stock`)
					last = n
				end
			end
			local qm = TraderStock.offersAt("quartermaster", 1)
			T.truthy(#qm > 0, "Quartermaster sells at level 1")
			for _, o in qm do
				T.truthy(classOf(o.id) <= 2, `{o.id} at level 1`)
			end
		end,
	},
}
