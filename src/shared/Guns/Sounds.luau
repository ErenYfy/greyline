--!strict
-- What each gun sounds like. A gun names its set; guns that sound the same in
-- real life share one. The names are the files in sounds/guns/parts (project
-- folder), all cut from recordings of the real gun or its closest relative.
local Figures = require("./Figures")
local Leads = require("./SoundLeads")
local Levels = require("./SoundLevels")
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
	full: { mid: number, far: number }, -- studs up to which those play at full volume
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
	quiet_big = { "ar", 0.45, QUIET }, -- .308 and its like
	quiet_huge = { "heavybolt", 0.45, QUIET }, -- .338 and .50
	quiet_45 = { "striker", 0.4, QUIET },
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

local FULL = { shot = 30, mid = 60, far = 36, quiet = 22 }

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
		full = Levels[name] or FULL,
	}
end

function GunSounds.get(set: string): Set
	return GunSounds.list[set] or error(`no gun sounds called {set}`)
end

-- The volume of an ordinary gun of its kind.
local function usual(sounds: Set): number
	return if sounds.carries <= SMALL then SETS.pistol9[2] else SETS.ar556[2]
end

-- Guns that don't sound like the ordinary silenced rifle or pistol.
local SILENCERS: { [string]: string } = {
	battle762 = "quiet_big",
	dmr762 = "quiet_big",
	bolt308 = "quiet_big",
	boreal = "quiet_big",
	steppe = "quiet_big",
	thresher = "quiet_big",
	ploughman = "quiet_big",
	magnum = "quiet_big",
	ridge = "quiet_huge",
	fifty = "quiet_huge",
	pistol45 = "quiet_45",
	bramble = "quiet_45",
}

local function silenced(set: string): Set
	local own = SILENCERS[set]
	if own and #GunSounds.get(own).shot > 0 then
		return GunSounds.get(own)
	end -- until they are uploaded, the ordinary one
	return GunSounds.get(if GunSounds.get(set).carries <= SMALL then "quiet_pistol" else "quiet_rifle")
end

-- What a shot sounds like, its volume and how far it carries. With a silencer
-- (`loud` well under 1) the recording of a silenced gun takes over.
function GunSounds.fired(set: string, loud: number): (Set, number, number)
	local sounds = GunSounds.get(set)
	if loud >= SILENCED then
		return sounds, sounds.volume * loud, sounds.carries * loud
	end
	local quiet = if sounds.carries == QUIET then sounds else silenced(set)
	-- The recordings are of an ordinary silencer.
	local share = math.clamp(loud / USUAL, 0.4, 1.6)
	local big = if quiet == sounds then 1 else sounds.volume / usual(sounds)
	return quiet, quiet.volume * math.sqrt(share * big), quiet.carries * share
end

-- How much faster or slower a gun's recordings play, so that no two guns sound the
-- same: of those that share a shot, the heavier is the deeper one. With a silencer
-- all rifles share one, and all pistols, so there it's the round that counts.
local APART, LIGHTER = 0.03, 0.06
local DEEPEST, HIGHEST = 0.78, 1.08

local shots: { [string]: number } = {}
local moves: { [string]: number } = {}
do
	local sets: { [string]: { string } } = {}
	local kits: { [string]: { string } } = {}
	for id, figures in Figures do
		local kit = SETS[figures.sounds][1]
		sets[figures.sounds] = sets[figures.sounds] or {}
		table.insert(sets[figures.sounds], id)
		kits[kit] = kits[kit] or {}
		table.insert(kits[kit], id)
	end
	for _, ids in sets do
		table.sort(ids, function(a, b)
			local one, two = Figures[a].weight, Figures[b].weight
			return if one == two then a < b else one < two
		end)
		for i, id in ids do
			shots[id] = 1 + APART * ((#ids + 1) / 2 - i)
		end
	end
	for _, ids in kits do
		local all = 0
		for _, id in ids do
			all += Figures[id].weight / #ids
		end
		for _, id in ids do
			moves[id] =
				math.clamp(1 + LIGHTER * math.log(all / Figures[id].weight, 2), 1 - LIGHTER, 1 + LIGHTER)
		end
	end
end

-- For a shot of this gun that plays `sounds` (from `fired`).
function GunSounds.pitch(id: string, sounds: Set): number
	local own = shots[id] or 1
	local name = if Figures[id] then Figures[id].sounds else ""
	local set = GunSounds.list[name]
	if set == nil or set == sounds or sounds == GunSounds.list[SILENCERS[name] or ""] then
		return own -- its own recording is as deep as it should be
	end
	return math.clamp(own * (usual(set) / set.volume) ^ 0.6, DEEPEST, HIGHEST)
end

-- For the parts of its reload.
function GunSounds.weight(id: string): number
	return moves[id] or 1
end

-- Studs from which on each recording is used. How far it plays at full volume is
-- measured for every gun (tools/sounds/levels.py), so a shot gets softer all the
-- way without a jump.
local MID, FAR = 130, 260

-- What someone hears of a shot this many studs away: the takes and the distance
-- up to which they play at full volume. What isn't recorded falls back to the
-- shot itself; a silenced gun has no other.
function GunSounds.heard(sounds: Set, distance: number): ({ string }, number)
	if sounds.tail == "quiet" then
		return sounds.shot, FULL.quiet
	elseif distance >= FAR and #sounds.far > 0 then
		return sounds.far, sounds.full.far
	elseif distance >= MID and #sounds.mid > 0 then
		return sounds.mid, sounds.full.mid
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

local function leadOf(set: string, sound: Timed): number
	local leads: { [string]: number } = Leads[GunSounds.get(set).handling] or {}
	local plays: string? = GunSounds.plays(set, sound.name :: any)
	return leads[plays or sound.name] or 0
end

-- When a sound of a move that takes `length` seconds has to be started, so that
-- the click itself is heard on time: the recordings begin up to half a second
-- before it.
function GunSounds.starts(set: string, sound: Timed, length: number): number
	return math.max(0, sound.at * length - leadOf(set, sound))
end

-- `into`: seconds of the recording to leave out, when the click comes too soon
-- after the move began for all that is before it.
export type Due = { name: Handling, into: number }

-- What should be started between two moments of a move, in seconds since it began.
function GunSounds.due(set: string, sounds: { Timed }, length: number, from: number, to: number): { Due }
	local found: { Due } = {}
	for _, sound in sounds do
		local start = GunSounds.starts(set, sound, length)
		if start > from and start <= to then
			table.insert(found, {
				name = sound.name :: any,
				into = math.max(0, leadOf(set, sound) - sound.at * length),
			})
		end
	end
	return found
end

return GunSounds
