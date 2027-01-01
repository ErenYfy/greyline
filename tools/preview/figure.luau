--!strict
-- Works out where the soldier of the menus (Menu/Stand) and everything they
-- wear go, for figure.py.
--
--   lune run tools/preview/figure.luau <out.json> <gun id or -> <worn+worn+...>
local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")

local harness = require("../../tests/harness")
local Fit = harness.shared("Wear/Fit")
local Guns = harness.shared("Guns")
local Size = harness.shared("Guns/Size")
local Soldier = harness.shared("Wear/Soldier")
local Stand = harness.shared("Menu/Stand")

local out, gun, worn = process.args[1], process.args[2], process.args[3]
assert(
	out and gun and worn,
	"usage: lune run tools/preview/figure.luau <out.json> <gun id or -> <worn+worn+...>"
)

local back = Stand.place:Inverse()
local pose = Stand.pose(if gun == "-" then nil else assert(Guns.get(gun)), 0)
local function numbers(v: any): { number }
	return { v.X, v.Y, v.Z }
end
local body, meshes = {}, {}
for name, size in Soldier.SIZES do
	table.insert(
		body,
		{ name = name, size = numbers(size), cframe = { (back * pose.parts[name]):GetComponents() } }
	)
end
for _, placed in Fit.solve(string.split(worn, "+"), {}) do
	table.insert(meshes, {
		item = placed.item,
		name = placed.name,
		cframe = { (back * pose.parts[placed.body] * placed.offset):GetComponents() },
		size = numbers(placed.size),
	})
end
fs.writeFile(
	out,
	serde.encode("json", {
		body = body,
		meshes = meshes,
		gun = if pose.gun
			then { id = gun, scale = Size.SCALE, cframe = { (back * pose.gun):GetComponents() } }
			else nil,
	})
)
