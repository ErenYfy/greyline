--!strict
-- What fades with the sights up: parts in front of the eye that aren't the sight in use.
local harness = require("./harness")
local CFrame, Vector3 = harness.CFrame, harness.Vector3
local Fit = harness.shared("Gunsmith/Fit")
local Gunsmith = harness.shared("Gunsmith")
local InTheWay = harness.shared("View/InTheWay")
local Parts = harness.shared("Gunsmith/Parts")

-- The gun with that part in its slot, and a box at the sight line with that part's name.
local function faded(id: string, slot: string, part: string, also: { [string]: string }?): boolean
	local uids = 0
	local item: any = { uid = "gun", id = id }
	Fit.factory(item, function()
		uids += 1
		return tostring(uids)
	end)
	item.parts = item.parts or {}
	item.parts[slot] = { uid = "new", id = part }
	for other, what in also or {} do
		item.parts[other] = { uid = other, id = what }
	end
	local gun = assert(Gunsmith.gun(item), id)
	local points = gun.rig.points
	local at = points.RearAperture:Lerp(points.FrontPost, 0.5)
	if Parts.get(part).kind == "frontsight" then
		at = nil
		for _, spot in Fit.spots(item) do
			if spot.item and spot.item.uid == "new" then
				at = spot.frame.Position + Vector3.new(0, 0.057, 0)
			end
		end
	end
	local box = { at = CFrame.new(at), size = Vector3.new(0.1, 0.166, 0.088), id = part }
	return InTheWay.parts(gun, { box })[part] == true
end

return {
	["a light on top in front of the eye fades"] = function()
		assert(faded("ar556_sentry", "irons", "irons_offset"))
		local gun = { rig = { points = { RearAperture = Vector3.zero, FrontPost = Vector3.new(0, 0, -1) } } }
		local light =
			{ at = CFrame.new(0, 0, -0.8), size = Vector3.new(0.1, 0.1, 0.3), id = "tac_laser_ergo" }
		assert(InTheWay.parts(gun, { light }).tac_laser_ergo)
		light.at = CFrame.new(0, -0.2, -0.8)
		assert(not InTheWay.parts(gun, { light }).tac_laser_ergo, "it is well below the line")
		light.at = CFrame.new(0, 0, 2)
		assert(not InTheWay.parts(gun, { light }).tac_laser_ergo, "it is behind the eye")
	end,

	["a front sight fades unless it is the one in use"] = function()
		assert(faded("hn76_paladin", "frontsight", "irons_fix_front"), "the rifle has its own")
		assert(
			not faded("hn76_paladin", "frontsight", "irons_fix_front", { irons = "irons_fix_rear" }),
			"its pair"
		)
		assert(not faded("b300_crest", "frontsight", "irons_fix_front"), "it gets a rear sight as high as it")
	end,

	["the irons one aims with, mounts and suppressors stay"] = function()
		assert(not faded("ar556_sentry", "irons", "irons_fix_rear"))
		local gun = { rig = { points = { RearAperture = Vector3.zero, FrontPost = Vector3.new(0, 0, -1) } } }
		for _, id in { "mount_swing", "supp_9_obs" } do
			local box = { at = CFrame.new(0, 0, -0.8), size = Vector3.one / 5, id = id }
			assert(next(InTheWay.parts(gun, { box })) == nil, id)
		end
	end,
}
