--!strict
-- Posters, notes and painted words on the walls of the finished areas. Together
-- they tell what the traders' quests are about (Progress/QuestList): a siren that
-- stayed silent, an empty train, a mayor who left by boat, 212 dead and not 31.
-- `layout.spec` checks that each one hangs on a wall and not over a window.
local Sketch = require("./Sketch")

-- What, x, y, z and the way it faces.
local list: { [string]: { { any } } } = {
	["Town centre"] = {
		{ "poster_missing", -29.94, 6.1, 36, 90 },
		{ "note_soup", -29.94, 5.7, -5, 90 },
		{ "paint_count", -86, 7.5, 40.06, 0 },
		{ "paint_siren", -86, 7.5, -40.06, 180 },
		{ "poster_mayor", -29.94, 6.1, 230, 90 },
		{ "poster_drill", -29.94, 6.1, 96, 90 },
		{ "paint_time", -100, 7.5, 120.06, 0 },
		{ "poster_mayor", 29.94, 6.1, -4, -90 },
		{ "poster_clean", 29.94, 6.1, 28, -90 },
		{ "paint_who", 69, 7.5, 50.06, 0 },
		{ "poster_clean", 29.94, 6.1, 218, -90 },
		{ "paint_here", 102, 7.5, 189.94, 180 },
		{ "poster_curfew", 29.94, 6.1, 335, -90 },
		{ "poster_missing", 29.94, 6.1, 304, -90 },
		{ "paint_count", 121, 7.5, 360.06, 0 },
		{ "poster_drill", -29.94, 6.1, 360, 90 },
		{ "paint_boat", -41, 7.5, 380.06, 0 },
	},
	["Apartment blocks"] = {
		{ "poster_drill", -560, 7.2, 260.06, 0 },
		{ "paint_count", -620.06, 8.8, 338, -90 },
		{ "paint_siren", -620.06, 8.8, 448, -90 },
		{ "paint_who", -301, 8.8, 209.94, 180 },
		{ "poster_missing", -560, 7.2, 360.06, 0 },
		{ "poster_curfew", -560, 7.2, 409.94, 180 },
		{ "paint_here", -620.06, 8.8, 238, -90 },
	},
	["Rail yard"] = {
		{ "paint_train", 449.94, 8.8, -380, -90 },
		{ "poster_clean", 472, 8.4, -319.94, 0 },
		{ "paint_count", 760, 7.5, -319.94, 0 },
		{ "poster_missing", 490, 6.1, -9.94, 0 },
		{ "paint_who", 716, 7.5, -99.94, 0 },
		{ "note_watch", 637, 5.5, -149.94, 0 },
		{ "poster_curfew", 626.94, 6.1, -176, -90 },
	},
	["Docks"] = {
		{ "poster_mayor", -470, 6.1, 580.06, 0 },
		{ "paint_here", -470, 7.5, 521.94, 180 },
		{ "paint_boat", -460.06, 7.5, 615, -90 },
		{ "poster_missing", -400, 6.1, 599.94, 180 },
		{ "note_boat", -400, 5.9, 648.06, 0 },
	},
	["South checkpoint"] = {
		{ "note_watch", 822, 5.5, 828.06, 0 },
		{ "poster_curfew", 840, 6.1, 828.06, 0 },
		{ "poster_missing", 815.94, 6.1, 820, -90 },
		{ "poster_drill", 840, 5.5, 799.94, 180 },
	},
}

local Stories = { list = list }

function Stories.hang(s: Sketch.Sketch, zone: string)
	for _, p in list[zone] do
		s:prop(p[1], p[2], p[3], p[4], p[5])
	end
end

return Stories
