--!strict
local AILoadouts = require("../src/shared/AILoadouts")
local Items = require("../src/shared/Items")
local Types = require("../src/shared/Types")
local WeaponMods = require("../src/shared/WeaponMods")
local Weapons = require("../src/shared/Weapons")
local T = require("./TestKit")

local function near(actual: number, expected: number, label: string?)
	if math.abs(actual - expected) > 1e-6 then
		error(`{label or "value"}: expected {expected}, got {actual}`, 2)
	end
end

local function item(uid: string, defId: string): Types.ItemInstance
	return { uid = uid, defId = defId, stack = 1, foundInRaid = false }
end

local function mod(id: string): Types.ModDef
	local def = WeaponMods.get(id)
	assert(def ~= nil, id)
	return def
end

return {
	{
		name = "every mod has an item and fits only real weapons with that slot",
		run = function()
			local mods = WeaponMods.all()
			T.truthy(#mods >= 16, `mod count {#mods}`)
			for _, def in mods do
				local itemDef = Items.getOrError(def.id)
				T.eq(itemDef.category, "Mod", `{def.id} category`)
				T.eq(itemDef.modSlot, def.slot, `{def.id} slot`)
				T.truthy(#def.fits >= 1, `{def.id} fits something`)
				for _, weaponId in def.fits do
					local stats = Weapons.get(weaponId)
					T.truthy(stats ~= nil, `{def.id} fits real weapon {weaponId}`)
					if stats ~= nil then
						T.truthy(Weapons.hasSlot(stats, def.slot), `{weaponId} has a {def.slot} slot`)
					end
				end
				if def.slot == "optic" then
					T.truthy(
						def.magnification ~= nil and def.adsFov ~= nil and def.reticle ~= nil,
						`{def.id} optic`
					)
				end
			end
			for _, def in Items.all() do
				if def.category == "Mod" then
					T.truthy(WeaponMods.get(def.id) ~= nil, `item {def.id} has mod stats`)
				end
			end
			-- The 8x scope only goes on the DMR and the sniper.
			local long = mod("optic_8x_long")
			T.eq(#long.fits, 2)
			T.truthy(WeaponMods.fits("b338_ridge", "optic_8x_long"), "8x on sniper")
			T.falsy(WeaponMods.fits("ar556_sentry", "optic_8x_long"), "no 8x on rifle")
		end,
	},
	{
		name = "canAttach checks fit, slot and occupancy",
		run = function()
			T.truthy((WeaponMods.canAttach("ar556_sentry", "supp_556", {})), "fits")
			local ok, reason = WeaponMods.canAttach("ar556_sentry", "supp_556", { muzzle = "comp_556" })
			T.falsy(ok, "slot taken")
			T.truthy(reason ~= nil, "reason given")
			T.falsy((WeaponMods.canAttach("p9_warden", "supp_556", {})), "wrong weapon")
			T.falsy((WeaponMods.canAttach("p9_warden", "grip_vert_post", {})), "no grip slot")
			T.falsy((WeaponMods.canAttach("ar556_sentry", "nope", {})), "unknown mod")
			T.falsy((WeaponMods.canAttach("bandage", "tac_light", {})), "not a weapon")
			T.truthy(
				(WeaponMods.canAttach("ar556_sentry", "tac_light", { muzzle = "supp_556" })),
				"other slot free"
			)
		end,
	},
	{
		name = "aggregate with no mods is the base weapon",
		run = function()
			for _, stats in Weapons.all() do
				local h = WeaponMods.aggregate(stats.itemId, {})
				near(h.recoilVertical, stats.recoil, `{stats.itemId} recoil`)
				near(h.recoilHorizontal, stats.recoilHorizontal)
				near(h.ergonomics, stats.ergonomics)
				near(h.adsTime, stats.adsTime * (1 - (stats.ergonomics - 50) / 200), `{stats.itemId} ads`)
				near(h.weight, Items.getOrError(stats.itemId).weight, "weight")
				T.eq(h.adsFov, stats.adsFov)
				T.eq(h.loudness, 1)
				T.eq(h.velocity, 1)
				T.eq(h.magnification, 1)
				T.eq(h.reticle, nil)
				T.falsy(h.suppressed or h.light or h.laser, "no extras")
			end
		end,
	},
	{
		name = "mods change handling",
		run = function()
			local base = WeaponMods.aggregate("ar556_sentry", {})
			local kit = { "supp_556", "grip_vert_post", "stock_heavy_brace", "optic_4x_tube", "tac_laser" }
			local h = WeaponMods.aggregate("ar556_sentry", kit)
			near(h.recoilVertical, base.recoilVertical * (1 - 0.08 - 0.07 - 0.18), "recoil sums")
			T.truthy(h.recoilHorizontal < base.recoilHorizontal, "horizontal too")
			T.truthy(h.suppressed and h.loudness < 0.5, "suppressed")
			T.truthy(h.laser and not h.light, "laser")
			T.eq(h.adsFov, 20, "optic FOV")
			T.eq(h.magnification, 4)
			T.eq(h.reticle, "mil")
			near(h.ergonomics, 55 - 6 + 3 - 6 - 5 - 1, "ergonomics")
			T.truthy(h.adsTime > base.adsTime, "scope and heavy stock slow ADS")
			local expected = Items.getOrError("ar556_sentry").weight
			for _, id in kit do
				expected += Items.getOrError(id).weight
			end
			near(h.weight, expected, "weight with mods")
			-- Light stock and angled grip speed ADS.
			local quick = WeaponMods.aggregate("ar556_sentry", { "stock_light_wire", "grip_angle_fin" })
			T.truthy(quick.adsTime < base.adsTime and quick.ergonomics > base.ergonomics, "quick handling")
			-- Mods that don't fit are ignored.
			local bad = WeaponMods.aggregate("p9_warden", { "supp_556", "nope" })
			near(bad.weight, Items.getOrError("p9_warden").weight, "ignored")
			T.falsy(pcall(WeaponMods.aggregate, "bandage", {}), "unknown weapon errors")
		end,
	},
	{
		name = "modIdsOf lists installed mods",
		run = function()
			local rifle = item("r", "ar556_sentry")
			T.eq(#WeaponMods.modIdsOf(rifle), 0)
			rifle.mods = { optic = item("o", "optic_rd_pip"), muzzle = item("m", "comp_556") }
			local ids = WeaponMods.modIdsOf(rifle)
			T.eq(#ids, 2)
			T.eq(ids[1], "comp_556")
			T.eq(ids[2], "optic_rd_pip")
		end,
	},
	{
		name = "AI weapon mods attach cleanly",
		run = function()
			local function check(key: string, w: AILoadouts.WeaponSpec?)
				local mods = if w ~= nil then w.mods else nil
				if w == nil or mods == nil then
					return
				end
				local current: { [string]: string } = {}
				for _, modId in mods do
					local ok, reason = WeaponMods.canAttach(w.weapon, modId, current)
					T.truthy(ok, `{key} {w.weapon} + {modId}: {reason}`)
					current[mod(modId).slot] = modId
				end
			end
			for key, specs in AILoadouts.all() do
				for _, spec in specs do
					check(key, spec.primary)
					check(key, spec.holster)
				end
			end
		end,
	},
}
