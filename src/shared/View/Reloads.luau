--!strict
-- Every way to load a gun, as shares of the time it takes, so a faster reload
-- keeps its rhythm. Which gun uses which is in Guns/Drills. Hands only go to
-- places that View/GunPose finds on the gun itself.
local Types = require("../Guns/Types")

export type Key = { at: number, place: string }
export type Share = { at: number, share: number }
export type Lean = { at: number, turn: Vector3, move: Vector3? }

export type Timeline = {
	poseIn: number, -- gun tipped over to show the magazine well
	poseOut: { number }, -- from, to: gun back on target
	hand: { Key }, -- where the support hand is; it glides in between
	right: { Key }?, -- the same for the firing hand, when it leaves the grip
	drop: number?, -- the old magazine falls free here
	carry: { number }, -- magazine rides in the hand from, to; past the end when it stays in
	bolt: number?, -- the bolt goes home by itself
	presses: boolean?, -- ...because the hand presses its catch
	charge: { Share }?, -- how far the charging handle is back
	sounds: { { at: number, name: string } }, -- when each should be heard
	bumps: { { at: number, turn: Vector3 } }, -- small knocks on the gun, degrees per second
	enter: boolean?, -- false: the gun is tipped over already
	leave: boolean?, -- false: it stays tipped over
	open: { Share }?, -- how far the bolt, cylinder, barrels or feed cover are open
	cycle: { number }?, -- the bolt or pump is worked by hand from, to
	pull: Vector3?, -- which way the magazine comes out, when that isn't down
	rock: number?, -- degrees it swings around its front end first
	lean: { Lean }?, -- turns the gun a bit more, around the grip
	round: { number }?, -- a round, or a clip, is in the hand from, to
	eject: number?, -- empty cases come out
}

export type Kind = Types.ReloadKind | "check"

local NEVER = { 2, 3 }
local ROCK = 32

local function keys(...: any): { Key }
	local list, row = {}, { ... }
	for i = 1, #row, 2 do
		table.insert(list, { at = row[i], place = row[i + 1] })
	end
	return list
end

local function shares(...: number): { Share }
	local list, row = {}, { ... }
	for i = 1, #row, 2 do
		table.insert(list, { at = row[i], share = row[i + 1] })
	end
	return list
end

local function sounds(...: any): { { at: number, name: string } }
	local list, row = {}, { ... }
	for i = 1, #row, 2 do
		table.insert(list, { at = row[i], name = row[i + 1] })
	end
	return list
end

local function v(x: number, y: number, z: number): Vector3
	return Vector3.new(x, y, z)
end

local function with(line: Timeline, more: { [string]: any }): Timeline
	local copy: any = table.clone(line)
	for key, value in more do
		copy[key] = value
	end
	return copy
end

-- Rolled so the right side shows, where the handle and the port are.
local SHOW_RIGHT = v(-4, -6, 58)

-- Clearing a stuck round ----------------------------------------------------

-- Slap the magazine, rack the stuck round out.
local jamLeft: Timeline = {
	poseIn = 0.16,
	poseOut = { 0.74, 0.97 },
	hand = keys(
		0,
		"handguard",
		0.17,
		"below",
		0.23,
		"seated",
		0.27,
		"seated",
		0.46,
		"charge",
		0.7,
		"charge",
		0.92,
		"handguard"
	),
	carry = NEVER,
	charge = shares(0.48, 0, 0.59, 1, 0.63, 1, 0.65, 0),
	eject = 0.58,
	sounds = sounds(0.23, "tap", 0.5, "chamberBack", 0.62, "eject", 0.65, "boltRelease"),
	bumps = {
		{ at = 0.23, turn = v(60, 0, -20) },
		{ at = 0.59, turn = v(35, 0, 0) },
		{ at = 0.65, turn = v(-35, 10, 0) },
	},
}

-- The same with the handle on the right: the other hand slaps, this one racks.
local jamRight = with(jamLeft, {
	hand = keys(0, "handguard", 0.17, "below", 0.23, "seated", 0.27, "seated", 0.45, "handguard"),
	right = keys(0, "grip", 0.28, "grip", 0.46, "charge", 0.66, "charge", 0.84, "grip"),
	lean = {
		{ at = 0.26, turn = v(0, 0, 0) },
		{ at = 0.44, turn = SHOW_RIGHT },
		{ at = 0.66, turn = SHOW_RIGHT },
		{ at = 0.9, turn = v(0, 0, 0) },
	},
})

-- No magazine to slap: only rack it.
local jamTube = with(jamRight, {
	hand = keys(0, "handguard", 1, "handguard"),
	right = keys(0, "grip", 0.1, "grip", 0.42, "charge", 0.66, "charge", 0.84, "grip"),
	sounds = sounds(0.5, "chamberBack", 0.65, "boltRelease"),
	bumps = { { at = 0.59, turn = v(35, 0, 0) }, { at = 0.65, turn = v(-35, 10, 0) } },
})

