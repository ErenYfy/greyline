--!strict
-- What one sees with the eye at a scope: a large round picture with a soft dark
-- edge, the end of the scope around it, and each scope's own crosshair. The view
-- itself is zoomed, so the tube of the real model would leave only a pinhole of
-- it: client/ScopeView hides the gun and draws this instead. Plain numbers; one
-- is the radius of the clear picture, up and right are positive.
local Scopes = {}

export type Bar = { x: number, y: number, w: number, h: number, turn: number?, lit: boolean? }
export type Spot = { x: number, y: number, size: number, ring: number?, lit: boolean? } -- `ring` is how thick
export type Cross = { bars: { Bar }, spots: { Spot } }
export type Edge = { out: number, thick: number, seen: number, tone: number } -- a ring around the picture
export type Kind = "small" | "long" | "heat" | "night"

local FINE, THIN, THICK = 0.005, 0.008, 0.034

local function cross(): Cross
	return { bars = {}, spots = {} }
end

local function bar(to: Cross, x: number, y: number, w: number, h: number, turn: number?, lit: boolean?)
	table.insert(to.bars, { x = x, y = y, w = w, h = h, turn = turn, lit = lit })
end

local function spot(to: Cross, size: number, lit: boolean?, y: number?)
	table.insert(to.spots, { x = 0, y = y or 0, size = size, lit = lit })
end

local function ring(to: Cross, size: number, thick: number, lit: boolean?)
	table.insert(to.spots, { x = 0, y = 0, size = size, ring = thick, lit = lit })
end

-- Lines from the edge in to `gap`: left, right, below, and above if `up`.
local function hairs(to: Cross, gap: number, thick: number, up: boolean?, out: number?)
	local far = out or 1
	local long, middle = far - gap, (far + gap) / 2
	bar(to, -middle, 0, long, thick)
	bar(to, middle, 0, long, thick)
	bar(to, 0, -middle, thick, long)
	if up then
		bar(to, 0, middle, thick, long)
	end
end

-- Two strokes that meet in a point at (0, y).
local function arrow(to: Cross, y: number, wide: number, high: number, thick: number, lit: boolean?)
	local long = math.sqrt((wide / 2) ^ 2 + high ^ 2)
	local turn = math.deg(math.atan2(high, wide / 2))
	bar(to, -wide / 4, y - high / 2, long, thick, -turn, lit)
	bar(to, wide / 4, y - high / 2, long, thick, turn, lit)
end

-- Part of a circle, `from` and `to` in degrees, 0 right and 90 up.
local function arc(on: Cross, radius: number, from: number, to: number, thick: number, lit: boolean?)
	local count = math.max(2, math.ceil((to - from) / 15))
	local each = (to - from) / count
	for i = 1, count do
		local at = math.rad(from + (i - 0.5) * each)
		local long = 2 * radius * math.sin(math.rad(each / 2)) + thick * 0.4
		bar(
			on,
			math.cos(at) * radius,
			math.sin(at) * radius,
			long,
			thick,
			-(from + (i - 0.5) * each) - 90,
			lit
		)
	end
end

local function steps(to: Cross, count: number, apart: number, widest: number, thick: number)
	for i = 1, count do
		bar(to, 0, -i * apart, widest * (1 - (i - 1) / (count + 1)), thick)
	end
end

local styles: { [string]: () -> Cross } = {}

-- A horseshoe with a dot, all of it lit: quick up close.
function styles.horseshoe()
	local c = cross()
	arc(c, 0.17, -55, 235, 0.022, true)
	spot(c, 0.026, true)
	steps(c, 3, 0.1, 0, THIN)
	for i = 1, 3 do
		bar(c, 0, -0.17 - i * 0.075, 0.08 - i * 0.014, THIN)
	end
	return c
end

-- A lit arrow, its tip is where it hits; below it steps for further away.
function styles.arrow()
	local c = cross()
	arrow(c, 0, 0.1, 0.085, 0.02, true)
	bar(c, 0, -0.42, THIN, 0.62)
	for i = 1, 5 do
		bar(c, 0, -0.13 - i * 0.1, 0.17 - i * 0.022, THIN)
	end
	bar(c, -0.62, 0, 0.5, THIN)
	bar(c, 0.62, 0, 0.5, THIN)
	return c
end

-- Thick posts from three sides, a fine cross and a lit dot in the middle.
function styles.posts()
	local c = cross()
	hairs(c, 0.42, THICK)
	hairs(c, 0.05, FINE, true, 0.42)
	bar(c, 0, 0.71, FINE, 0.58)
	spot(c, 0.03, true)
	steps(c, 3, 0.11, 0.07, FINE)
	return c
end

