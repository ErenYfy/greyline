--!strict
local HudAmmo = require("../src/shared/HudAmmo")
local T = require("./TestKit")

local function reading(count: number, capacity: number, inGun: boolean, known: boolean?): HudAmmo.MagReading
	return { count = count, capacity = capacity, inGun = inGun, known = known == true }
end

return {
	{
		name = "estimateCount keeps full and empty exact and stays inside the band",
		run = function()
			T.eq(HudAmmo.estimateCount("full", 30), 30)
			T.eq(HudAmmo.estimateCount("empty", 30), 0)
			T.eq(HudAmmo.estimateCount("most", 30), 25)
			T.eq(HudAmmo.estimateCount("half", 30), 15)
			T.eq(HudAmmo.estimateCount("few", 30), 5)
			-- Tiny magazines never round to full or empty.
			T.eq(HudAmmo.estimateCount("few", 2), 1)
			T.eq(HudAmmo.estimateCount("most", 2), 1)
			T.eq(HudAmmo.estimateCount("half", 0), 0)
		end,
	},
	{
		name = "fill is banded when estimated and exact when known",
		run = function()
			T.eq(HudAmmo.fillOf(reading(30, 30, false)), 1)
			T.eq(HudAmmo.fillOf(reading(0, 30, false)), 0)
			T.eq(HudAmmo.fillOf(reading(14, 30, false)), 0.5)
			T.eq(HudAmmo.fillOf(reading(21, 30, false)), 5 / 6)
			T.eq(HudAmmo.fillOf(reading(3, 30, false)), 1 / 6)
			T.eq(HudAmmo.fillOf(reading(21, 30, false, true)), 0.7)
			T.eq(HudAmmo.fillOf(reading(5, 0, false, true)), 0)
		end,
	},
	{
		name = "pips: carried fullest first, the gun's magazine last and current",
		run = function()
			local row = HudAmmo.pips({
				reading(5, 30, false),
				reading(15, 30, true),
				reading(30, 30, false),
				reading(0, 30, false),
			})
			T.eq(#row.pips, 4)
			T.eq(row.overflow, 0)
			T.eq(row.pips[1].fill, 1)
			T.eq(row.pips[2].fill, 1 / 6)
			T.eq(row.pips[3].fill, 0)
			T.eq(row.pips[4].current, true)
			T.eq(row.pips[4].fill, 0.5)
			T.eq(row.pips[4].estimated, true)
			for i = 1, 3 do
				T.eq(row.pips[i].current, false, `pip {i} current`)
			end
		end,
	},
	{
		name = "pips: overflow drops the emptiest carried magazines, never the gun's",
		run = function()
			local readings = { reading(10, 30, true) }
			for i = 1, 12 do
				table.insert(readings, reading(if i <= 3 then 0 else 30, 30, false))
			end
			local row = HudAmmo.pips(readings, 5)
			T.eq(#row.pips, 5)
			T.eq(row.overflow, 8)
			T.eq(row.pips[5].current, true)
			for i = 1, 4 do
				T.eq(row.pips[i].fill, 1, `pip {i} fill`)
			end
		end,
	},
	{
		name = "pips: only carried magazines, and an empty list",
		run = function()
			local row = HudAmmo.pips({ reading(30, 30, false), reading(15, 30, false) })
			T.eq(#row.pips, 2)
			T.eq(row.pips[2].current, false)
			T.eq(#HudAmmo.pips({}).pips, 0)
			-- A second "in gun" reading is treated as carried.
			local two = HudAmmo.pips({ reading(30, 30, true), reading(30, 30, true) })
			T.eq(two.pips[1].current, false)
			T.eq(two.pips[2].current, true)
		end,
	},
	{
		name = "countText marks estimates with ~",
		run = function()
			T.eq(HudAmmo.countText(30, false), "30")
			T.eq(HudAmmo.countText(25, true), "~25")
			T.eq(HudAmmo.countText(nil, true), "-")
			T.eq(HudAmmo.countText(-2, false), "0")
		end,
	},
	{
		name = "tracker: seating a magazine estimates from its band, shots count down",
		run = function()
			local t = HudAmmo.newTracker()
			t = HudAmmo.observe(t, "mag_vk47_30", 21, 30, false)
			T.eq(t.estimate, 25, "seated mostly full")
			t = HudAmmo.observe(t, "mag_vk47_30", 18, 30, false)
			T.eq(t.estimate, 22, "three shots")
			t = HudAmmo.observe(t, "mag_vk47_30", 18, 30, false)
			T.eq(t.estimate, 22, "no change")
			-- Estimates never go below zero before the magazine is empty.
			t = HudAmmo.observe(t, "mag_vk47_30", 1, 30, false)
			T.eq(t.estimate, 5)
			t = HudAmmo.observe(t, "mag_vk47_30", 0, 30, false)
			T.eq(t.estimate, 0, "dry")
		end,
	},
	{
		name = "tracker: reload and mag check restart the estimate",
		run = function()
			local t = HudAmmo.observe(HudAmmo.newTracker(), "mag_vk47_30", 10, 30, false)
			T.eq(t.estimate, 15)
			-- Same kind of magazine swapped in by a reload.
			t = HudAmmo.observe(t, "mag_vk47_30", 29, 30, true)
			T.eq(t.estimate, 25)
			-- A different kind of magazine counts as a swap too.
			t = HudAmmo.observe(t, "mag_vk47_10", 10, 10, false)
			T.eq(t.estimate, 10)
			t = HudAmmo.checked(t, "half")
			T.eq(t.estimate, 5)
			T.eq(t.lastCount, 10)
			-- No magazine: nothing to track, and a check changes nothing.
			t = HudAmmo.observe(t, nil, nil, 0, false)
			T.eq(t.estimate, nil)
			T.eq(HudAmmo.checked(t, "full").estimate, nil)
		end,
	},
	{
		name = "tracker: tube shells loaded add up and stop at capacity",
		run = function()
			local t = HudAmmo.observe(HudAmmo.newTracker(), "mag_m12_tube", 2, 6, false)
			T.eq(t.estimate, 3)
			t = HudAmmo.observe(t, "mag_m12_tube", 3, 6, false)
			T.eq(t.estimate, 4)
			t = HudAmmo.observe(t, "mag_m12_tube", 6, 6, false)
			T.eq(t.estimate, 6, "full tube is felt")
		end,
	},
	{
		name = "clockText is mm:ss and clamps at zero",
		run = function()
			T.eq(HudAmmo.clockText(35 * 60), "35:00")
			T.eq(HudAmmo.clockText(61.9), "01:01")
			T.eq(HudAmmo.clockText(-4), "00:00")
		end,
	},
}
