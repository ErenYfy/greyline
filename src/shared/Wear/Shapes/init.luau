--!strict
-- Every worn item's measured model, by item id.
local Types = require("./Types")

local files: { { [string]: Types.Shape | string } } = {
	require("@self/Armor"),
	require("@self/Carriers"),
	require("@self/Head"),
	require("@self/HelmetParts"),
	require("@self/Helmets"),
	require("@self/Looks"),
	require("@self/Packs"),
	require("@self/Rigs"),
	require("@self/Uniforms"),
}

local byId: { [string]: Types.Shape } = {}
for _, file in files do
	for id, shape in file do
		-- A text is another colour of the item it names.
		byId[id] = if type(shape) == "string" then file[shape] :: Types.Shape else shape
	end
end

local Shapes = { all = byId }

function Shapes.get(id: string): Types.Shape?
	return byId[id]
end

-- How a helmet part sits on a helmet, nil if it doesn't go there. Colours of a
-- helmet take the same parts.
function Shapes.seat(helmet: string, part: string): Types.Seat?
	local host, shape = byId[helmet], byId[part]
	local fits = shape and shape.fits
	if fits == nil or host == nil then
		return nil
	end
	return fits[helmet] or (if host.colourOf then fits[host.colourOf] else nil)
end

return Shapes