-- A pump or a bolt is worked as after a shot, only slower.
local jamPump: Timeline = {
	poseIn = 0.2,
	poseOut = { 0.72, 0.97 },
	hand = keys(0, "handguard", 1, "handguard"),
	carry = NEVER,
	cycle = { 0.15, 0.85 },
	eject = 0.42,
	sounds = sounds(0.3, "chamberBack", 0.68, "chamberForward"),
	bumps = { { at = 0.42, turn = v(35, 0, 0) }, { at = 0.72, turn = v(-35, 0, 0) } },
	lean = {
		{ at = 0, turn = v(0, 0, 0) },
		{ at = 0.3, turn = v(0, 0, 40) },
		{ at = 0.6, turn = v(0, 0, 40) },
		{ at = 0.95, turn = v(0, 0, 0) },
	},
}

local jamBolt: Timeline = {
	poseIn = 0.16,
	poseOut = { 0.74, 0.97 },
	hand = keys(0, "handguard", 1, "handguard"),
	carry = NEVER,
	cycle = { 0.1, 0.95 },
	eject = 0.48,
	sounds = sounds(0.3, "boltUp", 0.42, "chamberBack", 0.66, "chamberForward", 0.76, "boltDown"),
	bumps = { { at = 0.42, turn = v(25, 0, 0) }, { at = 0.66, turn = v(-25, 0, 0) } },
	lean = {
		{ at = 0, turn = v(0, 0, 0) },
		{ at = 0.2, turn = v(0, 0, 45) },
		{ at = 0.75, turn = v(0, 0, 45) },
		{ at = 1, turn = v(0, 0, 0) },
	},
}

-- Looking at the magazine ---------------------------------------------------

-- Half out, a look, and back in.
local checkMagazine: Timeline = {
	poseIn = 0.2,
	poseOut = { 0.8, 1 },
	hand = keys(
		0,
		"handguard",
		0.2,
		"seated",
		0.24,
		"seated",
		0.38,
		"peek",
		0.62,
		"peek",
		0.74,
		"seated",
		0.8,
		"seated",
		1,
		"handguard"
	),
	carry = { 0.24, 0.74 },
	sounds = sounds(0.25, "magOutLoaded", 0.74, "magIn"),
	bumps = { { at = 0.74, turn = v(30, 0, -12) } },
	lean = {
		{ at = 0.2, turn = v(0, 0, 0) },
		{ at = 0.4, turn = v(6, 4, -14) },
		{ at = 0.62, turn = v(6, 4, -14) },
		{ at = 0.85, turn = v(0, 0, 0) },
	},
}

-- What can't come out halfway is only felt and looked at.
local checkSeated: Timeline = {
	poseIn = 0.25,
	poseOut = { 0.75, 1 },
	hand = keys(0, "handguard", 0.28, "seated", 0.72, "seated", 1, "handguard"),
	carry = NEVER,
	sounds = {},
	bumps = {},
	lean = {
		{ at = 0.15, turn = v(0, 0, 0) },
		{ at = 0.4, turn = v(4, 4, -20) },
		{ at = 0.65, turn = v(4, 4, -20) },
		{ at = 0.9, turn = v(0, 0, 0) },
	},
}

-- Opened a little, to see the rounds.
local checkOpen: Timeline = {
	poseIn = 0.25,
	poseOut = { 0.75, 1 },
	hand = keys(0, "handguard", 1, "handguard"),
	carry = NEVER,
	open = shares(0.2, 0, 0.42, 0.7, 0.62, 0.7, 0.8, 0),
	sounds = sounds(0.25, "open", 0.8, "close"),
	bumps = { { at = 0.8, turn = v(-20, 0, 8) } },
}

-- Box magazines -------------------------------------------------------------

-- A half-full one goes back into the pouch. The bolt never moves.
local swap: Timeline = {
	poseIn = 0.15,
	poseOut = { 0.72, 0.97 },
	hand = keys(
		0,
		"handguard",
		0.19,
		"seated",
		0.22,
		"seated",
		0.29,
		"below",
		0.42,
		"pouch",
		0.45,
		"pouch",
		0.59,
		"below",
		0.645,
		"seated",
		0.7,
		"seated",
		0.9,
		"handguard"
	),
	carry = { 0.22, 0.645 },
	sounds = sounds(0.22, "magOutLoaded", 0.645, "magIn"),
	bumps = { { at = 0.22, turn = v(-25, 0, 10) }, { at = 0.645, turn = v(55, 0, -25) } },
	lean = {
		{ at = 0.15, turn = v(0, 0, 0) },
		{ at = 0.3, turn = v(5, 3, -8) },
		{ at = 0.45, turn = v(1, 0, 4) },
		{ at = 0.62, turn = v(6, 2, -6) },
		{ at = 0.8, turn = v(0, 0, 0) },
	},
}

-- The same with a magazine that hooks in at the front.
local rockSwap = with(swap, {
	hand = keys(
		0,
		"handguard",
		0.18,
		"seated",
		0.21,
		"seated",
		0.27,
		"rocked",
		0.32,
		"below",
		0.43,
		"pouch",
		0.46,
		"pouch",
		0.59,
		"below",
		0.635,
		"rocked",
		0.69,
		"seated",
		0.73,
		"seated",
		0.91,
		"handguard"
	),
	carry = { 0.21, 0.69 },
	rock = ROCK,
	sounds = sounds(0.21, "magOutLoaded", 0.69, "magIn"),
	bumps = {
		{ at = 0.22, turn = v(-30, 0, 10) },
		{ at = 0.635, turn = v(20, 0, -8) },
		{ at = 0.69, turn = v(45, 0, -20) },
	},
})

