--!strict
-- The clothes a player can pick. They only change how you look.
-- `enemy` is what only they wear: it can't be picked.
export type Uniform = { id: string, group: string, name: string, enemy: boolean? }

local Uniforms = {}

Uniforms.DEFAULT = "uniform_combat_multi"

Uniforms.list = {
	{ id = "uniform_combat_multi", group = "Combat", name = "Veldt" },
	{ id = "uniform_combat_ranger", group = "Combat", name = "Ranger Green" },
	{ id = "uniform_combat_tan", group = "Combat", name = "Tan" },
	{ id = "uniform_combat_black", group = "Combat", name = "Black" },
	{ id = "uniform_combat_aor", group = "Combat", name = "Desert Digital" },
	{ id = "uniform_field_wood", group = "Field", name = "Woodland" },
	{ id = "uniform_field_olive", group = "Field", name = "Olive" },
	{ id = "uniform_field_flora", group = "Field", name = "Flora" },
	{ id = "uniform_field_emr", group = "Field", name = "Mossgrid" },
	{ id = "uniform_field_pixel", group = "Field", name = "Pixel" },
	{ id = "uniform_field_ucp", group = "Field", name = "Ashgrid" },
	{ id = "uniform_field_desert", group = "Field", name = "Desert" },
	{ id = "uniform_drifter_hoodie", group = "Street", name = "Hoodie and Jeans" },
	{ id = "uniform_drifter_tracksuit", group = "Street", name = "Tracksuit" },
	{ id = "uniform_drifter_work", group = "Street", name = "Work Clothes" },
	{ id = "uniform_drifter_hoodie_b", group = "Street", name = "Brown Hoodie and Jeans" },
	{ id = "uniform_drifter_tracksuit_b", group = "Street", name = "Grey Tracksuit" },
	{ id = "uniform_drifter_work_b", group = "Street", name = "Grey Work Clothes" },
	{ id = "uniform_miner", group = "Street", name = "Miner" },
	{ id = "uniform_miner_br", group = "Street", name = "Brown Miner" },
	{ id = "uniform_miner_or", group = "Street", name = "Orange Miner" },
	{ id = "uniform_mole", group = "Street", name = "Sackcloth Coat", enemy = true },
	{ id = "uniform_nightshift", group = "Street", name = "Night Shift" },
	{ id = "uniform_foreman", group = "Street", name = "Foreman's Coat", enemy = true },
	{ id = "uniform_cordon_coat", group = "Street", name = "Cordon Coat", enemy = true },
	{ id = "uniform_cordon_coat_gy", group = "Street", name = "Grey Cordon Coat", enemy = true },
} :: { Uniform }

function Uniforms.has(id: unknown): boolean
	for _, uniform in Uniforms.list do
		if uniform.id == id and not uniform.enemy then
			return true
		end
	end
	return false
end

-- What a save says, or the usual one when that is gone or never was.
function Uniforms.pick(saved: string?): string
	return if saved and Uniforms.has(saved) then saved else Uniforms.DEFAULT
end

return Uniforms
