--!strict
-- How much is drawn. Three levels, from weak phones (1) to good computers (3).
-- A slow screen goes down a level by itself, and back up when it has room.
export type Level = {
	grass: number, -- studs it grows around the camera
	trees: number, -- studs up to which trees are drawn whole
	lamps: number, -- studs up to which the map's lamps shine
	shadows: number, -- how many of the nearest lamps throw shadows
	gearShadows: number, -- studs up to which worn gear and guns throw shadows
	casts: number, -- studs a thing of the town has to be long to throw a shadow
	full: number, -- soldiers smaller than this on a 1080 screen wear light models (Wear/Light)
	pictures: number, -- soldiers smaller than this on a 1080 screen wear plain colours
	pixels: number, -- pieces of a soldier smaller than this on a 1080 screen are left out
	small: number, -- and slight things of the town, see Speed.slight
	puffs: number, -- share of the particles
	marks: number, -- on walls and floors at once
	cases: number, -- lying about
	rain: number, -- share of the drops
	hits: number, -- studs up to which hits and shots of others are drawn
}

export type Meter = {
	level: number,
	time: number,
	frames: number,
	slow: number, -- windows in a row that were too slow
	fast: number,
	wait: number, -- windows until it may go up again
}

local Speed = {}

Speed.LEVELS = {
	{
		grass = 45,
		trees = 60,
		lamps = 90,
		shadows = 0,
		gearShadows = 0,
		casts = 2,
		full = 160,
		pictures = 28,
		pixels = 4,
		small = 10,
		puffs = 0.3,
		marks = 25,
		cases = 10,
		rain = 0.35,
		hits = 160,
	},
	{
		grass = 95,
		trees = 100,
		lamps = 180,
		shadows = 3,
		gearShadows = 40,
		casts = 1,
		full = 100,
		pictures = 20,
		pixels = 3,
		small = 6,
		puffs = 0.6,
		marks = 60,
		cases = 24,
		rain = 0.65,
		hits = 320,
	},
	{
		grass = 150,
		trees = 160,
		lamps = 320,
		shadows = 8,
		gearShadows = 90,
		casts = 0,
		full = 80,
		pictures = 16,
		pixels = 2,
		small = 4,
		puffs = 1,
		marks = 140,
		cases = 48,
		rain = 1,
		hits = 600,
	},
} :: { Level }

-- What the parts of the settings page (Settings.DRAWN) are made of.
local PARTS: { [string]: { string } } = {
	grass = { "grass" },
	shadows = { "shadows", "gearShadows", "casts" },
	effects = { "puffs", "marks", "cases", "rain" },
	distance = { "trees", "lamps", "full", "pictures", "pixels", "small", "hits" },
}

-- What is drawn at `level`, with the parts a player wants at another one. In
-- `wants` 0 is no wish.
function Speed.mix(level: number, wants: { [string]: number }): Level
	local mixed = table.clone(Speed.LEVELS[level]) :: any
	for part, names in PARTS do
		local other: any = Speed.LEVELS[wants[part] or 0]
		if other then
			for _, name in names do
				mixed[name] = other[name]
			end
		end
	end
	return mixed
end

local WINDOW = 2 -- seconds that are looked at together
local SLOW, FAST = 40, 56 -- frames per second
local DOWN, UP = 2, 10 -- windows in a row before something changes
local PATIENCE = 60 -- windows before trying a level again that was too much
local PAUSE = 0.5 -- a frame this long is loading or another window, not drawing

function Speed.meter(level: number): Meter
	return { level = level, time = 0, frames = 0, slow = 0, fast = 0, wait = 0 }
end

-- Call every frame. Returns true when the level changed.
function Speed.step(m: Meter, dt: number): boolean
	if dt > PAUSE then
		return false
	end
	m.time += dt
	m.frames += 1
	if m.time < WINDOW then
		return false
	end
	local rate = m.frames / m.time
	m.time, m.frames = 0, 0
	m.slow = if rate < SLOW then m.slow + 1 else 0
	m.fast = if rate > FAST then m.fast + 1 else 0
	m.wait = math.max(0, m.wait - 1)
	if m.slow >= DOWN and m.level > 1 then
		m.level -= 1
		m.slow, m.fast, m.wait = 0, 0, PATIENCE
		return true
	elseif m.fast >= UP and m.level < #Speed.LEVELS and m.wait == 0 then
		m.level += 1
		m.slow, m.fast = 0, 0
		return true
	end
	return false
end

-- How many of `count` particles to draw: at least one, so nothing goes missing.
-- Vital ones, like smoke that hides people, are never thinned out.
function Speed.count(count: number, share: number, vital: boolean?): number
	return if vital then count else math.max(1, math.floor(count * share + 0.5))
end

-- Whether a piece `size` studs big can be seen at all from `away` studs. `view` is
-- the camera's angle in degrees, so a scope brings small pieces back.
function Speed.seen(size: number, away: number, view: number, pixels: number): boolean
	return size * 540 >= pixels * away * math.tan(math.rad(view / 2))
end

-- Whether a thing of the town may be left out when it is only a few pixels big.
-- Nobody may see more on a low level than on a high one: what a head could be
-- behind is always drawn. So are leaves, whoever asks has to see to that.
local LONG, HEAD = 2.5, 1.2 -- studs
function Speed.slight(size: Vector3): boolean
	local longest = math.max(size.X, size.Y, size.Z)
	local middle = size.X + size.Y + size.Z - longest - math.min(size.X, size.Y, size.Z)
	return longest <= LONG and middle < HEAD
end

-- How long a soldier may stand in one pose before the next: every frame close
-- by, less often the smaller they are, and hardly ever behind the camera, where
-- only their steps are heard. `sees` is whether the camera points their way.
function Speed.pace(away: number, view: number, sees: boolean): number
	if not sees then
		return if away < 12 then 0 else 1 / 12 -- a shadow or an elbow may still be in the picture
	end
	local looks = away * math.tan(math.rad(view / 2)) / math.tan(math.rad(35))
	return if looks < 160 then 0 elseif looks < 300 then 1 / 32 else 1 / 20
end

return Speed
