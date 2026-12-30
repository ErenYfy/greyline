--!strict
-- Guns are bigger seen from outside (Guns/Size), and only that.
local harness = require("./harness")
local GunParts = harness.shared("View/GunParts")
local Guns = harness.shared("Guns")
local Size = harness.shared("Guns/Size")
local CFrame, Vector3 = harness.CFrame, harness.Vector3

local PLACES = { rig = true, drill = true }

return {
	["a bigger gun shoots and handles like the real one"] = function()
		for _, gun in Guns.list do
			local big = Size.gun(gun)
			assert(big == Size.gun(gun), "made only once")
			for key, value in gun do
				assert(PLACES[key] or (big :: any)[key] == value, `{gun.id}: {key} changed`)
			end
			assert(Guns.get(gun.id).rig.max == gun.rig.max, "the real one stays as it is")
		end
	end,
	["everything on it is further apart by the same share"] = function()
		for _, gun in Guns.list do
			local rig, big = gun.rig, Size.gun(gun).rig
			for _, sort in { "points", "pivots" } do
				for name, at in (rig :: any)[sort] do
					local want = Size.at(CFrame.new(at)).Position
					assert(((big :: any)[sort][name] - want).Magnitude < 1e-4, `{gun.id}: {name}`)
				end
			end
			-- The sights stay in line with the barrel.
			local line = (rig.points.FrontPost - rig.points.RearAperture).Unit
			local bigger = (big.points.FrontPost - big.points.RearAperture).Unit
			assert(line:Dot(bigger) > 0.99999, gun.id)
		end
	end,
	["its moving parts go as far as they look"] = function()
		local input = {
			sinceShot = 10,
			boltOpen = false,
			trigger = 0,
			mode = "semi",
			boltCatch = 0,
			charge = 1,
			lift = 1,
			open = 1,
		}
		local spot = Vector3.new(0.05, 0.1, -0.4)
		for _, gun in Guns.list do
			local real, big = GunParts.solve(gun, input), GunParts.solve(Size.gun(gun), input)
			for name, move in real do
				local off = (big[name] * (spot * Size.SCALE) - move * spot * Size.SCALE).Magnitude
				assert(off < 0.06, `{gun.id}: {name} is {off} off`)
			end
		end
	end,
}
