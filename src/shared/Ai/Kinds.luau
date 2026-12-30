--!strict
-- The sorts of enemies. Everything that makes one different from another is
-- here; who comes with whom, where and when is in Bosses.
local Items = require("../Items/Types")
local Pockets = require("./Pockets")
local Senses = require("./Senses")

export type Skill = {
	reaction: number, -- seconds from seeing someone to the first shot
	wild: number, -- degrees off when it first brings the gun up
	steady: number, -- degrees off once settled
	settle: number, -- seconds to get most of the way from one to the other
	kick: number, -- degrees added per shot
	turn: number, -- degrees per second
	burst: number, -- most rounds in one go
	pause: number, -- seconds between bursts
	head: number, -- how often it goes for the head, 0 to 1
}

-- How someone fights when it's not like everybody else (Natures).
export type Nature =
	"hold" -- keeps an angle and keeps heads down, never goes in
	| "charge" -- walks straight at you while the others keep your head down
	| "command" -- stays back and calls others on the radio
	| "brother" -- loses all caution when the other one dies
	| "ghost" -- shoots, disappears in smoke, waits somewhere else
	| "vulture" -- waits where people died
	| "post" -- never leaves its place
	| "blade" -- no gun: comes running

export type Kind = {
	id: string,
	name: string,
	side: "halvard" | "cordon", -- the two sides shoot at each other
	folk: "drifter" | "crew" | "nobody", -- whose friends drifter players are to it (Raid/Standing)
	skills: { string }, -- from the quiet edge of the map to the dangerous middle
	nature: Nature?,
	kin: string?, -- whose death it can't bear
	quiet: boolean?, -- doesn't shout
	loots: boolean?, -- searches bodies
	eyes: Senses.Eyes,
	bold: number, -- 0 stays back, 1 keeps coming
	nerve: number, -- share of health at which it breaks off
	breaks: number, -- how often that is the end of its courage: it gives up or runs, 0 to 1
	curious: number, -- studs it will go to look at a noise
	leash: number?, -- never further than this from home
	heals: number, -- times it can patch itself up
	tough: number, -- how much more a body takes than a soldier's
	calls: number, -- how often it can call for help
	-- One of these, or none for someone with only a blade. Left out: any gun, by price.
	guns: { string }?,
	ammo: number, -- 0 the cheapest rounds there are for it, 1 the best
	uniforms: { string },
	-- What it always wears, one of each list. "none" goes without. A slot that
	-- isn't here stays empty; without `wears` everything is picked by price.
	wears: { [Items.Slot]: { string } }?,
	carries: { Belonging }?, -- what it has on it for whoever gets that far
	pockets: Pockets.Pockets, -- and what else, by chance
	grenades: { number }, -- how many it carries on average, quiet to dangerous
	throws: string?, -- only this sort of grenade
	price: { number }, -- what its gear is worth, quiet to dangerous
}

-- `chance` is 1 when left out.
export type Belonging = { id: string, count: number?, chance: number? }

local skills: { [string]: Skill } = {
	rookie = {
		reaction = 1,
		wild = 7,
		steady = 1.7,
		settle = 1.1,
		kick = 0.55,
		turn = 170,
		burst = 3,
		pause = 1.1,
		head = 0.01,
	},
	regular = {
		reaction = 0.75,
		wild = 5.5,
		steady = 1.15,
		settle = 0.9,
		kick = 0.4,
		turn = 220,
		burst = 4,
		pause = 0.85,
		head = 0.03,
	},
	veteran = {
		reaction = 0.55,
		wild = 4.2,
		steady = 0.8,
		settle = 0.7,
		kick = 0.28,
		turn = 280,
		burst = 5,
		pause = 0.65,
		head = 0.06,
	},
	-- Long bursts that keep heads down more than they hit.
	gunner = {
		reaction = 0.8,
		wild = 5,
		steady = 1.5,
		settle = 0.9,
		kick = 0.09,
		turn = 170,
		burst = 16,
		pause = 1.2,
		head = 0.02,
	},
	-- Slow and exact: the first shot is a warning, the third isn't.
	marksman = {
		reaction = 1.7,
		wild = 3.2,
		steady = 0.3,
		settle = 2.2,
		kick = 1.2,
		turn = 110,
		burst = 1,
		pause = 2.4,
		head = 0.12,
	},
	-- A hunter: few shots, and each one is meant.
	hunter = {
		reaction = 0.45,
		wild = 1.8,
		steady = 0.3,
		settle = 0.5,
		kick = 0.6,
		turn = 280,
		burst = 1,
		pause = 0.35,
		head = 0.04,
	},
}