-- The empty one falls out while the hand is on its way to the next one.
local catchEmpty: Timeline = {
	poseIn = 0.12,
	poseOut = { 0.72, 0.95 },
	hand = keys(
		0,
		"handguard",
		0.06,
		"handguard",
		0.25,
		"pouch",
		0.29,
		"pouch",
		0.42,
		"below",
		0.47,
		"seated",
		0.51,
		"seated",
		0.61,
		"boltCatch",
		0.67,
		"boltCatch",
		0.88,
		"handguard"
	),
	drop = 0.12,
	carry = { 0.27, 0.47 },
	bolt = 0.635,
	presses = true,
	sounds = sounds(0.12, "magOut", 0.47, "magIn", 0.635, "boltRelease"),
	bumps = {
		{ at = 0.12, turn = v(15, 0, 0) },
		{ at = 0.47, turn = v(55, 0, -25) },
		{ at = 0.635, turn = v(-30, 20, 30) },
	},
	lean = {
		{ at = 0.04, turn = v(0, 0, 0) },
		{ at = 0.12, turn = v(0, 0, -12) }, -- a flick, so it falls clear
		{ at = 0.24, turn = v(3, 0, 6) },
		{ at = 0.44, turn = v(6, 2, -6) },
		{ at = 0.62, turn = v(-2, 0, -4) },
		{ at = 0.8, turn = v(0, 0, 0) },
	},
}

local rockCatchEmpty = with(catchEmpty, {
	poseOut = { 0.8, 0.98 },
	hand = keys(
		0,
		"handguard",
		0.13,
		"seated",
		0.15,
		"seated",
		0.2,
		"rocked",
		0.24,
		"below",
		0.33,
		"pouch",
		0.36,
		"pouch",
		0.48,
		"below",
		0.52,
		"rocked",
		0.58,
		"seated",
		0.61,
		"seated",
		0.7,
		"boltCatch",
		0.76,
		"boltCatch",
		0.93,
		"handguard"
	),
	carry = { 0.15, 0.58 },
	rock = ROCK,
	bolt = 0.73,
	sounds = sounds(0.15, "magOut", 0.58, "magIn", 0.73, "boltRelease"),
	bumps = {
		{ at = 0.16, turn = v(-30, 0, 10) },
		{ at = 0.58, turn = v(45, 0, -20) },
		{ at = 0.73, turn = v(-30, 20, 30) },
	},
	lean = swap.lean,
})
rockCatchEmpty.drop = nil

-- The magazine comes out by hand, and the right hand racks the bolt.
local rockEmpty: Timeline = {
	poseIn = 0.12,
	poseOut = { 0.84, 0.99 },
	hand = keys(
		0,
		"handguard",
		0.13,
		"seated",
		0.15,
		"seated",
		0.19,
		"rocked",
		0.23,
		"below",
		0.32,
		"pouch",
		0.35,
		"pouch",
		0.46,
		"below",
		0.5,
		"rocked",
		0.55,
		"seated",
		0.58,
		"seated",
		0.7,
		"handguard"
	),
	right = keys(0, "grip", 0.6, "grip", 0.735, "charge", 0.835, "charge", 0.95, "grip"),
	carry = { 0.15, 0.55 },
	rock = ROCK,
	charge = shares(0.745, 0, 0.805, 1, 0.825, 1, 0.84, 0),
	sounds = sounds(0.15, "magOut", 0.55, "magIn", 0.75, "chamberBack", 0.84, "chamberForward"),
	bumps = {
		{ at = 0.16, turn = v(-30, 0, 10) },
		{ at = 0.5, turn = v(20, 0, -8) },
		{ at = 0.55, turn = v(45, 0, -20) },
		{ at = 0.8, turn = v(30, -10, 0) },
		{ at = 0.84, turn = v(-40, 15, 20) },
	},
	lean = {
		{ at = 0.12, turn = v(0, 0, 0) },
		{ at = 0.23, turn = v(5, 3, -8) },
		{ at = 0.34, turn = v(1, 0, 4) },
		{ at = 0.5, turn = v(6, 2, -6) },
		{ at = 0.57, turn = v(4, 0, 0) },
		{ at = 0.72, turn = SHOW_RIGHT },
		{ at = 0.84, turn = SHOW_RIGHT },
		{ at = 0.97, turn = v(0, 0, 0) },
	},
}

-- Straight in instead of hooked in.
local STRAIGHT = keys(
	0,
	"handguard",
	0.137,
	"seated",
	0.158,
	"seated",
	0.209,
	"below",
	0.302,
	"pouch",
	0.324,
	"pouch",
	0.425,
	"below",
	0.464,
	"seated",
	0.504,
	"seated"
)

