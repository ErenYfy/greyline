--!strict
-- Works out how soldiers with different guns stand next to each other, for lineup.py.
--
--   lune run tools/preview/lineup.luau <lineup.json> <out.json> [gun scale]
--
-- lineup.json: [{ "gun": "<id>", "worn": ["<item id>", ...], "how": "low|aim|run|menu", "x": 0, "turn": 0 }]
local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")

local harness = require("../../tests/harness")
local BodyMotion = harness.shared("View/BodyMotion")
local BodyPose = harness.shared("View/BodyPose")
local Fit = harness.shared("Wear/Fit")
local Guns = harness.shared("Guns")
local Movement = harness.shared("Movement")
local Size = harness.shared("Guns/Size")
local Soldier = harness.shared("Wear/Soldier")
local Stand = harness.shared("Menu/Stand")
local CFrame, Vector3 = harness.CFrame, harness.Vector3

local source, out, scale = process.args[1], process.args[2], tonumber(process.args[3])
assert(source and out, "usage: lune run tools/preview/lineup.luau <lineup.json> <out.json> [gun scale]")
Size.SCALE = scale or Size.SCALE

local function numbers(v: any): { number }
	return { v.X, v.Y, v.Z }
end

local function posed(one: any): ({ [string]: any }, any)
	local gun = assert(Guns.get(one.gun), one.gun)
	if one.how == "menu" then
		local pose = Stand.pose(gun, 0)
		local back = (Stand.place * CFrame.new(0, BodyPose.HEIGHT, 0) * CFrame.Angles(0, math.pi, 0)):Inverse()
		local parts = {}
		for name, at in pose.parts do
			parts[name] = back * at
		end
		return parts, back * pose.gun
	end
	local motion = BodyMotion.new()
	local pose
	for _ = 1, 240 do
		pose = BodyMotion.step(motion, {
			velocity = if one.how == "run" then Vector3.new(0, 0, -Movement.SPRINT) else Vector3.zero,
			turned = 0,
			crouch = 0,
			prone = false,
			lean = 0,
			aside = 0,
			pitch = 0,
			gun = Size.gun(gun),
			low = one.how ~= "aim",
			stow = false,
		}, 1 / 120)
	end
	local parts = BodyPose.parts(pose)
	return parts, parts.UpperTorso * pose.gun
end

local people = {}
for _, one in serde.decode("json", fs.readFile(source)) do
	local parts, gun = posed(one)
	local body, meshes = {}, {}
	for name, size in Soldier.SIZES do
		table.insert(body, { name = name, size = numbers(size), cframe = { parts[name]:GetComponents() } })
	end
	for _, placed in Fit.solve(one.worn, {}) do
		table.insert(meshes, {
			item = placed.item,
			name = placed.name,
			cframe = { (parts[placed.body] * placed.offset):GetComponents() },
			size = numbers(placed.size),
		})
	end
	table.insert(people, {
		x = one.x,
		turn = one.turn,
		body = body,
		meshes = meshes,
		gun = { id = one.gun, scale = Size.SCALE, cframe = { gun:GetComponents() } },
	})
end
fs.writeFile(out, serde.encode("json", people))
