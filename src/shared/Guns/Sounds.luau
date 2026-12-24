--!strict
-- What each gun sounds like. A gun names its set; guns that sound the same in
-- real life share one. The names are the files in sounds/guns/parts (project
-- folder), all cut from recordings of the real gun or its closest relative.
local Sounds = require("../Sounds")

export type Set = {
	shot: { string }, -- several takes, so automatic fire isn't a loop
	far: { string }, -- the same shots from a distance
	handling: string, -- which kind of reload, a folder in guns/handling
	volume: number,
	carries: number, -- studs it can be heard over
}

-- The parts of a reload. Not every kind has every one.
export type Handling =
	"magOut"
	| "magOutLoaded"
	| "magIn"
	| "boltRelease" -- the bolt or slide snaps shut by itself
	| "chamberBack" -- bolt, slide or pump pulled back
	| "chamberForward"
	| "boltUp"
	| "boltDown"
	| "round" -- one round or shell pushed in
	| "open" -- cylinder, barrels or belt cover
	| "close"
	| "spin"
	| "dry"
	| "selector"

local HANDLING: { [string]: { Handling } } = {
	ar = {
		"magOut",
		"magOutLoaded",
		"magIn",
		"boltRelease",
		"chamberBack",
		"chamberForward",
		"dry",
		"selector",
	},
	ak = {
		"magOut",
		"magOutLoaded",
		"magIn",
		"boltRelease",
		"chamberBack",
		"chamberForward",
		"dry",
		"selector",
	},
	battle = {
		"magOut",
		"magOutLoaded",
		"magIn",
		"boltRelease",
		"chamberBack",
		"chamberForward",
		"dry",
		"selector",
	},
	belt = {
		"magOut",
		"magOutLoaded",
		"magIn",
		"boltRelease",
		"chamberBack",
		"chamberForward",
		"dry",
		"selector",
		"open",
		"close",
	},
	bolt = {
		"magOut",
		"magOutLoaded",
		"magIn",
		"boltUp",
		"chamberBack",
		"chamberForward",
		"boltDown",
		"dry",
		"selector",
	},
	mosin = {
		"round",
		"boltUp",
		"chamberBack",
		"chamberForward",
		"boltDown",
		"dry",
		"selector",
		"open",
		"close",
	},
	heavybolt = {
		"magOut",
		"magOutLoaded",
		"magIn",
		"boltUp",
		"chamberBack",
		"chamberForward",
		"boltDown",
		"boltRelease",
		"dry",
		"selector",
	},
	pistol = {
		"magOut",
		"magOutLoaded",
		"magIn",
		"boltRelease",
		"chamberBack",
		"chamberForward",
		"dry",
		"selector",
	},
	striker = {
		"magOut",
		"magOutLoaded",
		"magIn",
		"boltRelease",
		"chamberBack",
		"chamberForward",
		"dry",
		"selector",
	},
	small = {
		"magOut",
		"magOutLoaded",
		"magIn",
		"boltRelease",
		"chamberBack",
		"chamberForward",
		"dry",
		"selector",
	},
	deagle = {
		"magOut",
		"magOutLoaded",
		"magIn",
		"boltRelease",
		"chamberBack",
		"chamberForward",
		"dry",
		"selector",
	},
	revolver = { "open", "close", "round", "magOut", "spin", "dry", "selector" },
	smg = {
		"magOut",
		"magOutLoaded",
		"magIn",
		"boltRelease",
		"chamberBack",
		"chamberForward",
		"dry",
		"selector",
	},
	pdw = {
		"magOut",
		"magOutLoaded",
		"magIn",
		"boltRelease",
		"chamberBack",
		"chamberForward",
		"dry",
		"selector",
	},
	pump = { "round", "chamberBack", "chamberForward", "dry", "selector" },
	autoshotgun = { "round", "chamberBack", "chamberForward", "boltRelease", "dry", "selector" },
	magshotgun = {
		"magOut",
		"magOutLoaded",
		"magIn",
		"boltRelease",
		"chamberBack",
		"chamberForward",
		"dry",
		"selector",
	},
	double = { "open", "close", "round", "magOut", "dry", "selector" },
}

local SILENCED = 0.6
local RIFLE, PISTOL, SMALL, QUIET = 3500, 2200, 2600, 260

