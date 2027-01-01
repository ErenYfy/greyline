--!strict
-- What every effect is made of, as plain data. client/Effects turns it into
-- particles and tools/effects/preview.py draws the same data without Studio.
--
-- Lengths are studs for an effect of scale 1, times are seconds. Everything
-- flies along the effect's own front, `spread` degrees around it.
export type Shade = { number } -- 0 to 255
export type Curve = { { number } } -- { time from 0 to 1, value }

export type Puff = {
	picture: string, -- one from Pictures
	count: number,
	life: { number }, -- from, to
	speed: { number },
	spread: number,
	size: Curve,
	clear: Curve, -- 0 solid, 1 gone
	colour: { Shade }, -- first and last
	light: number?, -- how much it glows by itself, 0 to 1
	bright: number?,
	drag: number?,
	rise: number?, -- pull upwards, negative falls
	spin: { number }?, -- degrees a second
	upright: boolean?, -- keeps the picture the right way up; others are turned at random
	along: ("flight" | "ground")?, -- picture upwards along its flight, or flat across it
	wind: boolean?, -- carried off by the wind
	stays: boolean?, -- moves with what it comes from
	tint: number?, -- share of the colour of what was hit
	vital: boolean?, -- never thinned out on weak devices
}

-- `dark` times as bright at night. Roblox draws a new light a frame late, so with
-- `ahead` the flame waits for it: without, it was gone once the wall lit up (Studio, copy 31).
export type Lamp = {
	colour: Shade,
	bright: number,
	range: number,
	seconds: number,
	dark: number?,
	reach: number?, -- its range at night
	fades: number?, -- seconds to a third at night
	ahead: boolean?,
}
export type Recipe = { puffs: { Puff }, lamp: Lamp? }

-- Not brighter and not paler: on a screen it all turns white, and the jets cross to a star.
local FLAME: Shade = { 255, 190, 116 }
local EMBER: Shade = { 255, 118, 46 }
local GAS: Shade = { 176, 172, 164 }

local recipes: { [string]: Recipe } = {}

-- Shooting ------------------------------------------------------------------

-- Burning powder at the muzzle. Scale 1 is a flash one stud long.
recipes.flash = {
	puffs = {
		{
			picture = "flash",
			count = 1,
			life = { 0.045, 0.055 }, -- Roblox lights the walls a frame later
			speed = { 1.5, 2.5 },
			spread = 4,
			size = { { 0, 0.75 }, { 1, 1 } },
			clear = { { 0, 0.05 }, { 0.6, 0.3 }, { 1, 1 } },
			colour = { FLAME, EMBER },
			light = 1,
			bright = 1,
			stays = true,
			vital = true,
		},
		{ -- the air around it, so it has no hard edge
			picture = "glow",
			count = 1,
			life = { 0.04, 0.055 },
			speed = { 1, 1.5 },
			spread = 4,
			size = { { 0, 1.7 }, { 1, 2.3 } },
			clear = { { 0, 0.68 }, { 1, 1 } },
			colour = { EMBER, EMBER },
			light = 1,
			stays = true,
			vital = true,
		},
		{
			picture = "jet",
			count = 2,
			life = { 0.025, 0.04 },
			speed = { 8, 12 },
			spread = 9,
			size = { { 0, 0.7 }, { 1, 1 } },
			clear = { { 0, 0.1 }, { 1, 1 } },
			colour = { FLAME, EMBER },
			light = 1,
			bright = 0.6,
			along = "flight",
			stays = true,
			vital = true,
		},
	},
	-- By day hardly on the walls: a whole screen that blinks hurts some people. At night
	-- it reaches the ground and the walls close by, which stayed black (Studio, copy 43),
	-- and goes slower, so a burst is a warm glow and not a flicker.
	lamp = {
		colour = { 255, 188, 112 },
		bright = 0.6,
		range = 14,
		seconds = 0.045,
		dark = 3.5,
		reach = 28,
		fades = 0.12,
		ahead = true,
	},
}

