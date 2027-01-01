--!strict
-- Every round, by caliber. Only the calibers some gun in the game takes.
-- The first one of a caliber is the plain one that found and carried guns use.
local Guns = require("../Guns")
local GunParts = require("./GunParts")
local Types = require("./Types")

type Round = {
	id: string,
	short: string,
	damage: number, -- at the muzzle
	penetration: number, -- 0 to 100, against armor class * 10
	pellets: number?,
	scatter: number?, -- degrees
	speed: number?, -- share of the gun's usual muzzle speed; SUB stays under the speed of sound
}
type Caliber = { weight: number, stack: number, rounds: { Round } }

-- Closed boxes of the plain round, as many as the label says.
local BOXES: { [string]: { id: string, count: number } } = {
	["9x18"] = { id = "ammobox_9x18", count = 50 },
	["9x19"] = { id = "ammobox_9mm", count = 50 },
	["9x21"] = { id = "ammobox_9x21", count = 30 },
	["45"] = { id = "ammobox_45", count = 50 },
	["46"] = { id = "ammobox_46", count = 40 },
	["57"] = { id = "ammobox_57", count = 50 },
	["357"] = { id = "ammobox_357", count = 50 },
	["50ae"] = { id = "ammobox_50ae", count = 20 },
	["545"] = { id = "ammobox_545", count = 30 },
	["556"] = { id = "ammobox_556", count = 20 },
	["300"] = { id = "ammobox_300", count = 20 },
	["762x39"] = { id = "ammobox_762x39", count = 20 },
	["65"] = { id = "ammobox_65", count = 20 },
	["762x51"] = { id = "ammobox_308", count = 20 },
	["762x54"] = { id = "ammobox_762x54", count = 20 },
	["9x39"] = { id = "ammobox_9x39", count = 20 },
	["300wm"] = { id = "ammobox_300wm", count = 20 },
	["338"] = { id = "ammobox_338", count = 10 },
	["12"] = { id = "ammobox_12", count = 25 },
	["50"] = { id = "ammobox_50", count = 10 },
}

