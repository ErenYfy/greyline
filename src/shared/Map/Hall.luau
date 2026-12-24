--!strict
-- What every big hall shares: roof trusses, skylights, hanging lamps, vents,
-- and dirt strewn over floors and paving.
local Dice = require("./Dice")
local Shell = require("./Shell")
local Sketch = require("./Sketch")

local Hall = {}

local LAMP: Sketch.Colour = { 255, 232, 196 }

export type Roof = {
	x: number, -- north-west corner on the map
	z: number,
	w: number,
	d: number,
	base: number?, -- height of the floor
	high: number, -- floor to roof
}

local function under(o: Roof): number
	return (o.base or 0.5) + o.high - 1
end

-- Trusses across the hall, one at each place along the other side.
function Hall.trusses(s: Sketch.Sketch, o: Roof, along: "x" | "z", places: { number })
	local far = (if along == "x" then o.w else o.d) - 2
	local count = math.floor(far / 20)
	local size = far / count / 20
	for _, place in places do
		for i = 1, count do
			local d = 1 + (i - 0.5) * far / count
			if along == "x" then
				s:prop("truss", o.x + d, under(o), o.z + place, 0, size)
			else
				s:prop("truss", o.x + place, under(o), o.z + d, 90, size)
			end
		end
	end
end

-- Steel columns from the floor up to `high`, with a painted foot.
function Hall.columns(s: Sketch.Sketch, o: Roof, high: number, places: { { number } })
	local y = o.base or 0.5
	for _, p in places do
		local x, z = o.x + p[1], o.z + p[2]
		for _, flange in { -0.62, 0.62 } do
			s:box(
				"paint",
				{ 112, 124, 116 },
				{ x - 0.7, y, z + flange - 0.09 },
				{ x + 0.7, y + high, z + flange + 0.09 }
			)
		end
		s:box("paint", { 112, 124, 116 }, { x - 0.09, y, z - 0.55 }, { x + 0.09, y + high, z + 0.55 })
		s:box("paint", { 206, 164, 44 }, { x - 0.74, y, z - 0.76 }, { x + 0.74, y + 3.6, z + 0.76 })
		s:box("concrete", { 176, 174, 166 }, { x - 1.1, y - 0.1, z - 1.1 }, { x + 1.1, y + 0.4, z + 1.1 })
	end
end

-- Lamps hanging at `y` over the floor. The ones marked dead give no light.
function Hall.lamps(s: Sketch.Sketch, o: Roof, y: number, range: number, places: { { any } })
	for _, p in places do
		local x, z, top = o.x + p[1], o.z + p[2], (o.base or 0.5) + y
		s:prop(if p[3] == "dead" then "bay_lamp_dead" else "bay_lamp", x, top, z)
		if p[3] ~= "dead" then
			s:light(x, top - 2.7, z, range, 2.6, LAMP, 140) -- under the shade, or it would block it
		end
	end
end

-- Glass in the roof, each 20 by 6 with its middle at a point; `turn` 90 runs it north to south.
-- The roof is one storey above the hall, so the second for most of them.
function Hall.skylights(b: Shell.Shell, o: Roof, turn: number, places: { { number } }, storey: number?)
	local w, d = 9.7, 2.7
	if turn == 90 then
		w, d = d, w
	end
	for _, p in places do
		b:void(storey or 2, p[1] - w, p[2] - d, p[1] + w, p[2] + d)
		b.s:prop("skylight", o.x + p[1], under(o) + 1, o.z + p[2], turn)
	end
end

function Hall.outside(s: Sketch.Sketch, o: Roof)
	local top = under(o) + 1
	for i = 1, 4 do
		s:prop("roof_vent", o.x + o.w * i / 5, top, o.z + o.d * (if i % 2 == 0 then 0.24 else 0.76), 0, 1.6)
	end
end

-- Scatters floor pictures over a rectangle on the map.
function Hall.strew(
	s: Sketch.Sketch,
	r: Dice.Dice,
	kinds: { string },
	x0: number,
	z0: number,
	x1: number,
	z1: number,
	count: number,
	y: number
)
	for i = 1, count do
		local w = math.min(r.between(9, 22), x1 - x0, z1 - z0)
		s:overlay(
			r.pick(kinds),
			r.between(x0 + w / 2, x1 - w / 2),
			y + i * 0.0015,
			r.between(z0 + w / 2, z1 - w / 2),
			w,
			w,
			"up",
			r.between(0, 360)
		)
	end
end

-- Weeds and low shrubs along a strip of ground.
function Hall.weeds(
	s: Sketch.Sketch,
	r: Dice.Dice,
	x0: number,
	z0: number,
	x1: number,
	z1: number,
	count: number
)
	for _ = 1, count do
		s:prop(
			if r.between(0, 1) < 0.7 then "weed" else "shrub",
			r.between(x0, x1),
			-0.25,
			r.between(z0, z1),
			r.between(0, 360),
			r.between(0.5, 1.1)
		)
	end
end

function Hall.steps(from: number, to: number, gap: number): { number }
	local list = {}
	for x = from, to, gap do
		table.insert(list, x)
	end
	return list
end

return Hall
