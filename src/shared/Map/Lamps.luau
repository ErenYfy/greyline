--!strict
-- What the lamps standing and hanging outside light up. Every such model gets
-- its light by itself, so nobody can place a lamp and forget it. They are off by
-- day; Sky.dark says when they are on.
local Sketch = require("./Sketch")

type Shine = {
	at: { number }, -- in the model's own space
	range: number,
	bright: number,
	colour: Sketch.Colour,
	cone: number?,
}

local WARM: Sketch.Colour = { 255, 214, 160 }
local WHITE: Sketch.Colour = { 255, 236, 208 }

local Lamps = {}

-- A mast's light would fall off long before the ground, so it starts halfway down.
Lamps.shine = {
	street_lamp = { { at = { 0, 15.8, 0 }, range = 50, bright = 1.5, colour = WARM } },
	lamp_post = { { at = { 0, 25.4, 5.8 }, range = 56, bright = 2.6, colour = WARM, cone = 140 } },
	wall_lamp = { { at = { 0, -0.4, 1.2 }, range = 24, bright = 0.9, colour = WARM } },
	search_light = { { at = { 0, 4.6, 9 }, range = 46, bright = 1.6, colour = WHITE } },
	flood_mast = {
		{ at = { 0, 26, 14 }, range = 60, bright = 2.2, colour = WHITE },
		{ at = { 0, 26, -14 }, range = 60, bright = 2.2, colour = WHITE },
	},
} :: { [string]: { Shine } }

-- The lights of all lamp models in a sketch, in the world.
function Lamps.of(sketch: Sketch.Sketch): { Sketch.Light }
	local found: { Sketch.Light } = {}
	for _, piece in sketch.pieces do
		for _, shine in if piece.kind == "prop" then Lamps.shine[piece.id] or {} else {} do
			local a, scale = math.rad(piece.turn[2]), piece.size[1]
			local x, z = shine.at[1] * scale, shine.at[3] * scale
			table.insert(found, {
				at = {
					piece.at[1] + x * math.cos(a) + z * math.sin(a),
					piece.at[2] + shine.at[2] * scale,
					piece.at[3] - x * math.sin(a) + z * math.cos(a),
				},
				range = shine.range,
				bright = shine.bright,
				colour = shine.colour,
				cone = shine.cone,
			})
		end
	end
	return found
end

return Lamps
