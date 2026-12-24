--!strict
-- What can't be worn together, worked out from the models. That an armored rig
-- fills the armor slot is an inventory rule and lives there.
local Shapes = require("./Shapes")
local Types = require("./Types")

local Rules = {}

local function names(clashes: { string }?, id: string, shape: Types.Shape): boolean
	return clashes ~= nil and (table.find(clashes, id) ~= nil or table.find(clashes, shape.kind) ~= nil)
end

local function blocked(a: Types.Shape, b: Types.Shape): boolean
	return (a.ears == true and b.kind == "headset") or (a.face == true and b.sticksOut == true)
end

-- The worn item that is in the way of `id`, or nil. `worn` has the ids of
-- everything on the person, helmet parts too, without what `id` replaces.
function Rules.clash(worn: { string }, id: string): string?
	local new = Shapes.get(id)
	if new == nil then
		return nil
	end
	for _, other in worn do
		local shape = Shapes.get(other)
		if
			shape
			and (
				blocked(shape, new)
				or blocked(new, shape)
				or names(new.clashes, other, shape)
				or names(shape.clashes, id, new)
			)
		then
			return other
		end
	end
	return nil
end

return Rules