local function straight(...: any): { Key }
	local list = table.clone(STRAIGHT)
	for _, key in keys(...) do
		table.insert(list, key)
	end
	return list
end

local rightHandleEmpty = with(rockEmpty, {
	hand = straight(0.66, "handguard"),
	carry = { 0.158, 0.464 },
	sounds = sounds(0.158, "magOut", 0.464, "magIn", 0.75, "chamberBack", 0.84, "chamberForward"),
	bumps = {
		{ at = 0.158, turn = v(-25, 0, 10) },
		{ at = 0.464, turn = v(55, 0, -25) },
		{ at = 0.8, turn = v(30, -10, 0) },
		{ at = 0.84, turn = v(-40, 15, 20) },
	},
})
rightHandleEmpty.rock = nil

local leftHandleEmpty: Timeline = {
	poseIn = 0.12,
	poseOut = { 0.76, 0.97 },
	hand = straight(0.62, "charge", 0.65, "charge", 0.735, "charge", 0.75, "charge", 0.93, "handguard"),
	carry = { 0.158, 0.464 },
	charge = shares(0.65, 0, 0.71, 1, 0.735, 1, 0.75, 0),
	sounds = sounds(0.158, "magOut", 0.464, "magIn", 0.655, "chamberBack", 0.75, "chamberForward"),
	bumps = {
		{ at = 0.158, turn = v(-25, 0, 10) },
		{ at = 0.464, turn = v(55, 0, -25) },
		{ at = 0.71, turn = v(25, 0, 0) },
		{ at = 0.75, turn = v(-30, 20, 30) },
	},
	lean = swap.lean,
}

-- Bolt back and locked first, a slap to let it go.
local slapEmpty: Timeline = {
	poseIn = 0.1,
	poseOut = { 0.84, 0.99 },
	hand = keys(
		0,
		"handguard",
		0.09,
		"charge",
		0.11,
		"charge",
		0.18,
		"charge",
		0.21,
		"charge",
		0.31,
		"seated",
		0.33,
		"seated",
		0.38,
		"below",
		0.46,
		"pouch",
		0.48,
		"pouch",
		0.59,
		"below",
		0.64,
		"seated",
		0.67,
		"seated",
		0.78,
		"over",
		0.81,
		"over",
		0.84,
		"slap",
		0.86,
		"slap",
		0.97,
		"handguard"
	),
	carry = { 0.33, 0.64 },
	charge = shares(0.11, 0, 0.18, 1, 0.84, 1, 0.852, 0),
	sounds = sounds(0.12, "chamberBack", 0.33, "magOut", 0.64, "magIn", 0.84, "slap"),
	bumps = {
		{ at = 0.18, turn = v(25, 0, 0) },
		{ at = 0.33, turn = v(-25, 0, 10) },
		{ at = 0.64, turn = v(50, 0, -20) },
		{ at = 0.84, turn = v(-60, 10, 45) },
	},
	lean = {
		{ at = 0.22, turn = v(0, 0, 0) },
		{ at = 0.38, turn = v(5, 3, -8) },
		{ at = 0.62, turn = v(6, 2, -6) },
		{ at = 0.76, turn = v(-2, 0, 14) },
		{ at = 0.84, turn = v(-2, 0, 14) },
		{ at = 0.97, turn = v(0, 0, 0) },
	},
}

local TOP = v(0, 0.42, 0.1)

-- A box with a belt: cocked first, then the cover goes up, the box is swapped,
-- the belt laid in and the cover shut.
local beltEmpty: Timeline = {
	poseIn = 0.08,
	poseOut = { 0.9, 0.99 },
	right = keys(0, "grip", 0.03, "grip", 0.09, "charge", 0.17, "charge", 0.23, "grip"),
	charge = shares(0.095, 0, 0.13, 1, 0.135, 1, 0.165, 0),
	open = shares(0.28, 0, 0.34, 1, 0.8, 1, 0.845, 0),
	hand = keys(
		0,
		"handguard",
		0.19,
		"handguard",
		0.26,
		"cover",
		0.35,
		"cover",
		0.42,
		"seated",
		0.44,
		"seated",
		0.48,
		"below",
		0.54,
		"pouch",
		0.56,
		"pouch",
		0.63,
		"below",
		0.67,
		"seated",
		0.69,
		"seated",
		0.73,
		"tray",
		0.77,
		"tray",
		0.8,
		"cover",
		0.87,
		"cover",
		0.97,
		"handguard"
	),
	carry = { 0.44, 0.67 },
	sounds = sounds(
		0.1,
		"chamberBack",
		0.16,
		"chamberForward",
		0.29,
		"open",
		0.44,
		"magOut",
		0.67,
		"magIn",
		0.75,
		"belt",
		0.845,
		"close"
	),
	bumps = {
		{ at = 0.13, turn = v(20, 0, 0) },
		{ at = 0.16, turn = v(-15, 0, 5) },
		{ at = 0.34, turn = v(12, 0, 0) },
		{ at = 0.44, turn = v(-15, 0, 6) },
		{ at = 0.67, turn = v(30, 0, -12) },
		{ at = 0.845, turn = v(-45, 0, 8) },
	},
	lean = {
		{ at = 0, turn = v(0, 0, 0) },
		{ at = 0.08, turn = v(-4, -4, 45) },
		{ at = 0.17, turn = v(-4, -4, 45) },
		{ at = 0.28, turn = v(-14, 0, 22) },
		{ at = 0.4, turn = v(0, 0, 6) },
		{ at = 0.66, turn = v(0, 0, 6) },
		{ at = 0.74, turn = v(-14, 0, 22) },
		{ at = 0.85, turn = v(-14, 0, 22) },
		{ at = 0.97, turn = v(0, 0, 0) },
	},
}

