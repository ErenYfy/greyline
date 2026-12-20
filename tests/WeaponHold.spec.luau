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
				T.truthy(p.x >= 0 and p.x <= 0.42, `{id} hip x {p.x}`)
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
			check("k45_bramble", 0.33, -0.48, -0.95, 1, 12, 2)
			check("ar556_sentry", 0.34, -0.49, -0.95, 1, 12, 2)
			check("m12_harrow", 0.34, -0.49, -1.0, 1, 12, 2)
			check("sr308_longrun", 0.35, -0.50, -1.0, 1, 12, 2)
			check("b338_ridge", 0.33, -0.54, -1.05, 1, 10, 2)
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
		name = "every gun has a low ready except opt-outs; handguns dip less, heavy guns more",
		run = function()
			for _, st in Weapons.all() do
				local h = WeaponHold.resolve(st.itemId)
				if st.itemId == "b338_ridge" then
					T.eq(h.lowReady, nil, "B-338 opts out")
				else
					T.truthy(h.lowReady ~= nil, `{st.itemId} has a low ready`)
				end
			end
			local pistol = WeaponHold.resolve("p9_warden").lowReady :: WeaponHold.Pose
			local ar = WeaponHold.resolve("ar556_sentry").lowReady :: WeaponHold.Pose
			local smg = WeaponHold.resolve("k45_bramble").lowReady :: WeaponHold.Pose
			local lmg = WeaponHold.resolve("lmg556_anvil").lowReady :: WeaponHold.Pose
			T.truthy(smg ~= nil and smg.y == ar.y, "SMGs use the long-gun low ready")
			T.truthy(math.abs(pistol.y) < math.abs(ar.y), "pistol dips less")
			T.truthy(math.abs(pistol.x) < math.abs(ar.x), "pistol moves in less")
			T.truthy(lmg.y < ar.y and lmg.pitch < ar.pitch, "heavy gun dips deeper")
			-- Towards the bottom centre, muzzle down, rolled in.
			T.truthy(ar.x < -0.2 and ar.y < -0.1 and ar.pitch < 0 and ar.roll > 0, "long-gun direction")
			-- Derived bolt guns keep the low ready (only the B-338 opts out).
			T.truthy(WeaponHold.resolve("vm91_ploughman").lowReady ~= nil, "derived bolt gun")
		end,
	},
	{
		name = "low ready only while walking idle at the hip for 0.5 s",
		run = function()
			local lmg = WeaponHold.resolve("lmg556_anvil")
			local ar = WeaponHold.resolve("ar556_sentry")
			local smg = WeaponHold.resolve("k45_bramble")
			local pistol = WeaponHold.resolve("p9_warden")
			local bolt = WeaponHold.resolve("b338_ridge")
			for _, h in { lmg, ar, smg, pistol } do
				T.eq(WeaponHold.carryTarget(h, true, false, 0, false, 1), 1, `{h.itemId} walking idle`)
				T.eq(WeaponHold.carryTarget(h, false, false, 0, false, 1), 0, `{h.itemId} standing`)
				T.eq(WeaponHold.carryTarget(h, true, true, 0, false, 1), 0, `{h.itemId} sprinting`)
				T.eq(WeaponHold.carryTarget(h, true, false, 0.5, false, 1), 0, `{h.itemId} aiming`)
				T.eq(WeaponHold.carryTarget(h, true, false, 0, true, 1), 0, `{h.itemId} reloading`)
				T.eq(WeaponHold.carryTarget(h, true, false, 0, false, 0.49), 0, `{h.itemId} just shot`)
				T.eq(WeaponHold.carryTarget(h, true, false, 0, false, 0.5), 1, `{h.itemId} 0.5 s after`)
			end
			T.eq(WeaponHold.carryTarget(bolt, true, false, 0, false, 5), 0, "B-338 opts out")
		end,
	},
	{
		name = "activity timer: aiming or busy marks now, idle keeps the old time",
		run = function()
			T.eq(WeaponHold.markActive(1, 3, 0, false), 1, "idle")
			T.eq(WeaponHold.markActive(1, 3, 0.2, false), 3, "aiming")
			T.eq(WeaponHold.markActive(1, 3, 0, true), 3, "busy")
			-- Release ADS at t=2, keep walking: the gun dips only from t=2.5.
			local ar = WeaponHold.resolve("ar556_sentry")
			local last = 0
			local lastShot = -10
			local dipAt: number? = nil
			for i = 0, 240 do
				local t = i / 60
				last = WeaponHold.markActive(last, t, if t < 2 then 1 else 0, false)
				local target = WeaponHold.carryTarget(
					ar,
					true,
					false,
					if t < 2 then 1 else 0,
					false,
					t - math.max(last, lastShot)
				)
				if target == 1 and dipAt == nil then
					dipAt = t
				end
			end
			-- Last aiming frame is just before t=2.
			near(dipAt or -1, 2.5, 1 / 60 + 1e-9, "dips 0.5 s after ADS ends")
		end,
	},
	{
		name = "low ready blend stays in bounds, settles in slowly and snaps out",
		run = function()
			local lmg = WeaponHold.resolve("lmg556_anvil")
			local full = lmg.lowReady :: WeaponHold.Pose
			for _, inertia in { 0.7, 1, 1.6 } do
				local s = WeaponAnim.spring(WeaponHold.CARRY_IN_FREQ / inertia, 0.7)
				local function run(target: number, seconds: number): (number, number?)
					local x = 0
					local reached: number? = nil
					for i = 1, math.floor(seconds * 60) do
						s.freq = WeaponHold.carryFreq(s.x, target, inertia)
						x = WeaponAnim.springStep(s, target, 1 / 60)
						local p = WeaponHold.carryPose(lmg, x)
						local lo = full.y * WeaponHold.CARRY_MAX
						local hi = full.y * WeaponHold.CARRY_MIN
						T.truthy(p.y >= lo - 1e-9 and p.y <= hi + 1e-9, `carry y {p.y} in bounds`)
						if reached == nil and math.abs(x - target) < 0.1 then
							reached = i / 60
						end
					end
					return x, reached
				end
				-- Walk / stop flicker, then walk long, then stop long.
				for i = 1, 6 do
					run(if i % 2 == 1 then 1 else 0, 0.15)
				end
				local low = run(1, 4)
				near(low, 1, 0.01, `settles low at inertia {inertia}`)
				local back, outTime = run(0, 4)
				near(back, 0, 0.01, `settles back at inertia {inertia}`)
				T.truthy(outTime ~= nil and outTime <= 0.12, `snaps out fast at inertia {inertia}`)
			end
			T.truthy(WeaponHold.carryFreq(0, 1, 1) < WeaponHold.carryFreq(1, 0, 1), "out faster than in")
			-- Full blend drops the gun well down the screen.
			T.truthy(WeaponHold.carryPose(lmg, 1).y <= -0.15, "low enough")
			near(WeaponHold.carryPose(lmg, 0).y, 0, 1e-12, "none at rest")
			near(WeaponHold.carryPose(lmg, 5).y, full.y * WeaponHold.CARRY_MAX, 1e-12, "clamped")
			near(
				WeaponHold.carryPose(WeaponHold.resolve("b338_ridge"), 1).y,
				0,
				1e-12,
				"opt-out stays at hip"
			)
		end,
	},
	{
		name = "sprint: long guns drop and swing left with the support hand off; handguns tuck",
		run = function()
			local ar = WeaponHold.resolve("ar556_sentry")
			local lmg = WeaponHold.resolve("lmg556_anvil")
			local pistol = WeaponHold.resolve("p9_warden")
			local a = WeaponHold.sprintPose(ar, 1)
			T.truthy(
				a.x < 0 and a.y < -0.15 and a.yaw >= 35 and a.pitch < 0,
				"long gun down-left, muzzle left"
			)
			local l = WeaponHold.sprintPose(lmg, 1)
			T.truthy(l.y < a.y, "heavy gun drops deeper")
			local p = WeaponHold.sprintPose(pistol, 1)
			T.truthy(p.pitch < a.pitch and p.yaw < a.yaw, "pistol muzzle down, less swing")
			local zero = WeaponHold.sprintPose(ar, 0)
			T.eq(zero.yaw, 0, "no sprint, no pose")
			T.eq(WeaponHold.supportRelease(pistol, 1), 0, "pistol keeps both hands")
			T.eq(WeaponHold.supportRelease(ar, 0.2), 0, "hand stays on early in the swing")
			T.eq(WeaponHold.supportRelease(ar, 1), 1, "hand off at full sprint")
		end,
	},
}
