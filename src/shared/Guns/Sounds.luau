--!strict
-- What each gun sounds like. A gun names its set; guns that sound the same in
-- real life share one. The names are the files in sounds/guns/parts (project
-- folder), all cut from recordings of the real gun or its closest relative.
local Leads = require("./SoundLeads")
local Sounds = require("../Sounds")
local Surroundings = require("../Surroundings")

export type Timed = { at: number, name: string }

export type Set = {
	shot: { string }, -- several takes, so automatic fire isn't a loop
	mid: { string }, -- the same shots from down the street
	far: { string }, -- and from far away
	tail: string, -- what comes back after it, a kind in guns/tails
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
	| "tap" -- palm against the magazine
	| "slap" -- palm knocks the locked handle down, the bolt slams shut
	| "eject" -- a round or empty cases drop out
	| "clip" -- all rounds at once, from a clip or a speedloader
	| "belt" -- belt laid into the tray
	| "stuckPull" -- a handle that gives a little and stops
	| "stuckHit" -- the heel of the hand against it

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
		"tap",
		"eject",
	},
	vk = {
		"magOut",
		"magOutLoaded",
		"magIn",
		"boltRelease",
		"chamberBack",
		"chamberForward",
		"dry",
		"selector",
		"tap",
		"eject",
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
		"tap",
		"eject",
		"slap",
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
		"belt",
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
	ploughman = {
		"round",
		"boltUp",
		"chamberBack",
		"chamberForward",
		"boltDown",
		"dry",
		"selector",
		"open",
		"close",
		"clip",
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
		"tap",
		"eject",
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
		"tap",
		"eject",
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
		"tap",
		"eject",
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
		"tap",
		"eject",
	},
	monarch = {
		"magOut",
		"magOutLoaded",
		"magIn",
		"boltRelease",
		"chamberBack",
		"chamberForward",
		"dry",
		"selector",
		"tap",
		"eject",
	},
	revolver = { "open", "close", "round", "magOut", "spin", "dry", "selector", "eject", "clip" },
	smg = {
		"magOut",
		"magOutLoaded",
		"magIn",
		"boltRelease",
		"chamberBack",
		"chamberForward",
		"dry",
		"selector",
		"tap",
		"eject",
		"slap",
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
		"tap",
		"eject",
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
		"tap",
		"eject",
	},
	double = { "open", "close", "round", "magOut", "dry", "selector", "eject" },
}

local SILENCED = 0.6
local USUAL = 0.35
local RIFLE, PISTOL, SMALL, QUIET = 3500, 2200, 2600, 400

-- { handling, volume, how far it carries }
local SETS: { [string]: { any } } = {
	ar556 = { "ar", 1, RIFLE },
	rifle556 = { "ar", 1, RIFLE },
	bullpup556 = { "ar", 1, RIFLE },
	short556 = { "ar", 1.05, RIFLE },
	lmg556 = { "belt", 1.05, RIFLE },
	bastion = { "vk", 1.05, RIFLE },
	stray = { "vk", 1, RIFLE },
	thistle = { "vk", 1.05, RIFLE },
	battle762 = { "battle", 1.15, RIFLE },
	dmr762 = { "ar", 1.15, RIFLE },
	bolt308 = { "bolt", 1.15, RIFLE },
	ploughman = { "ploughman", 1.2, RIFLE },
	boreal = { "bolt", 1.15, RIFLE },
	steppe = { "vk", 1.15, RIFLE },
	thresher = { "belt", 1.15, RIFLE },
	magnum = { "heavybolt", 1.25, 4200 },
	ridge = { "heavybolt", 1.3, 4500 },
	fifty = { "heavybolt", 1.5, 5500 },
	pistol9 = { "pistol", 0.8, PISTOL },
	warden = { "striker", 0.8, PISTOL },
	pistol45 = { "pistol", 0.85, PISTOL },
	wren = { "small", 0.75, PISTOL },
	wisp = { "striker", 0.85, PISTOL },
	monarch = { "monarch", 1, SMALL },
	revolver = { "revolver", 0.95, SMALL },
	hornet = { "smg", 0.8, PISTOL },
	bramble = { "smg", 0.85, PISTOL },
	sable9 = { "smg", 0.85, PISTOL },
	gale = { "pdw", 0.85, SMALL },
	flint = { "pdw", 0.85, SMALL },
	harrow = { "pump", 1.15, RIFLE },
	marl = { "autoshotgun", 1.15, RIFLE },
	brute = { "magshotgun", 1.15, RIFLE },
	coach = { "double", 1.2, RIFLE },
	hush = { "vk", 0.45, QUIET },
	quiet_rifle = { "ar", 0.45, QUIET }, -- a rifle with a silencer
	quiet_pistol = { "striker", 0.4, QUIET }, -- a pistol or submachine gun with a silencer
}

