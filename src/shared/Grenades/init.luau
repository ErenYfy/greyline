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

export type Grenade = {
	id: string,
	name: string,
	kind: "frag" | "flash" | "smoke",
	fuse: number, -- seconds after the lever flies off
	middle: number, -- studs from its foot to its middle
	frag: Frag?,
	smoke: Smoke?,
}

local Grenades = {}

Grenades.PULL = 1.1 -- seconds to get it out, flick the clip off and pull the pin
Grenades.RELEASE = 0.13 -- seconds from letting go of the key to it leaving the hand
Grenades.AFTER = 0.4 -- seconds until the gun comes back up
Grenades.THROW = 62 -- studs per second, about 17 metres
Grenades.TOSS = 26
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
	smoke("grenade_smoke", "Green smoke grenade", Color3.fromRGB(96, 140, 92)),
	smoke("grenade_smoke_red", "Red smoke grenade", Color3.fromRGB(168, 66, 58)),
	smoke("grenade_smoke_violet", "Violet smoke grenade", Color3.fromRGB(122, 84, 150)),
	smoke("grenade_smoke_yellow", "Yellow smoke grenade", Color3.fromRGB(196, 170, 78)),
}

local byId: { [string]: Grenade } = {}
for _, grenade in list do
	byId[grenade.id] = grenade
end

Grenades.list = list

function Grenades.get(id: string): Grenade?
	return byId[id]
end

-- How it leaves the hand.
function Grenades.velocity(direction: Vector3, toss: boolean): Vector3
	local speed = if toss then Grenades.TOSS else Grenades.THROW
	return (direction + Vector3.new(0, Grenades.LIFT, 0)).Unit * speed
end

return Grenades
