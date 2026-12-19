--!strict
local Grid = require("../src/shared/Grid")
local Types = require("../src/shared/Types")
local WeaponMods = require("../src/shared/WeaponMods")
local Weight = require("../src/shared/Weight")
local T = require("./TestKit")

local function item(uid: string, defId: string, stack: number?): Types.ItemInstance
	return { uid = uid, defId = defId, stack = stack or 1, foundInRaid = false }
end

local function near(actual: number, expected: number, label: string?)
	if math.abs(actual - expected) > 1e-6 then
		error(`{label or "value"}: expected {expected}, got {actual}`, 2)
	end
end

return {
	{
		name = "single item and stacks",
		run = function()
			near(Weight.ofItem(item("a", "bandage")), 0.05)
			near(Weight.ofItem(item("b", "ammo_556_fmj", 60)), 0.72, "stack")
			near(Weight.ofItem(item("c", "nope")), 0, "unknown def")
		end,
	},
	{
		name = "magazines count their rounds",
		run = function()
			local mag = item("m", "mag_ar_30")
			mag.rounds = {}
			for _ = 1, 30 do
				table.insert(mag.rounds :: { string }, "ammo_556_fmj")
			end
			near(Weight.ofItem(mag), 0.13 + 30 * 0.012, "full mag")
			local rifle = item("r", "ar556_sentry")
			rifle.mag = mag
			rifle.chambered = "ammo_556_ap"
			near(Weight.ofItem(rifle), 1.85 + 0.13 + 31 * 0.012, "loaded rifle (bare receiver)")
		end,
	},
	{
		name = "nested contents",
		run = function()
			local pack = item("p", "daypack")
			pack.contents = Grid.new(4, 5)
			Grid.autoPlace(pack.contents :: Types.GridState, item("x", "car_battery"))
			Grid.autoPlace(pack.contents :: Types.GridState, item("y", "ammo_9mm_fmj", 50))
			near(Weight.ofItem(pack), 0.9 + 12 + 0.4, "pack")
			near(Weight.ofItems({ pack, item("v", "vest_heavy") }), 0.9 + 12 + 0.4 + 10.8, "list")
		end,
	},
	{
		name = "speed factor thresholds",
		run = function()
			T.eq(Weight.speedFactor(0), 1)
			T.eq(Weight.speedFactor(25), 1)
			near(Weight.speedFactor(35), 0.875, "mid")
			near(Weight.speedFactor(45), 0.75, "sprint limit")
			near(Weight.speedFactor(60), 0.55, "crawl limit")
			T.eq(Weight.speedFactor(61), 0.25)
			local last = 2
			for kg = 0, 80, 0.5 do
				local f = Weight.speedFactor(kg)
				T.truthy(f <= last, `monotonic at {kg}`)
				last = f
			end
		end,
	},
	{
		name = "sprint and stamina drain",
		run = function()
			T.truthy(Weight.canSprint(45))
			T.falsy(Weight.canSprint(45.1))
			T.eq(Weight.staminaDrain(10), 1)
			near(Weight.staminaDrain(35), 1.5)
			T.eq(Weight.staminaDrain(100), 2)
		end,
	},
	{
		name = "installed mods count toward a weapon",
		run = function()
			-- The factory build weighs what the rifle always did; parts nest.
			local rifle = WeaponMods.build("ar556_sentry")
			near(Weight.ofItem(rifle), 3.2, "factory rifle")
			local scoped = WeaponMods.build("ar556_sentry", {
				optic = "optic_4x_tube",
				["optic/piggyback"] = "optic_dot_micro",
				["barrel/muzzle"] = "supp_556",
			})
			near(Weight.ofItem(scoped), 3.2 + 0.5 + 0.05 + 0.45, "modded rifle")
			near(Weight.ofItem(scoped), WeaponMods.aggregate(scoped).weight, "same as handling weight")
			-- A loose part carries what is mounted on it.
			local hg = item("h", "hg_sentry_std")
			hg.mods = { rail_bottom = item("g", "grip_vert_post") }
			near(Weight.ofItem(hg), 0.3 + 0.1, "handguard with grip")
		end,
	},
}
