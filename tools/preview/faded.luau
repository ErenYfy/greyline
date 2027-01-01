--!strict
-- Which parts fade while aiming, for rows of builds.luau: lune run tools/preview/faded <rows> <boxes.json> <out>
-- boxes.json has the corners of every mesh of a part, in the part's own space.
local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")
local harness = require("../../tests/harness")
local InTheWay = harness.shared("View/InTheWay")
local CFrame, Vector3 = harness.CFrame, harness.Vector3

local boxes: any = serde.decode("json", fs.readFile(process.args[2]))
local lines = {}
for _, line in string.split(fs.readFile(process.args[1]), "\n") do
	if line == "" then
		continue
	end
	local row: any = serde.decode("json", line)
	local found = {}
	if not row.broken then
		local own = {}
		for _, part in row.parts or {} do
			for name, box in boxes[part.id] or {} do
				local low, high = Vector3.new(table.unpack(box[1])), Vector3.new(table.unpack(box[2]))
				local out = if name == "SightFront"
					then CFrame.new(0, 0, -(part.stretch or 0))
					else CFrame.new()
				local at = CFrame.new(table.unpack(part.frame)) * out * CFrame.new((low + high) / 2)
				table.insert(own, { at = at, size = high - low, id = part.id })
			end
		end
		local points = {
			RearAperture = Vector3.new(table.unpack(row.rear)),
			FrontPost = Vector3.new(table.unpack(row.front)),
		}
		for id in InTheWay.parts({ optic = row.optic, rig = { points = points } }, own) do
			table.insert(found, id)
		end
	end
	table.insert(lines, serde.encode("json", found))
end
fs.writeFile(process.args[3], table.concat(lines, "\n") .. "\n")
