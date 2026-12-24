--!strict
-- Writes a whole building into a sketch: outer walls, rooms, floors, stairs and
-- roof. A building has its own space: x from 0 to `w` going east, z from 0 to `d`
-- going south, and heights count from the floor of the storey (1 is the ground).
local Dress = require("./Dress")
local Props = require("./Props")
local Sketch = require("./Sketch")
local Wanted = require("./Wanted")

type Hole = Sketch.Hole
export type Side = "north" | "south" | "east" | "west"
export type Rect = { number } -- x0, z0, x1, z1

export type Options = {
	x: number, -- north-west corner on the map
	z: number,
	w: number,
	d: number,
	storeys: { number }, -- height of each, floor to floor, in whole studs
	base: number?, -- height of the ground floor
	parapet: number?,
	skin: Sketch.Skin?, -- outside
	lining: Sketch.Skin?, -- inside, and the walls between rooms
	floor: string?,
	roof: string?,
	open: boolean?, -- no roof
	floors: { string }?, -- surface per storey, instead of `floor`
	-- How it is dressed, see Dress.luau
	glass: ("house" | "shop" | "block" | "steel")?, -- window frames
	broken: number?, -- share of the windows that are, 0 to 1
	front: string?, -- prop for single outside doors
	inside: string?, -- prop for doors between rooms
	trim: Sketch.Colour?, -- bands and caps
	bands: boolean?,
	ceiling: (Sketch.Colour | false)?,
	lit: number?, -- share of the extra ceiling lamps that still work, 0 to 1
	-- Pitched roof, with stepped brick ends, or `plain` ones under a barge board and no chimneys
	gable: { rise: number, surface: string?, colour: Sketch.Colour?, plain: boolean? }?,
}

export type Shell = {
	s: Sketch.Sketch,
	outer: (self: Shell, storey: number, side: Side, holes: { Hole }?) -> (),
	inner: (
		self: Shell,
		storey: number,
		along: "x" | "z",
		at: number,
		from: number,
		to: number,
		holes: { Hole }?,
		high: number?
	) -> (),
	void: (self: Shell, storey: number, x0: number, z0: number, x1: number, z1: number) -> (),
	stairs: (self: Shell, storey: number, x: number, z: number, wide: number, towards: Side) -> (),
	dogleg: (self: Shell, storey: number, x: number, z: number, wide: number, towards: Side) -> (),
	rail: (self: Shell, storey: number, y: number, x0: number, z0: number, x1: number, z1: number) -> (),
	deck: (self: Shell, storey: number, y: number, x0: number, z0: number, x1: number, z1: number) -> (),
	flight: (
		self: Shell,
		storey: number,
		y: number,
		steps: number,
		x: number,
		z: number,
		wide: number,
		towards: Side
	) -> (),
	put: (
		self: Shell,
		storey: number,
		id: string,
		x: number,
		z: number,
		turn: number?,
		loot: string?
	) -> (),
	loot: (self: Shell, storey: number, kind: string, x: number, y: number, z: number, turn: number?) -> (),
	patrol: (self: Shell, storey: number, x: number, z: number) -> (),
	enemy: (self: Shell, storey: number, x: number, z: number, danger: number, kind: string?) -> (),
	quest: (self: Shell, storey: number, id: string, x: number, y: number, z: number) -> (),
	locked: (self: Shell, storey: number, key: string, x: number, z: number, turn: number?) -> (),
	light: (self: Shell, storey: number, x: number, z: number, range: number) -> (),
	ladder: (self: Shell, x: number, z: number, from: number, to: number) -> (),
	band: (
		self: Shell,
		side: Side,
		surface: string,
		colour: Sketch.Colour,
		from: number,
		to: number,
		low: number,
		high: number,
		out: number
	) -> (),
	hang: (self: Shell, side: Side, id: string, along: number, y: number, out: number?) -> (),
	columns: (self: Shell, storey: number, rect: Rect, xs: { number }, zs: { number }) -> (),
	paint: (
		self: Shell,
		storey: number,
		rect: Rect,
		colour: Sketch.Colour,
		high: number,
		surface: string?
	) -> (),
	lay: (self: Shell, storey: number, surface: string, colour: Sketch.Colour, rect: Rect) -> (),
	level: (self: Shell, storey: number) -> number,
	close: (self: Shell) -> (),
}

