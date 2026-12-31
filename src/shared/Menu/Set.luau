--!strict
-- The place behind the menus: the tunnel out of the shelter, with cold daylight
-- at its far end. Plain data (Map/Sketch), so the game and the offline pictures
-- show the same. The soldier stands at 0, 0, 0 and looks south, at the camera.
local Sketch = require("../Map/Sketch")

local Set = {}

-- Where it stands in the lobby: over and behind the eye that looks down on the hideout
-- (Hideout/View), out of its sight. Lamps far from the camera go out and take two
-- seconds to come back, so the two places have to be near each other.
Set.PLACE = CFrame.new(16, 272, 232)

local WEST, EAST, HIGH = -13, 10, 11.4
local NEAR, FAR = 26, -84 -- behind the camera, and where the daylight is

local WALL: Sketch.Colour = { 112, 114, 112 }
local LOW: Sketch.Colour = { 66, 76, 70 } -- the old paint up to the chest
local RIB: Sketch.Colour = { 92, 94, 94 }
local FLOOR: Sketch.Colour = { 104, 104, 100 }
local WARM: Sketch.Colour = { 255, 230, 200 }
local COLD: Sketch.Colour = { 194, 207, 214 }
local BLANKET: Sketch.Colour = { 74, 78, 58 }

-- What Lighting has to be while the set is shown.
Set.AIR = {
	Ambient = { 58, 61, 64 },
	OutdoorAmbient = { 58, 61, 64 },
	FogColor = { 78, 84, 87 },
	FogStart = 24,
	FogEnd = 150,
	Brightness = 0,
	ClockTime = 0,
	EnvironmentDiffuseScale = 0,
	EnvironmentSpecularScale = 0.25,
	ExposureCompensation = 0.35,
} :: { [string]: any }

-- A trader's table, between them and the camera. Its top, in studs around its middle.
Set.TABLE = { x = 0, y = 2.82, z = 3.3, w = 5.4, d = 3 }

local BOARDS: { { colour: Sketch.Colour, longer: number, off: number, lower: number } } = {
	{ colour = { 104, 88, 68 }, longer = 0.05, off = -0.1, lower = 0 },
	{ colour = { 122, 104, 80 }, longer = 0.16, off = 0.05, lower = 0.012 },
	{ colour = { 96, 80, 62 }, longer = 0.08, off = 0.12, lower = 0 },
	{ colour = { 116, 98, 74 }, longer = 0.2, off = -0.06, lower = 0.008 },
	{ colour = { 108, 90, 68 }, longer = 0.1, off = 0.04, lower = 0 },
}