-- One tongue of flame: out of the side of a brake, or a slot of a flash hider.
recipes.jet = {
	puffs = {
		{
			picture = "jet",
			count = 2,
			life = { 0.025, 0.04 },
			speed = { 9, 14 },
			spread = 7,
			size = { { 0, 0.8 }, { 1, 1.1 } },
			clear = { { 0, 0.15 }, { 1, 1 } },
			colour = { FLAME, EMBER },
			light = 1,
			bright = 0.7,
			along = "flight",
			stays = true,
			vital = true,
		},
	},
}

-- Gas that comes after the bullet: a quick thick puff, and a thin rest that
-- hangs about. It must never hide the sights for long.
recipes.muzzleSmoke = {
	puffs = {
		{
			picture = "smoke",
			count = 2,
			life = { 0.09, 0.17 },
			speed = { 9, 20 },
			spread = 14,
			size = { { 0, 0.18 }, { 0.5, 0.7 }, { 1, 0.95 } },
			clear = { { 0, 0.45 }, { 0.4, 0.62 }, { 1, 1 } },
			colour = { { 206, 200, 188 } },
			drag = 9,
			spin = { -90, 90 },
		},
		{
			picture = "smoke",
			count = 3,
			life = { 0.35, 0.8 },
			speed = { 3, 11 },
			spread = 11,
			size = { { 0, 0.18 }, { 0.3, 0.8 }, { 1, 1.8 } },
			clear = { { 0, 0.8 }, { 0.15, 0.83 }, { 1, 1 } },
			colour = { GAS },
			drag = 6,
			rise = 0.5,
			spin = { -40, 40 },
			wind = true,
		},
	},
}

-- What leaks out next to the case.
recipes.portSmoke = {
	puffs = {
		{
			picture = "smoke",
			count = 2,
			life = { 0.08, 0.2 },
			speed = { 5, 12 },
			spread = 12,
			size = { { 0, 0.05 }, { 0.4, 0.17 }, { 1, 0.3 } },
			clear = { { 0, 0.45 }, { 0.3, 0.74 }, { 1, 1 } },
			colour = { { 214, 200, 168 }, { 176, 172, 164 } },
			drag = 8,
			rise = 0.8,
			spin = { -60, 60 },
			wind = true,
		},
	},
}

-- A brake or a big gun close to the ground blows the dirt away.
recipes.groundBlast = {
	puffs = {
		{
			picture = "dust",
			count = 9,
			life = { 0.6, 1.5 },
			speed = { 4, 14 },
			spread = 88,
			size = { { 0, 0.4 }, { 0.3, 1.6 }, { 1, 3 } },
			clear = { { 0, 0.75 }, { 0.2, 0.7 }, { 1, 1 } },
			colour = { { 148, 134, 114 } },
			drag = 4,
			spin = { -30, 30 },
			wind = true,
			tint = 0.4,
		},
	},
}

-- Thin smoke off a hot barrel; client/Effects turns the rate up with the heat.
recipes.barrel = {
	puffs = {
		{
			picture = "smoke",
			count = 24, -- a second, red hot
			life = { 0.6, 1.4 },
			speed = { 0.3, 0.7 },
			spread = 12,
			size = { { 0, 0.05 }, { 1, 0.45 } },
			clear = { { 0, 0.8 }, { 1, 1 } },
			colour = { { 200, 200, 200 } },
			rise = 1.4,
			spin = { -40, 40 },
			wind = true,
		},
	},
}

-- What bullets hit ------------------------------------------------------------

local function dust(colour: Shade, count: number, more: number, tint: number): Puff
	return {
		picture = "dust",
		count = count,
		life = { 0.35, 1.15 },
		speed = { 3, 15 },
		spread = 24,
		size = { { 0, 0.2 }, { 0.12, 0.8 * more }, { 1, 2.1 * more } },
		clear = { { 0, 0.05 }, { 0.25, 0.36 }, { 1, 1 } },
		colour = { colour },
		drag = 5,
		rise = -1.5,
		spin = { -50, 50 },
		wind = true,
		tint = tint,
	}
end

local function bits(picture: string, colour: Shade, count: number, size: number, tint: number): Puff
	return {
		picture = picture,
		count = count + 3,
		life = { 0.4, 0.95 },
		speed = { 8, 26 },
		spread = 38,
		size = { { 0, size }, { 1, size * 0.8 } },
		clear = { { 0, 0 }, { 0.85, 0 }, { 1, 1 } },
		colour = { colour },
		drag = 0.6,
		rise = -35,
		spin = { -700, 700 },
		tint = tint,
	}
