--!strict
local GunFeel = require("../src/shared/GunFeel")
local T = require("./TestKit")

local function near(actual: number, expected: number, tolerance: number, label: string?)
	if math.abs(actual - expected) > tolerance then
		error(`{label or "value"}: expected {expected}, got {actual}`, 2)
	end
end

return {
	{
		name = "sensitivity follows the field of view",
		run = function()
			near(GunFeel.sensitivity(74, 74), 1, 1e-9, "hip")
			local scoped = GunFeel.sensitivity(10, 74)
			T.truthy(scoped < 0.2 and scoped > 0.05, "8x scope is much slower")
			T.truthy(GunFeel.sensitivity(55, 74) < 1, "irons slower than hip")
		end,
	},
	{
		name = "recoil never runs away under held fire",
		run = function()
			local settling = 0
			local climb = 0
			for _ = 1, 200 do
				local permanent
				settling, permanent = GunFeel.addKick(settling, 2.5, GunFeel.MAX_SETTLING_PITCH)
				climb += permanent
				settling = GunFeel.settle(settling, 8, 0.08)
			end
			T.truthy(settling <= GunFeel.MAX_SETTLING_PITCH, "settling capped")
			near(climb, 200 * 2.5 * GunFeel.CLIMB_FRACTION, 1e-6, "climb is a fixed share")
			-- After the trigger is released the settling part returns to zero.
			for _ = 1, 120 do
				settling = GunFeel.settle(settling, 8, 1 / 60)
			end
			T.eq(settling, 0, "settled")
		end,
	},
	{
		name = "settle moves towards zero from both sides without overshoot",
		run = function()
			T.truthy(GunFeel.settle(2, 4, 0.1) < 2, "positive shrinks")
			T.truthy(GunFeel.settle(-2, 4, 0.1) > -2, "negative shrinks")
			T.eq(GunFeel.settle(0.01, 4, 0.1), 0, "no overshoot")
		end,
	},
	{
		name = "burst index resets after a pause",
		run = function()
			T.eq(GunFeel.burstIndex(3, 0.08, 0.08), 4, "continues")
			T.eq(GunFeel.burstIndex(3, 0.5, 0.08), 1, "new burst")
		end,
	},
	{
		name = "arm stamina drains while aiming, faster with heavy guns",
		run = function()
			local light, heavy = 1, 1
			for _ = 1, 60 do
				light = GunFeel.armStamina(light, 0.1, true, 2)
				heavy = GunFeel.armStamina(heavy, 0.1, true, 7)
			end
			T.truthy(heavy < light, "heavier drains faster")
			T.truthy(light >= 0 and heavy >= 0, "bounded")
			T.eq(GunFeel.armStamina(0.99, 1, false, 3), 1, "recovers and clamps")
		end,
	},
	{
		name = "approach reaches ~95% in the given time",
		run = function()
			local v = 0
			for _ = 1, 60 do
				v = GunFeel.approach(v, 1, 1 / 60, 1)
			end
			near(v, 0.95, 0.01, "95%")
			T.eq(GunFeel.approach(0, 1, 0.1, 0), 1, "zero time snaps")
		end,
	},
	{
		name = "breathing and bob stay within bounds",
		run = function()
			for i = 0, 200 do
				local t = i * 0.13
				local p, y = GunFeel.breathing(t, 0.5)
				T.truthy(math.abs(p) <= 0.5 + 1e-9 and math.abs(y) <= 0.5 + 1e-9, "breathing bounded")
				local x, by, roll = GunFeel.bob(t, 1)
				T.truthy(math.abs(x) <= 0.03 and by <= 0 and math.abs(roll) <= 0.02, "bob bounded")
			end
		end,
	},
	{
		name = "two-bone elbow sits on both bones",
		run = function()
			local along, out = GunFeel.twoBone(1, 1, 1.2)
			near(along * along + out * out, 1, 1e-6, "upper bone length")
			near((1.2 - along) ^ 2 + out * out, 1, 1e-6, "lower bone length")
			local _, straight = GunFeel.twoBone(1, 1, 5)
			T.truthy(straight < 0.05, "out of reach is straight")
		end,
	},
	{
		name = "sway response is slower for heavy, unergonomic guns",
		run = function()
			T.truthy(GunFeel.swayResponse(8, 20) < GunFeel.swayResponse(1, 80), "heavy lags")
		end,
	},
	{
		name = "ease is a clamped smoothstep",
		run = function()
			T.eq(GunFeel.ease(-1), 0)
			T.eq(GunFeel.ease(2), 1)
			near(GunFeel.ease(0.5), 0.5, 1e-9)
		end,
	},
}