local Shell = {}
Shell.__index = Shell

Shell.RUN = 1.3 -- how deep one step is; each rises 1
local SLAB = 1
local PAVING = 0.32 -- how far paving rises over the ground
local RAIL: Sketch.Colour = { 92, 96, 98 }
local STAIR: Sketch.Colour = { 170, 168, 162 }

local PLASTER: Sketch.Skin = { surface = "plaster", colour = { 206, 202, 190 }, thick = 0.6 }
local LINING: Sketch.Skin = { surface = "plaster", colour = { 204, 206, 196 }, thick = 0.4 }

-- Openings. All heights are from the floor.
function Shell.door(at: number, wide: number?): Hole
	local half = (wide or 4.4) / 2
	return { from = at - half, to = at + half, low = 0, high = 8 }
end

function Shell.gate(from: number, to: number, high: number?): Hole
	return { from = from, to = to, low = 0, high = high or 12 }
end

function Shell.window(from: number, to: number, low: number?, high: number?): Hole
	return { from = from, to = to, low = low or 3, high = high or 9 }
end

-- `count` windows of `wide` studs, spread evenly between two points.
function Shell.windows(
	from: number,
	to: number,
	count: number,
	wide: number,
	low: number?,
	high: number?
): { Hole }
	local list = {}
	local step = (to - from) / count
	for i = 1, count do
		local middle = from + (i - 0.5) * step
		table.insert(list, Shell.window(middle - wide / 2, middle + wide / 2, low, high))
	end
	return list
end

-- Joins lists of openings and single ones. Windows give way to doors and gates.
function Shell.holes(...: any): { Hole }
	local found: { Hole } = {}
	local function add(hole: Hole)
		for _, other in found do
			if hole.from < other.to + 0.8 and hole.to > other.from - 0.8 then
				return
			end
		end
		table.insert(found, hole)
	end
	local parts = { ... }
	for _, floorLevel in { true, false } do
		for _, part in parts do
			for _, hole in if part.from then { part } else part do
				if (hole.low == 0) == floorLevel then
					add(hole)
				end
			end
		end
	end
	return found
end

function Shell.new(s: Sketch.Sketch, options: Options): Shell
	return setmetatable({
		s = s,
		o = options,
		base = options.base or 0.5,
		skin = options.skin or PLASTER,
		lining = options.lining or LINING,
		voids = {} :: { [number]: { Rect } },
		-- What the dressing works from
		outers = {} :: { any },
		inners = {} :: { any },
		things = {} :: { any },
		keys = {} :: { any },
		lamps = {} :: { any },
	}, Shell) :: any
end

function Shell.level(self: any, storey: number): number
	local y = self.base
	for i = 1, storey - 1 do
		y += self.o.storeys[i]
	end
	return y
end

local function lift(holes: { Hole }?, y: number, along: number, top: number): { Hole }
	local lifted = {}
	for _, hole in holes or {} do
		table.insert(lifted, {
			from = hole.from + along,
			to = hole.to + along,
			low = y + hole.low,
			high = math.min(y + hole.high, top),
		})
	end
	return lifted
end

-- Tells the enemies about the doors and windows of a wall. The ones too high or
-- too small to shoot through don't count.
local function openings(self: any, y: number, along: string, at: number, holes: { Hole }, out: number)
	for _, hole in holes do
		local wide, middle = hole.to - hole.from, (hole.from + hole.to) / 2
		local low, high = hole.low - y, hole.high - y
		if wide < 2 or low > 4 or high < 5.2 then
			continue
		end
		self.s:opening(
			if low < 1 then "door" else "window",
			if along == "x" then middle else at,
			y,
			if along == "x" then at else middle,
			if along == "x" then { 0, out } else { out, 0 },
			wide,
			low,
			high
		)
	end
end

