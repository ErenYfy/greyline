--!strict
-- Ballistic stats per ammo type. Pure module. Item data (size, price, stack)
-- for each round lives in Items.luau under the same id.
--
--   damage       flesh damage of one round (one pellet for shotguns)
--   penetration  0-70; compared against armor class * 10 in Ballistics
--   armorDamage  durability points one hit takes off armor
--   bleed        multiplier on the bleed chances of a penetrating hit
--   fracture     multiplier on the fracture chance of a limb hit
--   velocity     muzzle velocity in studs per second (1 stud = 0.28 m)
--   drag         per-second velocity decay for Projectile.step (nil = 0.08;
--                heavy rifle rounds lower). Read it with Ammo.dragOf.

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
	drag: number?,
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
	-- .45 ACP (K-45 Bramble): slow, heavy, hits hard but stops at armor
	{
		id = "ammo_45_hp",
		caliber = "45acp",
		damage = 58,
		penetration = 9,
		armorDamage = 3,
		bleed = 1.6,
		fracture = 0.7,
		velocity = 880,
		tracer = false,
		drag = 0.12,
	},
	{
		id = "ammo_45_fmj",
		caliber = "45acp",
		damage = 48,
		penetration = 21,
		armorDamage = 4,
		bleed = 1.0,
		fracture = 1.0,
		velocity = 930,
		tracer = false,
		drag = 0.11,
	},
	{
		id = "ammo_45_ap",
		caliber = "45acp",
		damage = 40,
		penetration = 33,
		armorDamage = 6,
		bleed = 0.7,
		fracture = 1.1,
		velocity = 1000,
		tracer = false,
		drag = 0.1,
	},
	-- 7.62 (SR-308 Longrun)
	{
		id = "ammo_308_sp",
		caliber = "308",
		damage = 84,
		penetration = 30,
		armorDamage = 10,
		bleed = 1.5,
		fracture = 1.4,
		velocity = 2750,
		tracer = false,
		drag = 0.05,
	},
	{
		id = "ammo_308_fmj",
		caliber = "308",
		damage = 72,
		penetration = 45,
		armorDamage = 12,
		bleed = 1.1,
		fracture = 1.3,
		velocity = 2950,
		tracer = false,
		drag = 0.05,
	},
	{
		id = "ammo_308_ap",
		caliber = "308",
		damage = 62,
		penetration = 60,
		armorDamage = 15,
		bleed = 0.8,
		fracture = 1.3,
		velocity = 3050,
		tracer = true,
		drag = 0.045,
	},
	-- .338 (B-338 Ridge)
	{
		id = "ammo_338_fmj",
		caliber = "338",
		damage = 120,
		penetration = 56,
		armorDamage = 20,
		bleed = 1.3,
		fracture = 1.8,
		velocity = 3150,
		tracer = false,
		drag = 0.035,
	},
	{
		id = "ammo_338_ap",
		caliber = "338",
		damage = 104,
		penetration = 68,
		armorDamage = 24,
		bleed = 1.0,
		fracture = 1.8,
		velocity = 3250,
		tracer = false,
		drag = 0.03,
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

Ammo.DEFAULT_DRAG = 0.08

-- Per-second velocity decay used by Projectile.step.
function Ammo.dragOf(stats: AmmoStats): number
	return stats.drag or Ammo.DEFAULT_DRAG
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