-- weight is kg for one whole round.
local calibers: { [string]: Caliber } = {
	["9x18"] = {
		weight = 0.010,
		stack = 50,
		rounds = {
			{ id = "ammo_9x18_fmj", short = "9x18 FMJ", damage = 34, penetration = 13 },
			{ id = "ammo_9x18_ap", short = "9x18 AP", damage = 30, penetration = 24, speed = 1.3 },
		},
	},
	["9x19"] = {
		weight = 0.012,
		stack = 50,
		rounds = {
			{ id = "ammo_9mm_fmj", short = "9x19 FMJ", damage = 38, penetration = 18 },
			{ id = "ammo_9mm_hp", short = "9x19 HP", damage = 52, penetration = 8 },
			{ id = "ammo_9mm_sub", short = "9x19 SUB", damage = 42, penetration = 14, speed = 0.8 },
			{ id = "ammo_9mm_ap", short = "9x19 AP", damage = 33, penetration = 34, speed = 1.15 },
		},
	},
	["9x21"] = {
		weight = 0.011,
		stack = 50,
		rounds = {
			{ id = "ammo_9x21_fmj", short = "9x21 FMJ", damage = 40, penetration = 28 },
			{ id = "ammo_9x21_ap", short = "9x21 AP", damage = 37, penetration = 42 },
		},
	},
	["45"] = {
		weight = 0.021,
		stack = 50,
		rounds = {
			{ id = "ammo_45_fmj", short = ".45 FMJ", damage = 50, penetration = 19 },
			{ id = "ammo_45_hp", short = ".45 HP", damage = 66, penetration = 8 },
			{ id = "ammo_45_sub", short = ".45 SUB", damage = 54, penetration = 15, speed = 0.9 },
			{ id = "ammo_45_ap", short = ".45 AP", damage = 45, penetration = 33, speed = 1.1 },
		},
	},
	["46"] = {
		weight = 0.0065,
		stack = 60,
		rounds = {
			{ id = "ammo_46_fmj", short = "4.6 FMJ", damage = 36, penetration = 34 },
			{ id = "ammo_46_hp", short = "4.6 HP", damage = 48, penetration = 18 },
			{ id = "ammo_46_ap", short = "4.6 AP", damage = 32, penetration = 49 },
		},
	},
	["57"] = {
		weight = 0.006,
		stack = 60,
		rounds = {
			{ id = "ammo_57_fmj", short = "5.7 FMJ", damage = 40, penetration = 28 },
			{ id = "ammo_57_sb", short = "5.7 SUB", damage = 44, penetration = 22, speed = 0.45 },
			{ id = "ammo_57_ap", short = "5.7 AP", damage = 35, penetration = 42 },
		},
	},
	["357"] = {
		weight = 0.016,
		stack = 50,
		rounds = {
			{ id = "ammo_357_fmj", short = ".357 FMJ", damage = 54, penetration = 24 },
			{ id = "ammo_357_jhp", short = ".357 HP", damage = 72, penetration = 10 },
			{ id = "ammo_357_ap", short = ".357 AP", damage = 48, penetration = 36 },
		},
	},
	["44"] = {
		weight = 0.021,
		stack = 50,
		rounds = {
			{ id = "ammo_44_fmj", short = ".44 FMJ", damage = 60, penetration = 26 },
			{ id = "ammo_44_jhp", short = ".44 HP", damage = 80, penetration = 12 },
		},
	},
	["50ae"] = {
		weight = 0.030,
		stack = 40,
		rounds = {
			{ id = "ammo_50ae_fmj", short = ".50S FMJ", damage = 70, penetration = 28 },
			{ id = "ammo_50ae_jhp", short = ".50S HP", damage = 90, penetration = 14 },
		},
	},
	["545"] = {
		weight = 0.011,
		stack = 60,
		rounds = {
			{ id = "ammo_545_fmj", short = "5.45 FMJ", damage = 40, penetration = 30 },
			{ id = "ammo_545_hp", short = "5.45 HP", damage = 56, penetration = 12 },
			{ id = "ammo_545_sub", short = "5.45 SUB", damage = 38, penetration = 16, speed = 0.35 },
			{ id = "ammo_545_ap", short = "5.45 AP", damage = 36, penetration = 50 },
		},
	},
	["556"] = {
		weight = 0.012,
		stack = 60,
		rounds = {
			{ id = "ammo_556_fmj", short = "5.56 FMJ", damage = 42, penetration = 32 },
			{ id = "ammo_556_sp", short = "5.56 SP", damage = 54, penetration = 16 },
			{ id = "ammo_556_ap", short = "5.56 AP", damage = 38, penetration = 52 },
		},
	},
	["300"] = {
		weight = 0.016,
		stack = 60,
		rounds = {
			{ id = "ammo_300_fmj", short = ".300 FMJ", damage = 48, penetration = 30 },
			{ id = "ammo_300_sub", short = ".300 SUB", damage = 54, penetration = 20, speed = 0.38 },
			{ id = "ammo_300_ap", short = ".300 AP", damage = 43, penetration = 50 },
		},
	},
	["762x39"] = {
		weight = 0.017,
		stack = 60,
		rounds = {
			{ id = "ammo_762x39_fmj", short = "7.62x39 FMJ", damage = 52, penetration = 34 },
			{ id = "ammo_762x39_hp", short = "7.62x39 HP", damage = 68, penetration = 18 },
			{ id = "ammo_762x39_sub", short = "7.62x39 SUB", damage = 54, penetration = 22, speed = 0.42 },
			{ id = "ammo_762x39_ap", short = "7.62x39 AP", damage = 47, penetration = 53 },
		},
	},
	["65"] = {
		weight = 0.021,
		stack = 40,
		rounds = {
			{ id = "ammo_65_fmj", short = "6.5 FMJ", damage = 64, penetration = 44 },
			{ id = "ammo_65_sp", short = "6.5 SP", damage = 78, penetration = 26 },
			{ id = "ammo_65_ap", short = "6.5 AP", damage = 57, penetration = 62 },
		},
	},
	["762x51"] = {
		weight = 0.025,
		stack = 40,
		rounds = {
			{ id = "ammo_308_fmj", short = "7.62x51 FMJ", damage = 68, penetration = 44 },
			{ id = "ammo_308_sp", short = "7.62x51 SP", damage = 98, penetration = 24 },
			{ id = "ammo_308_sub", short = "7.62x51 SUB", damage = 64, penetration = 26, speed = 0.38 },
			{ id = "ammo_308_ap", short = "7.62x51 AP", damage = 62, penetration = 64 },
		},
	},
	["762x54"] = {
		weight = 0.023,
		stack = 40,
		rounds = {
			{ id = "ammo_762x54_fmj", short = "7.62x54 FMJ", damage = 70, penetration = 44 },
			{ id = "ammo_762x54_sp", short = "7.62x54 SP", damage = 98, penetration = 26 },
			{ id = "ammo_762x54_ap", short = "7.62x54 AP", damage = 64, penetration = 64 },
		},
	},
	["9x39"] = {
		weight = 0.024,
		stack = 50,
		rounds = {
			{ id = "ammo_9x39_sub", short = "9x39 SUB", damage = 58, penetration = 38 },
			{ id = "ammo_9x39_ap", short = "9x39 AP", damage = 52, penetration = 54 },
		},
	},
	["300wm"] = {
		weight = 0.030,
		stack = 20,
		rounds = {
			{ id = "ammo_300wm_fmj", short = ".300L FMJ", damage = 102, penetration = 52 },
			{ id = "ammo_300wm_ap", short = ".300L AP", damage = 96, penetration = 68 },
		},
	},
	["338"] = {
		weight = 0.043,
		stack = 20,
		rounds = {
			{ id = "ammo_338_fmj", short = ".338 FMJ", damage = 120, penetration = 62 },
			{ id = "ammo_338_ap", short = ".338 AP", damage = 114, penetration = 80 },
		},
	},
	["12"] = {
		weight = 0.045,
		stack = 20,
		rounds = {
			{
				id = "ammo_12_buck",
				short = "12 ga buck",
				damage = 34,
				penetration = 8,
				pellets = 8,
				scatter = 1,
				speed = 0.85,
			},
			{ id = "ammo_12_slug", short = "12 ga slug", damage = 120, penetration = 20 },
			{
				id = "ammo_12_flech",
				short = "12 ga dart",
				damage = 20,
				penetration = 32,
				pellets = 8,
				scatter = 0.8,
			},
		},
	},
	["50"] = {
		weight = 0.117,
		stack = 10,
		rounds = {
			{ id = "ammo_50_fmj", short = ".50 FMJ", damage = 150, penetration = 78 },
			{ id = "ammo_50_ap", short = ".50 AP", damage = 140, penetration = 95 },
		},
	},
}