-- With `stall` there is the table that a trader stands behind.
function Set.sketch(stall: boolean?): Sketch.Sketch
	local s = Sketch.new(0, 0, 0)
	s:box("concrete", FLOOR, { WEST, -1, FAR }, { EAST, 0, NEAR })
	s:box("concrete", RIB, { WEST, HIGH, FAR }, { EAST, HIGH + 1, NEAR })
	for _, side in { { WEST - 1, WEST, WEST + 0.06 }, { EAST, EAST + 1, EAST - 0.06 } } do
		s:box("concrete", WALL, { side[1], 0, FAR }, { side[2], HIGH, NEAR })
		local a, b = math.min(side[2], side[3], side[1]), math.max(side[1], side[2], side[3])
		s:box(
			"paint",
			LOW,
			{ if side[1] < 0 then WEST else a, 0, FAR },
			{ if side[1] < 0 then b else EAST, 3.6, NEAR }
		)
	end
	-- Ribs every few steps give the tunnel its depth.
	for z = 14, FAR + 6, -14 do
		s:box("concrete", RIB, { WEST, 0, z - 0.7 }, { WEST + 1.1, HIGH, z + 0.7 })
		s:box("concrete", RIB, { EAST - 1.1, 0, z - 0.7 }, { EAST, HIGH, z + 0.7 })
		s:box("concrete", RIB, { WEST, HIGH - 1, z - 0.7 }, { EAST, HIGH, z + 0.7 })
	end
	-- The way out: doors that stand open a gap, with the day behind them.
	s:box("rust", { 96, 88, 80 }, { WEST, 0, FAR + 2 }, { -5.2, HIGH, FAR + 2.8 })
	s:box("rust", { 96, 88, 80 }, { -2.6, 0, FAR + 2 }, { EAST, HIGH, FAR + 2.8 })
	s:box("glow", { 122, 130, 132 }, { WEST, 0, FAR + 0.4 }, { EAST, HIGH, FAR + 0.8 })
	-- Along the ceiling.
	for z = 14, FAR + 12, -12 do
		s:prop("ceiling_pipes", WEST + 3, HIGH - 1, z, 90)
		s:prop("cable_tray", EAST - 2.6, HIGH - 1, z, 90)
	end
	s:prop("sign_way_out", -7, HIGH - 2.3, -41.2, 0)
	-- What people left who go out here: gear on the west wall, cover on the east.
	s:prop("locker_row", WEST + 1.2, 0, -5.6, 90)
	s:prop("gun_crate", WEST + 2.2, 0, 3.4, 90)
	s:prop("ammo_boxes", WEST + 2.4, 2.45, 3.6, 76)
	s:prop("wood_crate", 7.4, 0, -4.6, 12)
	s:prop("wood_crate", 7.9, 0, -8.2, -8)
	s:prop("wood_crate", 7.6, 2.82, -6.2, 31, 0.8)
	s:prop("poster_curfew", EAST - 0.05, 6.1, 0.6, -90)
	s:prop("meter_box", EAST - 0.05, 1.4, -11, -90)
	s:prop("jersey_barrier", 3.5, 0, -30, 8)
	s:prop("jersey_barrier", -8.4, 0, -36, -4)
	s:prop("sandbags", 4.2, 0, -52, 4)
	s:prop("hedgehog", -5, 0, -60, 30)
	s:prop("cable_reel", -9.6, 0, -22, 40, 0.8)
	s:prop("fuel_cans", 7.6, 0, -18.6, -70)
	s:overlay("oil", -3.6, 0.03, -7, 7, 7, "up", 40)
	s:overlay("dirt", 4, 0.03, 3, 9, 9, "up", 110)
	s:overlay("leak", EAST - 0.05, 8, -5, 3, 6, "west")
	s:overlay("leak", WEST + 0.08, 8, -18, 4, 6, "east")
	-- Light: a lamp from the front left on the face, daylight on the shoulders
	-- from behind, and tired lamps all the way down.
	s:light(-6.5, 8.6, 8.5, 22, 0.58, WARM)
	s:light(5.5, 9.4, -8, 18, 1.6, COLD)
	s:light(-7, 7.6, -7, 12, 0.35, WARM)
	for _, z in { -24, -45 } do
		s:prop("ceiling_light", -1.5, HIGH - 0.02, z, 90)
		s:light(-1.5, HIGH - 1.6, z, 18, 0.6, WARM)
	end
	s:light(-0.5, 6, FAR + 10, 40, 1.6, COLD)
	if stall then
		local t = Set.TABLE
		s:prop("wood_crate", t.x - 1.15, 0.01, t.z - 0.05, 1, 0.98)
		s:prop("wood_crate", t.x + 1.15, 0.01, t.z - 0.05, -1, 0.98)
		-- Old planks across both, none as long or as brown as the next.
		local deep = (t.d + 0.2) / #BOARDS
		for i, board in BOARDS do
			local z = t.z - (t.d + 0.2) / 2 + (i - 1) * deep
			local half = t.w / 2 + board.longer
			s:box(
				"planks",
				board.colour,
				{ t.x - half + board.off, t.y - 0.12, z + 0.02 },
				{ t.x + half + board.off, t.y + 0.06 - board.lower, z + deep - 0.02 }
			)
		end
		s:light(t.x + 0.4, 6.6, t.z + 1.8, 8, 0.9, WARM)
	end
	return s
end

local PLY: Sketch.Colour = { 136, 116, 88 }
local CANVAS: { [string]: Sketch.Colour } = {
	quartermaster = { 72, 76, 56 },
	ilse = { 128, 134, 130 },
	tinker = { 86, 72, 54 },
	broker = { 52, 46, 48 },
}

