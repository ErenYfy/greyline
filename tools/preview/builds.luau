--!strict
-- Built guns as numbers, for tools/gun-look/builds.py, which looks for parts that
-- float, sink into each other or stand in the way:
--   lune run tools/preview/builds <out.jsonl> <first gun> <last gun> <random builds per gun>
-- One line for every gun with every part that goes on it as it comes, then mixed builds.
local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")
local harness = require("../../tests/harness")
local ArmPose = harness.shared("View/ArmPose")
local Fit = harness.shared("Gunsmith/Fit")
local GunPose = harness.shared("View/GunPose")
local Guns = harness.shared("Guns")
local Gunsmith = harness.shared("Gunsmith")
local Inventory = harness.shared("Inventory")
local Parts = harness.shared("Gunsmith/Parts")
local Reloads = harness.shared("View/Reloads")
local Size = harness.shared("Guns/Size")

local out = process.args[1]
local from, to = tonumber(process.args[2]) or 1, tonumber(process.args[3]) or #Guns.list
local mixed = tonumber(process.args[4]) or 0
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
local lines: { string } = {}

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
	local row: any =
		{ gun = item.id, part = part, kind = kind, path = path, scale = scale, hold = gun.hold, poses = {} }
	local inputs: { [string]: any } =
		{ hip = { aim = 0, sprint = 0, wall = 0 }, aim = { aim = 1, sprint = 0, wall = 0 } }
	local moves = Reloads[gun.reload] and Reloads[gun.reload].loaded
	if moves and moves.carry then
		inputs.reload =
			{ aim = 0, sprint = 0, wall = 0, reload = { kind = "loaded", progress = moves.carry[1] + 0.02 } }
	end
	for name, input in inputs do
		local pose = GunPose.solve(gun, input)
		local arms = {}
		for side, arm in
			{
				Left = ArmPose.solve(
					pose.left.shoulder,
					pose.support,
					pose.left.pole,
					pose.left.back,
					pose.left.wide
				),
				Right = ArmPose.solve(
					pose.right.shoulder,
					pose.trigger,
					pose.right.pole,
					pose.right.back,
					pose.right.wide
				),
			}
		do
			arms[side] = { at = numbers(arm.fore.cframe), size = v(arm.fore.size) }
			arms[side .. "upper"] = { at = numbers(arm.upper.cframe), size = v(arm.upper.size) }
		end
		row.poses[name] = {
			gun = numbers(pose.gun),
			arms = arms,
			support = v(pose.support),
			trigger = v(pose.trigger),
			magazine = if pose.magazine
				then numbers(pose.magazine * harness.CFrame.new(-gun.rig.pivots.Magazine))
				else nil,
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
		row.parts[i] = {
			id = on.id,
			kind = on.kind,
			path = on.path,
			frame = numbers(on.frame),
			without = without,
			stretch = on.stretch,
		}
	end
	local points = gun.rig.points
	row.rear, row.front, row.muzzle = v(points.RearAperture), v(points.FrontPost), v(points.Muzzle)
	row.optic, row.field = gun.optic, gun.aimZoom
	table.insert(lines, serde.encode("json", row))
end

local function put(gun: any, spot: any, id: string): boolean
	local _, problem = Gunsmith.swap(gun, spot.holder.uid, spot.slot.name, Inventory.new(id, uid()))
	return problem == nil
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
	for _, spot in Fit.spots(gun) do
		for _, part in Parts.list do
			if spot.closed or not Fit.fits(base.id, spot.slot, part.id) then
				continue
			end
			local new = fresh()
			if put(new, spot, part.id) then
				dump(new, part.id, part.kind, spot.path)
			end
		end
	end
	math.randomseed(i)
	for n = 1, mixed do
		local new = fresh()
		for _ = 1, math.random(6, 22) do
			local spots = Fit.spots(new)
			local spot = spots[math.random(1, #spots)]
			if spot.closed then
				continue
			end
			local fitting = {}
			for _, part in Parts.list do
				if Fit.fits(base.id, spot.slot, part.id) then
					table.insert(fitting, part.id)
				end
			end
			if #fitting > 0 then
				put(new, spot, fitting[math.random(1, #fitting)])
			end
		end
		dump(new, `mixed {n}`, "mixed", "")
	end
end
fs.writeFile(out, table.concat(lines, "\n"))
print(#lines)