function Shell.outer(self: any, storey: number, side: Side, holes: { Hole }?)
	table.insert(self.outers, { storey = storey, side = side, holes = holes or {} })
	local o: Options = self.o
	local low = self:level(storey)
	local high = low + o.storeys[storey]
	if storey == #o.storeys then
		high += o.parapet or 2.6
	end
	local thick = self.skin.thick + self.lining.thick
	local along = side == "north" or side == "south"
	local far = side == "south" or side == "east"
	local start = if along then o.x else o.z
	local length = if along then o.w else o.d
	local at = if along then o.z else o.x
	if far then
		at += (if along then o.d else o.w) - thick
	end
	self.s:wall({
		along = if along then "x" else "z",
		from = start + (if along then 0 else thick),
		to = start + length - (if along then 0 else thick),
		at = at,
		low = low,
		high = high,
		skins = if far then { self.lining, self.skin } else { self.skin, self.lining },
		holes = lift(holes, low, start, high),
	})
	openings(
		self,
		low,
		if along then "x" else "z",
		at + thick / 2,
		lift(holes, low, start, high),
		if far then 1 else -1
	)
end

function Shell.inner(
	self: any,
	storey: number,
	along: "x" | "z",
	at: number,
	from: number,
	to: number,
	holes: { Hole }?,
	high: number?
)
	local o: Options = self.o
	local low = self:level(storey)
	local top = low + (high or (o.storeys[storey] - SLAB))
	table.insert(self.inners, {
		storey = storey,
		along = along,
		at = at,
		from = from,
		to = to,
		holes = holes or {},
	})
	local start = if along == "x" then o.x else o.z
	self.s:wall({
		along = along,
		from = start + from,
		to = start + to,
		at = (if along == "x" then o.z else o.x) + at - self.lining.thick,
		low = low,
		high = top,
		skins = { self.lining, self.lining },
		holes = lift(holes, low, start, top),
	})
	local middle = (if along == "x" then o.z else o.x) + at
	openings(self, low, along, middle, lift(holes, low, start, top), 1)
end

-- Leaves a hole in the floor of a storey (or in the roof, one above the last).
function Shell.void(self: any, storey: number, x0: number, z0: number, x1: number, z1: number)
	self.voids[storey] = self.voids[storey] or {}
	table.insert(self.voids[storey], { x0, z0, x1, z1 })
end

-- Bars you can see and shoot through, inside a box that nobody falls through.
local function railing(self: any, y: number, x0: number, z0: number, x1: number, z1: number)
	local o: Options = self.o
	x0, x1 = o.x + math.min(x0, x1), o.x + math.max(x0, x1)
	z0, z1 = o.z + math.min(z0, z1), o.z + math.max(z0, z1)
	self.s:box("steel", RAIL, { x0 - 0.1, y, z0 - 0.1 }, { x1 + 0.1, y + 3.2, z1 + 0.1 }, { clear = 1 })
	for _, high in { 0.5, 1.8, 3.1 } do
		local thick = if high > 3 then 0.12 else 0.06
		self.s:box(
			"steel",
			RAIL,
			{ x0 - thick, y + high - thick, z0 - thick },
			{ x1 + thick, y + high + thick, z1 + thick },
			{ solid = false }
		)
	end
	local long = math.max(x1 - x0, z1 - z0)
	local count = math.max(1, math.round(long / 3))
	for i = 0, count do
		local x, z = x0 + (x1 - x0) * i / count, z0 + (z1 - z0) * i / count
		self.s:box(
			"steel",
			RAIL,
			{ x - 0.09, y, z - 0.09 },
			{ x + 0.09, y + 3.1, z + 0.09 },
			{ solid = false }
		)
	end
end

local HEADING: { [string]: { number } } =
	{ north = { 0, -1 }, south = { 0, 1 }, east = { 1, 0 }, west = { -1, 0 } }