end

local SPARKS: Puff = {
	picture = "spark",
	count = 7,
	life = { 0.07, 0.24 },
	speed = { 16, 44 },
	spread = 46,
	size = { { 0, 0.34 }, { 1, 0.12 } },
	clear = { { 0, 0 }, { 0.6, 0.2 }, { 1, 1 } },
	colour = { { 255, 226, 172 }, { 255, 150, 70 } },
	light = 1,
	bright = 3,
	drag = 2,
	rise = -35,
	along = "flight",
}

recipes.hit_stone = {
	puffs = { dust({ 186, 180, 168 }, 5, 1.1, 0.15), bits("chips", { 92, 88, 82 }, 7, 0.08, 0.2) },
}
recipes.hit_brick = {
	puffs = { dust({ 164, 122, 104 }, 5, 1, 0.45), bits("chips", { 150, 88, 68 }, 7, 0.07, 0.5) },
}
recipes.hit_plaster = {
	puffs = { dust({ 206, 202, 194 }, 7, 1.25, 0.3), bits("chips", { 208, 204, 196 }, 6, 0.08, 0.5) },
}
recipes.hit_tile = {
	puffs = { dust({ 196, 194, 190 }, 3, 0.8, 0.4), bits("chips", { 214, 212, 206 }, 9, 0.07, 0.6) },
}
recipes.hit_wood = {
	puffs = { dust({ 164, 138, 104 }, 3, 0.7, 0.25), bits("splinters", { 186, 150, 104 }, 8, 0.12, 0.2) },
}
recipes.hit_metal = {
	puffs = { SPARKS, dust({ 128, 126, 122 }, 1, 0.45, 0) },
}
recipes.hit_soil = {
	puffs = { dust({ 112, 95, 74 }, 6, 1.3, 0), bits("chips", { 74, 60, 45 }, 10, 0.07, 0) },
}
recipes.hit_turf = {
	puffs = {
		dust({ 104, 92, 70 }, 4, 1.05, 0),
		bits("chips", { 66, 54, 40 }, 8, 0.07, 0),
		bits("splinters", { 88, 98, 52 }, 5, 0.1, 0),
	},
}
recipes.hit_cloth = { puffs = { dust({ 168, 162, 150 }, 4, 0.7, 0.5) } }
recipes.hit_plastic = {
	puffs = { dust({ 170, 168, 164 }, 2, 0.5, 0.6), bits("chips", { 170, 168, 164 }, 5, 0.05, 0.9) },
}
recipes.hit_water = {
	puffs = {
		{
			picture = "mist",
			count = 5,
			life = { 0.3, 0.6 },
			speed = { 8, 17 },
			spread = 9,
			size = { { 0, 0.2 }, { 0.4, 0.8 }, { 1, 1.3 } },
			clear = { { 0, 0.35 }, { 0.5, 0.6 }, { 1, 1 } },
			colour = { { 206, 214, 218 } },
			drag = 1,
			rise = -30,
			spin = { -60, 60 },
		},
		{
			picture = "ripple",
			count = 1,
			life = { 0.9, 1.1 },
			speed = { 0.02, 0.02 },
			spread = 0,
			size = { { 0, 0.4 }, { 1, 3.6 } },
			clear = { { 0, 0.4 }, { 1, 1 } },
			colour = { { 222, 228, 232 } },
			along = "ground",
		},
	},
}

-- People ----------------------------------------------------------------------

