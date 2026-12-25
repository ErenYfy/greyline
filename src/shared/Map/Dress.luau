--!strict
-- Turns a building's bare walls into a finished house: window frames and glass,
-- doors that open, rubble under knocked-through walls, plinth, storey bands,
-- caps, a pitched roof, ceilings, lamps, drainpipes and dirt. It works from what
-- the building already knows (openings, furniture, lights), so a layout can
-- change without anyone placing these by hand. Shell:close calls it.
--
-- Nothing here blocks the way: doors open and the rest is thin or overhead.
local Props = require("./Props")
local Sketch = require("./Sketch")

type Hole = Sketch.Hole
type Colour = Sketch.Colour

local Dress = {}

local GREY: Colour = { 176, 178, 178 }
local CONCRETE: Colour = { 190, 188, 180 }
local BOARD: Colour = { 196, 168, 132 }

-- The same building always gets the same broken panes and open doors.
local function roll(x: number, y: number, z: number): number
	local n = math.sin(x * 12.9898 + y * 78.233 + z * 37.719) * 43758.5453
	return n - math.floor(n)
end
Dress.roll = roll

type Face = { along: boolean, far: boolean, turn: number, facing: Sketch.Facing }

local FACES: { [string]: Face } = {
	north = { along = true, far = false, turn = 180, facing = "north" },
	south = { along = true, far = true, turn = 0, facing = "south" },
	west = { along = false, far = false, turn = -90, facing = "west" },
	east = { along = false, far = true, turn = 90, facing = "east" },
}
local SIDES = { "north", "south", "west", "east" }

-- A point on an outer wall: `u` along it, `out` studs out of its face.
local function on(o: any, side: string, u: number, out: number): (number, number)
	local face = FACES[side]
	if face.along then
		return o.x + u, if face.far then o.z + o.d + out else o.z - out
	end
	return if face.far then o.x + o.w + out else o.x - out, o.z + u
end

-- A box lying on an outer wall from `inside` to `out` studs off its face.
local function strip(
	self: any,
	side: string,
	surface: string,
	colour: Colour,
	from: number,
	to: number,
	low: number,
	high: number,
	inside: number,
	out: number
)
	if to - from < 0.05 then
		return
	end
	local ax, az = on(self.o, side, from, inside)
	local bx, bz = on(self.o, side, to, out)
	self.s:box(
		surface,
		colour,
		{ math.min(ax, bx), low, math.min(az, bz) },
		{ math.max(ax, bx), high, math.max(az, bz) },
		{ solid = false }
	)
end

Dress.strip = strip

-- Windows ------------------------------------------------------------------------

local function windowProp(style: string, wide: number, high: number): string?
	for _, name in { style, "shop", "house", "steel", "block" } do
		local id = `window_{name}_{wide}x{high}`
		if Props[id] then
			return id
		end
	end
	return nil
end

local function windows(self: any)
	local o = self.o
	local style = o.glass or "house"
	for _, wall in self.outers do
		local y = self:level(wall.storey)
		for _, hole: Hole in wall.holes do
			if hole.low == 0 then
				continue
			end
			local wide, high = math.round(hole.to - hole.from), math.round(hole.high - hole.low)
			local middle = (hole.from + hole.to) / 2
			local x, z = on(o, wall.side, middle, -0.5)
			local id = windowProp(
				if wide >= 10 and wall.storey == 1 and style ~= "steel" then "shop" else style,
				wide,
				high
			)
			if id == nil then
				continue
			end
			local r = roll(x, y, z)
			local broken = r < (o.broken or 0.3)
			self.s:prop(if broken then `{id}_broken` else id, x, y + hole.low, z, FACES[wall.side].turn)
			if r < 0.07 then -- somebody nailed boards over it
				for i, tilt in { 3, -5, 2 } do
					local at = hole.low + high * (i - 0.4) / 3
					local bx, bz = on(o, wall.side, middle, 0.12)
					local across = FACES[wall.side].along
					local size = if across then { wide + 0.8, 0.9, 0.14 } else { 0.14, 0.9, wide + 0.8 }
					self.s:box(
						"planks",
						BOARD,
						{ bx - size[1] / 2, y + at - size[2] / 2, bz - size[3] / 2 },
						{ bx + size[1] / 2, y + at + size[2] / 2, bz + size[3] / 2 },
						{ turn = if across then { 0, 0, tilt } else { tilt, 0, 0 }, solid = false }
					)
				end
			elseif r > 0.8 and wall.storey <= 2 then
				local lx, lz = on(o, wall.side, middle, 0.04)
				self.s:overlay("leak", lx, y + hole.low - 1.4, lz, wide, 2.8, FACES[wall.side].facing)
			end
		end
	end
