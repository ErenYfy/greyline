--!strict
-- Time of day and weather, worked out from the real time alone. So every
-- server has the same sky, and the lobby can say what a raid will be like.
export type Kind = "clear" | "cloudy" | "overcast" | "rain" | "fog"

export type Weather = {
	kind: Kind,
	cover: number, -- of the clouds, 0 to 1
	thick: number, -- how dense they are, 0 to 1
	rain: number, -- 0 to 1
	fog: number,
	wind: number,
	sun: number, -- how much of its light gets through
	far: number, -- studs to the end of the mist in the town
}

export type Shade = { number } -- red, green, blue

export type Look = {
	brightness: number,
	ambient: Shade,
	outdoor: Shade,
	exposure: number,
	density: number, -- of the air
	haze: number,
	air: Shade,
	decay: Shade,
	cloud: Shade,
	tint: Shade,
}

local Sky = {}

Sky.SPEED = 7 -- a raid of 35 minutes takes four hours of the day
local SPELL = 40 * 60 -- real seconds one kind of weather lasts
local TURN = 6 * 60 -- of them, seconds in which it changes to the next

local kinds: { { often: number, weather: Weather } } = {
	{
		often = 22,
		weather = {
			kind = "clear",
			cover = 0.38,
			thick = 0.35,
			rain = 0,
			fog = 0,
			wind = 0.25,
			sun = 1.15,
			far = 380,
		},
	},
	{
		often = 32, -- just after rain, a low sun through thin cloud
		weather = {
			kind = "cloudy",
			cover = 0.78,
			thick = 0.62,
			rain = 0,
			fog = 0.1,
			wind = 0.35,
			sun = 1,
			far = 230,
		},
	},
	{
		often = 20,
		weather = {
			kind = "overcast",
			cover = 0.95,
			thick = 0.85,
			rain = 0,
			fog = 0.2,
			wind = 0.6,
			sun = 0.62,
			far = 280, -- grey, but the air is dry
		},
	},
	{
		often = 17,
		weather = {
			kind = "rain",
			cover = 1,
			thick = 0.95,
			rain = 1,
			fog = 0.35,
			wind = 0.8,
			sun = 0.45,
			far = 165,
		},
	},
	{
		often = 9,
		weather = {
			kind = "fog",
			cover = 0.9,
			thick = 0.5,
			rain = 0,
			fog = 1,
			wind = 0.05,
			sun = 0.55,
			far = 115,
		},
	},
}

-- The day, by the hour. In between it is mixed. 15.6 is the look the map was
-- made with.
type Key = {
	hour: number,
	brightness: number,
	ambient: Shade,
	outdoor: Shade,
	exposure: number,
	air: Shade,
	decay: Shade,
	cloud: Shade,
	tint: Shade,
}

local NIGHT: Key = {
	hour = 0,
	brightness = 0.8, -- the moon
	ambient = { 70, 78, 98 },
	outdoor = { 98, 110, 140 },
	exposure = 0.3,
	air = { 34, 42, 58 },
	decay = { 18, 22, 32 },
	cloud = { 44, 50, 62 },
	tint = { 226, 236, 255 },
}

local function at(hour: number, key: Key): Key
	local copy = table.clone(key)
	copy.hour = hour
	return copy
end

local DAY: Key = {
	hour = 12,
	brightness = 2.7,
	ambient = { 145, 150, 157 },
	outdoor = { 116, 124, 134 },
	exposure = 0.08,
	air = { 194, 203, 212 },
	decay = { 126, 134, 144 },
	cloud = { 222, 226, 230 },
	tint = { 255, 253, 250 },
}

local keys: { Key } = {
	NIGHT,
	at(4.6, NIGHT),
	{
		hour = 6.2,
		brightness = 1.1,
		ambient = { 72, 76, 88 },
		outdoor = { 66, 70, 86 },
		exposure = 0.08,
		air = { 172, 158, 158 },
		decay = { 128, 104, 98 },
		cloud = { 186, 168, 166 },
		tint = { 255, 244, 236 },
	},
	at(9, DAY),
	at(13.5, DAY),
	{
		hour = 15.6,
		brightness = 2.4,
		ambient = { 130, 135, 142 },
		outdoor = { 104, 112, 122 },
		exposure = 0.1,
		air = { 186, 194, 200 },
		decay = { 122, 126, 130 },
		cloud = { 214, 217, 220 },
		tint = { 255, 250, 242 },
	},
	{
		hour = 17.8,
		brightness = 1.3,
		ambient = { 80, 80, 92 },
		outdoor = { 74, 74, 88 },
		exposure = 0.1,
		air = { 178, 152, 138 },
		decay = { 138, 98, 78 },
		cloud = { 196, 164, 148 },
		tint = { 255, 240, 226 },
	},
	at(19.6, NIGHT),
	at(24, NIGHT),
}