-- A short puff and two or three drops, small and soon gone (docs/RATING.md).
recipes.blood = {
	puffs = {
		{
			picture = "mist",
			count = 3,
			life = { 0.14, 0.28 },
			speed = { 2, 6 },
			spread = 26,
			size = { { 0, 0.2 }, { 0.3, 0.55 }, { 1, 0.8 } },
			clear = { { 0, 0.3 }, { 0.4, 0.55 }, { 1, 1 } },
			colour = { { 92, 12, 10 }, { 70, 10, 9 } },
			drag = 5,
			rise = -4,
			spin = { -80, 80 },
		},
		{
			picture = "drops",
			count = 2,
			life = { 0.3, 0.5 },
			speed = { 4, 9 },
			spread = 30,
			size = { { 0, 0.09 }, { 1, 0.07 } },
			clear = { { 0, 0.05 }, { 0.8, 0.1 }, { 1, 1 } },
			colour = { { 84, 8, 8 } },
			drag = 0.8,
			rise = -35,
			spin = { -200, 200 },
		},
	},
}
-- What a bullet knocks out of a jacket. This is what shows from across a street.
recipes.cloth = {
	puffs = { dust({ 172, 164, 148 }, 4, 0.6, 0.2) },
}
-- A plate or a helmet takes the bullet: dust out of the cloth, no blood.
recipes.armor = {
	puffs = { dust({ 134, 128, 114 }, 4, 0.65, 0.3), bits("chips", { 96, 92, 82 }, 3, 0.05, 0.3) },
}
recipes.helmet = {
	puffs = { dust({ 134, 128, 114 }, 2, 0.5, 0.3), table.clone(SPARKS) },
}
recipes.helmet.puffs[2].count = 3

-- Grenades --------------------------------------------------------------------

recipes.frag = {
	puffs = {
		{ -- fire: one dull orange ball, gone before the eye is on it, but there by day too
			picture = "flash",
			count = 6,
			life = { 0.11, 0.18 },
			speed = { 10, 26 },
			spread = 180,
			size = { { 0, 2.6 }, { 1, 5.5 } },
			clear = { { 0, 0 }, { 0.5, 0.2 }, { 1, 1 } },
			colour = { { 255, 190, 116 }, { 206, 88, 34 } },
			light = 0.7,
			bright = 2.4,
			spin = { -200, 200 },
			vital = true,
		},
		{ -- dirty ball of smoke, thin at first: thick from the start it hid the fire (Studio, copy 32)
			picture = "smoke",
			count = 22,
			life = { 1.8, 4.2 },
			speed = { 8, 50 },
			spread = 180,
			size = { { 0, 2.4 }, { 0.06, 6 }, { 0.3, 8 }, { 1, 10 } },
			clear = { { 0, 1 }, { 0.03, 0.8 }, { 0.07, 0.1 }, { 0.2, 0.25 }, { 0.6, 0.65 }, { 1, 1 } },
			colour = { { 78, 73, 67 }, { 142, 136, 127 } },
			drag = 6,
			rise = 1,
			spin = { -20, 20 },
			wind = true,
			vital = true,
		},
		{ -- earth thrown up
			picture = "dust",
			count = 12,
			life = { 0.7, 1.6 },
			speed = { 30, 88 },
			spread = 38,
			size = { { 0, 1.4 }, { 0.15, 4.4 }, { 1, 8 } },
			clear = { { 0, 0.05 }, { 0.4, 0.4 }, { 1, 1 } },
			colour = { { 98, 86, 70 } },
			drag = 4,
			rise = -14,
			spin = { -40, 40 },
			wind = true,
			tint = 0.3,
		},
		{ -- clods and splinters
			picture = "chips",
			count = 34,
			life = { 0.7, 1.7 },
			speed = { 24, 66 },
			spread = 62,
			size = { { 0, 0.3 }, { 1, 0.24 } },
			clear = { { 0, 0 }, { 0.9, 0 }, { 1, 1 } },
			colour = { { 58, 50, 42 } },
			drag = 0.5,
			rise = -35,
			spin = { -600, 600 },
			tint = 0.3,
		},
		{ -- glowing fragments
			picture = "spark",
			count = 16,
			life = { 0.08, 0.26 },
			speed = { 50, 120 },
			spread = 85,
			size = { { 0, 1.1 }, { 1, 0.4 } },
			clear = { { 0, 0 }, { 1, 1 } },
			colour = { { 255, 214, 150 }, { 255, 128, 54 } },
			light = 1,
			bright = 3,
			drag = 2,
			along = "flight",
		},
	},
	-- A dull short knock, not a flash: brighter, whole house fronts go white (Studio, copy 30).
	lamp = { colour = { 255, 172, 98 }, bright = 2.4, range = 26, seconds = 0.07, dark = 1.8 },
}

