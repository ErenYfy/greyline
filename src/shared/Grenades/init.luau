--!strict
-- Every grenade and what it does.
export type Frag = {
	pieces: number, -- fragments thrown out in all directions
	damage: number, -- of one fragment close by
	penetration: number,
	armorDamage: number,
	reach: number, -- studs; beyond it nothing is hit
	pressure: number, -- damage of the blast itself right next to it
	pressureReach: number,
}

export type Smoke = { radius: number, seconds: number, colour: Color3 }

-- One that only burns or glows where it lies.
export type Light = {
	colour: Color3,
	range: number, -- studs
	bright: number,
	seconds: number, -- from the moment it is lit, also in the hand
	lit: number, -- share of getting it ready at which it lights up
	thick: number, -- studs from its middle to its side: it comes to lie on that
}

export type Grenade = {
	id: string,
	name: string,
	kind: "frag" | "flash" | "smoke" | "flare" | "stick",
	fuse: number, -- seconds after the lever flies off
	middle: number, -- studs from its foot to its middle
	frag: Frag?,
	smoke: Smoke?,
	light: Light?,
	ready: number?, -- seconds to get it out and lit, PULL without it
}

local Grenades = {}

Grenades.PULL = 1.1 -- seconds to get it out, flick the clip off and pull the pin
Grenades.RELEASE = 0.24 -- seconds from letting go of the key to it leaving the hand
Grenades.AFTER = 0.5 -- seconds until the gun comes back up
Grenades.THROW = 62 -- studs per second, about 17 metres
Grenades.TOSS = 26
Grenades.ROLLS = 6 -- seconds a light may roll on before it counts as lying
Grenades.LIFT = 0.16 -- how much a throw goes above where someone looks

local function smoke(id: string, name: string, colour: Color3): Grenade
	return {
		id = id,
		name = name,
		kind = "smoke",
		fuse = 1.6,
		middle = 0.21,
		smoke = { radius = 15, seconds = 45, colour = colour },
	}
end

local list: { Grenade } = {
	{
		id = "grenade_frag",
		name = "Fragmentation grenade",
		kind = "frag",
		fuse = 4,
		middle = 0.11,
		frag = {
			pieces = 900,
			damage = 24,
			penetration = 20,
			armorDamage = 0.5,
			reach = 80, -- about 22 metres
			pressure = 75,
			pressureReach = 14,
		},
	},
	{ id = "grenade_flash", name = "Stun grenade", kind = "flash", fuse = 1.8, middle = 0.19 },
	-- Strong ones, as signal smoke is: paler, the town's mist makes them all grey (Studio, copy 42).
	smoke("grenade_smoke", "Green smoke grenade", Color3.fromRGB(137, 193, 126)),
	smoke("grenade_smoke_red", "Red smoke grenade", Color3.fromRGB(214, 108, 94)),
	smoke("grenade_smoke_violet", "Violet smoke grenade", Color3.fromRGB(159, 123, 198)),
	smoke("grenade_smoke_yellow", "Yellow smoke grenade", Color3.fromRGB(231, 202, 103)),
	-- A railway flare: a room as bright as day in red, and everybody around knows.
	{
		id = "light_flare",
		name = "Red hand flare",
		kind = "flare",
		fuse = 0.6,
		middle = 0.45,
		ready = 1.8,
		light = {
			colour = Color3.fromRGB(255, 58, 36),
			range = 48,
			bright = 3.2,
			seconds = 75,
			lit = 0.72,
			thick = 0.05,
		},
	},
	-- A light stick: a small room for a long time, without a sound.
	{
		id = "light_stick",
		name = "Green light stick",
		kind = "stick",
		fuse = 0.6,
		middle = 0.27,
		ready = 1.4,
		light = {
			colour = Color3.fromRGB(126, 255, 84),
			range = 18,
			bright = 1.3,
			seconds = 300,
			lit = 0.62,
			thick = 0.035,
		},
	},
}

local byId: { [string]: Grenade } = {}
for _, grenade in list do
	byId[grenade.id] = grenade
end

Grenades.list = list

function Grenades.get(id: string): Grenade?
	return byId[id]
end

-- Seconds until it can be thrown.
function Grenades.wait(grenade: Grenade): number
	return grenade.ready or Grenades.PULL
end

-- How bright one still is, 0 to 1, `left` seconds before it is out. A light
-- stick gets weaker all the time, a flare only sputters at the very end.
function Grenades.glow(grenade: Grenade, left: number): number
	local light = grenade.light
	if light == nil or left <= 0 then
		return 0
	elseif grenade.kind == "stick" then
		return math.min(1, 0.25 + 1.1 * left / light.seconds) * math.min(1, left / 10)
	end
	return math.min(1, 0.15 + left / 5)
end

-- How it leaves the hand.
function Grenades.velocity(direction: Vector3, toss: boolean): Vector3
	local speed = if toss then Grenades.TOSS else Grenades.THROW
	return (direction + Vector3.new(0, Grenades.LIFT, 0)).Unit * speed
end

return Grenades