-- One thick pointer from below, nothing else in the way.
function styles.pointer()
	local c = cross()
	arrow(c, 0, 0.044, 0.09, 0.016)
	bar(c, 0, -0.545, 0.044, 0.92)
	bar(c, 0, -0.045, 0.01, 0.07, nil, true)
	bar(c, -0.78, 0, 0.44, 0.02)
	bar(c, 0.78, 0, 0.44, 0.02)
	return c
end

-- Four arrows under each other and a scale to both sides, as in the East.
function styles.ladder()
	local c = cross()
	arrow(c, 0, 0.07, 0.06, 0.012, true)
	for i = 1, 3 do
		arrow(c, -0.07 - i * 0.085, 0.05, 0.042, THIN)
	end
	for _, side in { -1, 1 } do
		bar(c, side * 0.32, 0, 0.36, FINE)
		for i = 1, 5 do
			bar(
				c,
				side * (0.1 + i * 0.075),
				if i == 5 then 0.026 else 0.016,
				FINE,
				if i == 5 then 0.052 else 0.032
			)
		end
	end
	-- How far away a man is who fits between both lines.
	bar(c, -0.5, -0.62, 0.5, FINE)
	for i = 1, 5 do
		bar(c, -0.75 + i * 0.09, -0.36 - i * 0.035, 0.094, FINE, 21)
	end
	return c
end

-- A pointer that hangs from above.
function styles.thorn()
	local c = cross()
	bar(c, 0, 0.53, 0.032, 0.94)
	bar(c, 0, 0.03, 0.014, 0.06, nil, true)
	for i = 1, 3 do
		bar(c, 0, -i * 0.1, 0.1 - i * 0.018, THIN)
	end
	bar(c, 0, -0.2, FINE, 0.32)
	return c
end

-- A post from below and two bars that leave the middle open: the oldest one.
function styles.old()
	local c = cross()
	bar(c, 0, -0.51, 0.03, 0.96)
	arrow(c, 0, 0.03, 0.05, 0.012)
	bar(c, -0.6, 0, 0.8, 0.03)
	bar(c, 0.6, 0, 0.8, 0.03)
	return c
end

-- A circle to range with and a cross through it.
function styles.circle()
	local c = cross()
	hairs(c, 0.03, FINE, true)
	ring(c, 0.44, THIN)
	steps(c, 3, 0.11, 0.09, FINE)
	spot(c, 0.026, true)
	return c
end

-- Fine in the middle, thick outside: the hunter's cross.
function styles.duplex()
	local c = cross()
	hairs(c, 0.5, THICK, true)
	hairs(c, 0.03, FINE, true, 0.5)
	spot(c, 0.024, true)
	return c
end

-- A broken lit circle, marks along the cross: for sights that turn from 1.
function styles.quick()
	local c = cross()
	hairs(c, 0.62, THICK, true)
	hairs(c, 0.06, FINE, true, 0.62)
	for i = 0, 3 do
		arc(c, 0.21, 12 + i * 90, 78 + i * 90, 0.013, true)
	end
	spot(c, 0.02, true)
	for i = 1, 4 do
		bar(c, 0, -0.1 * i - 0.02, if i % 2 == 0 then 0.075 else 0.045, FINE)
	end
	return c
end

-- Marks at every step along all lines, for far away.
function styles.marks()
	local c = cross()
	hairs(c, 0.72, THICK, true)
	hairs(c, 0.025, FINE, true, 0.72)
	for i = 1, 11 do
		local long = if i % 5 == 0 then 0.06 elseif i % 2 == 0 then 0.036 else 0.022
		for _, side in { -1, 1 } do
			bar(c, side * i * 0.06, 0, FINE, long)
			bar(c, 0, side * i * 0.06, long, FINE)
		end
	end
	spot(c, 0.018, true)
	return c
end

-- The same with a tree below, to hold for wind and drop at once.
function styles.tree()
	local c = styles.marks()
	for i = 2, 10, 2 do
		for side = 1, i // 2 do
			for _, way in { -1, 1 } do
				table.insert(c.spots, { x = way * (0.06 + side * 0.06), y = -i * 0.06, size = 0.011 })
			end
		end
	end
	return c
end

-- The lit circle of a holo sight, and a plain dot, behind a magnifier.
function styles.holo()
	local c = cross()
	ring(c, 0.36, 0.022, true)
	spot(c, 0.03, true)
	for i = 0, 3 do
		local x, y = math.cos(i * math.pi / 2), math.sin(i * math.pi / 2)
		bar(c, x * 0.215, y * 0.215, 0.05, 0.022, i * 90, true)
	end
	return c
end

function styles.dot()
	local c = cross()
	spot(c, 0.055, true)
	return c
end

-- For pictures of heat and night: everything lit.
function styles.screen()
	local c = cross()
	for _, side in { -1, 1 } do
		bar(c, side * 0.23, 0, 0.3, THIN, nil, true)
		bar(c, 0, side * 0.23, THIN, 0.3, nil, true)
	end
	spot(c, 0.014, true)
	return c