-- Dust that hangs where a grenade went off.
recipes.haze = {
	puffs = {
		{
			picture = "smoke",
			count = 9,
			life = { 5, 9 },
			speed = { 0.4, 2.4 },
			spread = 75,
			size = { { 0, 4 }, { 1, 10 } },
			clear = { { 0, 1 }, { 0.12, 0.82 }, { 1, 1 } },
			colour = { { 150, 144, 134 } },
			drag = 0.8,
			spin = { -8, 8 },
			wind = true,
		},
	},
}

recipes.stun = {
	puffs = {
		{
			picture = "glow",
			count = 1,
			life = { 0.07, 0.09 },
			speed = { 0.1, 0.2 },
			spread = 0,
			size = { { 0, 9 }, { 1, 5 } },
			clear = { { 0, 0 }, { 1, 1 } },
			colour = { { 255, 255, 255 } },
			light = 1,
			bright = 6,
			vital = true,
		},
		{
			picture = "spark",
			count = 26,
			life = { 0.15, 0.5 },
			speed = { 20, 60 },
			spread = 120,
			size = { { 0, 0.55 }, { 1, 0.2 } },
			clear = { { 0, 0 }, { 0.7, 0.1 }, { 1, 1 } },
			colour = { { 255, 250, 236 }, { 255, 210, 150 } },
			light = 1,
			bright = 4,
			drag = 3,
			rise = -30,
			along = "flight",
		},
		{
			picture = "smoke",
			count = 9,
			life = { 1.4, 3.2 },
			speed = { 2, 9 },
			spread = 180,
			size = { { 0, 0.8 }, { 0.2, 2 }, { 1, 4.2 } },
			clear = { { 0, 0.4 }, { 0.3, 0.6 }, { 1, 1 } },
			colour = { { 214, 214, 208 } },
			drag = 3,
			rise = 0.8,
			spin = { -30, 30 },
			wind = true,
		},
	},
	lamp = { colour = { 255, 255, 255 }, bright = 18, range = 60, seconds = 0.09 },
}

-- The jet out of a smoke grenade, a second's worth. The dye gives the colour.
recipes.smokeJet = {
	puffs = {
		{
			picture = "smoke",
			count = 26,
			life = { 0.7, 1.5 },
			speed = { 5, 9 },
			spread = 14,
			size = { { 0, 0.18 }, { 0.3, 1 }, { 1, 2.6 } },
			clear = { { 0, 0.1 }, { 0.5, 0.4 }, { 1, 1 } },
			colour = { { 255, 255, 255 } },
			drag = 2.2,
			spin = { -60, 60 },
			wind = true,
			tint = 1,
			vital = true,
		},
	},
}
-- The cloud it makes. Everyone sees the same one, so it's never thinned out.
recipes.smokeCloud = {
	puffs = {
		{
			picture = "smoke",
			count = 26,
			life = { 4, 6.5 },
			speed = { 0.4, 1.6 },
			spread = 180,
			size = { { 0, 0.55 }, { 0.3, 0.8 }, { 1, 1 } },
			clear = { { 0, 1 }, { 0.1, 0.14 }, { 0.65, 0.24 }, { 1, 1 } },
			colour = { { 255, 255, 255 } },
			drag = 0.4,
			rise = 0.1,
			spin = { -9, 9 },
			wind = true,
			tint = 1,
			vital = true,
		},
		-- Smaller ones torn off all around, or the cloud has a straight edge.
		{
			picture = "smoke",
			count = 14,
			life = { 3, 5 },
			speed = { 0.5, 2.2 },
			spread = 180,
			size = { { 0, 0.18 }, { 0.4, 0.34 }, { 1, 0.5 } },
			clear = { { 0, 1 }, { 0.15, 0.45 }, { 0.6, 0.62 }, { 1, 1 } },
			colour = { { 255, 255, 255 } },
			drag = 0.4,
			rise = 0.25,
			spin = { -15, 15 },
			wind = true,
			tint = 0.9,
			vital = true,
		},
	},
}
-- What drifts right past the eyes of whoever stands in it, for depth: lighter and darker.
recipes.smokeWisps = {
	puffs = {
		{
			picture = "smoke",
			count = 8,
			life = { 2.5, 4.5 },
			speed = { 0.3, 1.1 },
			spread = 180,
			size = { { 0, 2.6 }, { 1, 5 } },
			clear = { { 0, 1 }, { 0.3, 0.5 }, { 0.65, 0.6 }, { 1, 1 } },
			colour = { { 255, 255, 255 } },
			drag = 0.4,
			spin = { -15, 15 },
			wind = true,
			tint = 0.8,
			vital = true,
		},
		{
			picture = "smoke",
			count = 7,
			life = { 2.5, 4.5 },
			speed = { 0.3, 1.1 },
			spread = 180,
			size = { { 0, 3.5 }, { 1, 7 } },
			clear = { { 0, 1 }, { 0.3, 0.35 }, { 0.65, 0.45 }, { 1, 1 } },
			colour = { { 0, 0, 0 } },
			drag = 0.4,
			spin = { -15, 15 },
			wind = true,
			tint = 0.6,
			vital = true,
		},
	},
}