-- Lives off what lies around.
local SCAVENGER: Pockets.Pockets = {
	many = { 1, 3 },
	what = {
		food = 4,
		medical = 2,
		round = 3,
		marks = 2.5,
		tool = 1.4,
		valuable = 0.7,
		brass_lighter = 0.8,
		key = 0.12,
	},
	cash = { 150, 2500 },
	haul = { 0, 2 },
	spoils = { tool = 4, food = 3, other = 0.5, worn = 1, ammo = 1, magazine = 0.7, part = 0.7 },
}
-- Came up from the mine with what was in the locker: a tin, lamp fuel, tools.
local MINER: Pockets.Pockets = {
	many = { 1, 3 },
	what = {
		food = 4,
		tool = 3,
		lamp_fuel = 1.2,
		medical = 1,
		round = 2,
		marks = 1.5,
		valuable = 0.5,
		key = 0.3,
	},
	cash = { 100, 1500 },
	haul = { 0, 2 },
	spoils = { tool = 5, food = 3 },
}
-- Gets paid and fed by a boss.
local HIRED: Pockets.Pockets = {
	many = { 1, 3 },
	what = {
		medical = 4,
		round = 4,
		food = 1.5,
		marks = 1.2,
		crowns = 0.8,
		tool = 0.8,
		valuable = 0.6,
		key = 0.2,
	},
	cash = { 500, 5000 },
	haul = { 0, 2 },
	spoils = { food = 3, ammo = 2, medical = 2, tool = 1, part = 1 },
}
local SOLDIER: Pockets.Pockets = {
	many = { 2, 3 },
	what = { medical = 5, round = 4, food = 1, ration_frp2 = 1, energy_bar = 0.6, crowns = 0.5 },
	cash = { 1000, 5000 },
	haul = { 1, 2 },
	spoils = { medical = 3, ammo = 3, food = 2, ration_frp2 = 2, magazine = 0.6 },
}
-- Besides what each of them is known for.
local BOSS: Pockets.Pockets = {
	many = { 1, 3 },
	what = { medical = 4, round = 2, valuable = 2, food = 1, key = 0.8 },
	cash = { 2000, 10000 },
	haul = { 1, 2 },
	spoils = { valuable = 2, medical = 2, tool = 2, ammo = 1 },
}

local FAR_EYES = { range = 460, angle = 150, close = 6, ears = 0.9 }
local GUARD_EYES = { range = 420, angle = 130, close = 9, ears = 1.1 }

