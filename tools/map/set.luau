--!strict
-- Writes the place behind the menus (Shared/Menu/Set) for tools/map/render.py:
--   lune run tools/map/set <out folder> [figure]
-- With "figure" plain blocks stand where the soldier does. Prints the camera of
-- the main menu the way render.py takes it.
local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")

local harness = require("../../tests/harness")
local Guns = harness.shared("Guns")
local Set = harness.shared("Menu/Set")
local Soldier = harness.shared("Wear/Soldier")
local Stand = harness.shared("Menu/Stand")
local Surfaces = harness.shared("Map/Surfaces")

local sketch = Set.sketch()
if process.args[2] == "figure" then
	local pose = Stand.pose(Guns.get("ar556_sentry"), 0)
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
	local at = assert(pose.gun, "no gun").Position
	sketch:box(
		"steel",
		{ 40, 42, 44 },
		{ at.X - 0.2, at.Y - 0.2, at.Z - 0.2 },
		{ at.X + 0.2, at.Y + 0.2, at.Z + 0.2 }
	)
end
local eye = Set.camera(Set.MENU, 16 / 9)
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
		Set.MENU.field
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
