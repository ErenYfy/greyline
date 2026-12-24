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
	bulb: { number }?, -- where to shoot it, when that is far from `at`
}

local WARM: Sketch.Colour = { 255, 214, 160 }
local WHITE: Sketch.Colour = { 255, 236, 208 }

local Lamps = {}

-- A mast's light would fall off long before the ground, so it starts halfway down.
Lamps.shine = {
	street_lamp = { { at = { 0, 15.8, 0 }, range = 50, bright = 1.5, colour = WARM } },
	lamp_post = { { at = { 0, 25.4, 5.8 }, range = 56, bright = 2.6, colour = WARM, cone = 140 } },
	wall_lamp = { { at = { 0, -0.4, 1.2 }, range = 24, bright = 0.9, colour = WARM } },
	search_light = { { at = { 0, 4.6, 9 }, range = 46, bright = 1.6, colour = WHITE, bulb = { 0, 5, 1 } } },
	flood_mast = {
		{ at = { 0, 26, 14 }, range = 60, bright = 2.2, colour = WHITE, bulb = { 0, 40.2, 1 } },
		{ at = { 0, 26, -14 }, range = 60, bright = 2.2, colour = WHITE, bulb = { 0, 40.2, -1 } },
	},
} :: { [string]: { Shine } }

-- A place in a model's own space, in the world.
local function placed(piece: Sketch.Piece, at: { number }): { number }
	local a, scale = math.rad(piece.turn[2]), piece.size[1]
	local x, z = at[1] * scale, at[3] * scale
	return {
		piece.at[1] + x * math.cos(a) + z * math.sin(a),
		piece.at[2] + at[2] * scale,
		piece.at[3] - x * math.sin(a) + z * math.cos(a),
	}
end

-- The lights of all lamp models in a sketch, in the world.
function Lamps.of(sketch: Sketch.Sketch): { Sketch.Light }
	local found: { Sketch.Light } = {}
	for _, piece in sketch.pieces do
		for _, shine in if piece.kind == "prop" then Lamps.shine[piece.id] or {} else {} do
			table.insert(found, {
				at = placed(piece, shine.at),
				bulb = if shine.bulb then placed(piece, shine.bulb) else nil,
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