end

-- Doors ----------------------------------------------------------------------------

type Rect = { number }

-- What furniture covers on one storey, as rectangles seen from above.
local function furniture(self: any, storey: number): { Rect }
	local found = {}
	for _, thing in self.things do
		local prop = Props[thing.id]
		if thing.storey == storey and prop then
			local a = math.rad(thing.turn)
			local c, s = math.cos(a), math.sin(a)
			local x0, z0, x1, z1 = math.huge, math.huge, -math.huge, -math.huge
			for _, px in { prop.low[1], prop.high[1] } do
				for _, pz in { prop.low[3], prop.high[3] } do
					local x, z = thing.x + px * c + pz * s, thing.z - px * s + pz * c
					x0, z0, x1, z1 = math.min(x0, x), math.min(z0, z), math.max(x1, x), math.max(z1, z)
				end
			end
			table.insert(found, { x0, z0, x1, z1 })
		end
	end
	return found
end

-- Would a leaf from (x, z) that stands `turn` degrees round lie in something?
local function hits(rects: { Rect }, x: number, z: number, turn: number, long: number): boolean
	local a = math.rad(turn)
	local ex, ez = x + math.cos(a) * long, z - math.sin(a) * long
	for _, r in rects do
		if
			math.max(x, ex) > r[1]
			and math.min(x, ex) < r[3]
			and math.max(z, ez) > r[2]
			and math.min(z, ez) < r[4]
		then
			return true
		end
	end
	return false
end

-- Hangs one leaf. (x, z) is the hinge in the building's space.
local function hang(
	self: any,
	storey: number,
	prop: string,
	x: number,
	z: number,
	turn: number,
	rects: { Rect },
	open: number, -- share that stands open
	key: string?
)
	local o = self.o
	local y = self:level(storey)
	local r = roll(o.x + x, y, o.z + z)
	local ajar: number? = nil
	if key == nil and r < open then
		local far = if r < open * 0.65 then 88 + 60 * r else 25 + 90 * r
		local first = if roll(x, z, y) < 0.5 then 1 else -1
		for _, way in { first, -first } do
			if not hits(rects, x, z, turn + way * far, 4) then
				ajar = way * far
				break
			end
		end
	end
	self.s:door(prop, o.x + x, y, o.z + z, turn, { key = key, ajar = ajar })
end

local function doors(self: any)
	local o = self.o
	local rects: { [number]: { Rect } } = {}
	for storey = 1, #o.storeys do
		rects[storey] = furniture(self, storey)
	end
	for _, key in self.keys do
		-- (x, z) is the middle of a doorway 4.4 wide.
		local along = key.turn % 180 == 0
		hang(
			self,
			key.storey,
			"steel_door",
			key.x - (if along then 2.2 else 0),
			key.z - (if along then 0 else 2.2),
			if along then 0 else -90,
			rects[key.storey],
			0,
			key.key
		)
	end
	for _, wall in self.inners do
		local y = self:level(wall.storey)
		local along = wall.along == "x"
		for _, hole: Hole in wall.holes do
			local wide, middle = hole.to - hole.from, (hole.from + hole.to) / 2
			local x, z = if along then middle else wall.at, if along then wall.at else middle
			local taken = false
			for _, key in self.keys do
				if key.storey == wall.storey and math.abs(key.x - x) + math.abs(key.z - z) < 2 then
					taken = true
				end
			end
			if hole.low > 0 or hole.high ~= 8 or taken then
				continue
			elseif wide > 4.5 then -- knocked through
				local k = if roll(x, y, z) < 0.5 then -1 else 1
				self.s:prop(
					"rubble",
					o.x + x + (if along then k * 0.8 else 0.6),
					y,
					o.z + z + (if along then 0.6 else k * 0.8),
					360 * roll(z, y, x)
				)
				continue
			end
			local prop = o.inside or "inner_door"
			local gap = 0
			if prop == "inner_door" then
				self.s:prop("door_frame", o.x + x, y, o.z + z, if along then 0 else 90)
				gap = 0.16
			end
			if roll(z, x, y) < 0.72 then
				local hinge = hole.from + gap
				hang(
					self,
					wall.storey,
					prop,
					if along then hinge else wall.at,
					if along then wall.at else hinge,
					if along then 0 else -90,
					rects[wall.storey],
					0.6
				)
			end
		end
	end
	for _, wall in self.outers do
		local along = FACES[wall.side].along
		local y = self:level(wall.storey)
		local at = if FACES[wall.side].far then (if along then o.d else o.w) - 0.5 else 0.5
		for _, hole: Hole in wall.holes do
			local wide = hole.to - hole.from
			if hole.low > 0 then
				continue
			elseif hole.high ~= 8 then -- a gate, its shutter rolled up
				local x, z = on(o, wall.side, (hole.from + hole.to) / 2, -1.9)
				local turn = FACES[wall.side].turn
				if hole.high <= 12 then
					self.s:prop("roller_drum", x, y + hole.high + 0.7, z, turn, wide / 13)
				end
				for _, u in { hole.from, hole.to } do
					strip(self, wall.side, "steel", GREY, u - 0.25, u + 0.25, y, y + hole.high, -1.3, 0.06)
				end
				continue
			end
			local pair = wide > 6.5
			local leaf = if pair then 6.8 else 4.4
			local spare = (wide - leaf) / 2
			if spare > 0.1 then -- posts fill what the doors leave
				for _, u in { hole.from + spare / 2, hole.to - spare / 2 } do
					strip(
						self,
						wall.side,
						"planks",
						{ 150, 130, 112 },
						u - spare / 2,
						u + spare / 2,
						y,
						y + 8,
						-0.8,
						-0.2
					)
				end
			end
			local a, b = hole.from + spare, hole.to - spare
			local function one(u: number, turn: number, prop: string)
				hang(
					self,
					wall.storey,
					prop,
					if along then u else at,
					if along then at else u,
					turn,
					rects[wall.storey],
					0.55
				)
			end
			local front = o.front or "house_door"
			if pair then
				one(a, if along then 0 else -90, "front_door")
				one(b, if along then 180 else 90, "front_door")
			else
				one(a, if along then 0 else -90, front)
			end
		end
	end