local kinds: { [string]: Kind } = {
	drifter = {
		id = "drifter",
		name = "drifter",
		side = "halvard",
		folk = "drifter",
		skills = { "rookie", "regular", "veteran" },
		loots = true,
		eyes = { range = 360, angle = 120, close = 7, ears = 1 },
		bold = 0.4,
		nerve = 0.35,
		breaks = 0.5,
		curious = 320,
		heals = 1,
		tough = 1,
		calls = 0,
		ammo = 0,
		uniforms = { "uniform_drifter_hoodie", "uniform_drifter_tracksuit", "uniform_drifter_work" },
		pockets = SCAVENGER,
		grenades = { 0.15, 1 },
		price = { 8000, 60000 },
	},
	-- A drifter without a gun. Indoors that is bad enough.
	cutter = {
		id = "cutter",
		name = "cutter",
		side = "halvard",
		folk = "drifter",
		skills = { "rookie" },
		nature = "blade",
		loots = true,
		eyes = { range = 260, angle = 130, close = 9, ears = 1.2 },
		bold = 1,
		nerve = 0.3,
		breaks = 0.4,
		curious = 200,
		heals = 0,
		tough = 1.15,
		calls = 0,
		guns = {},
		ammo = 0,
		uniforms = { "uniform_drifter_hoodie", "uniform_drifter_work" },
		wears = {
			melee = { "melee_cane", "melee_sever1", "melee_ram30", "melee_breach2" },
			face = { "face_hollowmere_ski", "face_strake_mesh", "face_hollowmere_bala", "none" },
			helmet = { "hat_watchcap", "hat_bandana", "none" },
			backpack = { "pack_hollowmere_sling", "daypack", "none" },
		},
		pockets = SCAVENGER,
		grenades = { 0, 0 },
		price = { 8000, 40000 },
	},
	-- Sits high up with a long gun and never comes down.
	lookout = {
		id = "lookout",
		name = "lookout",
		side = "halvard",
		folk = "drifter",
		skills = { "marksman" },
		nature = "post",
		eyes = FAR_EYES,
		bold = 0,
		nerve = 0.4,
		breaks = 0,
		curious = 0,
		leash = 14,
		heals = 1,
		tough = 1,
		calls = 0,
		guns = { "vm91_ploughman", "vd98_boreal", "vd54_steppe", "sr308_longrun" },
		ammo = 0,
		uniforms = { "uniform_field_wood", "uniform_field_flora", "uniform_drifter_work" },
		wears = {
			rig = { "rig_strap", "rig_grimwald_lifchik", "rig_bandolier" },
			face = { "face_hollowmere_veil", "face_hollowmere_shemagh", "none" },
			helmet = { "hat_boonie_wd", "hat_watchcap", "none" },
			backpack = { "daypack", "none" },
		},
		pockets = SCAVENGER,
		grenades = { 0, 0 },
		price = { 20000, 50000 },
	},
	-- Soldiers of the quarantine line. They sweep the town now and then and shoot
	-- at everyone who is still in it.
	cordon = {
		id = "cordon",
		name = "soldier of the cordon",
		side = "cordon",
		folk = "nobody",
		skills = { "veteran" },
		eyes = { range = 440, angle = 140, close = 10, ears = 1.3 },
		bold = 0.6,
		nerve = 0.3,
		breaks = 0,
		curious = 420,
		heals = 2,
		tough = 1.1,
		calls = 0,
		guns = { "ar556_sentry", "hn16_meridian", "mr556_carillon", "lmg556_anvil" },
		ammo = 0.5,
		uniforms = { "uniform_combat_ranger" },
		wears = {
			helmet = { "helmet_varrow_sf_rg", "helmet_calder_railback_bk" },
			headset = { "headset_quillmere_c4", "headset_quillmere_c5" },
			face = { "face_strake_m50", "face_hollowmere_bala" },
			rig = { "carrier_rook_rg", "carrier_trench5_rg", "carrier_grimwald_assaulter_rg" },
			backpack = { "pack_assault_rg", "pack_patrol_rg", "none" },
		},
		carries = { { id = "medkit_field", chance = 0.5 }, { id = "crowns", count = 40, chance = 0.4 } },
		pockets = SOLDIER,
		grenades = { 1.5, 2 },
		price = { 90000, 120000 },
	},

	-- The chemical works
	foreman = {
		id = "foreman",
		name = "the Foreman",
		side = "halvard",
		folk = "crew",
		skills = { "veteran" },
		nature = "charge",
		eyes = { range = 420, angle = 130, close = 11, ears = 1.2 },
		bold = 1,
		nerve = 0.2,
		breaks = 0,
		curious = 160,
		leash = 230,
		heals = 3,
		tough = 1.5,
		calls = 0,
		guns = { "vs12_brute" },
		ammo = 0.6,
		uniforms = { "uniform_drifter_work" },
		wears = {
			helmet = { "helmet_foreman" },
			face = { "face_strake_respirator" },
			armor = { "vest_heavy" },
			rig = { "rig_haul4_bk" },
			melee = { "melee_ram30" },
		},
		carries = {
			{ id = "foreman_watch" },
			{ id = "key_freight_gate", chance = 0.6 },
			{ id = "crowns", count = 250 },
			{ id = "gas_analyser", chance = 0.5 },
			{ id = "lab_flask", chance = 0.4 },
		},
		pockets = BOSS,
		grenades = { 3, 3 },
		price = { 160000, 160000 },
	},
	guard = {
		id = "guard",
		name = "guard of the Foreman",
		side = "halvard",
		folk = "crew",
		skills = { "regular", "veteran" },
		nature = "hold",
		eyes = GUARD_EYES,
		bold = 0.35,
		nerve = 0.2,
		breaks = 0,
		curious = 160,
		leash = 170,
		heals = 1,
		tough = 1.1,
		calls = 0,
		guns = { "ar556_sentry", "vk47_bastion", "dg556_falke", "lmg556_anvil" },
		ammo = 0.3,
		uniforms = { "uniform_drifter_work" },
		wears = {
			helmet = { "helmet_kordava_k47_bk", "helmet_steelpot", "helmet_pasgt" },
			face = { "face_strake_respirator", "face_hollowmere_ski" },
			rig = { "carrier_phalanx_bk", "carrier_rook" },
			backpack = { "pack_patrol", "none" },
		},
		pockets = HIRED,
		grenades = { 0.8, 1.2 },
		price = { 60000, 90000 },
	},

	-- The rail yard
	dispatcher = {
		id = "dispatcher",
		name = "the Dispatcher",
		side = "halvard",
		folk = "crew",
		skills = { "veteran" },
		nature = "command",
		eyes = { range = 440, angle = 140, close = 11, ears = 1.6 },
		bold = 0.1,
		nerve = 0.5,
		breaks = 0,
		curious = 120,
		leash = 260,
		heals = 3,
		tough = 1.4,
		calls = 2,
		guns = { "kx556_vigil" },
		ammo = 0.7,
		uniforms = { "uniform_combat_black" },
		wears = {
			helmet = { "hat_railway" },
			headset = { "headset_quillmere_c5" },
			armor = { "armor_pi5s" },
			rig = { "rig_recce_bk" },
			backpack = { "pack_patrol" },
		},
		carries = {
			{ id = "dispatcher_log" },
			{ id = "field_radio" },
			{ id = "crowns", count = 200 },
			{ id = "data_drive", chance = 0.5 },
			{ id = "relay_board", chance = 0.6 },
		},
		pockets = BOSS,
		grenades = { 2, 2 },
		throws = "smoke",
		price = { 140000, 140000 },
	},
	signalman = {
		id = "signalman",
		name = "man of the Dispatcher",
		side = "halvard",
		folk = "crew",
		skills = { "regular", "veteran" },
		eyes = GUARD_EYES,
		bold = 0.6,
		nerve = 0.25,
		breaks = 0,
		curious = 220,
		leash = 260,
		heals = 1,
		tough = 1.05,
		calls = 0,
		guns = { "vk74_stray", "vk74k_thistle", "m12_harrow", "dw36_granit" },
		ammo = 0.2,
		uniforms = { "uniform_drifter_work" },
		wears = {
			helmet = { "helmet_kordava_tanker", "helmet_kordava_k28", "hat_watchcap" },
			headset = { "headset_quillmere_c3", "none" },
			armor = { "armor_flak9", "armor_gatekeeper_bk" },
			rig = { "rig_grimwald_harrier", "rig_strap" },
		},
		pockets = HIRED,
		grenades = { 0.5, 1 },
		price = { 40000, 60000 },
	},

	-- The apartment blocks
	nils = {
		id = "nils",
		name = "Nils Brandt",
		side = "halvard",
		folk = "crew",
		skills = { "gunner" },
		nature = "brother",
		kin = "arvid",
		eyes = { range = 400, angle = 120, close = 9, ears = 1 },
		bold = 0.2,
		nerve = 0.25,
		breaks = 0,
		curious = 180,
		leash = 230,
		heals = 2,
		tough = 1.6,
		calls = 0,
		guns = { "vp54_thresher" },
		ammo = 0.4,
		uniforms = { "uniform_drifter_tracksuit" },
		wears = {
			helmet = { "hat_ushanka" },
			armor = { "armor_grimwald_k45" },
			rig = { "rig_packmule" },
			armband = { "armband_red" },
		},
		carries = { { id = "gold_chain" }, { id = "crowns", count = 120 }, { id = "brass_lighter" } },
		pockets = BOSS,
		grenades = { 1, 1 },
		price = { 120000, 120000 },
	},
	arvid = {
		id = "arvid",
		name = "Arvid Brandt",
		side = "halvard",
		folk = "crew",
		skills = { "veteran" },
		nature = "brother",
		kin = "nils",
		eyes = { range = 400, angle = 140, close = 11, ears = 1.3 },
		bold = 0.95,
		nerve = 0.25,
		breaks = 0,
		curious = 180,
		leash = 230,
		heals = 2,
		tough = 1.4,
		calls = 0,
		guns = { "pp9_sable" },
		ammo = 0.8,
		uniforms = { "uniform_drifter_tracksuit" },
		wears = {
			helmet = { "helmet_kordava_lynx" },
			armor = { "armor_grimwald_k23" },
			rig = { "rig_grimwald_lifchik" },
			armband = { "armband_red" },
			melee = { "melee_sever1" },
		},
		carries = {
			{ id = "brother_tags" },
			{ id = "silver_coin" },
			{ id = "crowns", count = 120 },
			{ id = "old_watch", chance = 0.5 },
		},
		pockets = BOSS,
		grenades = { 2, 2 },
		price = { 120000, 120000 },
	},

	-- Canal and docks
	ferryman = {
		id = "ferryman",
		name = "the Ferryman",
		side = "halvard",
		folk = "crew",
		skills = { "veteran" },
		nature = "ghost",
		quiet = true,
		eyes = { range = 430, angle = 150, close = 12, ears = 1.6 },
		bold = 0.3,
		nerve = 0.4,
		breaks = 0,
		curious = 200,
		leash = 260,
		heals = 3,
		tough = 1.7,
		calls = 0,
		guns = { "va9_murmur" },
		ammo = 1,
		uniforms = { "uniform_field_emr" },
		wears = {
			helmet = { "hat_boonie_wd" },
			face = { "face_hollowmere_veil" },
			armor = { "armor_grimwald_iv" },
			rig = { "rig_hollowmere_recon4" },
			backpack = { "pack_strake_hydro" },
		},
		carries = {
			{ id = "ferry_token" },
			{ id = "crowns", count = 350 },
			{ id = "pocket_compass" },
			{ id = "hp_nvg_b7", chance = 0.5 },
		},
		pockets = BOSS,
		grenades = { 5, 5 },
		throws = "smoke",
		price = { 140000, 140000 },
	},
	deckhand = {
		id = "deckhand",
		name = "deckhand of the Ferryman",
		side = "halvard",
		folk = "crew",
		skills = { "veteran" },
		eyes = GUARD_EYES,
		bold = 0.45,
		nerve = 0.25,
		breaks = 0,
		curious = 200,
		leash = 240,
		heals = 1,
		tough = 1.05,
		calls = 0,
		guns = { "t9_hornet", "k45_bramble", "m12_harrow", "vk47_bastion" },
		ammo = 0.3,
		uniforms = { "uniform_field_olive", "uniform_drifter_hoodie" },
		wears = {
			helmet = { "hat_watchcap", "hat_beret", "hat_bandana" },
			armor = { "armor_flak9", "armor_beat2", "armor_grimwald_ot2" },
			rig = { "rig_fieldman_od", "rig_grimwald_t56" },
			backpack = { "daypack_bk", "none" },
		},
		pockets = HIRED,
		grenades = { 0.6, 1 },
		price = { 40000, 60000 },
	},

	-- Anywhere people died
	undertaker = {
		id = "undertaker",
		name = "the Undertaker",
		side = "halvard",
		folk = "nobody",
		skills = { "hunter" },
		nature = "vulture",
		quiet = true,
		loots = true,
		eyes = { range = 460, angle = 140, close = 12, ears = 1.6 },
		bold = 0.1,
		nerve = 0.4,
		breaks = 0,
		curious = 60,
		heals = 3,
		tough = 2.4,
		calls = 0,
		guns = { "vm91_ploughman" },
		ammo = 0.6,
		uniforms = { "uniform_combat_black" },
		wears = {
			helmet = { "hat_widebrim" },
			face = { "face_grimwald_gp5" },
			armor = { "armor_kiln" },
			rig = { "rig_bandolier" },
			backpack = { "pack_ruck" },
			melee = { "melee_breach2" },
		},
		carries = {
			{ id = "burial_ledger" },
			{ id = "gold_chain" },
			{ id = "old_watch" },
			{ id = "crowns", count = 180 },
			{ id = "grey_star_medal", chance = 0.35 },
		},
		pockets = BOSS,
		grenades = { 1, 1 },
		price = { 140000, 140000 },
	},
}

local Kinds = {}

-- Who wears one of these has the pockets of somebody else than their kind.
Kinds.dressed = { helmet_miner = MINER, rig_miner = MINER } :: { [string]: Pockets.Pockets }

Kinds.skills = skills
Kinds.all = kinds

function Kinds.get(id: string): Kind
	return assert(kinds[id], `no enemy kind {id}`)
end

-- More dangerous places have better shots, with some luck either way.
function Kinds.skill(kind: Kind, danger: number, random: () -> number): Skill
	local place = math.clamp(danger + (random() - 0.5) * 0.5, 0, 0.999)
	return skills[kind.skills[math.floor(place * #kind.skills) + 1]]
end

return Kinds
