--!strict
-- How the real gun is worked: which reload it needs, how far its action goes
-- back and whether it stays open. Facts about the gun, not choices, so a new gun
-- needs one line here and no new moves.
-- What throws the action back after a shot. "gas" blows straight onto a light
-- bolt, "short" taps it with a small rod, "long" drives a heavy one along with
-- it. "roller" and "recoil" hold it shut for a moment, "blowback" lets a heavy
-- bolt fly. "hand": nothing moves until somebody does it.
export type Works = "gas" | "short" | "long" | "roller" | "recoil" | "blowback" | "hand"

export type Drill = {
	reload: string, -- key in View/Reloads
	back: number, -- millimetres the bolt, slide or pump goes back
	lift: number?, -- degrees a bolt handle turns up
	locks: boolean?, -- stays open after the last round
	-- The handle is part of the bolt and goes back and forth with every shot.
	-- Without it the handle stays put. A handle modelled as "Bolt" always goes along...
	along: boolean?,
	-- ...unless it says so: belt guns only use theirs to cock.
	still: boolean?,
	-- The safety is on the end of the bolt: "slides" back with it, or "turns" as well.
	shroud: ("slides" | "turns")?,
	-- The pin of the barrels, or of a feed cover (at its front), in the gun's own space.
	hinge: Vector3?,
	latch: Vector3?, -- where a hand lifts the feed cover, at its back
	sight: boolean?, -- the rear sight stands on the cover
	rail: boolean?, -- and so does the rail for optics
	works: Works?, -- what drives the action, nil is the usual one of its kind
}

local AR: Drill = { reload = "catch", back = 90, locks = true }
local ROD: Drill = { reload = "catch", back = 90, locks = true, works = "short" }
local PISTOL: Drill = { reload = "pistolMagazine", back = 42, locks = true }

local drills: { [string]: Drill } = {
	-- Thumb or palm on the bolt catch after an empty magazine.
	ar556_sentry = AR,
	dw556_lancer = ROD,
	kx556_vigil = AR,
	sr308_longrun = { reload = "catch", back = 105, locks = true },
	dw28_marshal = { reload = "catch", works = "short", back = 105, locks = true },
	hn16_meridian = { reload = "catch", works = "short", back = 95, locks = true, along = true },
	hn20_stratus = { reload = "catch", works = "short", back = 105, locks = true, along = true },
	sw20_tanager = ROD,
	cm85_rampart = { reload = "catch", works = "short", back = 95, locks = true, along = true },
	dw7_flint = { reload = "catch", works = "short", back = 60, locks = true },
	bh9_cicada = { reload = "catch", works = "recoil", back = 60, locks = true },
	k45_bramble = { reload = "catch", works = "blowback", back = 85, locks = true },
	-- The magazine hooks in at the front and swings up.
	tg55_alder = { reload = "rockCatch", works = "long", back = 95, locks = true, along = true },
	hn76_paladin = { reload = "rockCatch", works = "short", back = 100, locks = true },
	-- Kalashnikovs and what is built like one: the right hand racks it.
	vk47_bastion = { reload = "rock", works = "long", back = 100, along = true },
	vk74_stray = { reload = "rock", works = "long", back = 100, along = true },
	vk74k_thistle = { reload = "rock", works = "long", back = 85, along = true },
	vs12_brute = { reload = "rock", works = "long", back = 90, along = true },
	va9_murmur = { reload = "rock", works = "long", back = 80, along = true },
	vs9_hush = { reload = "rock", works = "long", back = 80, along = true },
	bg50_colossus = { reload = "rock", works = "recoil", back = 130, along = true },
	vd54_steppe = { reload = "rockOpen", works = "short", back = 105, locks = true, along = true },
	vd54k_tundra = { reload = "rockOpen", works = "short", back = 105, locks = true, along = true },
	pp9_sable = { reload = "rightHandle", works = "long", back = 60, along = true },
	-- The handle is locked back first and slapped down at the end.
	t9_hornet = { reload = "slap", works = "roller", back = 85 },
	dw308_talon = { reload = "slap", works = "roller", back = 100 },
	-- A handle for the left hand.
	dg556_falke = { reload = "leftHandle", works = "short", back = 90, locks = true },
	mr556_carillon = { reload = "leftHandle", works = "blowback", back = 85 },
	vp20_shrike = { reload = "leftHandle", works = "blowback", back = 55, along = true },
	dw36_granit = { reload = "leftHandleOpen", works = "short", back = 90, locks = true, along = true },
	pdw57_gale = { reload = "topMagazine", works = "blowback", back = 65 },
	-- Bolts worked by hand.
	b300_crest = { reload = "boltMagazine", back = 115, lift = 60 },
	b338_ridge = { reload = "boltMagazine", back = 107, lift = 60, shroud = "slides" },
	hn300_sable = { reload = "boltMagazine", back = 100, lift = 90, shroud = "turns" },
	hn308_vantage = { reload = "boltMagazine", back = 95, lift = 70, shroud = "slides" },
	ov50_menhir = { reload = "boltMagazine", back = 150, lift = 90, shroud = "turns" },
	ov762_verdict = { reload = "boltMagazine", back = 80, lift = 90, shroud = "turns" },
	vd98_boreal = { reload = "boltMagazine", back = 90, lift = 90, shroud = "slides" },
	vm91_ploughman = { reload = "clip", back = 95, lift = 90 },
	-- Belts, and an open bolt: the handle only cocks it.
	lmg556_anvil = {
		reload = "beltBox",
		works = "long",
		back = 100,
		still = true,
		sight = true,
		rail = true,
		hinge = Vector3.new(0, 0.112, -0.492),
		latch = Vector3.new(0, 0.119, 0.462),
	},
	vp54_thresher = {
		reload = "beltBox",
		works = "long",
		back = 105,
		still = true,
		sight = true,
		hinge = Vector3.new(0, 0.091, -0.77),
		latch = Vector3.new(0, 0.045, 0.368),
	},
	-- Shells one at a time.
	m12_harrow = { reload = "pumpTube", back = 95 },
	cs12_marl = { reload = "tube", works = "short", back = 70, locks = true, along = true },
	b20_coach = { reload = "breakOpen", works = "hand", back = 0, hinge = Vector3.new(0, -0.086, -0.357) },
	r357_lantern = { reload = "cylinder", back = 0, works = "hand" },
	-- The firing thumb lets the slide go.
	p9_warden = PISTOL,
	cs9_linnet = PISTOL,
	dw45p_obsidian = PISTOL,
	hn57_wisp = PISTOL,
	k45p_thorn = PISTOL,
	k9r_harrier = PISTOL,
	tn75_heron = PISTOL,
	-- The other hand pulls the slide: no lever worth pressing, or a stiff spring.
	p9c_ember = { reload = "pistolRack", back = 42, locks = true },
	kp18_kestrel = { reload = "pistolRack", back = 42, locks = true },
	c50_monarch = { reload = "pistolRack", back = 48, locks = true },
	-- The magazine doesn't fall by itself: a catch at the heel, or a brake on it.
	hn9_regent = { reload = "pistolPull", back = 40, locks = true },
	vm9_wren = { reload = "pistolPull", works = "blowback", back = 35, locks = true },
	vm9a_nightjar = { reload = "pistolPull", works = "blowback", back = 35, locks = true },
}

return drills
