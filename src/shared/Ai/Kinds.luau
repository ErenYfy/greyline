--!strict
-- The sorts of enemies. Everything that makes one different from another is
-- here; who comes with whom, where and when is in Bosses.
local Characters = require("./Characters")
local Items = require("../Items/Types")
local Pockets = require("./Pockets")
local Senses = require("./Senses")

export type Character = Characters.Character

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
	-- Seconds between the rounds of a burst, for someone who pulls the trigger for
	-- each one. Whoever is shot at hears every single one and can still move.
	tap: number?,
}

-- How someone fights when it's not like everybody else (Natures).
export type Nature =
	"hold" -- keeps an angle and keeps heads down, never goes in
	| "drill" -- one runs while the others kneel and cover, then the next one
	| "shift" -- puts all lamps out, then walks straight at you while the others keep your head down
	| "command" -- stays back and calls others on the radio
	| "brother" -- loses all caution when the other one dies
	| "ghost" -- shoots, disappears in smoke, waits somewhere else
	| "vulture" -- waits where people died
	| "post" -- never leaves its place
	| "stalk" -- follows a noise, comes from behind, is gone again (Stalk)
	| "blade" -- no gun: comes running

export type Kind = {
	id: string,
	name: string,
	side: "halvard" | "cordon", -- the two sides shoot at each other
	folk: "drifter" | "crew" | "nobody", -- whose friends drifter players are to it (Raid/Standing)
	skills: { string }, -- from the quiet edge of the map to the dangerous middle
	nature: Nature?,
	kin: string?, -- whose death it can't bear
	ward: string?, -- the kind it guards with its life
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
	character: string?, -- what sort of person it is (Characters), "ordinary" when left out
	stance: string?, -- how it stands around with its gun (View/Stance)
	-- One of these, or none for someone with only a blade. Left out: any gun, by price.
	guns: { string }?,
	lights: { string }?, -- for its gun, the first that fits; on once it has noticed something
	-- What is on its gun (Builds), from the quiet edge of the map to the middle.
	-- "none" leaves it as it came.
	builds: { string }?,
	magazine: string?, -- left out: the one its gun comes with
	reach: number?, -- studs from which on it holds its fire and comes closer
	ammo: number, -- 0 the cheapest rounds there are for it, 1 the best
	uniforms: { string },
	heads: { string }?, -- faces of their own, one of these
	looks: { Look }?, -- instead of the above, for some of them
	styles: { Style }?, -- how the others dress; left out: anything in the game, by price
	-- What it always wears, one of each list. "none" goes without. A slot that
	-- isn't here stays empty; without `wears` everything is picked by price.
	wears: { [Items.Slot]: { string } }?,
	carries: { Belonging }?, -- what it has on it for whoever gets that far
	pockets: Pockets.Pockets, -- and what else, by chance
	spares: number?, -- magazines besides the one in the gun, 2 or 3 if left out
	grenades: { number }, -- how many it carries on average, quiet to dangerous
	throws: string?, -- only this sort of grenade
	price: { number }, -- what its gear is worth, quiet to dangerous
}

-- A whole outfit, made to be seen together. What `wears` doesn't name is picked
-- as for everybody else of this kind.
export type Look = {
	chance: number, -- how many of them look like this, 0 to 1
	uniform: string,
	others: { string }?, -- the same clothes in other colours, one of these or that
	heads: { string }?, -- faces of their own, one of these
	guns: { string }?, -- one of these, by price
	wears: { [Items.Slot]: { string } },
	character: string?, -- who dresses like this is another sort of person than the rest
	stance: string?,
}

-- What goes together on somebody who dresses himself: of each slot one of these, by
-- price, so better things turn up where it is dangerous. A slot that isn't named
-- stays empty. `chance` is a weight, for the quiet edge of the map and the middle.
export type Style = {
	chance: { number },
	uniforms: { string }?, -- instead of the kind's own
	wears: { [Items.Slot]: { string } },
}

-- `chance` is 1 when left out.
export type Belonging = { id: string, count: number?, chance: number? }

