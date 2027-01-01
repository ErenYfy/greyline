--!strict
-- Who counts as new or unlucky, and what chance gives them.
local harness = require("./harness")
local Inventory = harness.shared("Inventory")
local Kit = harness.shared("Inventory/Kit")
local Newcomer = harness.shared("Raid/Newcomer")
local Record = harness.shared("Progress/Record")
local Sky = harness.shared("Sky")

local function after(...: string): any
	local record = Record.new()
	for _, outcome in { ... } do
		Record.raid(record, { outcome = outcome, time = 300, kills = 1, found = 0 })
	end
	return record
end

return {
	["the first five raids count, and three lost in a row later on"] = function()
		local out, died = "extracted", "died"
		assert(Newcomer.is(after()) and Newcomer.is(after(out, out, out, out)))
		assert(not Newcomer.is(after(out, out, out, out, out)))
		assert(not Newcomer.is(after(out, out, out, died, died)))
		assert(Newcomer.is(after(out, out, died, "missing", died)))
		assert(not Newcomer.is(after(out, died, died, died, out)), "the streak is over")
	end,
	["a squad goes among newcomers only while all of it is new"] = function()
		local new, third, old = after(), after("died", "died"), after("died", "died", "died")
		assert(Newcomer.among({ new }) and Newcomer.among({ new, third }))
		assert(not Newcomer.among({ new, old }) and not Newcomer.among({}))
	end,
	["they start nearest to a way out, and everybody else still has a place of the same draw"] = function()
		local far = { 300, 80, 200, 120, 90 }
		local function starts(draws: { { number } }, ...: boolean): { number }
			return Newcomer.starts(draws, { ... }, function(place)
				return far[place]
			end)
		end
		local one = starts({ { 1, 3, 4 }, { 3, 2, 1 } }, true, false, false)
		assert(one[1] == 2, table.concat(one, " "))
		table.sort(one)
		assert(one[1] == 1 and one[2] == 2 and one[3] == 3, "no mixing of two draws")
		local two = starts({ { 1, 3, 4, 2 } }, false, true, false, true)
		assert(two[2] == 2 and two[4] == 4, table.concat(two, " "))
	end,
	["a gun counts only with rounds and a magazine for it, or the free gear comes"] = function()
		local n = 0
		local function uid(): string
			n += 1
			return `u{n}`
		end
		local function owns(...: string): (any, any)
			local stash = Inventory.new("@stash_4", uid())
			for _, id in { ... } do
				local item = Inventory.new(id, uid())
				item.count = if id == "ammo_556_fmj" or id == "ammo_9mm_fmj" then 20 else nil
				assert(Inventory.add(stash, item) == nil)
			end
			return Inventory.new("@person", uid()), stash
		end
		assert(Kit.needed(owns()) and Kit.needed(owns("ar556_sentry")))
		assert(Kit.needed(owns("ar556_sentry", "ammo_556_fmj")), "nothing to put them in")
		assert(Kit.needed(owns("ar556_sentry", "mag_ar556_30", "ammo_9mm_fmj")), "the wrong rounds")
		assert(not Kit.needed(owns("ar556_sentry", "mag_ar556_30", "ammo_556_fmj")))
		assert(Kit.needed(owns("m12_harrow")) and not Kit.needed(owns("m12_harrow", "ammo_12_buck")))
		-- Who still has one gets what they lack to wear, once.
		local person, stash = owns("ar556_sentry", "mag_ar556_30", "ammo_556_fmj", "vest_soft")
		assert(Kit.dress(person, stash, uid) == 3 and person.parts.armor == nil)
		assert(person.parts.rig.issued and person.parts.backpack.issued and person.parts.helmet.issued)
		assert(Kit.dress(person, stash, uid) == 0)
		-- And the free gear itself is enough to go in with.
		local new, empty = owns()
		Kit.give(new, empty, uid)
		assert(not Kit.needed(new, empty) and Kit.dress(new, empty, uid) == 0)
	end,
	["they are offered the brighter of the two times of day"] = function()
		for hour = 0, 23 do
			local unix = hour * 3600 / Sky.SPEED
			local late = Newcomer.late(unix)
			assert(Sky.daylight(Sky.hour(unix, late)) >= Sky.daylight(Sky.hour(unix, not late)) - 0.05)
			assert(not Sky.night(Sky.hour(unix, late)), `{hour}`)
		end
	end,
}
