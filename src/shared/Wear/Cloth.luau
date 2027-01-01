--!strict
-- Which pieces of worn gear are cloth. A model that only has a colour picture is
-- as smooth as plastic, and creased trousers shine like metal foil then.
local Shapes = require("./Shapes")

local Cloth = {}

local SOFT =
	{ "Fabric", "Webbing", "Cloth", "Hat", "Hood", "Band", "Knot", "Rope", "Strap", "Straps", "Cover", "Net" }
-- Rubber and oilskin shine a bit when it's wet out.
local SMOOTH = { "^uniform_cordon_coat", "^hat_cordon_hood", "^face_grimwald_gp5" }

local soft: { [string]: boolean } = {}
for _, word in SOFT do
	soft[word] = true
end

function Cloth.is(id: string, name: string): boolean
	for _, pattern in SMOOTH do
		if string.find(id, pattern) then
			return false
		end
	end
	local shape = Shapes.get(id)
	if shape == nil then
		return false
	elseif shape.kind == "uniform" then
		return true
	end
	for word in string.gmatch(name, "%a+") do
		if soft[word] then
			return true
		end
	end
	return false
end

return Cloth
