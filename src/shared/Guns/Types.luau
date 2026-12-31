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

export type FireMode = "safe" | "semi" | "auto"

-- Whether a round is still in the chamber when the reload starts. "jam" isn't a
-- reload: it racks the stuck round out.
export type ReloadKind =
	"loaded"
	| "empty"
	| "jam"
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
}

export type Gun = {
	id: string,
	name: string,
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
	aimTime: number, -- seconds to bring the sights up
	aimZoom: number, -- field of view multiplier while aiming
	optic: boolean?, -- aimed through a sight with glass, not the gun's own irons
	sight: string?, -- the part one aims through
	magnified: boolean?, -- a magnifier stands behind it
	clip: string?, -- what is clipped on in front of it
	recoil: Recoil,
	reloadTime: { [ReloadKind]: number }, -- seconds
	sounds: string, -- key in Guns/Sounds
	locksOpen: boolean, -- the bolt stays back after the last round
	heatUp: number?, -- share of red hot per shot
	reliability: number?, -- 1 is normal, 2 jams half as often
	loud: number?, -- 1 is a bare muzzle; a suppressor makes it less
	device: Device?, -- nil is a bare muzzle
}

return nil
