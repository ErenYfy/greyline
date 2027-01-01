--!strict
-- What each part of the map and each machine sounds like.
local harness = require("./harness")
local AreaSounds = harness.shared("AreaSounds")
local GunSounds = harness.shared("Guns/Sounds")
local Machines = harness.shared("Machines")

return {
	["every area has its own sound in its middle, the woods have none"] = function()
		local middles = {
			sawmill = { -500, -580 },
			docks = { -370, 580 },
			factory = { 20, -630 },
			rails = { 680, -200 },
			town = { 40, 140 },
			radio = { -830, 0 },
		}
		for area, at in middles do
			assert(AreaSounds.main(at[1], at[2]) == area, area)
			assert(AreaSounds.at(at[1], at[2])[area] == 1)
			assert(AreaSounds.LOOPS[area] and #AreaSounds.SINGLES[area] > 1)
		end
		assert(AreaSounds.main(-900, 400) == nil and next(AreaSounds.at(-900, 400)) == nil)
	end,
	["it fades on the way out"] = function()
		local last = 1
		for x = 332, 440, 12 do
			local share = AreaSounds.at(x, -800).factory or 0
			assert(share <= last)
			last = share
		end
		assert(last == 0)
		-- The factory is its halls; elsewhere walls keep the sound out.
		assert(AreaSounds.volume("factory", 1, true) >= AreaSounds.volume("factory", 1, false))
		assert(AreaSounds.volume("town", 1, true) < AreaSounds.volume("town", 1, false))
	end,
	["animals keep to their hours and out of the rain"] = function()
		local function all(area: string, clock: number, rain: number): { [string]: boolean }
			local found = {}
			for roll = 0, 1, 0.05 do
				found[assert(AreaSounds.single(area, clock, rain, roll))] = true
			end
			return found
		end
		assert(all("docks", 12, 0)["ambience/gull"] and not all("docks", 1, 0)["ambience/gull"])
		assert(not all("docks", 12, 1)["ambience/gull"])
		assert(all("town", 1, 0)["ambience/dog"] and not all("town", 12, 0)["ambience/dog"])
		-- In the mining town dogs and crows only make a noise because of somebody.
		for roll = 0, 1, 0.05 do
			for _, clock in { 1, 12 } do
				local name = AreaSounds.single("town", clock, 0, roll, true)
				assert(name == nil or name == "ambience/shutter", name)
			end
		end
		for area in AreaSounds.LOOPS do
			all(area, 1, 1) -- there is always something left
		end
	end,
	["single sounds come from some way off"] = function()
		for turn = 0, 1, 0.1 do
			local far = AreaSounds.away(turn, turn).Magnitude
			assert(far > 40 and far < 140)
		end
		assert(AreaSounds.pause(0) > 10 and AreaSounds.pause(1) <= 40)
	end,
	["machines are quieter than a gun and stay in their room"] = function()
		for name, machine in Machines.list do
			if name ~= "weir" then -- water falling out in the open
				assert(machine.volume <= 0.5 and machine.carries <= 70, name)
			end
		end
	end,
	["each extra move of a reload has a recording for its kind of gun"] = function()
		local function has(kind: string, name: string): boolean
			return table.find(GunSounds.handling[kind], name) ~= nil
		end
		assert(has("belt", "belt") and has("smg", "slap") and has("ploughman", "clip"))
		assert(has("revolver", "clip") and has("double", "eject") and has("ar", "tap"))
		assert(not has("pump", "tap"))
	end,
}
