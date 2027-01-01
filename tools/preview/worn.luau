--!strict
-- Every pairing of worn gear the game allows, with where each mesh goes, for
-- measuring what floats or goes through what.
--
--     lune run tools/preview/worn <out.jsonl>
local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")
local harness = require("../../tests/harness")

local Fit = harness.shared("Wear/Fit")
local Rules = harness.shared("Wear/Rules")
local Shapes = harness.shared("Wear/Shapes")

local out = process.args[1]
assert(out, "lune run tools/preview/worn <out.jsonl>")

local kinds: { [string]: { string } } = {}
for id, shape in Shapes.all do
	-- Colours of one model sit the same.
	local same = shape.colourOf
	if same == nil then
		kinds[shape.kind] = kinds[shape.kind] or {}
		table.insert(kinds[shape.kind], id)
	end
end
for _, list in kinds do
	table.sort(list)
end

local lines: { string } = {}
local function dump(set: string, ids: { string }, pose: any?)
	local worn: { string } = {}
	for _, id in ids do
		if Rules.clash(worn, id) then
			return
		end
		table.insert(worn, id)
	end
	local pieces = {}
	local seen: { [string]: boolean } = {}
	for i, piece in Fit.solve(worn, pose) do
		local a = { piece.offset:GetComponents() }
		seen[piece.item] = true
		pieces[i] = {
			i = piece.item,
			n = piece.name,
			b = piece.body,
			c = a,
			s = { piece.size.X, piece.size.Y, piece.size.Z },
		}
	end
	for _, id in ids do
		if not seen[id] then
			return -- a helmet part that doesn't go on this helmet
		end
	end
	local down = pose ~= nil and (pose.visorDown or pose.nightVisionDown) or false
	table.insert(lines, serde.encode("json", { set = set, ids = ids, down = down, pieces = pieces }))
end

local DOWN = { visorDown = true, nightVisionDown = true }
local small = {}
for _, kind in { "face", "eyes", "headset" } do
	for _, id in kinds[kind] do
		table.insert(small, id)
	end
end
local covers = table.clone(kinds.helmet)
for _, id in kinds.hat do
	table.insert(covers, id)
end
for _, a in small do
	dump("one", { a })
	for _, b in small do
		if a < b then
			dump("two", { a, b })
		end
	end
end
for _, cover in covers do
	dump("one", { cover })
	for _, a in small do
		dump("cover", { cover, a })
	end
	for _, part in kinds.hp do
		local shape = Shapes.get(part)
		if shape.mount == nil then
			for _, pose in if shape.hinge then { {}, DOWN } else { {} } do
				dump("part", { cover, part }, pose)
				for _, a in small do
					dump("part3", { cover, part, a }, pose)
				end
			end
		else
			for _, pose in { {}, DOWN } do
				dump("night", { cover, shape.mount, part }, pose)
				for _, a in small do
					dump("night3", { cover, shape.mount, part, a }, pose)
				end
			end
		end
	end
end
local vests: { string } = {}
for _, kind in { "armor", "carrier", "rig" } do
	for _, id in kinds[kind] do
		dump("one", { id })
		if kind ~= "rig" then
			table.insert(vests, id)
		end
	end
end
for _, rig in kinds.rig do
	for _, vest in vests do
		dump("vest-rig", { vest, rig })
	end
end
for _, pack in kinds.pack do
	dump("one", { pack })
	for _, vest in vests do
		dump("vest-pack", { vest, pack })
	end
	for _, rig in kinds.rig do
		dump("rig-pack", { rig, pack })
	end
end
fs.writeFile(out, table.concat(lines, "\n") .. "\n")
print(#lines)
