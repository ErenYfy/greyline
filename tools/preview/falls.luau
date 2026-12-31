--!strict
-- What Health/Collapse makes of a list of deaths, as JSON for falls.py, which lets
-- the bodies fall.
--
--   lune run tools/preview/falls.luau <out.json> <gun id> <zone>/<from>/<force>/<speed>/<crouch>/<roll> ...
local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")

local harness = require("../../tests/harness")
local BodyPose = harness.shared("View/BodyPose")
local Collapse = harness.shared("Health/Collapse")
local Guns = harness.shared("Guns")
local Soldier = harness.shared("Wear/Soldier")
local Vector3 = harness.Vector3

local FROM: { [string]: any } = {
	front = Vector3.new(0, 0, 1),
	back = Vector3.new(0, 0, -1),
	left = Vector3.new(1, 0, 0),
	right = Vector3.new(-1, 0, 0),
}
local gun = assert(Guns.get(process.args[2]))

local function list(v: any): { number }
	return { v.X, v.Y, v.Z }
end

-- The limits that change on the way down, twenty times a second.
local function opening(plan: any): any
	local all = {}
	for age = 0, Collapse.OPEN + 0.05, 0.05 do
		table.insert(
			all,
			{ Hip = Collapse.limits(plan, "Hip", age), Knee = Collapse.limits(plan, "Knee", age) }
		)
	end
	return all
end

local falls = {}
for i = 3, #process.args do
	local words = string.split(process.args[i], "/")
	local speed, crouch = tonumber(words[4]) :: number, tonumber(words[5]) :: number
	local plan = Collapse.plan({
		zone = if words[1] ~= "" then words[1] else nil,
		push = if FROM[words[2]] then FROM[words[2]] * tonumber(words[3]) else Vector3.zero,
		velocity = Vector3.new(0, 0, -speed),
		crouched = crouch > 0.5,
		prone = false,
		lean = 0,
		roll = tonumber(words[6]),
	})
	-- The server's own stance, which is what falls.
	local pose = BodyPose.solve({ gun = gun, low = if speed > 11 then 1 else 0, crouch = crouch, breath = 0 })
	local parts, starts = {}, {}
	local places = BodyPose.parts(pose)
	local hips = Vector3.new(0, -1, 0)
	for name, at in places do
		parts[name] = { at:GetComponents() }
		local fast, spin = Collapse.starts(plan, name, at.Position - hips)
		starts[name] = { speed = list(fast), spin = list(spin) }
	end
	local joints = {}
	for name, joint in BodyPose.JOINTS do
		joints[name] = { upper = joint[1], lower = joint[2], from = list(joint[3]), to = list(joint[4]) }
	end
	local frame = pose.gun and places.UpperTorso * pose.gun
	table.insert(falls, {
		name = plan.name,
		parts = parts,
		starts = starts,
		joints = joints,
		stiff = plan.stiff,
		limits = opening(plan),
		gun = if frame then { frame:GetComponents() } else nil,
		struck = words[1],
		push = if FROM[words[2]] then list(FROM[words[2]] * tonumber(words[3])) else { 0, 0, 0 },
	})
end
local body = {}
for name, size in Soldier.SIZES do
	body[name] = list(size)
end
body.HumanoidRootPart = { 2, 2, 1 }
fs.writeFile(
	process.args[1],
	serde.encode("json", {
		falls = falls,
		body = body,
		limits = Collapse.LIMITS,
		stiff = Collapse.STIFF,
		rests = Collapse.RESTS,
		pull = Collapse.PULL,
		heavy = Collapse.HEAVY,
	})
)