-- Things that break ------------------------------------------------------------

local function shards(count: number, speed: { number }, spread: number, size: number, tint: number): Puff
	return {
		picture = "shards",
		count = count,
		life = { 0.5, 1 },
		speed = speed,
		spread = spread,
		size = { { 0, size }, { 1, size } },
		clear = { { 0, 0.15 }, { 0.8, 0.2 }, { 1, 1 } },
		colour = { { 214, 226, 224 } },
		drag = 0.4,
		rise = -35,
		spin = { -500, 500 },
		tint = tint,
	}
end

-- One piece of a pane, about two studs across. Most of it just drops.
recipes.glass = {
	puffs = {
		shards(9, { 5, 20 }, 24, 0.22, 0),
		shards(9, { 0.5, 4 }, 180, 0.32, 0),
		dust({ 216, 222, 222 }, 2, 0.6, 0),
	},
}
recipes.bottle = {
	puffs = {
		shards(12, { 3, 14 }, 70, 0.13, 0.9),
		{
			picture = "drops",
			count = 6,
			life = { 0.3, 0.6 },
			speed = { 4, 12 },
			spread = 60,
			size = { { 0, 0.09 }, { 1, 0.06 } },
			clear = { { 0, 0.3 }, { 0.8, 0.4 }, { 1, 1 } },
			colour = { { 196, 178, 132 } },
			drag = 0.8,
			rise = -35,
			spin = { -200, 200 },
		},
	},
}
-- The bulb bursts: one last spark, then thin glass and dust in the dark.
recipes.lamp = {
	puffs = {
		{
			picture = "spark",
			count = 9,
			life = { 0.1, 0.4 },
			speed = { 6, 20 },
			spread = 75,
			size = { { 0, 0.26 }, { 1, 0.1 } },
			clear = { { 0, 0 }, { 0.7, 0.2 }, { 1, 1 } },
			colour = { { 255, 236, 200 }, { 255, 156, 78 } },
			light = 1,
			bright = 3,
			drag = 1.5,
			rise = -35,
			along = "flight",
		},
		shards(10, { 1, 9 }, 90, 0.12, 0),
		dust({ 190, 188, 182 }, 2, 0.5, 0),
	},
	lamp = { colour = { 255, 236, 206 }, bright = 5, range = 22, seconds = 0.06 },
}

-- Water -----------------------------------------------------------------------

local function spray(count: number, speed: { number }, spread: number, size: number, life: { number }): Puff
	return {
		picture = "mist",
		count = count,
		life = life,
		speed = speed,
		spread = spread,
		size = { { 0, size * 0.3 }, { 0.4, size * 0.8 }, { 1, size * 1.3 } },
		clear = { { 0, 0.4 }, { 0.5, 0.65 }, { 1, 1 } },
		colour = { { 204, 212, 216 } },
		drag = 1,
		rise = -30,
		spin = { -60, 60 },
	}
end

local function ring(size: number, seconds: number): Puff
	return {
		picture = "ripple",
		count = 1,
		life = { seconds, seconds * 1.2 },
		speed = { 0.02, 0.02 },
		spread = 0,
		size = { { 0, size * 0.15 }, { 1, size } },
		clear = { { 0, 0.45 }, { 1, 1 } },
		colour = { { 220, 226, 230 } },
		along = "ground",
	}
