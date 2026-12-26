--!strict
-- The lit mark in the sights: on what will be hit, and only seen through the glass.
local harness = require("./harness")
local near = harness.near
local CFrame, Vector3 = harness.CFrame, harness.Vector3
local GunPose = harness.shared("View/GunPose")
local Gunsmith = harness.shared("Gunsmith")
local Inventory = harness.shared("Inventory")
local Kit = harness.shared("Inventory/Kit")
local Reticle = harness.shared("View/Reticle")

local function first(): any
	local uids = 0
	local person, stash = Inventory.new("@person", "p"), Inventory.new("@stash", "s")
	Kit.give(person, stash, function()
		uids += 1
		return tostring(uids)
	end)
	local rifle: any = nil
	Inventory.walk(person, function(item)
		if item.id == Kit.GUN then
			rifle = item
		end
		return false
	end)
	return assert(rifle, "no rifle in the first kit")
end

-- The glass of the sight on that rifle: a pane around the line of the sights.
local function pane(gun: any): any
	local rear = gun.rig.points.RearAperture
	return { at = CFrame.new(rear + Vector3.new(0, 0.005, -0.05)), size = Vector3.new(0.11, 0.08, 0.05) }
end

return {
	["the first rifle comes with a holo sight to look through"] = function()
		local gun = Gunsmith.gun(first())
		assert(gun, "it can't be fired")
		local on = false
		for _, spot in Gunsmith.spots(first()) do
			on = on or (spot.part ~= nil and spot.part.kind == "optic")
		end
		assert(on, "no sight on it")
		local pose = GunPose.solve(gun, { aim = 1, sprint = 0, wall = 0 })
		local rear = pose.gun * gun.rig.points.RearAperture
		assert(rear.Z < -0.3 and rear.Z > -1.2, `the glass is {-rear.Z} studs away`)
	end,
	["the mark stands where the shot goes, however the gun moves"] = function()
		local gun = Gunsmith.gun(first())
		local glass = Reticle.through(gun, {
			{ at = CFrame.new(0.3, 0.1, 0), size = Vector3.new(0.1, 0.1, 0.01) }, -- another one, at the side
			pane(gun),
		})
		assert(glass and math.abs(glass.wide - 0.11) < 1e-3, `the wrong glass: {glass and glass.wide}`)
		local still = GunPose.solve(gun, { aim = 1, sprint = 0, wall = 0 }).gun
		for _, moved in
			{
				CFrame.new(),
				CFrame.new(0.012, -0.01, 0.05),
				CFrame.Angles(math.rad(0.8), math.rad(-0.6), math.rad(5)),
			}
		do
			local frame = still * moved
			local at, away = Reticle.place(gun, glass, frame)
			assert(at and away > 0.2, "not seen")
			local muzzle, way = GunPose.shot(gun, frame, true)
			local lands = muzzle + way * (GunPose.ZERO - 1)
			local seen = (frame * (glass.at + at)).Unit
			assert(math.deg(math.acos(math.min(1, seen:Dot(lands.Unit)))) < 0.03, "beside the shot")
		end
		near((Reticle.place(gun, glass, still) :: any).X, 0, 1e-3)
		assert(
			Reticle.place(gun, glass, still * CFrame.Angles(0, math.rad(25), 0)) == nil,
			"seen from the side"
		)
		assert(Reticle.place(gun, glass, GunPose.solve(gun, { aim = 0, sprint = 0, wall = 0 }).gun) == nil)
	end,
	["every sight has a mark, scopes a crosshair"] = function()
		assert(Reticle.mark("optic_holo_box", 1).ring and Reticle.mark("optic_dot_micro", 1).dot)
		local scope = Reticle.mark("optic_4x_tube", 4)
		assert(#scope.lines > 4 and not scope.lit)
	end,
}
