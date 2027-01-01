--!strict
-- What a gun is. Everything about how it's held comes from `rig` (generated from
-- the Blender model), never from numbers tuned for one gun. Make.luau works out the rest from the
-- real figures.
local Drills = require("./Drills")

export type Points = {
	points: { [string]: Vector3 },
	pivots: { [string]: Vector3 },
	min: Vector3,
	max: Vector3,
}
-- Where a hand can hold it, measured on the model.
export type Grips = {
	under: { Vector3 }, -- its underside, from the handguard back to the magazine well
	magazine: Vector3?, -- the magazine's left side, foot and middle; nil when it has none to take out
	handle: Vector3?, -- what is pulled to bring up a round, nil when there is nothing to pull
	pulled: string?, -- the part it is on
	hold: Vector3?, -- where the other hand closes around a foregrip
	busy: { { number } }?, -- front and back end of what else hangs where that hand goes, Z
}
export type Rig = Points & { grips: Grips }

-- How it behaves in the hands, see Feel.
export type Kind = "rifle" | "smg" | "pistol" | "shotgun" | "marksman" | "sniper" | "machine"

export type FireMode = "safe" | "semi" | "auto"

-- What can stop a gun: a round that doesn't go off, an empty case caught in the
-- port, two rounds pushed into each other, or a bolt that won't move.
export type Jam = "dud" | "case" | "feed" | "stuck"

-- Whether a round is still in the chamber when the reload starts. "fast" lets
-- the old magazine fall. A jam is cleared like a reload, each in its own way.
export type ReloadKind =
	"loaded"
	| "empty"
	| "fast"
	| Jam
	-- Guns without a magazine to change: open it, put rounds in, close it.
	| "open"
	| "openEmpty" -- a shotgun with nothing in it: the first shell goes in at the top
	| "first"
	| "round"
	| "clip" -- several at once, from a clip or speedloader
	| "close"

-- What sits on the end of the barrel, for what a shot looks like.
export type Device = "bare" | "hider" | "comp" | "brake" | "silencer"

export type Drill = Drills.Drill

export type Recoil = {
	climb: number, -- camera, degrees up per shot
	side: number, -- camera, degrees left or right at most
	settle: number, -- share of the climb that comes back by itself
	kick: number, -- gun, studs back
	tilt: number, -- gun, degrees up
	aimed: number, -- multiplier while aiming
	pace: number, -- how quickly the gun comes back, 1 for the usual rifle
	home: number, -- how quickly the view does
	rattle: number, -- how much its action shakes it, 1 for the usual rifle
	grain: number, -- 0 to 1, which way it wanders in a burst
}

export type Magnifies = { least: number, most: number, lever: boolean }

export type Gun = {
	id: string,
	name: string,
	kind: Kind, -- how it behaves in the hands
	hold: string, -- key in View/Holds
	reload: string, -- key in View/Reloads
	drill: Drill, -- how the real one is worked
	rig: Rig,
	caliber: string,
	modes: { FireMode },
	rpm: number,
	magSize: number, -- as its maker counts them
	-- Loaded round by round: how many it holds besides the one that's fired next.
	inside: number?,
	action: "self" | "bolt" | "pump", -- what brings up the next round
	muzzleSpeed: number, -- studs per second
	drag: number, -- share of its speed a bullet loses each second, faster than sound
	spread: number, -- degrees, the gun's own accuracy
	weight: number, -- kg in the hands, without the magazine
	aimTime: number, -- seconds to bring the sights up
	aimZoom: number, -- field of view multiplier while aiming, with the sight turned all the way
	magnifies: Magnifies?, -- how far that sight can be turned
	optic: boolean?, -- aimed through a sight with glass, not the gun's own irons
	ring: true?, -- fitted irons with a small hole to look through
	sight: string?, -- the part one aims through
	magnified: boolean?, -- a magnifier stands behind it
	clip: string?, -- what is clipped on in front of it
	legs: string?, -- the bipod with legs that fold, around the pivot Bipod
	recoil: Recoil,
	reloadTime: { [ReloadKind]: number }, -- seconds, with a magazine of the usual weight
	usualLoad: number?, -- that weight in kg, with its rounds
	sounds: string, -- key in Guns/Sounds
	locksOpen: boolean, -- the bolt stays back after the last round
	heatUp: number?, -- share of red hot per shot
	reliability: number?, -- 1 is normal, 2 jams half as often
	loud: number?, -- 1 is a bare muzzle; a suppressor makes it less
	device: Device?, -- nil is a bare muzzle
}

return nil
