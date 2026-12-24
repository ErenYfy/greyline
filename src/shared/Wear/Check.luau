--!strict
-- Finds what is wrong with an imported item model before anybody sees it on a
-- soldier: missing meshes, wrong size or direction, lost textures.
local Shapes = require("./Shapes")
local Soldier = require("./Soldier")

export type Found = { size: Vector3, textured: boolean }

local Check = {}

local ROUNDING = 0.02 -- studs

local function differs(a: Vector3, b: Vector3): boolean
	local off = a - b
	return math.max(math.abs(off.X), math.abs(off.Y), math.abs(off.Z)) > ROUNDING
end

function Check.problems(id: string, model: { [string]: Found }): { string }
	local shape = Shapes.get(id)
	if shape == nil then
		return { "not a worn item" }
	end
	local problems = {}
	for _, piece in shape.pieces do
		local found = model[piece.name]
		if found == nil then
			table.insert(problems, `{piece.name} is missing`)
			continue
		end
		if not found.textured then
			table.insert(problems, `{piece.name} has no texture`)
		end
		if differs(found.size, piece.size) then
			table.insert(problems, `{piece.name} is {found.size}, not {piece.size}`)
		end
	end
	return problems
end

-- Gear only fits the body it was made around.
function Check.body(sizes: { [string]: Vector3 }): { string }
	local problems = {}
	for name, size in Soldier.SIZES do
		if sizes[name] == nil then
			table.insert(problems, `{name} is missing`)
		elseif differs(sizes[name], size) then
			table.insert(problems, `{name} is {sizes[name]}, not {size}`)
		end
	end
	return problems
end

return Check
