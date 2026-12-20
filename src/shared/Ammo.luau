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
	-- .45 ACP (DU-45 Bramble): slow, heavy, hits hard but stops at armor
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
	-- 7.62 (TF-308 Longrun)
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
	-- .357 (R357 Lantern)
	{
		id = "ammo_357_jhp",
		caliber = "357",
		damage = 62,
		penetration = 12,
		armorDamage = 3,
		bleed = 1.5,
		fracture = 0.9,
		velocity = 1450,
		tracer = false,
	},
	{
		id = "ammo_357_fmj",
		caliber = "357",
		damage = 52,
		penetration = 26,
		armorDamage = 5,
		bleed = 1.0,
		fracture = 1.2,
		velocity = 1500,
		tracer = false,
	},
	{
		id = "ammo_357_ap",
		caliber = "357",
		damage = 44,
		penetration = 38,
		armorDamage = 7,
		bleed = 0.8,
		fracture = 1.2,
		velocity = 1600,
		tracer = false,
	},
	-- 5.7 (BX-57 Wisp, BX-P57 Gale): light, fast, good penetration for a pistol round
	{
		id = "ammo_57_sb",
		caliber = "57",
		damage = 40,
		penetration = 18,
		armorDamage = 3,
		bleed = 1.3,
		fracture = 0.6,
		velocity = 2300,
		tracer = false,
	},
	{
		id = "ammo_57_fmj",
		caliber = "57",
		damage = 34,
		penetration = 32,
		armorDamage = 4,
		bleed = 1.0,
		fracture = 0.8,
		velocity = 2500,
		tracer = false,
	},
	{
		id = "ammo_57_ap",
		caliber = "57",
		damage = 30,
		penetration = 44,
		armorDamage = 6,
		bleed = 0.8,
		fracture = 0.9,
		velocity = 2600,
		tracer = true,
	},
	-- 5.45 (VK-74 Stray)
	{
		id = "ammo_545_hp",
		caliber = "545",
		damage = 58,
		penetration = 14,
		armorDamage = 3,
		bleed = 1.6,
		fracture = 0.8,
		velocity = 2700,
		tracer = false,
	},
	{
		id = "ammo_545_fmj",
		caliber = "545",
		damage = 46,
		penetration = 30,
		armorDamage = 5,
		bleed = 1.1,
		fracture = 1.0,
		velocity = 2900,
		tracer = false,
	},
	{
		id = "ammo_545_ap",
		caliber = "545",
		damage = 40,
		penetration = 50,
		armorDamage = 8,
		bleed = 0.8,
		fracture = 1.0,
		velocity = 3000,
		tracer = true,
	},
	-- 7.62x39 (VK-47 Bastion)
	{
		id = "ammo_762x39_hp",
		caliber = "762x39",
		damage = 66,
		penetration = 16,
		armorDamage = 5,
		bleed = 1.6,
		fracture = 1.0,
		velocity = 2300,
		tracer = false,
	},
	{
		id = "ammo_762x39_fmj",
		caliber = "762x39",
		damage = 54,
		penetration = 36,
		armorDamage = 8,
		bleed = 1.1,
		fracture = 1.2,
		velocity = 2450,
		tracer = false,
	},
	{
		id = "ammo_762x39_ap",
		caliber = "762x39",
		damage = 48,
		penetration = 52,
		armorDamage = 11,
		bleed = 0.8,
		fracture = 1.3,
		velocity = 2550,
		tracer = true,
	},
	-- 9x39 subsonic (ZS-9 Hush): heavy and slow, drops fast
	{
		id = "ammo_9x39_sub",
		caliber = "9x39",
		damage = 68,
		penetration = 34,
		armorDamage = 8,
		bleed = 1.3,
		fracture = 1.2,
		velocity = 1050,
		tracer = false,
		drag = 0.1,
	},
	{
		id = "ammo_9x39_ap",
		caliber = "9x39",
		damage = 58,
		penetration = 52,
		armorDamage = 11,
		bleed = 1.0,
		fracture = 1.3,
		velocity = 1100,
		tracer = false,
		drag = 0.1,
	},
	-- 7.62x54R (VD-54 Steppe, VM-91 Ploughman, VP-54 Thresher)
	{
		id = "ammo_762x54_sp",
		caliber = "762x54",
		damage = 84,
		penetration = 26,
		armorDamage = 9,
		bleed = 1.6,
		fracture = 1.4,
		velocity = 2800,
		tracer = false,
		drag = 0.05,
	},
	{
		id = "ammo_762x54_fmj",
		caliber = "762x54",
		damage = 74,
		penetration = 44,
		armorDamage = 13,
		bleed = 1.1,
		fracture = 1.6,
		velocity = 2900,
		tracer = false,
		drag = 0.05,
	},
	{
		id = "ammo_762x54_ap",
		caliber = "762x54",
		damage = 66,
		penetration = 60,
		armorDamage = 17,
		bleed = 0.9,
		fracture = 1.7,
		velocity = 3000,
		tracer = true,
		drag = 0.05,
	},
	-- 12 gauge flechettes: fewer, harder projectiles
	{
		id = "ammo_12_flech",
		caliber = "12ga",
		damage = 16,
		penetration = 24,
		armorDamage = 2,
		bleed = 1.6,
		fracture = 0.4,
		velocity = 1450,
		tracer = false,
		pellets = 6,
	},
	---------------------------------------------------------------- batch 3
	-- .300 subsonic carbine (KX-300 Vigil): heavy subsonic for cans, or a supersonic load
	{
		id = "ammo_300_sub",
		caliber = "300",
		damage = 62,
		penetration = 24,
		armorDamage = 6,
		bleed = 1.4,
		fracture = 1.1,
		velocity = 1100,
		tracer = false,
		drag = 0.1,
	},
	{
		id = "ammo_300_fmj",
		caliber = "300",
		damage = 50,
		penetration = 32,
		armorDamage = 6,
		bleed = 1.1,
		fracture = 1.0,
		velocity = 2400,
		tracer = false,
	},
	{
		id = "ammo_300_ap",
		caliber = "300",
		damage = 46,
		penetration = 44,
		armorDamage = 9,
		bleed = 0.9,
		fracture = 1.1,
		velocity = 2450,
		tracer = false,
	},
	-- 6.5 long-range (BX-65 Pike): flat and far, hits like a .308 with less kick
	{
		id = "ammo_65_sp",
		caliber = "65",
		damage = 72,
		penetration = 28,
		armorDamage = 8,
		bleed = 1.5,
		fracture = 1.3,
		velocity = 2950,
		tracer = false,
		drag = 0.04,
	},
	{
		id = "ammo_65_fmj",
		caliber = "65",
		damage = 66,
		penetration = 44,
		armorDamage = 12,
		bleed = 1.1,
		fracture = 1.5,
		velocity = 3000,
		tracer = false,
		drag = 0.04,
	},
	{
		id = "ammo_65_ap",
		caliber = "65",
		damage = 60,
		penetration = 58,
		armorDamage = 16,
		bleed = 0.9,
		fracture = 1.6,
		velocity = 3050,
		tracer = true,
		drag = 0.04,
	},
	-- 4.6x30 (DK-46 Wasp): small, fast, made to beat soft armor
	{
		id = "ammo_46_hp",
		caliber = "46",
		damage = 40,
		penetration = 12,
		armorDamage = 2,
		bleed = 1.5,
		fracture = 0.6,
		velocity = 2300,
		tracer = false,
	},
	{
		id = "ammo_46_fmj",
		caliber = "46",
		damage = 32,
		penetration = 34,
		armorDamage = 4,
		bleed = 1.0,
		fracture = 0.8,
		velocity = 2550,
		tracer = false,
	},
	{
		id = "ammo_46_ap",
		caliber = "46",
		damage = 28,
		penetration = 46,
		armorDamage = 6,
		bleed = 0.8,
		fracture = 0.8,
		velocity = 2600,
		tracer = true,
	},
	-- 9x21 (ZS-21 Lynx): a heavy pistol round with a hard core
	{
		id = "ammo_9x21_fmj",
		caliber = "9x21",
		damage = 46,
		penetration = 30,
		armorDamage = 4,
		bleed = 1.1,
		fracture = 1.0,
		velocity = 1400,
		tracer = false,
	},
	{
		id = "ammo_9x21_ap",
		caliber = "9x21",
		damage = 40,
		penetration = 44,
		armorDamage = 6,
		bleed = 0.9,
		fracture = 1.0,
		velocity = 1450,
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