-- With rounds left it's cocked already.
local beltLoaded = with(beltEmpty, {
	hand = keys(
		0,
		"handguard",
		0.03,
		"handguard",
		0.11,
		"cover",
		0.21,
		"cover",
		0.31,
		"seated",
		0.33,
		"seated",
		0.38,
		"below",
		0.46,
		"pouch",
		0.48,
		"pouch",
		0.57,
		"below",
		0.62,
		"seated",
		0.65,
		"seated",
		0.7,
		"tray",
		0.75,
		"tray",
		0.79,
		"cover",
		0.87,
		"cover",
		0.97,
		"handguard"
	),
	open = shares(0.13, 0, 0.2, 1, 0.79, 1, 0.84, 0),
	carry = { 0.33, 0.62 },
	sounds = sounds(0.14, "open", 0.33, "magOutLoaded", 0.62, "magIn", 0.72, "belt", 0.84, "close"),
	bumps = {
		{ at = 0.2, turn = v(12, 0, 0) },
		{ at = 0.33, turn = v(-15, 0, 6) },
		{ at = 0.62, turn = v(30, 0, -12) },
		{ at = 0.84, turn = v(-45, 0, 8) },
	},
	lean = {
		{ at = 0, turn = v(0, 0, 0) },
		{ at = 0.12, turn = v(-14, 0, 22) },
		{ at = 0.2, turn = v(-14, 0, 22) },
		{ at = 0.32, turn = v(0, 0, 6) },
		{ at = 0.61, turn = v(0, 0, 6) },
		{ at = 0.71, turn = v(-14, 0, 22) },
		{ at = 0.85, turn = v(-14, 0, 22) },
		{ at = 0.97, turn = v(0, 0, 0) },
	},
})
beltLoaded.right, beltLoaded.charge = nil, nil

-- Pistols -------------------------------------------------------------------

local pistolEmpty: Timeline = {
	poseIn = 0.12,
	poseOut = { 0.76, 0.96 },
	hand = keys(
		0,
		"handguard",
		0.06,
		"handguard",
		0.27,
		"pouch",
		0.32,
		"pouch",
		0.52,
		"below",
		0.6,
		"seated",
		0.66,
		"seated",
		0.86,
		"handguard"
	),
	carry = { 0.29, 0.6 },
	drop = 0.12,
	bolt = 0.75,
	sounds = sounds(0.12, "magOut", 0.6, "magIn", 0.75, "boltRelease"),
	bumps = {
		{ at = 0.12, turn = v(15, 0, 0) },
		{ at = 0.6, turn = v(40, 0, -15) },
		{ at = 0.75, turn = v(-30, 0, 10) },
	},
	lean = {
		{ at = 0.03, turn = v(0, 0, 0) },
		{ at = 0.12, turn = v(4, 0, -12) },
		{ at = 0.3, turn = v(2, 0, 4) },
		{ at = 0.55, turn = v(8, 4, -10) },
		{ at = 0.8, turn = v(0, 0, 0) },
	},
}

-- The other hand comes over the top and pulls the slide.
local pistolRackEmpty = with(pistolEmpty, {
	poseOut = { 0.86, 0.99 },
	hand = keys(
		0,
		"handguard",
		0.05,
		"handguard",
		0.23,
		"pouch",
		0.27,
		"pouch",
		0.43,
		"below",
		0.5,
		"seated",
		0.54,
		"seated",
		0.69,
		"charge",
		0.73,
		"charge",
		0.8,
		"charge",
		0.81,
		"charge",
		0.96,
		"handguard"
	),
	carry = { 0.25, 0.5 },
	bolt = 0.79,
	charge = shares(0, 0, 0.73, 0, 0.731, 0.9, 0.78, 1, 0.79, 1, 0.805, 0),
	sounds = sounds(0.12, "magOut", 0.5, "magIn", 0.74, "chamberBack", 0.8, "chamberForward"),
	bumps = {
		{ at = 0.12, turn = v(15, 0, 0) },
		{ at = 0.5, turn = v(40, 0, -15) },
		{ at = 0.8, turn = v(-40, 0, 12) },
	},
	lean = {
		{ at = 0.03, turn = v(0, 0, 0) },
		{ at = 0.12, turn = v(4, 0, -12) },
		{ at = 0.26, turn = v(2, 0, 4) },
		{ at = 0.46, turn = v(8, 4, -10) },
		{ at = 0.68, turn = v(-6, 8, 4) },
		{ at = 0.8, turn = v(-6, 8, 4) },
		{ at = 0.96, turn = v(0, 0, 0) },
	},
})