-- A straight run of steps from the middle of its foot.
function Shell.flight(
	self: any,
	storey: number,
	y: number,
	steps: number,
	x: number,
	z: number,
	wide: number,
	towards: Side
)
	local o: Options = self.o
	local d = HEADING[towards]
	local low = self:level(storey) + y
	for i = 1, steps do
		local a, b = (i - 1) * Shell.RUN, i * Shell.RUN
		local x0, x1 = x + d[1] * a, x + d[1] * b
		local z0, z1 = z + d[2] * a, z + d[2] * b
		local across = wide / 2
		self.s:box("concrete", STAIR, {
			o.x + math.min(x0, x1) - (if d[1] == 0 then across else 0),
			low + math.max(i - 1.5, 0),
			o.z + math.min(z0, z1) - (if d[2] == 0 then across else 0),
		}, {
			o.x + math.max(x0, x1) + (if d[1] == 0 then across else 0),
			low + i,
			o.z + math.max(z0, z1) + (if d[2] == 0 then across else 0),
		})
	end
end

-- One straight flight up to the next storey, with a railed hole above it.
function Shell.stairs(self: any, storey: number, x: number, z: number, wide: number, towards: Side)
	local steps = self.o.storeys[storey] - 1
	local d, half = HEADING[towards], wide / 2
	local fx, fz = x + d[1] * steps * Shell.RUN, z + d[2] * steps * Shell.RUN
	self:flight(storey, 0, steps, x, z, wide, towards)
	local side = if d[1] == 0 then { half, 0 } else { 0, half }
	local r = {
		math.min(x, fx) - side[1],
		math.min(z, fz) - side[2],
		math.max(x, fx) + side[1],
		math.max(z, fz) + side[2],
	}
	self:void(storey + 1, r[1], r[2], r[3], r[4])
	local y, o = self:level(storey + 1), self.o
	local back = { -d[1], -d[2] }
	self.s:opening("stairs", o.x + x, self:level(storey), o.z + z, back, wide)
	self.s:opening("stairs", o.x + fx, y, o.z + fz, d, wide)
	railing(self, y, x - side[1], z - side[2], x + side[1], z + side[2]) -- over the foot
	for _, k in { -1, 1 } do
		railing(self, y, x + k * side[1], z + k * side[2], fx + k * side[1], fz + k * side[2])
	end
end

-- Two half flights round a landing. (x, z) is the shaft's north-west corner;
-- you start and arrive at the end you walk away from. Lane one is the west or
-- north one.
function Shell.dogleg(self: any, storey: number, x: number, z: number, wide: number, towards: Side)
	local o: Options = self.o
	local height = o.storeys[storey]
	local half = height // 2
	local run = math.max(half, height - half) * Shell.RUN
	local long = run + wide
	local d = HEADING[towards]
	local alongX = d[1] ~= 0
	local w, deep = if alongX then long else wide * 2, if alongX then wide * 2 else long
	local foot = {
		if d[1] < 0 then x + long elseif alongX then x else x + wide / 2,
		if d[2] < 0 then z + long elseif alongX then z + wide / 2 else z,
	}
	local back: Side = ({ north = "south", south = "north", east = "west", west = "east" } :: any)[towards]
	self:flight(storey, 0, half - 1, foot[1], foot[2], wide, towards)
	-- The landing, from the end of the first flight to the far wall.
	local reach = (half - 1) * Shell.RUN
	local first = {
		if d[1] > 0 then x + reach else x,
		if d[2] > 0 then z + reach else z,
		if d[1] < 0 then x + long - reach elseif alongX then x + long else x + wide,
		if d[2] < 0 then z + long - reach elseif alongX then z + wide else z + long,
	}
	local up = self:level(storey) + half
	self.s:box("concrete", STAIR, { o.x + first[1], up - SLAB, o.z + first[2] }, {
		o.x + first[3],
		up,
		o.z + first[4],
	})
	local steps = height - half - 1
	local reach2 = steps * Shell.RUN
	local second = {
		if d[1] > 0 then x + reach2 elseif alongX then x else x + wide,
		if d[2] > 0 then z + reach2 elseif alongX then z + wide else z,
		if d[1] < 0 then x + long - reach2 elseif alongX then x + long else x + wide * 2,
		if d[2] < 0 then z + long - reach2 elseif alongX then z + wide * 2 else z + long,
	}
	self.s:box("concrete", STAIR, { o.x + second[1], up - SLAB, o.z + second[2] }, {
		o.x + second[3],
		up,
		o.z + second[4],
	})
	self:flight(
		storey,
		half,
		steps,
		if alongX then (if d[1] > 0 then second[1] else second[3]) else x + wide * 1.5,
		if alongX then z + wide * 1.5 else (if d[2] > 0 then second[2] else second[4]),
		wide,
		back
	)
	self:void(storey + 1, x, z, x + w, z + deep)
	-- You arrive beside where you started.
	local away = { -d[1], -d[2] }
	self.s:opening("stairs", o.x + foot[1], self:level(storey), o.z + foot[2], away, wide)
	self.s:opening(
		"stairs",
		o.x + foot[1] + (if alongX then 0 else wide),
		self:level(storey + 1),
		o.z + foot[2] + (if alongX then wide else 0),
		away,
		wide
	)