end

-- Outside -----------------------------------------------------------------------------

local function outside(self: any)
	local o = self.o
	local skin: Sketch.Skin = self.skin
	local trim: Colour = o.trim or CONCRETE
	local top = self:level(#o.storeys + 1) + (o.parapet or 2.6)
	for _, side in SIDES do
		local length = if FACES[side].along then o.w else o.d
		-- Plinth, broken at every door.
		local gaps: { { number } } = {}
		for _, wall in self.outers do
			if wall.side == side and wall.storey == 1 then
				for _, hole: Hole in wall.holes do
					if hole.low == 0 then
						table.insert(gaps, { hole.from, hole.to })
					end
				end
			end
		end
		table.sort(gaps, function(a: { number }, b: { number })
			return a[1] < b[1]
		end)
		table.insert(gaps, { length + 0.15, length + 0.15 })
		local from = -0.15
		for _, gap in gaps do
			strip(
				self,
				side,
				"concrete",
				{ 158, 156, 150 },
				from,
				gap[1],
				math.min(-0.7, self.base - 1.1),
				self.base + 1.3,
				-0.1,
				0.15
			)
			from = gap[2]
		end
		if o.bands ~= false then
			for storey = 2, #o.storeys do
				local y = self:level(storey)
				strip(self, side, "concrete", trim, -0.16, length + 0.16, y - 0.35, y + 0.35, -0.1, 0.16)
			end
		end
		if o.gable == nil then
			strip(self, side, "concrete", trim, -0.35, length + 0.35, top, top + 0.4, -1.3, 0.35)
			if o.bands ~= false then
				strip(self, side, "concrete", trim, -0.22, length + 0.22, top - 1.1, top - 0.5, -0.1, 0.22)
			end
		end
		-- Dirt splashed up the wall, and water marks from the top.
		for u = 8, length - 8, 17 do
			local x, z = on(o, side, u, 0.03)
			local r = roll(x, 1, z)
			if r < 0.6 then
				local sx, sz = on(o, side, u, 0.17)
				self.s:overlay("splash", sx, self.base + 0.2, sz, 12, 2.4, FACES[side].facing)
			end
			if r > 0.45 and o.gable == nil then
				self.s:overlay("leak", x, top - 4.4, z, 5 + 4 * r, 6.4, FACES[side].facing)
			end
		end
	end
	-- Corners in the outside's own surface, and a pipe down two of them.
	for i, corner in { { 0, 0 }, { o.w, 0 }, { 0, o.d }, { o.w, o.d } } do
		local x = o.x + (if corner[1] == 0 then -0.03 else o.w - 0.97)
		local z = o.z + (if corner[2] == 0 then -0.03 else o.d - 0.97)
		self.s:box(
			skin.surface,
			skin.colour,
			{ x, self.base, z },
			{ x + 1, top - 0.02, z + 1 },
			{ solid = false }
		)
		if i % 3 == 1 then
			local px, pz = x + 0.5, if corner[2] == 0 then o.z - 0.42 else o.z + o.d + 0.42
			px += if corner[1] == 0 then 0.9 else -0.9
			self.s:box(
				"steel",
				GREY,
				{ px - 0.22, 0, pz - 0.22 },
				{ px + 0.22, top - 0.6, pz + 0.22 },
				{ solid = false }
			)
		end
	end
end

-- A pitched roof along the longer side, between two stepped or plain end walls.
local function gable(self: any)
	local o = self.o
	local look = o.gable
	local alongX = o.w >= o.d
	local long, deep = if alongX then o.w else o.d, if alongX then o.d else o.w
	local low = self:level(#o.storeys + 1) + (o.parapet or 2.6)
	local function box(surface: string, colour: Colour, u0, u1, v0, v1, y0, y1)
		self.s:box(
			surface,
			colour,
			{ o.x + (if alongX then u0 else v0), y0, o.z + (if alongX then v0 else u0) },
			{ o.x + (if alongX then u1 else v1), y1, o.z + (if alongX then v1 else u1) }
		)
	end
	local steps = if look.plain then 0 else 6
	if look.plain then
		-- Thin layers that stay just under the slope; the barge board hides their ends.
		local layers = math.ceil(look.rise)
		for _, u in { 0, long - 0.6 } do
			for i = 0, layers - 1 do
				local v = (i + 1) * deep / 2 / layers
				local y = low + look.rise * i / layers
				if deep - 2 * v > 0.4 then
					box(
						self.skin.surface,
						self.skin.colour,
						u,
						u + 0.6,
						v - 0.4,
						deep - v + 0.4,
						y - (if i == 0 then 0.2 else 0),
						y + look.rise / layers
					)
				end
			end
		end
	end
	for _, u in { 0, long - 1 } do
		for i = 0, steps - 1 do
			local v, y = i * deep / 2 / steps, low + look.rise * i / steps
			local up = y + look.rise / steps
			box(
				self.skin.surface,
				self.skin.colour,
				u,
				u + 1,
				v,
				deep - v,
				y + (if i > 0 then 0.8 else 0),
				up + 0.8
			)
			local next = v + deep / 2 / steps
			for _, side in { { v - 0.2, next + 0.1 }, { deep - next - 0.1, deep - v + 0.2 } } do
				box("concrete", o.trim or CONCRETE, u - 0.2, u + 1.2, side[1], side[2], up + 0.8, up + 1.15)
			end
		end
	end
	-- Two slopes, a little past the walls, meeting at the ridge.
	local half, eave = deep / 2, 1.6
	local past = if look.plain then 1.2 else -1
	local pitch = math.atan2(look.rise, half)
	local slope = (half + eave) / math.cos(pitch)
	for _, k in { -1, 1 } do
		local v = half + k * (half + eave) / 2
		local y = low + look.rise * (1 - (half + eave) / 2 / half) + 0.25
		local x = o.x + (if alongX then long / 2 else v)
		local z = o.z + (if alongX then v else long / 2)
		self.s:box(
			look.surface or "rooftile",
			look.colour or { 226, 214, 206 },
			{ x - long / 2 - past, y - 0.25, z - slope / 2 },
			{ x + long / 2 + past, y + 0.25, z + slope / 2 },
			{ turn = { k * math.deg(pitch), if alongX then 0 else 90, 0 } }
		)
		for _, u in if look.plain then { -0.55, long + 0.55 } else {} do
			local bx = o.x + (if alongX then u else v)
			local bz = o.z + (if alongX then v else u)
			self.s:box(
				"planks",
				o.trim or { 150, 124, 94 },
				{ bx - 0.14, y - 1.5, bz - slope / 2 },
				{ bx + 0.14, y - 0.2, bz + slope / 2 },
				{ turn = { k * math.deg(pitch), if alongX then 0 else 90, 0 }, solid = false }
			)
		end
		box(
			"steel",
			GREY,
			0.4,
			long - 0.4,
			half + k * (half + eave) - 0.3,
			half + k * (half + eave) + 0.3,
			low - look.rise * eave / half - 0.5,
			low - look.rise * eave / half + 0.1
		)
	end
	box(
		look.surface or "rooftile",
		if look.plain then look.colour or GREY else { 176, 150, 140 },
		-past,
		long + past,
		half - 0.5,
		half + 0.5,
		low + look.rise + 0.1,
		low + look.rise + 0.7
	)
	-- Chimneys
	for _, u in if look.plain then {} else { long * 0.28, long * 0.7 } do
		local v = half - 5
		box(
			"brick",
			{ 178, 122, 98 },
			u - 1.4,
			u + 1.4,
			v - 1.2,
			v + 1.2,
			low + look.rise * 0.5,
			low + look.rise + 5
		)
		box(
			"concrete",
			CONCRETE,
			u - 1.7,
			u + 1.7,
			v - 1.5,
			v + 1.5,
			low + look.rise + 5,
			low + look.rise + 5.5
		)
	end
end

-- Inside ------------------------------------------------------------------------------

local function inside(self: any, cut: (Rect, { Rect }) -> { Rect })
	local o = self.o
	local paint: Colour = o.ceiling or { 214, 212, 204 }
	for storey = 1, #o.storeys do
		local under = self:level(storey + 1) - 1
		if o.ceiling ~= false and not (o.open and storey == #o.storeys) then
			for _, r in cut({ 1, 1, o.w - 1, o.d - 1 }, self.voids[storey + 1] or {}) do
				self.s:box(
					"plaster",
					paint,
					{ o.x + r[1], under - 0.06, o.z + r[2] },
					{ o.x + r[3], under - 0.01, o.z + r[4] },
					{ solid = false }
				)
			end
		end
		-- Dirt and paper on the floor, clear of the stairs.
		local y = self:level(storey)
		local many = math.floor(o.w * o.d / 1100)
		for i = 1, many do
			local u, v = 6 + (o.w - 12) * roll(i, storey, o.x), 6 + (o.d - 12) * roll(storey, i, o.z)
			local free = true
			for _, r in self.voids[storey] or {} do
				if u > r[1] - 7 and u < r[3] + 7 and v > r[2] - 7 and v < r[4] + 7 then
					free = false
				end
			end
			if free then
				local kind = if roll(u, v, i) < 0.82 then "dirt" else "oil"
				local size = 8 + 7 * roll(v, u, i)
				self.s:overlay(
					kind,
					o.x + u,
					y + 0.03 + i * 0.001,
					o.z + v,
					size,
					size * 0.75,
					"up",
					360 * roll(i, u, v)
				)
			end
		end
	end
	-- More ceiling lamps between the ones the layout asked for; most are dead.
	local function clear(storey: number, x: number, z: number): boolean
		for _, lamp in self.lamps do
			if lamp.storey == storey and (lamp.x - x) ^ 2 + (lamp.z - z) ^ 2 < 17 ^ 2 then
				return false
			end
		end
		for _, r in self.voids[storey + 1] or {} do
			if x > r[1] - 3 and x < r[3] + 3 and z > r[2] - 3 and z < r[4] + 3 then
				return false
			end
		end
		for _, wall in self.inners do
			local across, along = z, x
			if wall.along == "z" then
				across, along = x, z
			end
			if
				wall.storey == storey
				and math.abs(wall.at - across) < 2.6
				and along > wall.from - 2
				and along < wall.to + 2
			then
				return false
			end
		end
		return true
	end
	if o.ceiling ~= false then
		local nx, nz = math.max(1, math.round(o.w / 27)), math.max(1, math.round(o.d / 24))
		for storey = 1, #o.storeys do
			local y = self:level(storey + 1) - 1.06
			for i = 1, nx do
				for k = 1, nz do
					local u, v = (i - 0.5) * o.w / nx, (k - 0.5) * o.d / nz
					if clear(storey, u, v) then
						local r = roll(o.x + u, y, o.z + v)
						local lit = r < (o.lit or 0.5)
						self.s:prop(
							if lit or r > 0.85 then "ceiling_light" else "ceiling_light_dead",
							o.x + u,
							y,
							o.z + v,
							if o.w >= o.d then 0 else 90
						)
						if lit then
							self.s:light(
								o.x + u,
								y - 1,
								o.z + v,
								math.min(32, o.storeys[storey] + 7),
								0.7,
								{ 236, 238, 236 }
							)
						end
					end
				end
			end
		end
	end
	for _, lamp in self.lamps do
		local x, z = o.x + lamp.x, o.z + lamp.z
		local y = self:level(lamp.storey + 1) - 1.06
		self.s:prop("ceiling_light", x, y, z, if o.w >= o.d then 0 else 90)
	end
end

function Dress.shell(self: any, cut: (Rect, { Rect }) -> { Rect })
	windows(self)
	doors(self)
	outside(self)
	if self.o.gable then
		gable(self)
	end
	inside(self, cut)
end

return Dress
