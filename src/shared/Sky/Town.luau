--!strict
-- The light and the mist of the mining town, by the hour and the weather. Its
-- mist is the old kind with a start and an end, because the town was built for
-- it: at 14:00 with thin cloud everything is exactly as the map was made.
--
-- The night is black: away from a burning lamp one sees nothing without a light or
-- night vision, only roofs against the sky. What is left of the light is too
-- little to be drawn at all (`black`), so a brighter screen shows no more. Tuned on pictures (design/feel/night/night_look.py in the project's
-- files), not yet in Studio.
local Sky = require("../Sky")

type Shade = Sky.Shade

export type Look = {
	brightness: number,
	ambient: Shade, -- in rooms
	outdoor: Shade,
	exposure: number,
	fog: Shade,
	fogEnd: number, -- studs
	tint: Shade,
	saturation: number,
	contrast: number,
	black: number, -- anything darker than this isn't drawn, 0 to 1
	windows: number, -- how much daylight falls through them, 0 to 1
	shine: number, -- how much of the sky things mirror, more when wet
	sky: string, -- which picture of the sky
	reach: number, -- studs an enemy can see at most through this mist
}

local Town = {}

Town.FOG_START = 12
Town.STEPS = 12 -- pictures of the sky from night to day
local CLEAR = 230 -- studs to the end of the mist on a usual day
local THICKEST = 0.5 -- of that is left in fog
local WET = 0.2 -- of it goes in rain
local EYES = 110 / CLEAR -- enemies see no further than a player does
local THIN = 0.1 -- fog there is on a usual day
local DRY, SOAKED = 0.35, 0.9
local NIGHT_LIGHT = 0.02
local BRIGHT = 165 -- green of the mist by day, to tell how light it is outside

type Key = {
	hour: number,
	brightness: number,
	ambient: Shade,
	outdoor: Shade,
	exposure: number,
	fog: Shade,
	tint: Shade,
	saturation: number,
	contrast: number,
	black: number,
}

local function at(hour: number, key: Key): Key
	local copy = table.clone(key)
	copy.hour = hour
	return copy
end

local NIGHT: Key = {
	hour = 0,
	brightness = 0, -- the mist hides the moon
	ambient = { 3, 3, 4 },
	outdoor = { 4, 5, 7 },
	exposure = 0.05,
	fog = { 2, 2, 3 },
	tint = { 238, 244, 255 },
	saturation = -0.15,
	contrast = 0.09,
	black = 0.02,
}

local BLUE: Key = { -- before sunrise and after sunset
	hour = 5.4,
	brightness = 0.1,
	ambient = { 54, 60, 74 },
	outdoor = { 70, 79, 100 },
	exposure = 0.05,
	fog = { 50, 59, 76 },
	tint = { 243, 247, 255 },
	saturation = -0.18,
	contrast = 0.09,
	black = 0,
}

local WARM: Key = { -- the sun just over the hills: gold where it falls, blue where it doesn't
	hour = 6.8,
	brightness = 2.4,
	ambient = { 78, 82, 92 },
	outdoor = { 96, 103, 121 },
	exposure = 0.05,
	fog = { 194, 175, 154 },
	tint = { 255, 249, 242 },
	saturation = 0,
	contrast = 0.1,
	black = 0,
}

local DAY: Key = {
	hour = 14,
	brightness = 0.55,
	ambient = { 112, 113, 108 },
	outdoor = { 126, 129, 123 },
	exposure = 0.05,
	fog = { 160, 165, 156 },
	tint = { 252, 250, 240 },
	saturation = -0.24,
	contrast = 0.09,
	black = 0,
}

local keys: { Key } = {
	NIGHT,
	at(4.4, NIGHT),
	BLUE,
	WARM,
	at(8.6, DAY),
	at(15.6, DAY),
	at(17.4, WARM),
	at(18.8, BLUE),
	at(19.8, NIGHT),
	at(24, NIGHT),
}

