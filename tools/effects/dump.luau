--!strict
-- Writes what tools/effects/preview.py needs from the game's own rules as JSON:
--
--   lune run tools/effects/dump <out.json>
local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")

local harness = require("../../tests/harness")
local Cases = harness.shared("Effects/Cases")
local Guns = harness.shared("Guns")
local Impacts = harness.shared("Effects/Impacts")
local Muzzle = harness.shared("Effects/Muzzle")
local Pictures = harness.shared("Effects/Pictures")
local Recipes = harness.shared("Effects/Recipes")
local Strain = harness.shared("Effects/Strain")
local Surfaces = harness.shared("Map/Surfaces")

local gun = Guns.get("ar556_sentry")

local function numbers(v: any): { number }
	return { v.X, v.Y, v.Z }
end

local blasts = {}
for _, device in { "bare", "hider", "brake", "silencer" } do
	local copy = table.clone(gun)
	copy.device = device
	local blast = Muzzle.blast(copy, 0.45)
	local ways = {}
	for i, way in blast.ways do
		ways[i] = numbers(way.Unit)
	end
	blast.ways = ways
	blasts[device] = blast
end

local impacts = {}
for name, surface in Surfaces do
	impacts[name] = Impacts.of(surface.terrain or surface.base)
end

-- Under fire: six rifle bullets a second, two studs past the ear.
local strain = Strain.new()
local look = nil
for i = 1, 60 do
	if i % 10 == 0 then
		Strain.pass(strain, 2, 1)
	end
	look = Strain.step(strain, 1 / 60, 60)
end

fs.writeFile(
	process.args[1],
	serde.encode("json", {
		recipes = Recipes,
		puffs = Pictures.puffs,
		marks = Pictures.marks,
		blasts = blasts,
		impacts = impacts,
		case = Cases.of(gun.caliber),
		throw = numbers((Cases.throw(Cases.of(gun.caliber), 0.5, 0.5, 0.5))),
		muzzle = numbers(gun.rig.points.Muzzle),
		port = numbers(gun.rig.points.Port),
		strain = look,
	})
)