end

-- A floor or catwalk at any height inside the building.
function Shell.deck(self: any, storey: number, y: number, x0: number, z0: number, x1: number, z1: number)
	local o: Options = self.o
	local top = self:level(storey) + y
	self.s:box("steel", { 126, 130, 132 }, { o.x + x0, top - 0.4, o.z + z0 }, { o.x + x1, top, o.z + z1 })
end

-- A railing at any height, along x or z.
function Shell.rail(self: any, storey: number, y: number, x0: number, z0: number, x1: number, z1: number)
	railing(self, self:level(storey) + y, x0, z0, x1, z1)
end

-- Where a thing lies when it lies on a prop: how high, and how far to the front.
local CONTAINER = { crate = true, medbox = true, gunbox = true, safe = true }

local function rest(id: string, kind: string): (number, number)
	local prop = Props[id]
	local wanted = Wanted[id]
	local low = if prop then prop.low[2] else wanted.lift or 0
	local high = if prop then prop.high[2] else low + wanted.h
	local front = if prop then prop.high[3] else wanted.d / 2
	if CONTAINER[kind] then
		return low + (high - low) * 0.55, front + 0.2
	elseif high > 4.6 then
		return 3.3, front - 0.7
	end
	return high + 0.05, 0
end

-- Loot on a prop standing anywhere, in world space.
function Shell.lootOn(
	s: Sketch.Sketch,
	zone: string,
	id: string,
	x: number,
	y: number,
	z: number,
	turn: number,
	kind: string
)
	local up, out = rest(id, kind)
	local a = math.rad(turn)
	s:mark(
		"LootPoint",
		x + math.sin(a) * out,
		y + up,
		z + math.cos(a) * out,
		{ Zone = zone, Kind = kind },
		turn
	)
end

function Shell.put(self: any, storey: number, id: string, x: number, z: number, turn: number?, loot: string?)
	local o: Options = self.o
	local y = self:level(storey)
	table.insert(self.things, { storey = storey, id = id, x = x, z = z, turn = turn or 0 })
	self.s:prop(id, o.x + x, y + (if Wanted[id] then Wanted[id].lift or 0 else 0), o.z + z, turn)
	if loot then
		Shell.lootOn(self.s, self.zone, id, o.x + x, y, o.z + z, turn or 0, loot)
	end
end

function Shell.loot(self: any, storey: number, kind: string, x: number, y: number, z: number, turn: number?)
	local o: Options = self.o
	self.s:mark(
		"LootPoint",
		o.x + x,
		self:level(storey) + y,
		o.z + z,
		{ Zone = self.zone, Kind = kind },
		turn
	)
end

function Shell.patrol(self: any, storey: number, x: number, z: number)
	local o: Options = self.o
	self.s:mark("EnemyPatrol", o.x + x, self:level(storey), o.z + z, { Zone = self.zone })
end

function Shell.enemy(self: any, storey: number, x: number, z: number, danger: number, kind: string?)
	local o: Options = self.o
	local about: { [string]: string | number } = { Zone = self.zone, Danger = danger }
	if kind then
		about.Kind = kind
	end
	self.s:mark("EnemySpawn", o.x + x, self:level(storey), o.z + z, about)
end

function Shell.quest(self: any, storey: number, id: string, x: number, y: number, z: number)
	local o: Options = self.o
	self.s:mark("QuestSpot", o.x + x, self:level(storey) + y, o.z + z, { Id = id })