end

local RED, GREEN, AMBER = { 255, 52, 34 }, { 120, 255, 110 }, { 255, 170, 50 }

type Sight = { style: string, kind: Kind, colour: { number } }
local function sight(style: string, kind: Kind, colour: { number }?): Sight
	return { style = style, kind = kind, colour = colour or RED }
end

Scopes.SIGHTS = {
	optic_prism_lantern = sight("horseshoe", "small"),
	optic_2x_prism = sight("horseshoe", "small"),
	optic_3x_prism = sight("circle", "small"),
	optic_granit_dual = sight("circle", "small"),
	optic_4x_tube = sight("arrow", "small"),
	optic_6x_steeple = sight("arrow", "small", AMBER),
	optic_turnkey = sight("posts", "small"),
	optic_4x_rampart = sight("pointer", "small", AMBER),
	optic_4x_sentinel = sight("ladder", "small"),
	optic_bastion = sight("ladder", "small", AMBER),
	optic_tulip = sight("thorn", "small"),
	optic_ploughman = sight("old", "small"),
	optic_steppe = sight("quick", "long"),
	optic_6x_vault = sight("quick", "long"),
	optic_lpvo_8 = sight("quick", "long"),
	optic_lpvo_10 = sight("tree", "long"),
	optic_6x_ranger = sight("duplex", "long"),
	optic_ridge_6x = sight("duplex", "long"),
	optic_8x_long = sight("duplex", "long"),
	optic_hunt_9 = sight("duplex", "long"),
	optic_10x_longwatch = sight("marks", "long"),
	optic_10x_short = sight("marks", "long"),
	optic_hyperion = sight("marks", "long"),
	optic_20x_marshal = sight("tree", "long"),
	optic_20x_ridge = sight("tree", "long"),
	optic_25x_farwatch = sight("tree", "long"),
	optic_thermal = sight("screen", "heat", { 255, 255, 255 }),
	optic_nv_east = sight("ladder", "night", RED),
} :: { [string]: Sight }

local made: { [string]: Cross } = {}

local HOLO, DOT = sight("holo", "small"), sight("dot", "small")

-- Nil for a sight one just looks through. With a magnifier behind it, one sees its
-- mark in that.
function Scopes.get(id: string, magnified: boolean?): Sight?
	local own = Scopes.SIGHTS[id]
	if own or not magnified then
		return own
	end
	return if string.find(id, "holo", 1, true) then HOLO else DOT
end

function Scopes.cross(style: string): Cross
	local known = made[style]
	if known == nil then
		known = styles[style]()
		made[style] = known
	end
	return known
end

-- How wide the clear picture is, as a share of the screen's height.
Scopes.WIDE = { small = 0.66, long = 0.76, heat = 0.74, night = 0.7 } :: { [Kind]: number }

-- The soft edge inside the picture, then the scope around it: how far out each
-- ring begins and how thick it is (radii), how much of it one sees and how grey
-- it is.
local SOFT, DEEP = 12, 0.16
function Scopes.edges(kind: Kind): { Edge }
	local list: { Edge } = {}
	-- Each one reaches all the way out over the ones before it, so no seams show.
	local before = 0
	for i = 1, SOFT do
		local wanted = 0.98 * (i / SOFT) ^ 2.2
		local begins = DEEP * (1 - (i - 1) / SOFT)
		table.insert(
			list,
			{ out = 1 - begins, thick = begins, seen = 1 - (1 - wanted) / (1 - before), tone = 3 }
		)
		before = wanted
	end
	local rim = if kind == "small" then 0.24 else 0.17
	table.insert(list, { out = 1, thick = rim * 0.42, seen = 1, tone = 5 })
	table.insert(list, { out = 1 + rim * 0.42, thick = rim * 0.08, seen = 1, tone = 34 })
	table.insert(list, { out = 1 + rim * 0.5, thick = rim * 0.42, seen = 1, tone = 19 })
	table.insert(list, { out = 1 + rim * 0.92, thick = rim * 0.08, seen = 1, tone = 42 })
	return list
end

function Scopes.outer(kind: Kind): number
	return if kind == "small" then 1.24 else 1.17
end

-- What carries it, below: how wide each step is, and how far down it begins.
Scopes.FOOT = { { wide = 0.62, down = 1.08 }, { wide = 0.86, down = 1.3 } }

-- How dark it is beside the scope: turned far in, the eye sees only the picture.
-- What shows heat or the night fills the whole view, so there it's always dark.
function Scopes.dark(now: number, screen: boolean?): number
	return if screen then 1 else math.clamp((now - 3.4) / 2, 0.12, 1)
end

-- How much of it is there while the gun comes up: 0 or less, the gun itself.
function Scopes.shown(aim: number): number
	return math.clamp((aim - 0.8) / 0.15, 0, 1)
end

return Scopes
