--!strict
-- Writes the place behind the menus (Shared/Menu/Set) for tools/map/render.py:
--   lune run tools/map/set <out folder> [figure [home | gunsmith | <trader> [talk]]]
-- With "figure" plain blocks stand where the soldier does. "home" is
-- the place after a raid, a trader's name their stall. Prints the camera the way render.py takes it.
local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")

local harness = require("../../tests/harness")
local Guns = harness.shared("Guns")
local Set = harness.shared("Menu/Set")
local Soldier = harness.shared("Wear/Soldier")
local Stand = harness.shared("Menu/Stand")
local Surfaces = harness.shared("Map/Surfaces")

local trader = if process.args[3] ~= "home" then process.args[3] else nil
local home = process.args[3] ~= nil
local shot = if trader
	then (if process.args[4] == "talk" then Set.TALK else Set.TRADE)
	elseif home then Set.HOME
	else Set.MENU
local shop = trader == "gunsmith"
local sketch = if shop then Set.workshop() else Set.sketch(home)
if trader and not shop then
	local stall = Set.stall(trader)
	table.move(stall.pieces, 1, #stall.pieces, #sketch.pieces + 1, sketch.pieces)
	table.move(stall.lights, 1, #stall.lights, #sketch.lights + 1, sketch.lights)
end
if process.args[2] == "figure" then
	local pose = if trader then Stand.trade(0) else Stand.pose(Guns.get("ar556_sentry"), 0)
	for name, size in Soldier.SIZES do
		local at = pose.parts[name]
		local x, y, z = at:ToOrientation()
		table.insert(sketch.pieces, {
			kind = "box",
			id = "cloth",
			colour = if name == "Head" then { 190, 145, 115 } else { 92, 92, 76 },
			at = { at.X, at.Y, at.Z },
			turn = { math.deg(x), math.deg(y), math.deg(z) },
			size = { size.X, size.Y, size.Z },
			clear = 0,
			solid = true,
		})
	end
	local at = if pose.gun then pose.gun.Position else harness.Vector3.new(0, -5, 0)
	sketch:box(
		"steel",
		{ 40, 42, 44 },
		{ at.X - 0.2, at.Y - 0.2, at.Z - 0.2 },
		{ at.X + 0.2, at.Y + 0.2, at.Z + 0.2 }
	)
end
if home and not trader then
	-- Boxes about as big as real finds.
	local Spread = harness.shared("View/Spread")
	local sizes = {}
	for _, size in
		{ { 3.4, 1 }, { 1.4, 1.2 }, { 1, 0.8 }, { 0.9, 0.6 }, { 0.8, 0.8 }, { 0.8, 0.4 }, { 0.8, 0.5 } }
	do
		table.insert(sizes, { w = size[1], d = size[2] })
		table.insert(sizes, { w = size[1] * 0.8, d = size[2] * 0.8 })
	end
	local t = Set.TABLE
	for i, spot in Spread.lay(sizes, t.w - 0.3, t.d - 0.2) do
		if spot then
			local x, z, w, d =
				t.x + spot.x,
				t.z + spot.z,
				math.max(sizes[i].w, sizes[i].d) / 2,
				math.min(sizes[i].w, sizes[i].d) / 2
			sketch:box(
				"steel",
				{ 60 + i * 9, 80, 200 - i * 9 },
				{ x - w, t.y + 0.07, z - d },
				{ x + w, t.y + 0.35, z + d }
			)
		end
	end
end
local eye = if shop then harness.CFrame.new() else Set.camera(shot, 16 / 9)
local to = eye * harness.Vector3.new(0, 0, -10)
print(
	string.format(
		"menu=%.2f,%.2f,%.2f:%.2f,%.2f,%.2f:%d:in",
		eye.X,
		eye.Y,
		eye.Z,
		to.X,
		to.Y,
		to.Z,
		if shop then 24 else shot.field
	)
)
fs.writeFile(
	`{process.args[1]}/Set.json`,
	serde.encode("json", {
		pieces = sketch.pieces,
		origin = { 0, 0, 0 },
		marks = {},
		lights = sketch.lights,
		middle = { 0, 0 },
		surfaces = Surfaces,
		inside = true,
		dark = false,
	})
)
