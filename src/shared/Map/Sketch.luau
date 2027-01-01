--!strict
-- What an area is written with. An area adds pieces to a sketch as plain data,
-- so the server, the specs and the offline preview all read the same map.
--
-- Studs, Roblox axes: +X east, +Y up, +Z south. `turn` is degrees round Y, and
-- a prop's front faces south when it is 0.

export type Colour = { number } -- r, g, b, 0 to 255

export type Piece = {
	kind: "box" | "prop" | "overlay" | "climb",
	id: string, -- surface, prop or overlay picture
	at: { number }, -- centre; for a prop its origin
	size: { number }, -- for a prop, how much it is scaled
	turn: { number }, -- degrees round X, Y, Z
	colour: Colour,
	clear: number, -- 0 solid to 1 invisible
	solid: boolean,
	coat: boolean?, -- paint that goes when its wall comes drawn, see Hideout/Cellar
	camp: boolean?, -- true: only where its model is, false: only where it isn't (Cellar.settle)
}

export type Mark = {
	tag: string,
	at: { number },
	turn: number,
	attributes: { [string]: string | number },
	size: { number },
}

export type Light = {
	at: { number },
	range: number,
	bright: number,
	colour: Colour,
	cone: number?, -- degrees, points down; none means all round
	bulb: { number }?, -- where its lamp is, when it shines from somewhere else
}

-- Where people see, shoot and walk through a wall, or go to another floor. For
-- the enemies (Ai/Places); nothing of it is built.
export type Opening = {
	kind: "window" | "door" | "stairs",
	at: { number }, -- the middle of it, on the floor of the storey
	out: { number }, -- x and z: across the wall, or away from the stairs
	wide: number,
	low: number, -- from the floor
	high: number,
}

export type Sketch = {
	pieces: { Piece },
	marks: { Mark },
	lights: { Light },
	openings: { Opening },
	origin: { number },
	box: (
		self: Sketch,
		surface: string,
		colour: Colour,
		from: { number },
		to: { number },
		more: { turn: { number }?, clear: number?, solid: boolean? }?
	) -> Piece,
	wall: (self: Sketch, wall: Wall) -> (),
	prop: (self: Sketch, id: string, x: number, y: number, z: number, turn: number?, scale: number?) -> Piece,
	overlay: (
		self: Sketch,
		picture: string,
		x: number,
		y: number,
		z: number,
		w: number,
		h: number,
		facing: Facing,
		turn: number?
	) -> (),
	climb: (self: Sketch, x: number, y: number, z: number, height: number, turn: number?) -> (),
	mark: (
		self: Sketch,
		tag: string,
		x: number,
		y: number,
		z: number,
		attributes: { [string]: string | number }?,
		turn: number?,
		size: { number }?
	) -> (),
	opening: (
		self: Sketch,
		kind: "window" | "door" | "stairs",
		x: number,
		y: number,
		z: number,
		out: { number },
		wide: number,
		low: number?,
		high: number?
	) -> (),
	fire: (self: Sketch, x: number, y: number, z: number) -> (),
	door: (
		self: Sketch,
		prop: string,
		x: number,
		y: number,
		z: number,
		turn: number,
		look: DoorLook?
	) -> (),
	light: (
		self: Sketch,
		x: number,
		y: number,
		z: number,
		range: number,
		bright: number,
		colour: Colour,
		cone: number?
	) -> (),
}

export type DoorLook = {
	key: string?, -- item id; without one it's never locked
	ajar: number?, -- degrees it stands open at the start
	swing: number?, -- 1 or -1: only opens that way; otherwise away from whoever opens it
}

export type Facing = "up" | "north" | "south" | "east" | "west"

export type Skin = { surface: string, colour: Colour, thick: number }

export type Hole = { from: number, to: number, low: number, high: number }

-- A straight wall along "x" or "z", in one or more layers, with openings.
export type Wall = {
	along: "x" | "z",
	from: number,
	to: number,
	at: number, -- the face its first layer starts from
	low: number,
	high: number,
	skins: { Skin }, -- layer by layer towards +Z (along x) or +X (along z)
	holes: { Hole }?,
}

local FACING: { [string]: { number } } = {
	up = { -90, 0, 0 }, -- the picture's top points north
	south = { 0, 0, 0 },
	north = { 0, 180, 0 },
	east = { 0, 90, 0 },
	west = { 0, -90, 0 },
}

local Sketch = {}
Sketch.__index = Sketch

function Sketch.new(x: number, y: number, z: number): Sketch
	return setmetatable(
			{ pieces = {}, marks = {}, lights = {}, openings = {}, origin = { x, y, z } },
			Sketch
		) :: any
end

local function world(self: any, x: number, y: number, z: number): { number }
	return { self.origin[1] + x, self.origin[2] + y, self.origin[3] + z }
end

function Sketch.box(
	self: any,
	surface: string,
	colour: Colour,
	from: { number },
	to: { number },
	more: any
): Piece
	local size = {}
	for i = 1, 3 do
		size[i] = to[i] - from[i]
		assert(size[i] > 0, `box {surface}: side {i} runs from {from[i]} to {to[i]}`)
	end
	local options = more or {}
	local piece: Piece = {
		kind = "box",
		id = surface,
		at = world(self, (from[1] + to[1]) / 2, (from[2] + to[2]) / 2, (from[3] + to[3]) / 2),
		size = size,
		turn = options.turn or { 0, 0, 0 },
		colour = colour,
		clear = options.clear or 0,
		solid = options.solid ~= false,
	}
	table.insert(self.pieces, piece)
	return piece