-- What stands behind a trader, who is where the soldier is otherwise: a canvas
-- hung across the tunnel, and what they live from. It goes with the set that has the table.
function Set.stall(trader: string): Sketch.Sketch
	local s = Sketch.new(0, 0, 0)
	local z = -5.6
	s:box("cloth", CANVAS[trader] or BLANKET, { WEST, 0.1, z - 0.12 }, { 7.4, 9.3, z })
	s:box("planks", PLY, { WEST, 9.2, z - 0.2 }, { 7.6, 9.5, z + 0.1 })
	s:box("planks", PLY, { 7.3, 0, z - 0.25 }, { 7.6, 9.5, z + 0.15 })
	-- The camera is left of them: most is seen from -3 to 6.
	if trader == "quartermaster" then
		s:prop("gun_wall", 1.9, 1.2, z, 0)
		s:prop("gun_crate", -1.8, 0, z + 1.9, 3)
		s:prop("ammo_boxes", -1.6, 2.45, z + 1.9, -8)
		s:prop("gun_crate", 5.4, 0, z + 1.9, -5)
		s:prop("ammo_boxes", 5.6, 2.45, z + 1.8, 10)
	elseif trader == "ilse" then
		s:prop("medicine_cabinet", -1.3, 0, z + 1.1, 0)
		s:prop("medicine_cabinet", 4.6, 0, z + 1.1, 0)
		s:prop("med_trolley", 1.6, 0, z + 1.6, 6)
		s:prop("medical_crate", -4.8, 0, z + 1.6, 8)
	elseif trader == "tinker" then
		s:prop("tool_board", -1, 6, z + 0.02, 0)
		s:prop("workbench", -0.9, 0, z + 1.6, 0)
		s:prop("metal_shelf", 5, 0, z + 1.1, 0)
	else
		s:prop("filing_cabinet", -2.3, 0, z + 1.3, 0)
		s:prop("filing_cabinet", -0.5, 0, z + 1.3, 0)
		s:prop("safe", 4.3, 0, z + 1.8, -6)
		s:prop("lantern", 4.2, 3, z + 1.7, 20)
		s:prop("wood_crate", -5, 0, z + 1.9, 14)
		s:light(4.2, 4.6, z + 2.6, 9, 0.7, { 255, 196, 130 })
	end
	s:light(-0.5, 8, z + 3.6, 13, 0.75, WARM)
	return s
end

-- What is seen behind the gun that is worked on, from the camera's place: a plain
-- dark wall with a pool of light in its middle, so that a black gun stands out and
-- nothing else does. Tools and shelves behind it were only in the way.
function Set.workshop(): Sketch.Sketch
	local s = Sketch.new(0, 0, 0)
	local z, floor, roof = -19, -6.2, 6.4
	local wall: Sketch.Colour, low: Sketch.Colour = { 62, 64, 64 }, { 40, 45, 43 }
	local rib: Sketch.Colour, pipe: Sketch.Colour = { 50, 52, 52 }, { 44, 44, 42 }
	s:box("paint", wall, { -20, -1.5, z - 1 }, { 20, roof, z })
	s:box("paint", low, { -20, floor, z - 1 }, { 20, -1.5, z + 0.05 })
	s:box("concrete", low, { -20, floor - 1, z }, { 20, floor, 4 })
	s:box("concrete", low, { -20, roof, z }, { 20, roof + 1, 4 })
	for _, x in { -7.2, 6 } do
		s:box("concrete", rib, { x, floor, z }, { x + 0.8, roof, z + 0.7 })
	end
	s:box("steel", pipe, { -20, 3.3, z + 0.7 }, { 20, 3.42, z + 0.82 })
	s:box("steel", pipe, { -20, 3.55, z + 0.7 }, { 20, 3.75, z + 0.9 })
	s:overlay("leak", -3, 2.2, z + 0.02, 2.4, 5, "south")
	s:light(0.8, 1.4, z + 6.5, 13, 0.38, { 236, 243, 244 })
	return s
end

-- The lamps on that gun: over the camera's shoulder, from the other side, and
-- from behind along its edges. They don't reach the wall. A bit cold: the game's
-- light makes browns redder, and a sand gun came out orange (seen in Studio). Weak in front, or black metal looks like pale
-- plastic: a black receiver should be about 45 to 60 of 255 on the screen.
Set.GUN_LAMPS = {
	{ at = { -4, 5, -1.5 }, range = 14, bright = 0.4, colour = { 230, 243, 255 } },
	{ at = { 6, 0.5, -3 }, range = 13, bright = 0.2, colour = { 236, 245, 255 } },
	{ at = { 1.5, 4.5, -10 }, range = 12, bright = 1.1, colour = COLD },
} :: { { at: { number }, range: number, bright: number, colour: Sketch.Colour } }

-- Where the soldier has to be on the screen, as shares of it, and how they are
-- looked at: `turn` is the camera to the left, `tip` up, in degrees.
export type Shot = { x: number, top: number, bottom: number, field: number, turn: number, tip: number }