-- The old one is pulled out by hand, also when it's empty.
local pistolPullEmpty = with(pistolEmpty, {
	hand = keys(
		0,
		"handguard",
		0.12,
		"seated",
		0.15,
		"seated",
		0.21,
		"below",
		0.34,
		"pouch",
		0.37,
		"pouch",
		0.54,
		"below",
		0.61,
		"seated",
		0.66,
		"seated",
		0.86,
		"handguard"
	),
	carry = { 0.15, 0.61 },
	sounds = sounds(0.15, "magOut", 0.61, "magIn", 0.75, "boltRelease"),
	bumps = {
		{ at = 0.16, turn = v(-15, 0, 5) },
		{ at = 0.61, turn = v(40, 0, -15) },
		{ at = 0.75, turn = v(-30, 0, 10) },
	},
	lean = swap.lean,
})
pistolPullEmpty.drop = nil

-- Round by round ------------------------------------------------------------

-- Turned up so the hand sees where the shell goes. Every step starts and ends
-- like this, or the gun would jump between them.
local TUBE = v(8, 4, -28)
local STILL = v(0, 0, 0)

local tubeOpen: Timeline = {
	poseIn = 0.6,
	poseOut = { 0.9, 1 },
	leave = false,
	hand = keys(0, "handguard", 0.1, "handguard", 1, "pouch"),
	carry = NEVER,
	round = { 0.9, 2 },
	sounds = {},
	bumps = {},
	lean = { { at = 0, turn = STILL }, { at = 0.8, turn = TUBE } },
}

local tubeRound: Timeline = {
	poseIn = 0.1,
	poseOut = { 0.9, 1 },
	enter = false,
	leave = false,
	hand = keys(0, "pouch", 0.4, "port", 0.44, "port", 0.58, "pushed", 0.62, "pushed", 1, "pouch"),
	carry = NEVER,
	round = { 0, 0.56 },
	sounds = sounds(0.55, "round"),
	bumps = { { at = 0.52, turn = v(14, 0, -6) } },
	lean = { { at = 0, turn = TUBE } },
}

local tubeClose: Timeline = {
	poseIn = 0.1,
	poseOut = { 0.35, 0.95 },
	enter = false,
	hand = keys(0, "pouch", 0.8, "handguard"),
	carry = NEVER,
	sounds = {},
	bumps = {},
	lean = { { at = 0.1, turn = TUBE }, { at = 0.8, turn = STILL } },
}

-- One in the chamber first: over the port on the right, then the action shuts.
local CHAMBER = v(4, -4, 40)

local tubeFirst: Timeline = {
	poseIn = 0.1,
	poseOut = { 0.9, 1 },
	enter = false,
	leave = false,
	hand = keys(0, "pouch", 0.3, "chamber", 0.42, "chamber", 0.52, "release", 0.62, "release", 1, "pouch"),
	carry = NEVER,
	round = { 0, 0.38 },
	bolt = 0.56,
	sounds = sounds(0.38, "round", 0.56, "boltRelease"),
	bumps = { { at = 0.38, turn = v(12, 0, 6) }, { at = 0.56, turn = v(-35, 10, 0) } },
	lean = {
		{ at = 0, turn = TUBE },
		{ at = 0.26, turn = CHAMBER },
		{ at = 0.6, turn = CHAMBER },
		{ at = 0.9, turn = TUBE },
	},
}

local pumpFirst = with(tubeFirst, {
	hand = keys(
		0,
		"pouch",
		0.3,
		"chamber",
		0.42,
		"chamber",
		0.56,
		"handguard",
		0.6,
		"handguard",
		0.72,
		"handguard",
		1,
		"pouch"
	),
	charge = shares(0, 1, 0.6, 1, 0.7, 0),
	sounds = sounds(0.38, "round", 0.69, "chamberForward"),
	bumps = { { at = 0.38, turn = v(12, 0, 6) }, { at = 0.7, turn = v(-35, 0, 0) } },
})
pumpFirst.bolt = nil

local pumpOpenEmpty = with(tubeOpen, {
	hand = keys(0, "handguard", 0.36, "handguard", 1, "pouch"),
	charge = shares(0.1, 0, 0.32, 1),
	sounds = sounds(0.12, "chamberBack"),
	bumps = { { at = 0.3, turn = v(30, 0, 0) } },
})

-- What a clip-loaded, cylinder or break-open gun shares.
local dropIn = with(tubeRound, { open = shares(0, 1) })
local clipIn: Timeline = with(dropIn, {
	hand = keys(0, "pouch", 0.36, "port", 0.44, "port", 0.62, "pushed", 0.7, "pushed", 1, "pouch"),
	round = { 0, 0.6 },
	sounds = sounds(0.6, "clip"),
	bumps = { { at = 0.6, turn = v(30, 0, -10) } },
})

local function leaning(line: Timeline, turn: Vector3): Timeline
	return with(line, { lean = { { at = 0, turn = turn } } })
end