end

-- The doors and windows of a wall. Ones too high or too small to shoot through
-- don't count, nor does a gap as wide as a road.
local function openings(self: any, wall: Wall, holes: { Hole })
	local thick = 0
	for _, skin in wall.skins do
		thick += skin.thick
	end
	for _, hole in holes do
		local wide, middle = hole.to - hole.from, (hole.from + hole.to) / 2
		local low, high = math.max(hole.low - wall.low, 0), hole.high - wall.low
		if wide < 2 or wide > 18 or low > 4 or high < 5.2 then
			continue
		end
		local across = wall.at + thick / 2
		self:opening(
			if low < 1 then "door" else "window",
			if wall.along == "x" then middle else across,
			wall.low,
			if wall.along == "x" then across else middle,
			if wall.along == "x" then { 0, 1 } else { 1, 0 },
			wide,
			low,
			high
		)
	end
end

function Sketch.wall(self: any, wall: Wall)
	local holes: { Hole } = table.clone(wall.holes or {})
	table.sort(holes, function(a: Hole, b: Hole)
		return a.from < b.from
	end)
	openings(self, wall, holes)
	local depth = wall.at
	for _, skin in wall.skins do
		local function add(a: number, b: number, low: number, high: number)
			if b - a < 0.01 or high - low < 0.01 then
				return
			end
			if wall.along == "x" then
				self:box(skin.surface, skin.colour, { a, low, depth }, { b, high, depth + skin.thick })
			else
				self:box(skin.surface, skin.colour, { depth, low, a }, { depth + skin.thick, high, b })
			end
		end
		local reached = wall.from
		for _, hole in holes do
			assert(hole.from >= reached - 0.001, "holes in one wall must not overlap")
			add(reached, hole.from, wall.low, wall.high)
			add(hole.from, hole.to, wall.low, hole.low)
			add(hole.from, hole.to, hole.high, wall.high)
			reached = hole.to
		end
		add(reached, wall.to, wall.low, wall.high)
		depth += skin.thick
	end
end

function Sketch.prop(
	self: any,
	id: string,
	x: number,
	y: number,
	z: number,
	turn: number?,
	scale: number?
): Piece
	local s = scale or 1
	local piece: Piece = {
		kind = "prop",
		id = id,
		at = world(self, x, y, z),
		size = { s, s, s },
		turn = { 0, turn or 0, 0 },
		colour = { 255, 255, 255 },
		clear = 0,
		solid = true,
	}
	table.insert(self.pieces, piece)
	return piece
end

function Sketch.overlay(
	self: any,
	picture: string,
	x: number,
	y: number,
	z: number,
	w: number,
	h: number,
	facing: Facing,
	turn: number?
)
	local base = FACING[facing]
	table.insert(self.pieces, {
		kind = "overlay",
		id = picture,
		at = world(self, x, y, z),
		size = { w, h, 0.05 },
		turn = if facing == "up" then { base[1], turn or 0, 0 } else { 0, base[2], turn or 0 },
		colour = { 255, 255, 255 },
		clear = 0,
		solid = false,
	})
end

function Sketch.climb(self: any, x: number, y: number, z: number, height: number, turn: number?)
	table.insert(self.pieces, {
		kind = "climb",
		id = "climb",
		at = world(self, x, y + height / 2, z),
		size = { 2, height, 2 },
		turn = { 0, turn or 0, 0 },
		colour = { 255, 255, 255 },
		clear = 1,
		solid = true,
	})
end

function Sketch.mark(
	self: any,
	tag: string,
	x: number,
	y: number,
	z: number,
	attributes: any,
	turn: number?,
	size: any
)
	table.insert(self.marks, {
		tag = tag,
		at = world(self, x, y, z),
		turn = turn or 0,
		attributes = attributes or {},
		size = size or { 1, 1, 1 },
	})
end

-- A drum with a fire in it, standing on the ground at the point.
function Sketch.opening(
	self: any,
	kind: "window" | "door" | "stairs",
	x: number,
	y: number,
	z: number,
	out: { number },
	wide: number,
	low: number?,
	high: number?
)
	table.insert(self.openings, {
		kind = kind,
		at = world(self, x, y, z),
		out = out,
		wide = wide,
		low = low or 0,
		high = high or 8,
	})
end

function Sketch.fire(self: any, x: number, y: number, z: number)
	Sketch.prop(self, "burning_drum", x, y, z, (x * 37 + z * 11) % 360)
	Sketch.mark(self, "Fire", x, y + 2.75, z, { Size = 1 })
end

-- A door that opens (see Map/Doors). `turn` is where it stands shut, hinge at
-- the point and leaf along +X.
function Sketch.door(self: any, prop: string, x: number, y: number, z: number, turn: number, look: DoorLook?)
	local l: DoorLook = look or {}
	Sketch.mark(
		self,
		"DoorPoint",
		x,
		y,
		z,
		{ Prop = prop, Key = l.key, Ajar = l.ajar, Swing = l.swing },
		turn
	)
end

function Sketch.light(
	self: any,
	x: number,
	y: number,
	z: number,
	range: number,
	bright: number,
	colour: Colour,
	cone: number?
)
	table.insert(self.lights, {
		at = world(self, x, y, z),
		range = range,
		bright = bright,
		colour = colour,
		cone = cone,
	})
end

return Sketch
