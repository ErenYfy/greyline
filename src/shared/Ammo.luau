--!strict
-- Ballistic stats per ammo type. Pure module. Item data (size, price, stack)
-- for each round lives in Items.luau under the same id.
--
--   damage       flesh damage of one round (one pellet for shotguns)
--   penetration  0-70; compared against armor class * 10 in Ballistics
--   armorDamage  durability points one hit takes off armor
--   bleed        multiplier on the bleed chances of a penetrating hit
--   fracture     multiplier on the fracture chance of a limb hit
--   velocity     studs per second (tracers only for now; bullet drop comes later)

export type AmmoStats = {
	id: string,
	caliber: string,
	damage: number,
	penetration: number,
	armorDamage: number,
	bleed: number,
	fracture: number,
	velocity: number,
	tracer: boolean,
	-- Shotgun shells: projectiles per shot, each dealing `damage`. nil = 1.
	pellets: number?,
}

local list: { AmmoStats } = {
	-- 9x19 (P9 Warden)
	{
		id = "ammo_9mm_hp",
		caliber = "9x19",
		damage = 44,
		penetration = 8,
		armorDamage = 2,
		bleed = 1.5,
		fracture = 0.6,
		velocity = 1100,
		tracer = false,
	},
	{
		id = "ammo_9mm_fmj",
		caliber = "9x19",
		damage = 34,
		penetration = 22,
		armorDamage = 3,
		bleed = 1.0,
		fracture = 1.0,
		velocity = 1250,
		tracer = false,
	},
	{
		id = "ammo_9mm_ap",
		caliber = "9x19",
		damage = 28,
		penetration = 36,
		armorDamage = 4,
		bleed = 0.7,
		fracture = 1.0,
		velocity = 1350,
		tracer = false,
	},
	-- 5.56 (AR-556 Sentry)
	{
		id = "ammo_556_sp",
		caliber = "556",
		damage = 56,
		penetration = 18,
		armorDamage = 4,
		bleed = 1.4,
		fracture = 0.8,
		velocity = 2800,
		tracer = false,
	},
	{
		id = "ammo_556_fmj",
		caliber = "556",
		damage = 44,
		penetration = 34,
		armorDamage = 6,
		bleed = 1.0,
		fracture = 1.0,
		velocity = 3000,
		tracer = false,
	},
	{
		id = "ammo_556_ap",
		caliber = "556",
		damage = 38,
		penetration = 52,
		armorDamage = 8,
		bleed = 0.7,
		fracture = 1.1,
		velocity = 3100,
		tracer = true,
	},
	-- 12 gauge (M12 Harrow)
	{
		id = "ammo_12_buck",
		caliber = "12ga",
		damage = 14,
		penetration = 4,
		armorDamage = 1,
		bleed = 1.2,
		fracture = 0.5,
		velocity = 1200,
		tracer = false,
		pellets = 8,
	},
	{
		id = "ammo_12_slug",
		caliber = "12ga",
		damage = 82,
		penetration = 26,
		armorDamage = 12,
		bleed = 1.6,
		fracture = 1.6,
		velocity = 1350,
		tracer = false,
	},
}

local byId: { [string]: AmmoStats } = {}
for _, stats in list do
	assert(byId[stats.id] == nil, `duplicate ammo {stats.id}`)
	byId[stats.id] = stats
	table.freeze(stats)
end

local Ammo = {}

function Ammo.get(id: string): AmmoStats?
	return byId[id]
end

function Ammo.all(): { AmmoStats }
	return table.clone(list)
end

-- Projectiles per shot (8 for buckshot, 1 for everything else).
function Ammo.pelletCount(stats: AmmoStats): number
	return math.max(1, stats.pellets or 1)
end

function Ammo.forCaliber(caliber: string): { AmmoStats }
	local out = {}
	for _, stats in list do
		if stats.caliber == caliber then
			table.insert(out, stats)
		end
	end
	return out
end

return table.freeze(Ammo)
