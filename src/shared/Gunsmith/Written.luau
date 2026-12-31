--!strict
-- A gun and what is on it in one line of text, for an attribute that everybody
-- can read: how it looks and is held, but not what is loaded.
local ItemTypes = require("../Items/Types")

type Item = ItemTypes.Item

local Written = {}

-- In the menus somebody has the first of these in the hands.
Written.HELD = { "primary", "secondary", "holster" }

local function list(item: Item, path: string, into: { string })
	for slot, part in item.parts or {} do
		local way = path .. slot
		table.insert(into, `{way}={part.id}`)
		list(part, `{way}>`, into)
	end
end

function Written.write(item: Item): string
	local lines: { string } = {}
	list(item, "", lines)
	table.sort(lines) -- what a part is on comes before the part
	return table.concat({ item.id, table.unpack(lines) }, ";")
end

function Written.read(text: string): Item
	local lines = string.split(text, ";")
	local item: Item = { uid = "seen", id = lines[1] }
	for i = 2, #lines do
		local pair = string.split(lines[i], "=")
		local on, way = item, string.split(pair[1], ">")
		for j = 1, #way - 1 do
			on = (on.parts :: { [string]: Item })[way[j]]
		end
		local parts: { [string]: Item } = on.parts or {}
		parts[way[#way]] = { uid = `seen{i}`, id = pair[2] }
		on.parts = parts
	end
	return item
end

return Written