-- What goes through armor is dear, what only hurts is cheap.
local function price(round: Round): number
	local pellets = round.pellets or 1
	local through = 0.0017 * round.penetration ^ 3 * math.sqrt(pellets)
	return math.floor((through + 0.8 * round.damage * math.sqrt(pellets)) / 5 + 0.5) * 5
end

local used: { [string]: boolean } = {}
for _, gun in Guns.list do
	used[gun.caliber] = true
end
for _, def in GunParts do
	if def.magazine then
		used[def.magazine.caliber] = true
	end
end

local names: { string } = {}
for name in used do
	assert(calibers[name], `no rounds for {name}`)
	table.insert(names, name)
end
table.sort(names)

local list: { Types.Def } = {}
for _, name in names do
	local caliber = calibers[name]
	for _, round in caliber.rounds do
		table.insert(list, {
			id = round.id,
			name = round.short,
			short = round.short,
			size = { w = 1, h = 1 },
			weight = caliber.weight,
			price = price(round),
			stack = caliber.stack,
			slots = {},
			ammo = {
				caliber = name,
				damage = round.damage,
				penetration = round.penetration,
				armorDamage = 0.24 + 0.005 * round.penetration,
				speed = round.speed or 1,
				pellets = round.pellets,
				scatter = round.scatter,
			},
		})
	end
	local box = BOXES[name]
	if box then
		local plain = caliber.rounds[1]
		table.insert(list, {
			id = box.id,
			name = `Box of {plain.short}, {box.count} rounds`,
			short = plain.short,
			size = { w = 1, h = 1 },
			weight = caliber.weight * box.count + 0.05,
			price = price(plain) * box.count,
			stack = 1,
			slots = {},
			pack = { id = plain.id, count = box.count },
		})
	end
end

return list