-- Reloads of the kinds that aren't rifles, and what comes back after their shots.
local TAILS: { [string]: string } = {
	pistol = "pistol",
	striker = "pistol",
	small = "pistol",
	monarch = "pistol",
	revolver = "pistol",
	smg = "pistol",
	pdw = "pistol",
	pump = "shotgun",
	autoshotgun = "shotgun",
	magshotgun = "shotgun",
	double = "shotgun",
}
local BIG = 1.15 -- rifles at least this loud roll on for longer

-- The same on every gun, in guns/handling_soft. Until such a recording is
-- there, the first of STAND_INS that the gun has is played.
local SHARED: { [string]: string } = { stuckPull = "stuck_pull", stuckHit = "stuck_hit" }
local STAND_INS: { Handling } = { "tap", "boltDown", "dry" }

local GunSounds = { list = {} :: { [string]: Set }, handling = HANDLING }

for name, row in SETS do
	GunSounds.list[name] = {
		shot = Sounds.takes(`guns/{name}/shot`),
		mid = Sounds.takes(`guns/{name}/mid`),
		far = Sounds.takes(`guns/{name}/far`),
		tail = if row[3] == QUIET
			then "quiet"
			else TAILS[row[1]] or (if row[2] >= BIG then "big" else "rifle"),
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
	if loud >= SILENCED then
		return sounds, sounds.volume * loud, sounds.carries * loud
	end
	local quiet = if sounds.carries == QUIET
		then sounds
		else GunSounds.get(if sounds.carries <= SMALL then "quiet_pistol" else "quiet_rifle")
	-- The recordings are of an ordinary silencer.
	local share = math.clamp(loud / USUAL, 0.4, 1.6)
	return quiet, quiet.volume * math.sqrt(share), quiet.carries * share
end

-- Studs from which on each recording is used, and within which it doesn't get
-- louder. The distant ones are recorded quieter than they are close up, so these
-- keep a shot getting softer all the way without a jump.
local MID, FAR = 130, 260
local FULL = { shot = 30, mid = 60, far = 45, quiet = 22 }

-- What someone hears of a shot this many studs away: the takes and the distance
-- up to which they play at full volume. What isn't recorded falls back to the
-- shot itself; a silenced gun has no other.
function GunSounds.heard(sounds: Set, distance: number): ({ string }, number)
	if sounds.tail == "quiet" then
		return sounds.shot, FULL.quiet
	elseif distance >= FAR and #sounds.far > 0 then
		return sounds.far, FULL.far
	elseif distance >= MID and #sounds.mid > 0 then
		return sounds.mid, FULL.mid
	end
	return sounds.shot, FULL.shot
end

-- What comes back after the shot. The distant recordings have it in them.
function GunSounds.tail(sounds: Set, place: Surroundings.Tail): { string }
	return Sounds.takes(`guns/tails/{sounds.tail}_{place}`)
end

-- What a set plays for this part, nil if it has nothing for it.
function GunSounds.plays(set: string, name: Handling): Handling?
	local parts = HANDLING[GunSounds.get(set).handling]
	if SHARED[name] == nil then
		return if table.find(parts, name) then name else nil
	elseif #Sounds.takes(`guns/handling_soft/{SHARED[name]}`) > 0 then
		return name
	end
	for _, other in STAND_INS do
		if table.find(parts, other) then
			return other
		end
	end
	return nil
end

-- One part of the reload of this set, or nothing if it has no such part.
function GunSounds.part(set: string, name: Handling): { string }
	local plays = GunSounds.plays(set, name)
	if plays == nil then
		return {}
	elseif SHARED[plays] then
		return Sounds.takes(`guns/handling_soft/{SHARED[plays]}`)
	end
	name = plays
	return Sounds.takes(`guns/handling/{GunSounds.get(set).handling}/{name}`)
end

-- When a sound of a move that takes `length` seconds has to be started, so that
-- the click itself is heard on time: the recordings begin up to a third of a
-- second before it.
function GunSounds.starts(set: string, sound: Timed, length: number): number
	local leads: { [string]: number } = Leads[GunSounds.get(set).handling] or {}
	local plays: string? = GunSounds.plays(set, sound.name :: any)
	local lead: number = leads[plays or sound.name] or 0
	return math.max(0, sound.at * length - lead)
end

-- What should be started between two moments of a move, in seconds since it began.
function GunSounds.due(set: string, sounds: { Timed }, length: number, from: number, to: number): { Handling }
	local found: { Handling } = {}
	for _, sound in sounds do
		local start = GunSounds.starts(set, sound, length)
		if start > from and start <= to then
			table.insert(found, sound.name :: any)
		end
	end
	return found
end

return GunSounds