end

-- The middle of a doorway that needs a key.
function Shell.locked(self: any, storey: number, key: string, x: number, z: number, turn: number?)
	table.insert(self.keys, { storey = storey, key = key, x = x, z = z, turn = turn or 0 })
end

function Shell.light(self: any, storey: number, x: number, z: number, range: number)
	local o: Options = self.o
	local y = self:level(storey) + o.storeys[storey] - SLAB - 1
	table.insert(self.lamps, { storey = storey, x = x, z = z })
	self.s:light(o.x + x, y - 0.6, o.z + z, range, 1.2, { 236, 238, 236 })
end

-- Hangs a sign or an awning on an outer wall; `y` counts from the ground floor.
function Shell.hang(self: any, side: Side, id: string, along: number, y: number, out: number?)
	local o: Options = self.o
	local off = out or 0
	local x = if side == "west" then -off elseif side == "east" then o.w + off else along
	local z = if side == "north" then -off elseif side == "south" then o.d + off else along
	local turn = ({ north = 180, south = 0, east = 90, west = -90 } :: any)[side]
	self.s:prop(id, o.x + x, self.base + y, o.z + z, turn)
end

-- A flat piece on the outside of a wall, sticking out this far.
function Shell.band(
	self: any,
	side: Side,
	surface: string,
	colour: Sketch.Colour,
	from: number,
	to: number,
	low: number,
	high: number,
	out: number
)
	Dress.strip(self, side, surface, colour, from, to, self.base + low, self.base + high, -0.1, out)
end

-- Columns under beams in a big room; the beams run along x from wall to wall.
function Shell.columns(self: any, storey: number, rect: Rect, xs: { number }, zs: { number })
	local o: Options = self.o
	local y = self:level(storey)
	local top = y + o.storeys[storey] - SLAB
	local colour: Sketch.Colour = { 214, 212, 204 }
	for _, z in zs do
		self.s:box(
			"plaster",
			colour,
			{ o.x + rect[1], top - 1.1, o.z + z - 0.7 },
			{ o.x + rect[3], top, o.z + z + 0.7 }
		)
		for _, x in xs do
			self.s:box(
				"plaster",
				colour,
				{ o.x + x - 0.8, y, o.z + z - 0.8 },
				{ o.x + x + 0.8, top - 1.1, o.z + z + 0.8 }
			)
			self.s:box(
				"planks",
				{ 128, 108, 92 },
				{ o.x + x - 0.9, y, o.z + z - 0.9 },
				{ o.x + x + 0.9, y + 0.7, o.z + z + 0.9 }
			)
		end
	end
end

