--!strict
-- What a person has on, as the short text that is put on their character so
-- every player can see it.
local Shapes = require("./Shapes")
local Types = require("../Items/Types")

local Worn = {}

-- Ids of everything with a model, parts on helmets too. Sorted, so the same
-- gear always gives the same text.
function Worn.list(item: Types.Item): { string }
	local ids = {}
	local function visit(parts: { [string]: Types.Item }?)
		for _, part in parts or {} do
			if Shapes.get(part.id) then
				table.insert(ids, part.id)
				visit(part.parts)
			end
		end
	end
	visit(item.parts)
	for _, id in item.stays or {} do
		table.insert(ids, id)
	end
	table.sort(ids)
	return ids
end

function Worn.write(ids: { string }): string
	return table.concat(ids, ",")
end

function Worn.read(text: string): { string }
	return if text == "" then {} else string.split(text, ",")
end

return Worn