local function mix(a: number, b: number, share: number): number
	return a + (b - a) * share
end

local function shade(a: Shade, b: Shade, share: number): Shade
	return { mix(a[1], b[1], share), mix(a[2], b[2], share), mix(a[3], b[3], share) }
end

-- The hour of the day in a raid. There are two raids to pick from, twelve
-- hours apart; `late` is the other one.
function Sky.hour(unix: number, late: boolean): number
	return (unix * Sky.SPEED / 3600 + (if late then 12 else 0)) % 24
end

-- 14.4 is "14:24".
function Sky.clock(hour: number): string
	local minutes = math.floor(hour * 60 + 1e-6) % 1440
	return string.format("%02d:%02d", minutes // 60, minutes % 60)
end

-- 1 by day, down to a quarter in the night.
function Sky.daylight(hour: number): number
	return math.clamp(1 - (math.abs(hour - 12) - 5.5) / 2, 0.25, 1)
end

-- What anyone would call night: some light may be left at its edges.
function Sky.night(hour: number): boolean
	return Sky.daylight(hour) < 0.5
end

-- Whether the lamps outside are on: at night, and in thick fog.
function Sky.dark(hour: number, weather: Weather): boolean
	return hour < 6.6 or hour > 17.6 or weather.fog > 0.7
end

-- Always the same throw of the dice for the same spell, 0 to 1.
local function dice(spell: number): number
	local wild = math.sin(spell * 12.9898 + 78.233) * 43758.5453
	return wild - math.floor(wild)
end

local function drawn(spell: number): Weather
	local total = 0
	for _, entry in kinds do
		total += entry.often
	end
	local left = dice(spell) * total
	for _, entry in kinds do
		left -= entry.often
		if left < 0 then
			return entry.weather
		end
	end
	return kinds[1].weather
end

function Sky.kind(kind: string): Weather?
	for _, entry in kinds do
		if entry.weather.kind == kind then
			return entry.weather
		end
	end
	return nil
end

local function between(a: Weather, b: Weather, share: number): Weather
	return {
		kind = if share < 0.5 then a.kind else b.kind,
		cover = mix(a.cover, b.cover, share),
		thick = mix(a.thick, b.thick, share),
		rain = mix(a.rain, b.rain, share),
		far = mix(a.far, b.far, share),
		fog = mix(a.fog, b.fog, share),
		wind = mix(a.wind, b.wind, share),
		sun = mix(a.sun, b.sun, share),
	}
end

function Sky.weather(unix: number): Weather
	local spell = unix // SPELL
	local into = unix - spell * SPELL
	local now = drawn(spell)
	if into < SPELL - TURN then
		return now
	end
	return between(now, drawn(spell + 1), (into - (SPELL - TURN)) / TURN)
end

function Sky.look(hour: number, weather: Weather): Look
	local a, b = keys[1], keys[2]
	for i = 1, #keys - 1 do
		if hour >= keys[i].hour then
			a, b = keys[i], keys[i + 1]
		end
	end
	local share = (hour - a.hour) / (b.hour - a.hour)
	local sun = weather.sun
	-- Without sun everything is greyer, but the shadows don't get much darker.
	local dim = 1 - (1 - math.min(1, sun)) * 0.3
	local function soft(one: Shade, two: Shade): Shade
		local mixed = shade(one, two, share)
		return { mixed[1] * dim, mixed[2] * dim, mixed[3] * dim }
	end
	return {
		brightness = mix(a.brightness, b.brightness, share) * sun,
		ambient = soft(a.ambient, b.ambient),
		outdoor = soft(a.outdoor, b.outdoor),
		exposure = mix(a.exposure, b.exposure, share),
		density = 0.33 + weather.fog * 0.3,
		haze = 1.8 + weather.fog * 3,
		air = soft(a.air, b.air),
		decay = soft(a.decay, b.decay),
		cloud = soft(a.cloud, b.cloud),
		tint = shade(a.tint, b.tint, share),
	}
end

-- What's left of how far enemies see and hear in this weather.
function Sky.sight(weather: Weather): number
	return 1 - 0.55 * weather.fog - 0.15 * weather.rain
end

function Sky.hearing(weather: Weather): number
	return 1 - 0.35 * weather.rain - 0.1 * weather.wind
end

return Sky