end

-- A step through it, somebody falling in, a grenade going off in it.
recipes.wade = { puffs = { spray(3, { 3, 8 }, 40, 0.5, { 0.25, 0.5 }), ring(4, 1) } }
recipes.plunge = { puffs = { spray(14, { 7, 20 }, 38, 1.3, { 0.5, 1 }), ring(9, 1.6) } }
recipes.plume = {
	puffs = {
		spray(26, { 24, 72 }, 13, 4.5, { 1, 2 }),
		spray(12, { 10, 30 }, 60, 3.5, { 0.7, 1.3 }),
		ring(10, 2.2),
	},
}

-- The world -------------------------------------------------------------------

-- Rain on the ground: a little crown and a ring that runs outwards.
recipes.raindrop = {
	puffs = {
		{
			picture = "drops",
			count = 3,
			life = { 0.1, 0.2 },
			speed = { 3.5, 7.5 },
			spread = 42,
			size = { { 0, 0.085 }, { 1, 0.05 } },
			clear = { { 0, 0.2 }, { 0.6, 0.4 }, { 1, 1 } },
			colour = { { 226, 233, 242 } },
			rise = -48,
		},
		{
			picture = "ripple",
			count = 1,
			life = { 0.32, 0.5 },
			speed = { 0.02, 0.02 },
			spread = 0,
			size = { { 0, 0.12 }, { 1, 1.1 } },
			clear = { { 0, 0.15 }, { 0.5, 0.5 }, { 1, 1 } },
			colour = { { 222, 230, 238 } },
			along = "ground",
		},
	},
}

-- A thick drop off the edge of a roof.
recipes.drip = {
	puffs = {
		{
			picture = "drops",
			count = 5,
			life = { 0.14, 0.26 },
			speed = { 5, 10 },
			spread = 50,
			size = { { 0, 0.12 }, { 1, 0.06 } },
			clear = { { 0, 0.1 }, { 0.6, 0.35 }, { 1, 1 } },
			colour = { { 226, 233, 242 } },
			rise = -48,
		},
		{
			picture = "ripple",
			count = 1,
			life = { 0.4, 0.6 },
			speed = { 0.02, 0.02 },
			spread = 0,
			size = { { 0, 0.14 }, { 1, 1.3 } },
			clear = { { 0, 0.2 }, { 0.5, 0.55 }, { 1, 1 } },
			colour = { { 222, 230, 238 } },
			along = "ground",
		},
	},
}

-- Crumbs of a wall that fly past the eyes of whoever stands beside the hole.
recipes.grit = {
	puffs = {
		{
			picture = "glow",
			count = 14,
			life = { 0.12, 0.3 },
			speed = { 14, 30 },
			spread = 24,
			size = { { 0, 0.035 }, { 1, 0.03 } },
			clear = { { 0, 0.15 }, { 0.8, 0.35 }, { 1, 1 } },
			colour = { { 178, 170, 158 } },
			drag = 2,
			rise = -12,
			tint = 0.6,
		},
		{
			picture = "smoke",
			count = 3,
			life = { 0.35, 0.8 },
			speed = { 4, 9 },
			spread = 30,
			size = { { 0, 0.3 }, { 1, 1.9 } },
			clear = { { 0, 0.55 }, { 0.4, 0.8 }, { 1, 1 } },
			colour = { { 190, 184, 172 } },
			drag = 3,
			spin = { -40, 40 },
			tint = 0.5,
		},
	},
}