local function mix(a: number, b: number, share: number): number
	return a + (b - a) * share
end

-- How well one is seen under the open sky, 0 to 1. At night enemies without a
-- light are as blind as players.
function Town.daylight(hour: number): number
	return math.max(NIGHT_LIGHT, (Sky.daylight(hour) - 0.25) / 0.75)
end

-- The sky takes no mist, so near the ground its picture has the colour the mist
-- has at that hour: 0 is night, STEPS is day, evenings are mornings backwards.
function Town.step(hour: number): number
	local morning = if hour < 12 then hour else 24.2 - hour
	return math.round(math.clamp((morning - 4.4) / 4.2, 0, 1) * Town.STEPS)
end

-- "dry_0" to "wet_12". The pictures are made by tools/town_sky.
local function picture(hour: number, sun: number): string
	return `{if sun < 0.75 then "wet" else "dry"}_{Town.step(hour)}`
end

function Town.look(hour: number, weather: Sky.Weather): Look
	local a, b = keys[1], keys[2]
	for i = 1, #keys - 1 do
		if hour >= keys[i].hour then
			a, b = keys[i], keys[i + 1]
		end
	end
	local share = (hour - a.hour) / (b.hour - a.hour)
	-- Bad weather takes light away, less of it where there is little, and the
	-- warmth out of what is left.
	local bad = 1 - math.min(1, weather.sun)
	local dim = 1 - bad * mix(0.15, 0.35, math.clamp(mix(a.fog[2], b.fog[2], share) / BRIGHT, 0, 1))
	local red, blue = 1 - bad * 0.05, 1 + bad * 0.05
	local function soft(one: Shade, two: Shade, less: number): Shade
		return {
			mix(one[1], two[1], share) * less * red,
			mix(one[2], two[2], share) * less,
			mix(one[3], two[3], share) * less * blue,
		}
	end
	local thick = math.clamp((weather.fog - THIN) / (1 - THIN), 0, 1)
	local fogEnd = CLEAR * mix(1, THICKEST, thick) * (1 - WET * weather.rain)
	local fog = soft(a.fog, b.fog, dim)
	return {
		brightness = mix(a.brightness, b.brightness, share) * weather.sun,
		ambient = soft(a.ambient, b.ambient, dim),
		outdoor = soft(a.outdoor, b.outdoor, dim),
		exposure = mix(a.exposure, b.exposure, share),
		fog = fog,
		fogEnd = fogEnd,
		tint = {
			mix(a.tint[1], b.tint[1], share),
			mix(a.tint[2], b.tint[2], share),
			mix(a.tint[3], b.tint[3], share),
		},
		saturation = mix(a.saturation, b.saturation, share),
		contrast = mix(a.contrast, b.contrast, share),
		black = mix(a.black, b.black, share),
		windows = math.clamp((fog[2] / BRIGHT - 0.12) / 0.88, 0, 1),
		shine = DRY + (SOAKED - DRY) * weather.rain,
		sky = picture(hour, weather.sun),
		reach = fogEnd * EYES,
	}
end

-- At night there is little power: these street lamps and two in three of the
-- hanging lamps in rooms are off. What the army runs, fires, candles and the
-- lamps of people still at home burn on.
local OFF = { Vector3.new(28.1, 0, 329), Vector3.new(28.6, 0, 196), Vector3.new(372, 0, 17.6) }
local ROOM = 140 -- degrees, the cone of a hanging lamp

function Town.burns(at: Vector3, cone: number?): boolean
	if cone and cone >= ROOM then
		return (math.floor(math.abs(at.X)) * 7 + math.floor(math.abs(at.Z)) * 13 + math.floor(at.Y)) % 3 == 0
	end
	for _, post in OFF do
		if math.abs(at.X - post.X) < 4 and math.abs(at.Z - post.Z) < 4 then
			return false
		end
	end
	return true
end

return Town
