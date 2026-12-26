--!strict
-- The place behind the menus: the tunnel out of the shelter, with cold daylight
-- at its far end. Plain data (Map/Sketch), so the game and the offline pictures
-- show the same. The soldier stands at 0, 0, 0 and looks south, at the camera.
local Sketch = require("../Map/Sketch")

local Set = {}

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

-- Back from a raid: a table between the soldier and the camera, for what they
-- brought. Its top, in studs around its middle.
Set.TABLE = { x = 0, y = 2.82, z = 3.3, w = 6.4, d = 3.2 }

-- With `home` it is where a soldier comes back to.
function Set.sketch(home: boolean?): Sketch.Sketch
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
	if home then
		local t = Set.TABLE
		s:prop("wood_crate", t.x - 1.75, 0, t.z, 1)
		s:prop("wood_crate", t.x + 1.75, 0, t.z + 0.1, -2)
		-- A blanket over both, hanging down a little at the front.
		s:box(
			"cloth",
			BLANKET,
			{ t.x - t.w / 2 - 0.15, t.y - 0.02, t.z - t.d / 2 - 0.1 },
			{ t.x + t.w / 2 + 0.15, t.y + 0.06, t.z + t.d / 2 + 0.1 }
		)
		s:box(
			"cloth",
			BLANKET,
			{ t.x - t.w / 2 - 0.15, t.y - 0.75, t.z + t.d / 2 + 0.04 },
			{ t.x + t.w / 2 + 0.15, t.y + 0.05, t.z + t.d / 2 + 0.12 }
		)
		s:light(t.x + 0.4, 7.4, t.z + 0.6, 11, 1.3, WARM)
	end
	return s
end

-- Where the soldier has to be on the screen, as shares of it, and how they are
-- looked at: `turn` is the camera to the left, `tip` up, in degrees.
export type Shot = { x: number, top: number, bottom: number, field: number, turn: number, tip: number }

-- The main menu: right of the middle, whole, with the tunnel behind them.
Set.MENU = { x = 0.61, top = 0.19, bottom = 0.965, field = 32, turn = 3, tip = -4 } :: Shot

-- Making a soldier: close to the head, right of the middle.
Set.FACE = { x = 0.66, top = 0.2, bottom = 2.12, field = 22, turn = 9, tip = -3 } :: Shot

-- The introduction: at the right edge, the words are left of them.
Set.INTRO = { x = 0.82, top = 0.14, bottom = 1.02, field = 32, turn = 12, tip = -4 } :: Shot

-- Back home: closer and from higher up, so that the table is seen from above.
Set.HOME = { x = 0.7, top = 0.05, bottom = 0.8, field = 34, turn = 0, tip = -24 } :: Shot

local TALL = 5.5 -- feet to helmet

-- `aspect` is the screen's width by its height. Returns the camera's place.
function Set.camera(shot: Shot, aspect: number): CFrame
	local half = math.tan(math.rad(shot.field / 2))
	local away = TALL / ((shot.bottom - shot.top) * 2 * half)
	local middle = (shot.top + shot.bottom) / 2
	local look = CFrame.Angles(0, math.rad(shot.turn), 0) * CFrame.Angles(math.rad(shot.tip), 0, 0)
	local to = Vector3.new((2 * shot.x - 1) * half * aspect, (1 - 2 * middle) * half, -1) * away
	return look + (Vector3.new(0, TALL / 2, 0) - look * to)
end

return Set