local skills: { [string]: Skill } = {
	-- Drifters give whoever they find a moment, and shoot one round at a time:
	-- being found is bad, but it isn't the end yet (tools/duels).
	rookie = {
		reaction = 1.5,
		wild = 7.49,
		steady = 1.65,
		settle = 1,
		kick = 0.5,
		turn = 170,
		burst = 3,
		pause = 1.1,
		head = 0.01,
		tap = 0.46,
	},
	regular = {
		reaction = 1.25,
		wild = 6.42,
		steady = 1.2,
		settle = 0.85,
		kick = 0.42,
		turn = 220,
		burst = 4,
		pause = 0.8,
		head = 0.02,
		tap = 0.38,
	},
	seasoned = {
		reaction = 1.05,
		wild = 5.56,
		steady = 0.91,
		settle = 0.75,
		kick = 0.34,
		turn = 260,
		burst = 5,
		pause = 0.7,
		head = 0.03,
		tap = 0.31,
	},
	veteran = {
		reaction = 0.55,
		wild = 4.49,
		steady = 0.91,
		settle = 0.7,
		kick = 0.28,
		turn = 280,
		burst = 5,
		pause = 0.65,
		head = 0.06,
	},
	-- A soldier who was sent to walk along a fence, not to fight.
	drafted = {
		reaction = 1.05,
		wild = 6.42,
		steady = 1.31,
		settle = 0.9,
		kick = 0.42,
		turn = 220,
		burst = 3,
		pause = 0.95,
		head = 0.02,
	},
	-- Long bursts that keep heads down more than they hit.
	gunner = {
		reaction = 0.8,
		wild = 5.35,
		steady = 1.71,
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
		wild = 3.42,
		steady = 0.34,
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
		wild = 1.93,
		steady = 0.34,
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

local FAR_EYES: Senses.Eyes = { range = 460, angle = 150, close = 6, ears = 0.9 }
local GUARD_EYES: Senses.Eyes = { range = 420, angle = 130, close = 9, ears = 1.1 }

-- How people dress who stayed in the closed town.
local TOWN: { Style } = {
	-- What was in the wardrobe.
	{
		chance = { 0.6, 0.3 },
		wears = {
			helmet = { "hat_watchcap", "hat_ballcap", "hat_bandana", "hat_ushanka" },
			face = {
				"face_hollowmere_ski",
				"face_hollowmere_bala",
				"face_hollowmere_neoprene",
				"face_miner_rag",
				"face_strake_respirator",
			},
			rig = { "rig_bandolier", "rig_strap", "rig_strap_bk", "rig_hollowmere_micro", "rig_minnow_rg" },
			backpack = { "pack_hollowmere_sling", "daypack", "daypack_bk", "pack_grimwald_duffel" },
			armor = { "armor_undercover", "armor_undercover_tn", "vest_soft" },
			eyes = { "eyes_ostrin_roamer", "eyes_ostrin_navigator" },
		},
	},
	-- Out of an army store that nobody guards any more.
	{
		chance = { 0.4, 0.4 },
		uniforms = { "uniform_field_olive", "uniform_field_flora", "uniform_field_wood" },
		wears = {
			helmet = {
				"hat_boonie_wd",
				"hat_patrol",
				"hat_ushanka",
				"helmet_kordava_tanker",
				"helmet_steelpot",
				"helmet_kordava_k28",
				"helmet_kordava_k47",
			},
			face = {
				"face_hollowmere_veil",
				"face_hollowmere_shemagh",
				"face_hollowmere_bala",
				"face_grimwald_gp5",
			},
			rig = {
				"rig_grimwald_t56",
				"rig_grimwald_lifchik",
				"rig_grimwald_harrier",
				"rig_fieldman_od",
				"rig_brigand",
			},
			backpack = {
				"pack_grimwald_para",
				"pack_grimwald_duffel",
				"pack_grimwald_medic",
				"pack_grimwald_patrol3",
				"pack_grimwald_trizip",
			},
			armor = {
				"armor_flak9_mg",
				"armor_flak9",
				"armor_grimwald_ot2",
				"armor_grimwald_guardian2",
				"armor_grimwald_k3",
			},
		},
	},
	-- Taken off somebody who knew what he was buying, all in black.
	{
		chance = { 0, 0.3 },
		uniforms = { "uniform_combat_black" },
		wears = {
			helmet = {
				"hat_watchcap",
				"helmet_varrow_mt",
				"helmet_kordava_k47_bk",
				"helmet_ashby_cs_bk",
				"helmet_calder_railback_bk",
				"helmet_varrow_hc_bk",
			},
			face = { "face_hollowmere_ski", "face_hollowmere_bala", "face_strake_mesh" },
			rig = {
				"rig_recce_bk",
				"rig_fieldman_bk",
				"rig_split6_bk",
				"carrier_hollowmere_slick_bk",
				"carrier_lpv2_bk",
				"carrier_drift3_bk",
			},
			backpack = { "daypack_bk", "pack_hollowmere_needle_bk", "pack_assault_bk" },
			armor = { "vest_soft", "armor_gatekeeper_bk", "armor_featherline_bk" },
			headset = { "headset_tolvane_supra", "headset_quillmere_c3", "headset_quillmere_c4" },
			eyes = { "eyes_lumivane_crossline", "eyes_ostrin_jshield", "eyes_ostrin_diffract" },
		},
	},
}

local kinds: { [string]: Kind } = {
	drifter = {
		id = "drifter",
		name = "drifter",
		side = "halvard",
		folk = "drifter",
		skills = { "rookie", "regular", "seasoned" },
		loots = true,
		eyes = { range = 360, angle = 120, close = 7, ears = 1 },
		bold = 0.4,
		nerve = 0.35,
		breaks = 0.5,
		curious = 320,
		heals = 1,
		tough = 1,
		calls = 0,
		stance = "loose",
		builds = { "rough", "rough", "kept" },
		ammo = 0,
		uniforms = {
			"uniform_drifter_hoodie",
			"uniform_drifter_hoodie_b",
			"uniform_drifter_tracksuit",
			"uniform_drifter_tracksuit_b",
			"uniform_drifter_work",
			"uniform_drifter_work_b",
		},
		heads = { "head_drifter_1", "head_drifter_2", "head_drifter_3" },
		styles = TOWN,
		looks = {
			-- From the Halvard mine, in what they wore on the last shift.
			{
				chance = 0.35,
				uniform = "uniform_miner",
				others = { "uniform_miner_br", "uniform_miner_or" },
				heads = { "head_miner_1", "head_miner_2", "head_miner_3" },
				wears = {
					helmet = { "helmet_miner", "helmet_miner", "helmet_miner_or", "helmet_miner_gn" },
					rig = { "rig_miner" },
					face = { "face_strake_respirator", "face_miner_rag", "none", "none" },
					armor = { "none" },
					headset = { "none" },
					eyes = { "eyes_mine_goggles", "none", "none" },
					backpack = { "pack_miner_sack", "none", "none" },
				},
				character = "clumsy",
				stance = "worker",
				-- What hung on the wall at home, or came cheap.
				guns = { "b20_coach", "m12_harrow", "dw7_flint", "vk47_bastion", "vk74_stray" },
			},
		},
		pockets = SCAVENGER,
		grenades = { 0.15, 1 },
		price = { 8000, 60000 },
	},
	-- From the shift that never came up again, years ago. They live in the old
	-- tunnels and come out of cellars.
	mole = {
		id = "mole",
		name = "mole",
		side = "halvard",
		folk = "nobody",
		skills = { "rookie", "regular" },
		nature = "stalk",
		quiet = true,
		eyes = { range = 210, angle = 150, close = 9, ears = 1.9, owl = true },
		bold = 0.5,
		nerve = 0.3,
		breaks = 0,
		curious = 220,
		heals = 1,
		tough = 0.85,
		calls = 0,
		stance = "bent",
		character = "silent",
		guns = { "k45_bramble" },
		builds = { "hush" },
		ammo = 0,
		uniforms = { "uniform_mole" },
		heads = { "head_miner_1", "head_miner_2", "head_miner_3" },
		wears = {
			helmet = { "hat_mole_hood" },
			face = { "face_mole_wrap" },
			backpack = { "pack_mole_roll" },
		},
		pockets = MINER,
		grenades = { 0, 0 },
		price = { 15000, 30000 },
	},
	-- A drifter without a gun. Indoors that is bad enough.
	cutter = {
		id = "cutter",
		name = "cutter",
		side = "halvard",
		folk = "drifter",
		stance = "loose",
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
		uniforms = { "uniform_drifter_hoodie_b", "uniform_drifter_work_b" },
		heads = { "head_drifter_1", "head_drifter_2", "head_drifter_3" },
		wears = {
			melee = { "melee_cane", "melee_sever1", "melee_ram30", "melee_breach2" },
			face = { "face_hollowmere_ski", "face_strake_mesh", "face_hollowmere_bala", "none" },
			helmet = { "hat_watchcap", "hat_bandana", "hat_ballcap" },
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
		character = "firm",
		guns = { "vm91_ploughman", "vd98_boreal", "vd54_steppe", "sr308_longrun" },
		builds = { "far" },
		ammo = 0,
		uniforms = { "uniform_drifter_work_b", "uniform_drifter_hoodie_b", "uniform_field_flora" },
		heads = { "head_drifter_1", "head_drifter_2", "head_drifter_3" },
		wears = {
			rig = { "rig_strap", "rig_grimwald_lifchik", "rig_bandolier" },
			face = { "face_hollowmere_veil", "face_hollowmere_shemagh" },
			helmet = { "hat_boonie_wd", "hat_watchcap" },
			backpack = { "daypack", "none" },
		},
		pockets = SCAVENGER,
		grenades = { 0, 0 },
		price = { 20000, 50000 },
	},
	-- Soldiers of the quarantine line, in long rubber coats, hoods and gas masks.
	-- They sweep the town now and then and shoot at everyone who is still in it.
	-- Nothing on their heads stops a bullet.
	cordon = {
		id = "cordon",
		name = "soldier of the cordon",
		side = "cordon",
		folk = "nobody",
		stance = "drilled",
		skills = { "veteran" },
		nature = "drill",
		eyes = { range = 440, angle = 140, close = 10, ears = 1.3 },
		bold = 0.6,
		nerve = 0.3,
		breaks = 0,
		curious = 420,
		heals = 2,
		tough = 1.1,
		calls = 0,
		character = "trained",
		guns = { "ar556_sentry", "hn16_meridian" },
		lights = { "tac_light", "tac_scout", "tac_light_compact" },
		builds = { "issue" },
		ammo = 0.5,
		uniforms = { "uniform_cordon_coat" },
		-- Who sprays down what the others leave behind.
		looks = {
			{
				chance = 0.25,
				uniform = "uniform_cordon_coat_gy",
				wears = {
					helmet = { "hat_cordon_hood_gy" },
					face = { "face_grimwald_gp5_smoke" },
					backpack = { "pack_decon" },
				},
				guns = { "bh9_cicada" },
			},
		},
		wears = {
			helmet = { "hat_cordon_hood" },
			face = { "face_grimwald_gp5_smoke" },
			rig = { "carrier_rook_rg", "rig_grimwald_lifchik" },
		},
		carries = { { id = "medkit_field", chance = 0.5 }, { id = "crowns", count = 40, chance = 0.4 } },
		pockets = SOLDIER,
		grenades = { 1.5, 2 },
		price = { 90000, 120000 },
	},

	-- Mine 4. The Foreman and his night shift, who carry on as if it had never been
	-- closed: white hat for him, red ones for his guards.
	foreman = {
		id = "foreman",
		name = "the Foreman",
		side = "halvard",
		folk = "crew",
		stance = "boss",
		skills = { "veteran" },
		nature = "shift",
		eyes = { range = 420, angle = 130, close = 11, ears = 1.2 },
		bold = 1,
		nerve = 0.2,
		breaks = 0,
		curious = 160,
		leash = 230,
		heals = 3,
		tough = 1.5,
		calls = 0,
		character = "firm",
		guns = { "vs12_brute" },
		builds = { "foreman" },
		magazine = "mag_vs12_10",
		spares = 3, -- he charges with it
		reach = 90, -- his guards shoot far, he comes
		ammo = 0.6,
		uniforms = { "uniform_foreman" },
		-- In the white hat the foremen had, and what else the mine left him.
		looks = {
			{
				chance = 1,
				uniform = "uniform_foreman",
				heads = { "head_foreman" },
				wears = {
					helmet = { "helmet_mine4" },
					armor = { "armor_minecart" },
					backpack = { "pack_rescue4" },
					melee = { "melee_ram30" },
				},
			},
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
		stance = "guard",
		skills = { "regular" },
		nature = "hold",
		ward = "foreman",
		eyes = GUARD_EYES,
		bold = 0.35,
		nerve = 0.2,
		breaks = 0,
		curious = 160,
		leash = 170,
		heals = 1,
		tough = 1.25,
		calls = 0,
		character = "firm",
		guns = { "ar556_sentry", "vk47_bastion", "dg556_falke", "lmg556_anvil" },
		builds = { "night" },
		ammo = 0.3,
		uniforms = { "uniform_nightshift" },
		-- The last night shift: red hats, no plates.
		looks = {
			{
				chance = 1,
				uniform = "uniform_nightshift",
				heads = { "head_miner_1", "head_miner_2", "head_miner_3" },
				wears = {
					helmet = { "helmet_nightshift" },
					face = { "face_strake_respirator", "face_hollowmere_ski", "none" },
					rig = { "rig_haul4_bk" },
				},
			},
		},
		pockets = HIRED,
		grenades = { 0.4, 0.6 },
		price = { 60000, 90000 },
	},

	-- The rail yard
	dispatcher = {
		id = "dispatcher",
		name = "the Dispatcher",
		side = "halvard",
		folk = "crew",
		stance = "boss",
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
		character = "firm",
		guns = { "kx556_vigil" },
		builds = { "dispatcher" },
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
		stance = "guard",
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
		character = "firm",
		guns = { "vk74_stray", "vk74k_thistle", "m12_harrow", "dw36_granit" },
		builds = { "kept" },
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
		stance = "loose",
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
		character = "firm",
		guns = { "vp54_thresher" },
		builds = { "nils" },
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
		stance = "loose",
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
		character = "firm",
		guns = { "pp9_sable" },
		builds = { "arvid" },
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
		stance = "loose",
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
		character = "firm",
		guns = { "va9_murmur" },
		builds = { "ferryman" },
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
		name = "helper of the Ferryman",
		side = "halvard",
		folk = "crew",
		stance = "worker",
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
		character = "firm",
		guns = { "t9_hornet", "k45_bramble", "m12_harrow", "vk47_bastion" },
		builds = { "kept" },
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
		stance = "worker",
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
		character = "firm",
		guns = { "vm91_ploughman" },
		builds = { "undertaker" },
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

-- Whether these two start on each other: soldiers of the cordon and ordinary people
-- of the town. Bosses, their men and whoever waits at a window are left for the players.
function Kinds.rivals(a: Kind, b: Kind): boolean
	local other = if a.side == "cordon" then b else a
	return a.side ~= b.side and other.folk == "drifter" and other.nature ~= "post"
end

-- Somebody of a small patrol shoots like this, whoever he is.
function Kinds.drafted(): Skill
	return skills.drafted
end

-- The outfit of its own somebody of this kind wears, if any.
local function look(kind: Kind, uniform: string?): Look?
	for _, one in kind.looks or {} do
		if one.uniform == uniform or table.find(one.others or {}, uniform or "") then
			return one
		end
	end
	return nil
end

-- What sort of person this is. Some show it in what they wear.
function Kinds.character(kind: Kind, uniform: string?): Characters.Character
	local own = look(kind, uniform)
	return Characters.get(own and own.character or kind.character)
end

-- How it stands (View/Stance).
function Kinds.stance(kind: Kind, uniform: string?): string?
	local own = look(kind, uniform)
	return own and own.stance or kind.stance
end

-- The same skill in the hands of somebody like that.
function Kinds.tuned(skill: Skill, character: Characters.Character): Skill
	local own = table.clone(skill)
	own.reaction *= character.react
	own.wild *= character.wild
	own.burst = math.max(1, math.round(own.burst * character.burst))
	own.pause *= character.pause
	return own
end

return Kinds
