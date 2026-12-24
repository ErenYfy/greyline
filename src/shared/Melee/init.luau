--!strict
-- Every melee weapon, and what one swing of it does.
local Points = require("@self/Points")

export type Attack = {
	time: number, -- seconds for the whole swing
	damage: number,
	move: "slash" | "stab" | "chop", -- key in Swing
}

export type Weapon = {
	id: string,
	name: string,
	quick: Attack,
	heavy: Attack,
	penetration: number, -- 0 to 100, like a round
	armorDamage: number,
	bleed: number, -- 1 bleeds like a gunshot of the same damage
	twoHands: boolean,
	reach: number, -- studs from the eyes
	points: Points.Points,
}

local Melee = {}

Melee.IMPACT = 0.42 -- share of the swing at which it lands
Melee.EARLY = 0.12 -- seconds a swing may land early because of the network
local ARM = 2.6 -- studs from the eyes to the end of a stretched arm

-- Rays around where someone looks: pitch and yaw in degrees, the middle first.
Melee.FAN = { { 0, 0 }, { 0, -8 }, { 0, 8 }, { -8, 0 }, { 6, 0 } }

type Numbers = {
	quick: Attack,
	heavy: Attack,
	penetration: number,
	armorDamage: number,
	bleed: number,
	twoHands: boolean?,
}

local list: { Weapon } = {}
local byId: { [string]: Weapon } = {}

local function add(id: string, name: string, n: Numbers)
	local weapon: Weapon = {
		id = id,
		name = name,
		quick = n.quick,
		heavy = n.heavy,
		penetration = n.penetration,
		armorDamage = n.armorDamage,
		bleed = n.bleed,
		twoHands = n.twoHands == true,
		reach = ARM + Points[id].length,
		points = Points[id],
	}
	table.insert(list, weapon)
	byId[id] = weapon
end

add("melee_ring7", "Ferrow Ring-7 dagger", {
	quick = { time = 0.42, damage = 22, move = "slash" },
	heavy = { time = 0.7, damage = 42, move = "stab" },
	penetration = 14,
	armorDamage = 0.1,
	bleed = 1.8,
})
add("melee_k4", "Ferrow K-4 fixed blade", {
	quick = { time = 0.46, damage = 26, move = "slash" },
	heavy = { time = 0.75, damage = 44, move = "stab" },
	penetration = 12,
	armorDamage = 0.1,
	bleed = 1.8,
})
add("melee_t78", "Tesk T78 field knife", {
	quick = { time = 0.5, damage = 28, move = "slash" },
	heavy = { time = 0.8, damage = 47, move = "stab" },
	penetration = 12,
	armorDamage = 0.1,
	bleed = 1.8,
})
add("melee_fb9", "Ferrow FB-9 bayonet", {
	quick = { time = 0.52, damage = 30, move = "slash" },
	heavy = { time = 0.82, damage = 50, move = "stab" },
	penetration = 14,
	armorDamage = 0.12,
	bleed = 1.8,
})
add("melee_sever1", "Varnhold Sever-1 survival machete", {
	quick = { time = 0.62, damage = 38, move = "slash" },
	heavy = { time = 0.95, damage = 62, move = "chop" },
	penetration = 10,
	armorDamage = 0.2,
	bleed = 1.6,
})
add("melee_cane", "Ferrow Cane 18 machete", {
	quick = { time = 0.66, damage = 40, move = "slash" },
	heavy = { time = 1, damage = 64, move = "chop" },
	penetration = 8,
	armorDamage = 0.15,
	bleed = 1.8,
})
add("melee_breach2", "Kessmark Breach-2 tactical axe", {
	quick = { time = 0.72, damage = 46, move = "slash" },
	heavy = { time = 1.1, damage = 78, move = "chop" },
	penetration = 22,
	armorDamage = 0.4,
	bleed = 1.3,
})
add("melee_ram30", "Torvin Ram-30 entry bar", {
	quick = { time = 0.95, damage = 52, move = "slash" },
	heavy = { time = 1.35, damage = 92, move = "chop" },
	penetration = 28,
	armorDamage = 0.6,
	bleed = 0.7,
	twoHands = true,
})

Melee.list = list

function Melee.get(id: string): Weapon?
	return byId[id]
end

return Melee
