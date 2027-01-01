--!strict
-- Every gun with every part that fits: where hands and parts are, for tools/gun-look.
--   lune run tools/preview/parts <out.jsonl> <first gun> <last gun>
local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")
local harness = require("../../tests/harness")
local ArmPose = harness.shared("View/ArmPose")
local GunPose = harness.shared("View/GunPose")
local CFrame = harness.CFrame
local Reloads = harness.shared("View/Reloads")
local Guns = harness.shared("Guns")
local Gunsmith = harness.shared("Gunsmith")
local Fit = harness.shared("Gunsmith/Fit")
local Inventory = harness.shared("Inventory")
local Parts = harness.shared("Gunsmith/Parts")
local Size = harness.shared("Guns/Size")
local Muzzle = harness.shared("Effects/Muzzle")
local out, from, to = process.args[1], tonumber(process.args[2]), tonumber(process.args[3])
local WANT = {
	foregrip = true,
	bipod = true,
	stock = true,
	magazine = true,
	barrel = true,
	muzzle = true,
	handguard = true,
	tactical = true,
}
local count = 0
local function uid(): string
	count += 1
	return `p{count}`
end
local function numbers(frame: any): { number }
	return { frame:GetComponents() }
end
local function v(p: any): any
	return if p then { p.X, p.Y, p.Z } else nil
end
local lines = {}
local function dump(item: any, part: string, kind: string, path: string)
	local built = Gunsmith.gun(item)
	if built == nil then
		table.insert(
			lines,
			serde.encode("json", { gun = item.id, part = part, kind = kind, path = path, broken = true })
		)
		return
	end
	local gun, scale = Size.own(built)
	local row: any = {
		gun = item.id,
		part = part,
		kind = kind,
		path = path,
		scale = scale,
		hold = gun.hold,
		reload = gun.reload,
		poses = {},
	}
	local at = 0.3
	local timeline = Reloads[gun.reload] and Reloads[gun.reload].loaded
	if timeline then
		at = timeline.carry[1] + 0.02
	end
	for name, input: any in
		{
			reload = if kind == "magazine" and timeline
				then { aim = 0, sprint = 0, wall = 0, reload = { kind = "loaded", progress = at } }
				else nil,
			hip = { aim = 0, sprint = 0, wall = 0 },
			aim = { aim = 1, sprint = 0, wall = 0 },
		}
	do
		local pose = GunPose.solve(gun, input)
		local arms = {}
		for side, arm in
			{
				Left = ArmPose.solve(pose.left.shoulder, pose.support, pose.left.pole, pose.left.back),
				Right = ArmPose.solve(pose.right.shoulder, pose.trigger, pose.right.pole, pose.right.back),
			}
		do
			for piece, block in { upper = arm.upper, fore = arm.fore } do
				arms[side .. piece] = { at = numbers(block.cframe), size = v(block.size) }
			end
		end
		row.poses[name] = {
			gun = numbers(pose.gun),
			arms = arms,
			support = v(pose.support),
			magazine = if pose.magazine
				then numbers(pose.magazine * CFrame.new(-gun.rig.pivots.Magazine))
				else nil,
			shoulder = v(pose.left.shoulder),
		}
	end
	local layout = Gunsmith.layout(item)
	row.own, row.parts = {}, {}
	for mesh, frame in layout.own do
		row.own[mesh] = if frame then numbers(frame) else false
	end
	for i, on in layout.parts do
		local without = {}
		for mesh in on.without do
			table.insert(without, mesh)
		end
		row.parts[i] = { id = on.id, kind = on.kind, frame = numbers(on.frame), without = without }
	end
	local rig = gun.rig
	row.rig = {
		max = v(rig.max),
		min = v(rig.min),
		muzzle = v(rig.points.Muzzle),
		grip = v(rig.points.PistolGrip),
		guard = v(rig.points.Handguard),
		magazine = v(rig.grips.magazine),
		well = v(rig.pivots.Magazine),
		port = v(rig.points.Port),
	}
	local flash = {}
	if harness.shared("Guns/Make").rounds[built.caliber] == nil then
		print("NO ROUND", item.id, part, built.caliber)
		return
	end
	local blast = Muzzle.blast(built, 0.5)
	row.blast = {
		kind = Muzzle.kind(built),
		flash = blast.flash,
		jets = blast.jets,
		smoke = blast.smoke,
		lamp = blast.lamp,
	}
	row.kick = {
		climb = built.recoil.climb,
		kick = built.recoil.kick,
		side = built.recoil.side,
		loud = built.loud,
		aim = built.aimTime,
		weight = built.weight,
	}
	table.insert(lines, serde.encode("json", row))
end
for i, base in Guns.list do
	if i < from or i > to then
		continue
	end
	local gun = Inventory.new(base.id, uid())
	Gunsmith.factory(gun, uid)
	local function fresh(): any
		return serde.decode("json", serde.encode("json", gun))
	end
	dump(gun, "factory", "factory", "")
	local seen = {}
	for _, part in Parts.list do
		if not WANT[part.kind] then
			continue
		end
		for _, spot in Gunsmith.spots(gun) do
			local key = part.id .. spot.path
			if seen[key] or not Fit.fits(base.id, spot.slot, part.id) then
				continue
			end
			seen[key] = true
			local new = fresh()
			local _, problem = Gunsmith.swap(
				new,
				if spot.holder then spot.holder.uid else new.uid,
				spot.slot.name,
				Inventory.new(part.id, uid())
			)
			if problem == nil then
				dump(new, part.id, part.kind, spot.path)
			end
		end
	end
end
fs.writeFile(out, table.concat(lines, "\n"))
print(#lines)