-- The end of a burning flare: a short white-hot jet, sparks, thin smoke in its light.
recipes.flare = {
	puffs = {
		{
			picture = "glow",
			count = 40,
			life = { 0.06, 0.14 },
			speed = { 3, 6 },
			spread = 16,
			size = { { 0, 0.34 }, { 1, 0.1 } },
			clear = { { 0, 0 }, { 1, 0.9 } },
			colour = { { 255, 214, 196 }, { 255, 70, 44 } },
			light = 1,
			bright = 6,
			vital = true,
		},
		{ -- seen from the other end of the street
			picture = "glow",
			count = 12,
			life = { 0.12, 0.2 },
			speed = { 0, 0.1 },
			spread = 0,
			size = { { 0, 2.6 }, { 1, 2.1 } },
			clear = { { 0, 0.72 }, { 1, 0.86 } },
			colour = { { 255, 58, 36 } },
			light = 1,
			bright = 3,
			vital = true,
		},
		{
			picture = "glow",
			count = 9,
			life = { 0.25, 0.6 },
			speed = { 5, 9 },
			spread = 32,
			size = { { 0, 0.07 }, { 1, 0.03 } },
			clear = { { 0, 0 }, { 0.7, 0.2 }, { 1, 1 } },
			colour = { { 255, 200, 160 }, { 255, 96, 48 } },
			light = 1,
			bright = 4,
			drag = 1,
			rise = -9,
		},
		{
			picture = "smoke",
			count = 5,
			life = { 2.5, 4 },
			speed = { 1.4, 2.4 },
			spread = 12,
			size = { { 0, 0.25 }, { 0.4, 1.3 }, { 1, 3 } },
			clear = { { 0, 1 }, { 0.1, 0.72 }, { 0.5, 0.86 }, { 1, 1 } },
			colour = { { 214, 204, 200 } },
			rise = 1.2,
			drag = 0.5,
			spin = { -25, 25 },
			wind = true,
		},
	},
}

-- A fire in a drum or a ring of stones, a second's worth. Scale 1 is a drum.
recipes.fire = {
	puffs = {
		{
			picture = "fire",
			count = 9,
			life = { 0.55, 0.95 },
			speed = { 1.6, 3.2 },
			spread = 9,
			size = { { 0, 1.1 }, { 0.3, 1.9 }, { 1, 0.9 } },
			clear = { { 0, 1 }, { 0.12, 0.12 }, { 0.6, 0.35 }, { 1, 1 } },
			colour = { { 255, 214, 160 }, { 255, 140, 74 } },
			light = 0.9,
			bright = 1.8,
			rise = 2,
			upright = true,
			vital = true,
		},
		{
			picture = "smoke",
			count = 3,
			life = { 3, 5 },
			speed = { 2.5, 4 },
			spread = 9,
			size = { { 0, 0.7 }, { 0.3, 1.9 }, { 1, 4.6 } },
			clear = { { 0, 1 }, { 0.15, 0.78 }, { 0.5, 0.86 }, { 1, 1 } },
			colour = { { 66, 63, 60 }, { 122, 118, 114 } },
			rise = 0.7,
			drag = 0.3,
			spin = { -25, 25 },
			wind = true,
		},
		{
			picture = "glow",
			count = 3,
			life = { 0.7, 1.7 },
			speed = { 3, 6 },
			spread = 20,
			size = { { 0, 0.09 }, { 1, 0.04 } },
			clear = { { 0, 0 }, { 0.7, 0.2 }, { 1, 1 } },
			colour = { { 255, 190, 104 }, { 255, 98, 36 } },
			light = 1,
			bright = 3,
			drag = 0.6,
			rise = 1.4,
			wind = true,
		},
	},
}

-- Dust in the air of a room. It takes the light that falls on it, so it only
-- shows in front of a lamp or a window.
recipes.motes = {
	puffs = {
		{
			picture = "mote",
			count = 14,
			life = { 5, 9 },
			speed = { 0.05, 0.35 },
			spread = 180,
			size = { { 0, 0.02 }, { 1, 0.02 } },
			clear = { { 0, 1 }, { 0.2, 0.55 }, { 0.8, 0.55 }, { 1, 1 } },
			colour = { { 232, 226, 214 } },
		},
	},
}

-- Breath in cold air.
recipes.breath = {
	puffs = {
		{
			picture = "smoke",
			count = 3,
			life = { 0.7, 1.4 },
			speed = { 1.4, 2.8 },
			spread = 11,
			size = { { 0, 0.1 }, { 0.4, 0.42 }, { 1, 0.8 } },
			clear = { { 0, 1 }, { 0.12, 0.88 }, { 1, 1 } },
			colour = { { 220, 226, 232 } },
			drag = 2.4,
			rise = 0.4,
			spin = { -30, 30 },
			wind = true,
		},
	},
}

return recipes