-- { handling, volume, how far it carries }
local SETS: { [string]: { any } } = {
	ar556 = { "ar", 1, RIFLE }, -- M4
	rifle556 = { "ar", 1, RIFLE }, -- HK416, SCAR-L, Type 20, MCX
	bullpup556 = { "ar", 1, RIFLE }, -- L85, AUG, FAMAS
	short556 = { "ar", 1.05, RIFLE }, -- G36K, SG 552
	lmg556 = { "belt", 1.05, RIFLE }, -- M249
	ak47 = { "ak", 1.05, RIFLE }, -- AKM
	ak74 = { "ak", 1, RIFLE }, -- AK-74M
	ak74u = { "ak", 1.05, RIFLE }, -- AKS-74U
	battle762 = { "battle", 1.15, RIFLE }, -- G3, FAL
	dmr762 = { "ar", 1.15, RIFLE }, -- M110, Mk 20, G28
	bolt308 = { "bolt", 1.15, RIFLE }, -- Tikka T3, Ultima Ratio
	mosin = { "mosin", 1.2, RIFLE }, -- Mosin-Nagant
	sv98 = { "bolt", 1.15, RIFLE }, -- SV-98
	svd = { "ak", 1.15, RIFLE }, -- SVD, OTs-03
	pkm = { "belt", 1.15, RIFLE }, -- PKM
	magnum = { "heavybolt", 1.25, 4200 }, -- M2010, G22A2
	lapua = { "heavybolt", 1.3, 4500 }, -- L115A3
	fifty = { "heavybolt", 1.5, 5500 }, -- M107A1, Hecate II
	pistol9 = { "pistol", 0.8, PISTOL }, -- M9, P226, CZ 75, Hi-Power
	glock = { "striker", 0.8, PISTOL }, -- Glock 17 and 18, M17
	pistol45 = { "pistol", 0.85, PISTOL }, -- M45A1, USP45
	makarov = { "small", 0.75, PISTOL }, -- Makarov, APB
	fiveseven = { "striker", 0.85, PISTOL }, -- Five-seveN
	deagle = { "deagle", 1, SMALL }, -- Desert Eagle
	revolver = { "revolver", 0.95, SMALL }, -- S&W 686
	mp5 = { "smg", 0.8, PISTOL }, -- MP5, MP9, PP-2000
	ump45 = { "smg", 0.85, PISTOL }, -- UMP45
	sr2 = { "smg", 0.85, PISTOL }, -- SR-2M
	p90 = { "pdw", 0.85, SMALL }, -- P90
	mp7 = { "pdw", 0.85, SMALL }, -- MP7
	pump590 = { "pump", 1.15, RIFLE }, -- M590A1
	m1014 = { "autoshotgun", 1.15, RIFLE }, -- M1014
	saiga = { "magshotgun", 1.15, RIFLE }, -- Saiga-12
	coach = { "double", 1.2, RIFLE }, -- side-by-side
	vss = { "ak", 0.45, QUIET }, -- VSS, AS Val
	quiet_rifle = { "ar", 0.45, QUIET }, -- a rifle with a silencer
	quiet_pistol = { "striker", 0.4, QUIET }, -- a pistol or submachine gun with a silencer
}

local GunSounds = { list = {} :: { [string]: Set }, handling = HANDLING }

for name, row in SETS do
	GunSounds.list[name] = {
		shot = Sounds.takes(`guns/{name}/shot`),
		far = Sounds.takes(`guns/{name}/far`),
		handling = row[1],
		volume = row[2],
		carries = row[3],
	}
end

function GunSounds.get(set: string): Set
	return GunSounds.list[set] or error(`no gun sounds called {set}`)
end

-- What a shot sounds like, its volume and how far it carries. With a silencer
-- (`loud` well under 1) the recording of a silenced gun takes over.
function GunSounds.fired(set: string, loud: number): (Set, number, number)
	local sounds = GunSounds.get(set)
	if loud >= SILENCED or sounds.carries == QUIET then
		return sounds, sounds.volume * loud, sounds.carries * loud
	end
	local quiet = GunSounds.get(if sounds.carries <= SMALL then "quiet_pistol" else "quiet_rifle")
	return quiet, quiet.volume, quiet.carries
end

-- One part of the reload of this set, or nothing if it has no such part.
function GunSounds.part(set: string, name: Handling): { string }
	return Sounds.takes(`guns/handling/{GunSounds.get(set).handling}/{name}`)
end

return GunSounds