-- The main menu: right of the middle, whole, with the tunnel behind them.
Set.MENU = { x = 0.61, top = 0.19, bottom = 0.965, field = 32, turn = 3, tip = -4 } :: Shot

-- Making a soldier: close to the head, right of the middle.
Set.FACE = { x = 0.66, top = 0.2, bottom = 2.12, field = 22, turn = 9, tip = -3 } :: Shot

-- A page of the lobby with something on both sides of the soldier.
Set.BESIDE = { x = 0.538, top = 0.2, bottom = 0.9, field = 32, turn = 3, tip = -4 } :: Shot

-- The same with the squad around them, who have to fit in between too.
Set.SQUAD = { x = 0.508, top = 0.27, bottom = 0.86, field = 32, turn = 3, tip = -4 } :: Shot

-- The insurance: between the table and what is on its way.
Set.INSURED = { x = 0.587, top = 0.22, bottom = 0.86, field = 32, turn = 3, tip = -4 } :: Shot

-- What they wear: bigger, at the right.
Set.WORN = { x = 0.815, top = 0.13, bottom = 0.92, field = 32, turn = 3, tip = -4 } :: Shot

-- The introduction: at the right edge, the words are left of them.
Set.INTRO = { x = 0.82, top = 0.14, bottom = 1.02, field = 32, turn = 12, tip = -4 } :: Shot

-- Out of a raid: in the middle, whole, between the word over them and the button.
Set.OUT = { x = 0.5, top = 0.235, bottom = 0.885, field = 32, turn = 3, tip = -4 } :: Shot

-- Who goes into the raid: two of them side by side, this many studs from the middle.
Set.WHO = { x = 0.5, top = 0.17, bottom = 0.92, field = 32, turn = 0, tip = -4 } :: Shot
Set.APART = 2.75

local TALL = 5.5 -- feet to helmet

-- Where the squad stands around you: studs beside and behind your place.
Set.MATES = {
	{ side = -2.8, back = 2.6 },
	{ side = 2.8, back = 2.6 },
	{ side = -1.75, back = 5.6 },
} :: { { side: number, back: number } }

local CROWN, CHEST = 5.55, 3.05 -- how high a portrait starts and ends
local CLOSE = 30 -- its field of view: with more, a face at the edge of the screen gets wide

-- Head and shoulders of who stands there, filling a box on the screen: its
-- middle, top and bottom as shares of it. They are looked at from the front,
-- wherever on the screen the box is.
function Set.portrait(x: number, top: number, bottom: number, aspect: number): Shot
	local stud = (bottom - top) / (CROWN - CHEST)
	local feet = bottom + CHEST * stud
	local half = math.tan(math.rad(CLOSE / 2))
	return {
		x = x,
		top = feet - TALL * stud,
		bottom = feet,
		field = CLOSE,
		turn = math.deg(math.atan((2 * x - 1) * half * aspect)),
		tip = -3 - math.deg(math.atan((1 - top - bottom) * half)),
	}
end

-- Where somebody `studs` beside the soldier's place is on the screen, 0 to 1.
function Set.beside(shot: Shot, aspect: number, studs: number): number
	return shot.x + studs * (shot.bottom - shot.top) / TALL / aspect
end

-- `aspect` is the screen's width by its height. Returns the camera's place.
function Set.camera(shot: Shot, aspect: number): CFrame
	local half = math.tan(math.rad(shot.field / 2))
	local away = TALL / ((shot.bottom - shot.top) * 2 * half)
	local middle = (shot.top + shot.bottom) / 2
	local look = CFrame.Angles(0, math.rad(shot.turn), 0) * CFrame.Angles(math.rad(shot.tip), 0, 0)
	local to = Vector3.new((2 * shot.x - 1) * half * aspect, (1 - 2 * middle) * half, -1) * away
	return look + (Vector3.new(0, TALL / 2, 0) - look * to)
end

-- Where on the screen the feet of somebody are who stands there, as shares of it.
function Set.feet(shot: Shot, aspect: number, side: number, back: number): (number, number)
	local half = math.tan(math.rad(shot.field / 2))
	local to = Set.camera(shot, aspect):PointToObjectSpace(Vector3.new(side, 0, -back))
	return 0.5 + to.X / -to.Z / half / aspect / 2, 0.5 - to.Y / -to.Z / half / 2
end

return Set
