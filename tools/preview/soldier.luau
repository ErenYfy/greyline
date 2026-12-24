--!strict
-- Works out where the game would put gear on the soldier, for soldier.py.
--
--   lune run tools/preview/soldier.luau <outfits.json> <out.json>
--
-- outfits.json: [{ "name": "...", "worn": ["item id", ...], "nightVisionDown": false, "visorDown": false }]
local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")

local harness = require("../../tests/harness")
local Fit = harness.shared("Wear/Fit")
local Soldier = harness.shared("Wear/Soldier")

local source, out = process.args[1], process.args[2]
assert(source and out, "usage: lune run tools/preview/soldier.luau <outfits.json> <out.json>")

local function numbers(v: any): { number }
	return { v.X, v.Y, v.Z }
end

local body = {}
for name, size in Soldier.SIZES do
	table.insert(body, { name = name, size = numbers(size), centre = numbers(Soldier.STANDING[name]) })
end
local outfits = {}
for _, outfit in serde.decode("json", fs.readFile(source)) do
	local meshes = {}
	for _, placed in Fit.solve(outfit.worn, outfit) do
		local at = harness.CFrame.new(Soldier.STANDING[placed.body]) * placed.offset
		table.insert(meshes, {
			item = placed.item,
			name = placed.name,
			body = placed.body,
			cframe = { at:GetComponents() },
			size = numbers(placed.size),
		})
	end
	table.insert(outfits, { name = outfit.name, meshes = meshes })
end
fs.writeFile(out, serde.encode("json", { body = body, outfits = outfits }))