-- The right hand opens the bolt, the left one feeds.
local BOLT_OPEN = v(0, 0, 38)
local clipOpen: Timeline = {
	poseIn = 0.5,
	poseOut = { 0.9, 1 },
	leave = false,
	open = shares(0.32, 0, 0.62, 1),
	hand = keys(0, "handguard", 0.4, "handguard", 1, "pouch"),
	right = keys(0, "grip", 0.3, "charge", 0.66, "charge", 1, "grip"),
	carry = NEVER,
	sounds = sounds(0.36, "boltUp", 0.5, "chamberBack"),
	bumps = { { at = 0.62, turn = v(20, 0, 10) } },
	lean = { { at = 0, turn = STILL }, { at = 0.5, turn = BOLT_OPEN } },
	round = { 0.9, 2 },
}
local clipClose: Timeline = {
	poseIn = 0.1,
	poseOut = { 0.55, 0.97 },
	enter = false,
	open = shares(0.3, 1, 0.6, 0),
	hand = keys(0, "pouch", 0.5, "handguard"),
	right = keys(0, "grip", 0.28, "charge", 0.62, "charge", 0.92, "grip"),
	carry = NEVER,
	sounds = sounds(0.48, "chamberForward", 0.6, "boltDown"),
	bumps = { { at = 0.6, turn = v(-25, 0, 10) } },
	lean = { { at = 0.4, turn = BOLT_OPEN }, { at = 0.9, turn = STILL } },
}

-- Muzzle up and a palm on the rod, so the cases fall; then down for the rounds.
local EMPTYING, FILLING = v(38, 0, 8), v(-26, 6, 0)
local cylinderOpen: Timeline = {
	poseIn = 0.3,
	poseOut = { 0.9, 1 },
	leave = false,
	open = shares(0.12, 0, 0.3, 1),
	hand = keys(0, "handguard", 0.3, "rod", 0.4, "rod", 0.47, "struck", 0.52, "struck", 1, "pouch"),
	carry = NEVER,
	eject = 0.46,
	round = { 0.92, 2 },
	sounds = sounds(0.16, "open", 0.46, "eject"),
	bumps = { { at = 0.3, turn = v(20, 0, 10) }, { at = 0.46, turn = v(-25, 0, 0) } },
	lean = {
		{ at = 0, turn = STILL },
		{ at = 0.34, turn = EMPTYING },
		{ at = 0.52, turn = EMPTYING },
		{ at = 0.95, turn = FILLING },
	},
}
local cylinderClose: Timeline = {
	poseIn = 0.1,
	poseOut = { 0.35, 0.95 },
	enter = false,
	open = shares(0.42, 1, 0.65, 0),
	hand = keys(0, "pouch", 0.4, "struck", 0.45, "struck", 0.64, "wheel", 0.7, "wheel", 0.95, "handguard"),
	carry = NEVER,
	sounds = sounds(0.65, "close"),
	bumps = { { at = 0.65, turn = v(-25, 0, 10) } },
	lean = { { at = 0.2, turn = FILLING }, { at = 0.7, turn = STILL } },
}

local BROKEN = v(6, -6, 12)
local breakOpen: Timeline = {
	poseIn = 0.5,
	poseOut = { 0.9, 1 },
	leave = false,
	open = shares(0.15, 0, 0.45, 1),
	hand = keys(0, "handguard", 0.5, "handguard", 1, "pouch"),
	carry = NEVER,
	eject = 0.44,
	round = { 0.92, 2 },
	sounds = sounds(0.17, "open", 0.46, "eject"),
	bumps = { { at = 0.45, turn = v(20, 0, 10) } },
	lean = { { at = 0, turn = STILL }, { at = 0.5, turn = BROKEN } },
}
local breakClose: Timeline = {
	poseIn = 0.1,
	poseOut = { 0.45, 0.95 },
	enter = false,
	open = shares(0.45, 1, 0.7, 0),
	hand = keys(0, "pouch", 0.42, "handguard", 1, "handguard"),
	carry = NEVER,
	sounds = sounds(0.7, "close"),
	bumps = { { at = 0.7, turn = v(-40, 0, 10) } },
	lean = { { at = 0.4, turn = BROKEN }, { at = 0.9, turn = STILL } },
}

-- A bolt gun's magazine, and the bolt worked by hand after an empty one.
local boltEmpty: Timeline = {
	poseIn = 0.13,
	poseOut = { 0.56, 0.72 },
	cycle = { 0.62, 0.98 },
	hand = straight(0.62, "handguard"),
	carry = { 0.158, 0.464 },
	sounds = sounds(
		0.158,
		"magOut",
		0.464,
		"magIn",
		0.71,
		"boltUp",
		0.76,
		"chamberBack",
		0.865,
		"chamberForward",
		0.905,
		"boltDown"
	),
	bumps = {
		{ at = 0.158, turn = v(-25, 0, 10) },
		{ at = 0.464, turn = v(55, 0, -25) },
		{ at = 0.785, turn = v(25, 0, 0) },
		{ at = 0.905, turn = v(-20, 0, 0) },
	},
	lean = swap.lean,
}

-- A dud in a cylinder or a barrel is taken out the way it went in.
local turnedOut = with(checkOpen, {
	hand = keys(0, "handguard", 0.2, "wheel", 0.8, "wheel", 1, "handguard"),
})

