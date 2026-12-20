--!strict
local Items = require("../src/shared/Items")
local WeaponAnim = require("../src/shared/WeaponAnim")
local WeaponHold = require("../src/shared/WeaponHold")
local Weapons = require("../src/shared/Weapons")
local T = require("./TestKit")

local function near(actual: number, expected: number, tolerance: number, label: string?)
	if math.abs(actual - expected) > tolerance then
		error(`{label or "value"}: expected {expected}, got {actual}`, 2)
	end
end

local function finite(n: number): boolean
	return n == n and n > -math.huge and n < math.huge
end

local BATCH_2 = {
	"p9c_ember",
	"k45p_thorn",
	"r357_lantern",
	"kp18_kestrel",
	"hn57_wisp",
	"t9_hornet",
	"pp9_sable",
	"pdw57_gale",
	"vk74_stray",
	"vk47_bastion",
	"dg556_falke",
	"dw308_talon",
	"vs9_hush",
	"vs12_brute",
	"b20_coach",
	"vd54_steppe",
	"vm91_ploughman",
	"hn308_vantage",
	"lmg556_anvil",
	"vp54_thresher",
}

local HANDGUNS = { "p9c_ember", "k45p_thorn", "r357_lantern", "kp18_kestrel", "hn57_wisp" }

