--!strict
-- What one sees through every sight: writes the aimed gun with each of them on it.
--
--     lune run tools/preview/sights <out.json> [sight ...]
--
-- sights.py makes the pictures.
local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")

local harness = require("../../tests/harness")
local ArmPose = harness.shared("View/ArmPose")
local GunPose = harness.shared("View/GunPose")
local Guns = harness.shared("Guns")
local Gunsmith = harness.shared("Gunsmith")
local Inventory = harness.shared("Inventory")
local Parts = harness.shared("Gunsmith/Parts")
local Reticle = harness.shared("View/Reticle")
local Size = harness.shared("Guns/Size")

local out, only = process.args[1], {}
for i = 2, #process.args do
	only[process.args[i]] = true
end
local count = 0
local function uid(): string
	count += 1
	return `p{count}`
end
local function numbers(frame: any): { number }
	return { frame:GetComponents() }
end

local ids = { "ar556_sentry" }
for _, gun in Guns.list do
	if gun.id ~= "ar556_sentry" then
		table.insert(ids, gun.id)
	end
end

-- The first gun it fits, with it on.
local function fitted(sight: string): any
	for _, id in ids do
		local gun = Inventory.new(id, uid())
		Gunsmith.factory(gun, uid)
		for _, spot in Gunsmith.spots(gun) do
			local _, problem = Gunsmith.swap(
				gun,
				if spot.holder then spot.holder.uid else gun.uid,
				spot.slot.name,
				Inventory.new(sight, uid())
			)
			if problem == nil then
				local built = Gunsmith.gun(gun)
				if built and built.optic then
					return gun, built
				end
			end
		end
	end
	return nil, nil
end

local all = {}
for _, part in Parts.list do
	if part.kind == "optic" and (next(only) == nil or only[part.id]) then
		local item, built = fitted(part.id)
		if item == nil then
			print("fits nothing alone:", part.id)
			continue
		end
		local gun, scale = Size.own(built)
		local pose = GunPose.solve(gun, { aim = 1, sprint = 0, wall = 0 })
		local arms = {}
		for side, arm in
			{
				Left = ArmPose.solve(pose.left.shoulder, pose.support, pose.left.pole, pose.left.back),
				Right = ArmPose.solve(pose.right.shoulder, pose.trigger, pose.right.pole, pose.right.back),
			}
		do
			arms[side] = {}
			for name, block in { upper = arm.upper, fore = arm.fore } do
				arms[side][name] =
					{ at = numbers(block.cframe), size = { block.size.X, block.size.Y, block.size.Z } }
			end
		end
		local layout = Gunsmith.layout(item)
		local own, parts = {}, {}
		for mesh, frame in layout.own do
			own[mesh] = if frame then numbers(frame) else false
		end
		for _, on in layout.parts do
			local without = {}
			for mesh in on.without do
				table.insert(without, mesh)
			end
			table.insert(
				parts,
				{ id = on.id, frame = numbers(on.frame), without = without, stretch = on.stretch }
			)
		end
		local bare = Guns.get(item.id)
		local zoom = bare.aimZoom / gun.aimZoom
		local least = if gun.magnifies then gun.magnifies.least else zoom
		local rear, front = gun.rig.points.RearAperture, gun.rig.points.FrontPost
		all[part.id] = {
			name = part.name,
			gun = item.id,
			scale = scale,
			pose = numbers(pose.gun),
			arms = arms,
			own = own,
			parts = parts,
			zoom = zoom,
			least = least,
			field = 70 * gun.aimZoom,
			rear = { rear.X, rear.Y, rear.Z },
			front = { front.X, front.Y, front.Z },
			mark = Reticle.mark(part.id),
		}
	end
end
fs.writeFile(out, serde.encode("json", all))
