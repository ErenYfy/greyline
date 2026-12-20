--!strict
local AILoadouts = require("../src/shared/AILoadouts")
local Ammo = require("../src/shared/Ammo")
local Items = require("../src/shared/Items")
local LootTables = require("../src/shared/LootTables")
local Magazine = require("../src/shared/Magazine")
local Weapons = require("../src/shared/Weapons")
local T = require("./TestKit")

-- Deterministic rng in [0, 1) (linear congruential generator).
local function lcg(seed: number): () -> number
	local s = seed
	return function(): number
		s = (s * 1103515245 + 12345) % 2147483648
		return s / 2147483648
	end
end

local function scripted(values: { number }): () -> number
	local i = 0
	return function(): number
		i += 1
		return values[(i - 1) % #values + 1]
	end
end

local function checkWeapon(label: string, w: AILoadouts.WeaponSpec?, slot: string)
	if w == nil then
		return
	end
	local def = Items.getOrError(w.weapon)
	T.eq(def.category, "Weapon", `{label} {w.weapon} is a weapon`)
	T.eq(def.slot, slot, `{label} {w.weapon} slot`)
	T.truthy(Weapons.get(w.weapon) ~= nil, `{label} {w.weapon} has stats`)
	T.truthy(Magazine.compatible(w.weapon, w.mag), `{label} {w.mag} fits {w.weapon}`)
	local ammo = Ammo.get(w.ammo)
	T.truthy(ammo ~= nil, `{label} {w.ammo} has ballistics`)
	T.eq(Items.getOrError(w.ammo).caliber, Items.getOrError(w.mag).caliber, `{label} {w.ammo} caliber`)
	T.truthy(w.fill.min > 0 and w.fill.min <= w.fill.max and w.fill.max <= 1, `{label} fill range`)
end

return {
	{
		name = "every id exists and calibers match magazines",
		run = function()
			for key, specs in AILoadouts.all() do
				T.truthy(#specs > 0, `{key} has variants`)
				for _, spec in specs do
					checkWeapon(key, spec.primary, "primary")
					checkWeapon(key, spec.holster, "holster")
					T.truthy(spec.primary ~= nil or spec.holster ~= nil, `{key} is armed`)
					local slots: { [string]: string? } = {
						Helmet = spec.helmet,
						Armor = spec.armor,
						Rig = spec.rig,
						Backpack = spec.backpack,
					}
					for category, id in slots do
						if id ~= nil then
							T.eq(Items.getOrError(id).category, category, `{key} {id}`)
						end
					end
					for _, p in spec.pockets do
						local def = Items.getOrError(p.id)
						T.truthy(
							p.min >= 1 and p.min <= p.max and p.max <= def.maxStack,
							`{key} pocket {p.id}`
						)
					end
					if spec.extraLootTable ~= nil then
						T.truthy(
							LootTables.has(spec.extraLootTable),
							`{key} loot table {spec.extraLootTable}`
						)
					end
				end
			end
		end,
	},
	{
		name = "shotgun carriers bring loose shells for the tube",
		run = function()
			for key, specs in AILoadouts.all() do
				for _, spec in specs do
					local w = spec.primary
					if w ~= nil and w.weapon == "m12_harrow" then
						T.eq(w.spares, nil, `{key} tube has no spare magazines`)
						local shells = 0
						for _, p in spec.pockets do
							if Items.getOrError(p.id).caliber == "12ga" then
								shells += p.min
							end
						end
						T.truthy(shells > 0, `{key} carries shells`)
					end
				end
			end
		end,
	},
	{
		name = "the Foreman has the shotgun, heavy armor and boss loot",
		run = function()
			for _, spec in AILoadouts.variants("foreman") do
				local w = spec.primary
				T.truthy(w ~= nil and w.weapon == "m12_harrow", "Foreman carries the M12")
				-- Heavy body armor, or a heavy armored rig that fills the armor slot.
				local torso = spec.armor or spec.rig
				local armor = if torso ~= nil then Items.getOrError(torso).armor else nil
				T.truthy(armor ~= nil and armor.class >= 5, "heavy class")
				T.eq(spec.extraLootTable, "boss_loot")
			end
			T.eq(AILoadouts.defaultTier("foreman"), "boss")
			T.eq(AILoadouts.defaultTier("guard"), "veteran")
		end,
	},
	{
		name = "the M12 is a pump with a fixed tube and buckshot has pellets",
		run = function()
			local stats = Weapons.get("m12_harrow")
			T.truthy(stats ~= nil, "m12 stats")
			if stats ~= nil then
				T.truthy(stats.internalMag == true, "internal magazine")
				T.eq(stats.defaultMag, "mag_m12_tube")
				T.eq(stats.fireMode, "semi")
				T.truthy((stats.pelletSpread or 0) > 0, "pellet spread")
				T.truthy(Weapons.secondsPerShot(stats) >= (stats.pumpTime or 0), "pump limits rate")
			end
			T.eq(Items.getOrError("mag_m12_tube").capacity, 6)
			local buck = Ammo.get("ammo_12_buck")
			local slug = Ammo.get("ammo_12_slug")
			T.truthy(buck ~= nil and Ammo.pelletCount(buck) == 8, "8 pellets")
			T.truthy(slug ~= nil and Ammo.pelletCount(slug) == 1, "slug is one projectile")
			T.truthy(buck ~= nil and slug ~= nil and buck.penetration < slug.penetration, "buck has low pen")
		end,
	},
	{
		name = "pick is weighted and deterministic",
		run = function()
			-- rookie weights 5/3/1/2: low roll picks the pistol, high roll the rifle.
			local low = AILoadouts.pick("drifter", "rookie", scripted({ 0.1 }))
			T.truthy(low.primary == nil and low.holster ~= nil, "pistol variant")
			local high = AILoadouts.pick("drifter", "rookie", scripted({ 0.95 }))
			T.truthy(high.primary ~= nil and high.primary.weapon == "ar556_sentry", "rifle variant")
			local a = AILoadouts.pick("drifter", "veteran", lcg(7))
			local b = AILoadouts.pick("drifter", "veteran", lcg(7))
			T.eq(a, b, "same seed, same spec")
			T.falsy(pcall(AILoadouts.pick, "drifter", "legend", lcg(1)), "unknown tier errors")
		end,
	},
	{
		name = "round and pocket rolls stay in range",
		run = function()
			local rng = lcg(3)
			for _ = 1, 200 do
				local n = AILoadouts.rollRounds({ min = 0.3, max = 0.8 }, 30, rng)
				T.truthy(n >= 9 and n <= 24, `rounds {n}`)
				local p = AILoadouts.rollPocket({ id = "ammo_12_buck", min = 4, max = 10 }, rng)
				T.truthy(p >= 4 and p <= 10, `pocket {p}`)
			end
			T.eq(AILoadouts.rollRounds({ min = 0, max = 0 }, 6, rng), 1, "at least one round")
			T.eq(
				AILoadouts.rollPocket({ id = "bandage", min = 1, max = 1, chance = 0.5 }, scripted({ 0.9 })),
				0
			)
		end,
	},
	{
		name = "danger shifts drifter tiers toward veterans",
		run = function()
			local function veterans(danger: number): number
				local rng = lcg(11)
				local n = 0
				for _ = 1, 1000 do
					if AILoadouts.drifterTier(danger, rng) == "veteran" then
						n += 1
					end
				end
				return n
			end
			T.truthy(veterans(1) > veterans(0) * 2, "more veterans near the factory")
		end,
	},
}