return {
	{
		name = "every weapon resolves a sane hold",
		run = function()
			for _, s in Weapons.all() do
				local id = s.itemId
				local h = WeaponHold.resolve(id)
				T.eq(h.itemId, id, `{id} itemId`)
				T.truthy(table.find(WeaponHold.TUNED_IDS, h.from) ~= nil, `{id} comes from a tuned gun`)
				local p = h.hip
				for _, n in { p.x, p.y, p.z, p.pitch, p.yaw, p.roll, h.eye } do
					T.truthy(finite(n), `{id} numbers are finite`)
				end
				-- Right of centre, below the eye, in front of it.
				T.truthy(p.x >= 0 and p.x <= 0.35, `{id} hip x {p.x}`)
				T.truthy(p.y <= -0.3 and p.y >= -0.7, `{id} hip y {p.y}`)
				T.truthy(p.z <= -0.6 and p.z >= -2.2, `{id} hip z {p.z}`) -- handguns are held out further
				T.truthy(h.eye > 0.1 and h.eye < 2, `{id} eye relief`)
			end
		end,
	},
	{
		name = "every batch 2 gun has its own hold, from a tuned gun of its class",
		run = function()
			for _, id in BATCH_2 do
				T.truthy(Weapons.get(id) ~= nil, `{id} is a weapon`)
				T.truthy(WeaponHold.isExplicit(id), `{id} has an explicit hold`)
			end
			for _, id in HANDGUNS do
				local h = WeaponHold.resolve(id)
				T.eq(h.from, "p9_warden", `{id} from the P9`)
				T.truthy(h.twoHand ~= nil, `{id} is held two-handed`)
				near(h.eye, 1.05, 1e-9, `{id} eye`)
			end
			for id, from in
				{
					t9_hornet = "k45_bramble",
					pp9_sable = "k45_bramble",
					pdw57_gale = "k45_bramble",
					vk74_stray = "ar556_sentry",
					vk47_bastion = "ar556_sentry",
					dg556_falke = "ar556_sentry",
					vs9_hush = "ar556_sentry",
					dw308_talon = "sr308_longrun",
					vd54_steppe = "sr308_longrun",
					vm91_ploughman = "b338_ridge",
					hn308_vantage = "b338_ridge",
					vs12_brute = "m12_harrow",
					b20_coach = "m12_harrow",
					lmg556_anvil = "sr308_longrun",
					vp54_thresher = "sr308_longrun",
				}
			do
				local h = WeaponHold.resolve(id)
				T.eq(h.from, from, `{id} source`)
				T.truthy(h.twoHand == nil, `{id} support hand on the handguard`)
			end
		end,
	},
	{
		name = "tuned holds are kept exactly",
		run = function()
			local function check(
				id: string,
				x: number,
				y: number,
				z: number,
				pitch: number,
				yaw: number,
				roll: number
			)
				local p = WeaponHold.resolve(id).hip
				near(p.x, x, 1e-9, `{id} x`)
				near(p.y, y, 1e-9, `{id} y`)
				near(p.z, z, 1e-9, `{id} z`)
				near(p.pitch, pitch, 1e-9, `{id} pitch`)
				near(p.yaw, yaw, 1e-9, `{id} yaw`)
				near(p.roll, roll, 1e-9, `{id} roll`)
			end
			check("p9_warden", 0.14, -0.32, -1.1, 4, 16, 3)
			check("k45_bramble", 0.25, -0.45, -0.8, 1, 12, 2)
			check("ar556_sentry", 0.26, -0.46, -0.8, 1, 12, 2)
			check("m12_harrow", 0.26, -0.46, -0.85, 1, 12, 2)
			check("sr308_longrun", 0.27, -0.47, -0.85, 1, 12, 2)
			check("b338_ridge", 0.29, -0.54, -0.9, 1, 10, 2)
			near(WeaponHold.resolve("m12_harrow").eye, 0.85, 1e-9, "m12 eye")
			near(WeaponHold.resolve("k45_bramble").eye, 0.42, 1e-9, "k45 eye")
			near(WeaponHold.resolve("b338_ridge").scopeShift.y, -0.05, 1e-9, "b338 scope shift")
			near(WeaponHold.resolve("ar556_sentry").scopeShift.y, -0.11, 1e-9, "ar scope shift")
		end,
	},
	{
		name = "length scales the hold: shorter guns closer, the bullpup further back",
		run = function()
			local ar = WeaponHold.resolve("ar556_sentry").hip
			local k45 = WeaponHold.resolve("k45_bramble").hip
			T.truthy(WeaponHold.resolve("pp9_sable").hip.z > k45.z, "3-cell SMG closer than the K45")
			T.truthy(WeaponHold.resolve("dg556_falke").hip.z > ar.z + 0.05, "bullpup held further back")
			local lmg = WeaponHold.resolve("lmg556_anvil").hip
			local sr = WeaponHold.resolve("sr308_longrun").hip
			T.truthy(lmg.y < sr.y and lmg.z < sr.z, "LMG lower and further out than the SR-308")
		end,
	},
	{
		name = "heavy guns carry low, light ones don't",
		run = function()
			T.truthy(WeaponHold.resolve("lmg556_anvil").lowCarry, "anvil")
			T.truthy(WeaponHold.resolve("vp54_thresher").lowCarry, "thresher")
			T.falsy(WeaponHold.resolve("ar556_sentry").lowCarry, "AR")
			T.falsy(WeaponHold.resolve("b338_ridge").lowCarry, "B-338 (tuned off)")
			for _, s in Weapons.all() do
				local id = s.itemId
				local def = Items.get(id)
				if def ~= nil and def.weight >= WeaponHold.HEAVY_KG and id ~= "b338_ridge" then
					T.truthy(WeaponHold.resolve(id).lowCarry, `{id} is heavy`)
				end
			end
		end,
	},
	{
		name = "low carry target only while moving at the hip",
		run = function()
			local lmg = WeaponHold.resolve("lmg556_anvil")
			local ar = WeaponHold.resolve("ar556_sentry")
			T.eq(WeaponHold.carryTarget(lmg, true, false, 0, false), 1, "walking")
			T.eq(WeaponHold.carryTarget(lmg, false, false, 0, false), 0, "standing")
			T.eq(WeaponHold.carryTarget(lmg, true, true, 0, false), 0, "sprinting")
			T.eq(WeaponHold.carryTarget(lmg, true, false, 0.5, false), 0, "aiming")
			T.eq(WeaponHold.carryTarget(lmg, true, false, 0, true), 0, "reloading")
			T.eq(WeaponHold.carryTarget(ar, true, false, 0, false), 0, "light gun")
		end,
	},
	{
		name = "low carry blend stays in bounds and settles",
		run = function()
			local lmg = WeaponHold.resolve("lmg556_anvil")
			for _, inertia in { 0.7, 1, 1.6 } do
				local s = WeaponAnim.spring(2.4 / inertia, 0.7)
				local function run(target: number, seconds: number)
					local x = 0
					for _ = 1, math.floor(seconds * 60) do
						x = WeaponAnim.springStep(s, target, 1 / 60)
						local p = WeaponHold.carryPose(x)
						local lo = WeaponHold.LOW_CARRY.y * WeaponHold.CARRY_MAX
						local hi = WeaponHold.LOW_CARRY.y * WeaponHold.CARRY_MIN
						T.truthy(p.y >= lo - 1e-9 and p.y <= hi + 1e-9, `carry y {p.y} in bounds`)
					end
					return x
				end
				-- Walk / stop flicker, then walk long, then stop long.
				for i = 1, 6 do
					run(WeaponHold.carryTarget(lmg, i % 2 == 1, false, 0, false), 0.15)
				end
				near(run(1, 4), 1, 0.01, `settles low at inertia {inertia}`)
				near(run(0, 4), 0, 0.01, `settles back at inertia {inertia}`)
			end
			-- Full blend drops the gun well down the screen.
			T.truthy(WeaponHold.carryPose(1).y <= -0.2, "low enough")
			near(WeaponHold.carryPose(0).y, 0, 1e-12, "none at rest")
			near(WeaponHold.carryPose(5).y, WeaponHold.LOW_CARRY.y * WeaponHold.CARRY_MAX, 1e-12, "clamped")
		end,
	},
}
