--!strict
-- Writes the first-person poses the game would show as JSON for render.py.
--
--   lune run tools/preview/poses.luau <gun id> <out.json> [uniform id]
local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")

local harness = require("../../tests/harness")
local Guns = harness.shared("Guns")
local GunPose = harness.shared("View/GunPose")
local GunParts = harness.shared("View/GunParts")
local ArmPose = harness.shared("View/ArmPose")
local Holds = harness.shared("View/Holds")

local Sleeve = harness.shared("View/Sleeve")
local Uniforms = harness.shared("Wear/Uniforms")

local id, out = process.args[1], process.args[2]
local uniform = process.args[3] or Uniforms.DEFAULT
assert(id and out, "usage: lune run tools/preview/poses.luau <gun id> <out.json>")
local gun = assert(Guns.get(id), `no gun {id}`)
local hold = Holds[gun.hold]

local function numbers(cf: any): { number }
	return { cf:GetComponents() }
end

local shots = {
	{ name = "hip" },
	{ name = "aim", aim = 1 },
	{ name = "raise", aim = 0.5 },
	{ name = "sprint", sprint = 1 },
	{ name = "wall", wall = 1 },
	{ name = "check", check = 1 },
}
for _, kind in { "loaded", "empty" } do
	for _, p in { 0.1, 0.2, 0.26, 0.34, 0.5, 0.6, 0.66, 0.8 } do
		table.insert(
			shots,
			{ name = `{kind}_{math.round(p * 100)}`, reload = { kind = kind, progress = p } } :: any
		)
	end
end

local frames = {}
for _, shot: any in shots do
	local pose = GunPose.solve(gun, {
		aim = shot.aim or 0,
		sprint = shot.sprint or 0,
		wall = shot.wall or 0,
		check = shot.check,
		reload = shot.reload,
	})
	local left = ArmPose.solve(
		hold.left.shoulder:Lerp(hold.leftAimed.shoulder, shot.aim or 0),
		pose.support,
		hold.left.pole:Lerp(hold.leftAimed.pole, shot.aim or 0)
	)
	local right = ArmPose.solve(hold.right.shoulder, pose.trigger, hold.right.pole)
	local moved = GunParts.solve(gun, {
		sinceShot = 10,
		boltOpen = shot.reload ~= nil and shot.reload.kind == "empty" and shot.reload.progress < 0.635,
		trigger = 0,
		mode = "auto",
		boltCatch = pose.boltCatch,
		charge = 0,
	})
	local parts = {}
	for name, cf in moved do
		parts[name] = numbers(cf)
	end
	local blocks, sleeves = {}, {}
	for side, arm: any in { Left = left, Right = right } do
		for _, which in { "upper", "fore" } do
			for _, piece in Sleeve.solve(uniform, side, which, arm[which]) do
				table.insert(sleeves, {
					name = piece.name,
					cframe = numbers(piece.cframe),
					size = { piece.size.X, piece.size.Y, piece.size.Z },
				})
			end
		end
	end
	for _, arm in { left, right } do
		for _, piece in { arm.upper, arm.fore } do
			table.insert(blocks, {
				cframe = numbers(piece.cframe),
				size = { piece.size.X, piece.size.Y, piece.size.Z },
			})
		end
	end
	table.insert(frames, {
		name = shot.name,
		fov = 70 * (1 + (gun.aimZoom - 1) * (shot.aim or 0)),
		gun = numbers(pose.gun),
		magazine = if pose.magazine then numbers(pose.magazine) else nil,
		parts = parts,
		blocks = blocks,
		sleeves = sleeves,
	})
	print(
		string.format(
			"%-10s left stretch %.2f  right stretch %.2f",
			shot.name,
			left.stretched,
			right.stretched
		)
	)
end
fs.writeFile(
	out,
	serde.encode("json", {
		gun = id,
		front = -gun.rig.min.Z,
		magazinePivot = {
			gun.rig.pivots.Magazine.X,
			gun.rig.pivots.Magazine.Y,
			gun.rig.pivots.Magazine.Z,
		},
		frames = frames,
	})
)