local reloads: { [string]: { [Kind]: Timeline } } = {
	catch = { loaded = swap, empty = catchEmpty, jam = jamLeft, check = checkMagazine },
	rockCatch = {
		loaded = rockSwap,
		empty = rockCatchEmpty,
		jam = jamLeft,
		check = with(checkMagazine, { rock = ROCK }),
	},
	rock = {
		loaded = rockSwap,
		empty = rockEmpty,
		jam = jamRight,
		check = with(checkMagazine, { rock = ROCK }),
	},
	-- It stayed open, handle and all: a short tug lets it go.
	rockOpen = {
		loaded = rockSwap,
		empty = with(rockEmpty, {
			bolt = 0.8,
			charge = shares(0, 1, 0.825, 1, 0.84, 0),
			sounds = sounds(0.15, "magOut", 0.55, "magIn", 0.835, "boltRelease"),
		}),
		jam = jamRight,
		check = with(checkMagazine, { rock = ROCK }),
	},
	rightHandle = { loaded = swap, empty = rightHandleEmpty, jam = jamRight, check = checkMagazine },
	leftHandle = {
		loaded = swap,
		empty = with(leftHandleEmpty, { bolt = 0.735 }),
		jam = jamLeft,
		check = checkMagazine,
	},
	leftHandleOpen = {
		loaded = swap,
		empty = with(leftHandleEmpty, {
			bolt = 0.735,
			charge = shares(0, 1, 0.735, 1, 0.75, 0),
			sounds = sounds(0.158, "magOut", 0.464, "magIn", 0.75, "boltRelease"),
		}),
		jam = jamLeft,
		check = checkMagazine,
	},
	slap = { loaded = swap, empty = slapEmpty, jam = jamLeft, check = checkMagazine },
	-- The magazine lies on top and shows its rounds.
	topMagazine = {
		loaded = with(swap, { pull = TOP }),
		empty = with(leftHandleEmpty, { pull = TOP }),
		jam = jamLeft,
		check = with(checkSeated, { hand = keys(0, "handguard", 1, "handguard") }),
	},
	boltMagazine = { loaded = swap, empty = boltEmpty, jam = jamBolt, check = checkMagazine },
	beltBox = { loaded = beltLoaded, empty = beltEmpty, jam = jamTube, check = checkSeated },
	pistolMagazine = { loaded = swap, empty = pistolEmpty, jam = jamLeft, check = checkMagazine },
	pistolRack = { loaded = swap, empty = pistolRackEmpty, jam = jamLeft, check = checkMagazine },
	pistolPull = { loaded = swap, empty = pistolPullEmpty, jam = jamLeft, check = checkMagazine },
	tube = {
		open = tubeOpen,
		openEmpty = tubeOpen,
		first = tubeFirst,
		round = tubeRound,
		clip = tubeRound,
		close = tubeClose,
		jam = jamTube,
		check = checkSeated,
	},
	pumpTube = {
		open = tubeOpen,
		openEmpty = pumpOpenEmpty,
		first = pumpFirst,
		round = tubeRound,
		clip = tubeRound,
		close = tubeClose,
		jam = jamPump,
		check = checkSeated,
	},
	clip = {
		open = clipOpen,
		round = leaning(dropIn, BOLT_OPEN),
		clip = leaning(clipIn, BOLT_OPEN),
		close = clipClose,
		jam = jamBolt,
		check = with(checkOpen, {
			open = shares(0.22, 0, 0.38, 1, 0.68, 1, 0.84, 0),
			right = keys(
				0,
				"grip",
				0.2,
				"charge",
				0.4,
				"charge",
				0.5,
				"grip",
				0.56,
				"grip",
				0.66,
				"charge",
				0.85,
				"charge",
				1,
				"grip"
			),
			sounds = sounds(0.25, "boltUp", 0.37, "chamberBack", 0.76, "chamberForward", 0.83, "boltDown"),
			lean = {
				{ at = 0, turn = STILL },
				{ at = 0.3, turn = BOLT_OPEN },
				{ at = 0.75, turn = BOLT_OPEN },
				{ at = 1, turn = STILL },
			},
		}),
	},
	cylinder = {
		open = cylinderOpen,
		round = leaning(dropIn, FILLING),
		clip = leaning(clipIn, FILLING),
		close = cylinderClose,
		jam = turnedOut,
		-- The hand opens it and gets out of the way.
		check = with(checkOpen, {
			hand = keys(
				0,
				"handguard",
				0.17,
				"wheel",
				0.3,
				"wheel",
				0.42,
				"handguard",
				0.6,
				"handguard",
				0.7,
				"wheel",
				0.82,
				"wheel",
				1,
				"handguard"
			),
		}),
	},
	breakOpen = {
		open = breakOpen,
		round = leaning(dropIn, BROKEN),
		clip = leaning(with(clipIn, { sounds = sounds(0.6, "round") }), BROKEN), -- both by hand
		close = breakClose,
		jam = checkOpen,
		check = checkOpen,
	},
}

return reloads
