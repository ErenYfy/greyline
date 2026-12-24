--!strict
-- Writes the first-person moves with a grenade or a melee weapon as JSON for
-- hands.py, straight from the code the game runs.
--
--   lune run tools/preview/hands.luau <item id> <out.json>
local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")

local harness = require("../../tests/harness")
local ArmPose = harness.shared("View/ArmPose")
local Grenades = harness.shared("Grenades")
local HandPose = harness.shared("View/HandPose")
local Melee = harness.shared("Melee")

local id, out = process.args[1], process.args[2]
assert(id and out, "usage: lune run tools/preview/hands.luau <item id> <out.json>")

local frames = {}

local function numbers(cf: any): { number }
	return { cf:GetComponents() }
end

local function add(name: string, pose: any, lever: boolean)
	local blocks = {}
	for _, side in { { HandPose.LEFT, pose.left }, { HandPose.RIGHT, pose.right } } do
		if side[2] then
			local arm = ArmPose.solve(side[1].shoulder, side[2], side[1].pole)
			for _, piece in { arm.upper, arm.fore } do
				table.insert(blocks, {
					cframe = numbers(piece.cframe),
					size = { piece.size.X, piece.size.Y, piece.size.Z },
				})
			end
		end
	end
	table.insert(frames, {
		name = name,
		item = numbers(pose.item),
		ring = pose.ring,
		leftRing = if pose.leftRing then numbers(pose.leftRing) else nil,
		lever = lever,
		blocks = blocks,
	})
end

local grenade, weapon = Grenades.get(id), Melee.get(id)
if grenade then
	for _, p in { 0.25, 0.5, 0.7, 0.85, 1 } do
		add(`pull_{math.round(p * 100)}`, HandPose.pull(p, grenade.middle), true)
	end
	for _, toss in { false, true } do
		for _, p in { 0.16, 0.3, 0.45 } do
			add(
				`{if toss then "toss" else "throw"}_{math.round(p * 100)}`,
				HandPose.throw(p, grenade.middle, toss),
				true
			)
		end
	end
elseif weapon then
	for name, attack in { quick = weapon.quick, heavy = weapon.heavy } do
		for _, p in { 0.1, 0.2, 0.28, 0.36, 0.42, 0.56, 0.75 } do
			add(
				`{name}_{math.round(p * 100)}`,
				HandPose.swing(attack.move, p, weapon.points, weapon.twoHands),
				true
			)
		end
	end
else
	error(`no grenade or melee weapon {id}`)
end
fs.writeFile(out, serde.encode("json", { item = id, tip = weapon ~= nil, frames = frames }))
