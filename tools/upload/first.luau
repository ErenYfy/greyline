--!strict
-- Lists what the first look needs (Shared/Raid/FirstLook), for plan.py --first:
--
--   lune run tools/upload/first.luau <out>.json
local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")

local harness = require("../../tests/harness")
local FirstLook = harness.shared("Raid/FirstLook")
local Inventory = harness.shared("Inventory")
local Map = harness.shared("Map")
local Props = harness.shared("Map/Props")
local Surfaces = harness.shared("Map/Surfaces")

assert(process.args[1], "usage: lune run tools/upload/first.luau <out>.json")

-- Shots, handling, and a few steps and hits: few enough for an account without
-- an ID check.
local SOUNDS =
	{ "guns/ar556/", "guns/handling/ar/", "steps/concrete_", "impacts/concrete_", "impacts/metal_" }

local uid = 0
local soldier = FirstLook.soldier(function()
	uid += 1
	return tostring(uid)
end)

local found: { [string]: { [string]: boolean } } = { items = {}, props = {}, surfaces = {}, overlays = {} }
found.items[FirstLook.UNIFORM] = true
Inventory.walk(soldier, function(item)
	found.items[item.id] = true
	for _, round in item.rounds or {} do
		found.items[round] = true
	end
	return false
end)
for _, area in Map.areas do
	if area.zone == FirstLook.ZONE then
		for _, piece in area.build().pieces do
			local list = if piece.kind == "prop"
				then found.props
				elseif piece.kind == "overlay" then found.overlays
				elseif piece.kind == "box" then found.surfaces
				else nil
			if list then
				list[piece.id] = true
			end
			-- A tree has a second, light model for further away.
			if piece.kind == "prop" and Props[`{piece.id}_far`] then
				found.props[`{piece.id}_far`] = true
			end
		end
	end
end
-- What grows on the ground (Client/Grass).
found.props.grass_a, found.props.grass_b = true, true
for name, surface in Surfaces do
	if surface.terrain then
		found.surfaces[name] = true
	end
end

local out: { [string]: { string } } = { sounds = SOUNDS }
for name, set in found do
	local list = {}
	for id in set do
		if string.sub(id, 1, 1) ~= "@" then
			table.insert(list, id)
		end
	end
	table.sort(list)
	out[name] = list
end
fs.writeFile(process.args[1], serde.encode("json", out, true))
print(`{#out.items} items, {#out.props} props, {#out.surfaces} surfaces`)
