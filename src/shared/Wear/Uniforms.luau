--!strict
-- The clothes a player can pick. They only change how you look.
local Shapes = require("./Shapes")

export type Uniform = { id: string, name: string }

local Uniforms = {}

Uniforms.DEFAULT = "uniform_combat_multi"

Uniforms.list = {
	{ id = "uniform_combat_multi", name = "Combat, Veldt" },
	{ id = "uniform_combat_ranger", name = "Combat, Ranger Green" },
	{ id = "uniform_combat_tan", name = "Combat, Tan" },
	{ id = "uniform_combat_black", name = "Combat, Black" },
	{ id = "uniform_combat_aor", name = "Combat, Desert Digital" },
	{ id = "uniform_field_wood", name = "Field, Woodland" },
	{ id = "uniform_field_olive", name = "Field, Olive" },
	{ id = "uniform_field_flora", name = "Field, Flora" },
	{ id = "uniform_field_emr", name = "Field, Mossgrid" },
	{ id = "uniform_field_pixel", name = "Field, Pixel" },
	{ id = "uniform_field_ucp", name = "Field, Ashgrid" },
	{ id = "uniform_field_desert", name = "Field, Desert" },
	{ id = "uniform_drifter_hoodie", name = "Hoodie and Jeans" },
	{ id = "uniform_drifter_tracksuit", name = "Tracksuit" },
	{ id = "uniform_drifter_work", name = "Work Clothes" },
} :: { Uniform }

function Uniforms.has(id: unknown): boolean
	for _, uniform in Uniforms.list do
		if uniform.id == id then
			return true
		end
	end
	return false
end

-- What a save says, or the usual one when that is gone or never was.
function Uniforms.pick(saved: string?): string
	return if saved and Uniforms.has(saved) then saved else Uniforms.DEFAULT
end

-- Main colours of the jacket and the trousers, as hex.
function Uniforms.colours(id: string): (string, string)
	local shape = Shapes.get(id)
	local tint: { [string]: string } = (shape and shape.tint) or {}
	return tint.LeftUpperArm or "565a42", tint.LeftUpperLeg or "565a42"
end

return Uniforms