-- Paints the lower part of the walls round a room, up to `high`. The rectangle
-- is the room's inside, wall to wall.
function Shell.paint(
	self: any,
	storey: number,
	rect: Rect,
	colour: Sketch.Colour,
	high: number,
	surface: string?
)
	local o: Options = self.o
	local y = self:level(storey)
	-- Every wall along one edge of the room, with its openings.
	local function edge(alongX: boolean, at: number, from: number, to: number, into: number)
		local holes: { Hole } = {}
		for _, wall in self.inners do
			if wall.storey == storey and (wall.along == "x") == alongX and math.abs(wall.at - at) < 1 then
				table.move(wall.holes, 1, #wall.holes, #holes + 1, holes)
			end
		end
		for _, wall in self.outers do
			local x = wall.side == "north" or wall.side == "south"
			local far = wall.side == "south" or wall.side == "east"
			local where = if not far then 1 elseif x then o.d - 1 else o.w - 1
			if wall.storey == storey and x == alongX and math.abs(where - at) < 0.5 then
				table.move(wall.holes, 1, #wall.holes, #holes + 1, holes)
			end
		end
		local function add(a: number, b: number, low: number, top: number)
			a, b = math.max(a, from), math.min(b, to)
			if b - a < 0.05 or top - low < 0.05 then
				return
			end
			local near, off = math.min(at, at + into), math.max(at, at + into)
			self.s:box(
				surface or "paint",
				colour,
				{ o.x + (if alongX then a else near), y + low, o.z + (if alongX then near else a) },
				{ o.x + (if alongX then b else off), y + top, o.z + (if alongX then off else b) },
				{ solid = false }
			)
		end
		table.sort(holes, function(a: Hole, b: Hole)
			return a.from < b.from
		end)
		local reached = from
		for _, hole in holes do
			add(reached, hole.from - (if hole.high == 8 then 0.55 else 0), 0, high)
			add(hole.from, hole.to, 0, math.min(hole.low, high))
			reached = math.max(reached, hole.to + (if hole.high == 8 then 0.55 else 0))
		end
		add(reached, to, 0, high)
	end
	edge(true, rect[2], rect[1], rect[3], 0.03)
	edge(true, rect[4], rect[1], rect[3], -0.03)
	edge(false, rect[1], rect[2], rect[4], 0.03)
	edge(false, rect[3], rect[2], rect[4], -0.03)
end

-- Another floor covering in one room.
function Shell.lay(self: any, storey: number, surface: string, colour: Sketch.Colour, rect: Rect)
	local o: Options = self.o
	local y = self:level(storey)
	self.s:box(
		surface,
		colour,
		{ o.x + rect[1], y - 0.02, o.z + rect[2] },
		{ o.x + rect[3], y + 0.02, o.z + rect[4] },
		{ solid = false }
	)
end

-- Heights from the ground floor.
function Shell.ladder(self: any, x: number, z: number, from: number, to: number)
	local o: Options = self.o
	self.s:climb(o.x + x, self.base + from, o.z + z, to - from)
end

-- A rectangle with holes cut out, as rectangles.
function Shell.cut(rect: Rect, holes: { Rect }): { Rect }
	local left = { rect }
	for _, hole in holes do
		local after: { Rect } = {}
		for _, r in left do
			local x0, z0 = math.max(r[1], hole[1]), math.max(r[2], hole[2])
			local x1, z1 = math.min(r[3], hole[3]), math.min(r[4], hole[4])
			if x1 - x0 < 0.01 or z1 - z0 < 0.01 then
				table.insert(after, r)
				continue
			end
			for _, piece in
				{
					{ r[1], r[2], r[3], z0 },
					{ r[1], z1, r[3], r[4] },
					{ r[1], z0, x0, z1 },
					{ x1, z0, r[3], z1 },
				}
			do
				if piece[3] - piece[1] > 0.01 and piece[4] - piece[2] > 0.01 then
					table.insert(after, piece)
				end
			end
		end
		left = after
	end
	return left
end

-- Writes the floors and the roof, then dresses it all. Call it last, when all
-- openings and furniture are known.
function Shell.close(self: any)
	local o: Options = self.o
	local inset = self.skin.thick
	self.s:box(
		(o.floors and o.floors[1]) or o.floor or "concrete",
		{ 190, 188, 182 },
		{ o.x + 0.02, math.min(-0.6, self.base - 1), o.z + 0.02 },
		{ o.x + o.w - 0.02, self.base, o.z + o.d - 0.02 }
	)
	for storey = 2, #o.storeys + (if o.open then 0 else 1) do
		local top = self:level(storey)
		local isRoof = storey > #o.storeys
		for _, r in Shell.cut({ inset, inset, o.w - inset, o.d - inset }, self.voids[storey] or {}) do
			self.s:box(
				if isRoof
					then o.roof or "roofing"
					else (o.floors and o.floors[storey]) or o.floor or "concrete",
				{ 190, 188, 182 },
				{ o.x + r[1], top - SLAB, o.z + r[2] },
				{ o.x + r[3], top, o.z + r[4] }
			)
		end
	end
	Dress.shell(self, Shell.cut)
end

export type Yard = {
	put: (id: string, x: number, z: number, turn: number?, loot: string?, y: number?) -> (),
	row: (id: string, x0: number, z0: number, x1: number, z1: number, count: number, turn: number?) -> (),
	pave: (surface: string, x0: number, z0: number, x1: number, z1: number) -> (),
	steps: (x: number, z: number, wide: number, count: number, towards: Side, from: number?) -> (),
	loot: (kind: string, x: number, y: number, z: number, turn: number?) -> (),
	patrol: (points: { { number } }) -> (),
	enemy: (x: number, z: number, danger: number, kind: string?) -> (),
	fence: (along: "x" | "z", at: number, from: number, to: number, high: number, gaps: { { number } }) -> (),
}

-- The same for what stands outside, in the sketch's own space at one height.
function Shell.yard(s: Sketch.Sketch, zone: string, ground: number?): Yard
	local y0 = ground or -0.2
	local yard = {}
	local paves: { Rect } = {}
	-- Without a height of its own a thing stands on the ground, or on paving laid before it.
	function yard.put(id: string, x: number, z: number, turn: number?, loot: string?, y: number?)
		local at = y or y0
		for _, r in if y then {} else paves do
			if x > r[1] and z > r[2] and x < r[3] and z < r[4] then
				at = y0 + PAVING
			end
		end
		s:prop(id, x, at + (if Wanted[id] then Wanted[id].lift or 0 else 0), z, turn)
		if loot then
			Shell.lootOn(s, zone, id, x, at, z, turn or 0, loot)
		end
	end
	function yard.row(
		id: string,
		x0: number,
		z0: number,
		x1: number,
		z1: number,
		count: number,
		turn: number?
	)
		for i = 0, count - 1 do
			local t = if count == 1 then 0 else i / (count - 1)
			yard.put(id, x0 + (x1 - x0) * t, z0 + (z1 - z0) * t, turn)
		end
	end
	function yard.pave(surface: string, x0: number, z0: number, x1: number, z1: number)
		s:box(surface, { 200, 198, 190 }, { x0, y0 - 0.6, z0 }, { x1, y0 + PAVING, z1 })
		table.insert(paves, { x0, z0, x1, z1 })
	end
	-- Solid steps from the middle of their foot, starting on the ground.
	function yard.steps(x: number, z: number, wide: number, count: number, towards: Side, from: number?)
		local d, low = HEADING[towards], from or y0
		for i = 1, count do
			local a, b = (i - 1) * Shell.RUN, i * Shell.RUN
			local ax = if d[1] == 0 then wide / 2 else 0
			local az = if d[2] == 0 then wide / 2 else 0
			local x0, x1 = x + d[1] * a, x + d[1] * b
			local z0, z1 = z + d[2] * a, z + d[2] * b
			s:box(
				"concrete",
				STAIR,
				{ math.min(x0, x1) - ax, low - 0.4, math.min(z0, z1) - az },
				{ math.max(x0, x1) + ax, low + i, math.max(z0, z1) + az }
			)
		end
	end
	function yard.loot(kind: string, x: number, y: number, z: number, turn: number?)
		s:mark("LootPoint", x, y0 + y, z, { Zone = zone, Kind = kind }, turn)
	end
	function yard.patrol(points: { { number } })
		for _, p in points do
			s:mark("EnemyPatrol", p[1], y0 + 0.3, p[2], { Zone = zone })
		end
	end
	function yard.enemy(x: number, z: number, danger: number, kind: string?)
		local about: { [string]: string | number } = { Zone = zone, Danger = danger }
		if kind then
			about.Kind = kind
		end
		s:mark("EnemySpawn", x, y0 + 0.3, z, about)
	end
	-- A solid concrete wall with gaps, each from one number to the next.
	function yard.fence(
		along: "x" | "z",
		at: number,
		from: number,
		to: number,
		high: number,
		gaps: { { number } }
	)
		local holes = {}
		for _, gap in gaps do
			table.insert(holes, { from = gap[1], to = gap[2], low = y0 - 0.6, high = y0 + high })
		end
		s:wall({
			along = along,
			from = from,
			to = to,
			at = at - 0.5,
			low = y0 - 0.6,
			high = y0 + high,
			skins = { { surface = "concrete", colour = { 188, 186, 180 }, thick = 1 } },
			holes = holes,
		})
	end
	return yard
end

-- The zone name goes on every mark the building makes.
function Shell.of(s: Sketch.Sketch, zone: string): (Options) -> Shell
	return function(options: Options): Shell
		local shell = Shell.new(s, options);
		(shell :: any).zone = zone
		return shell
	end
end

return Shell
