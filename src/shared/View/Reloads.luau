--!strict
-- Every way to load a gun, as shares of the time it takes, so a faster reload
-- keeps its rhythm. Which gun uses which is in Guns/Drills. Hands only go to
-- places that View/GunPose finds on the gun itself. Weight comes from stops: a
-- magazine catches on the edge of the well (`mouth`) on its way out and in, and
-- the gun gives way to every push and pull (`weighed`).
local OnTime = require("./OnTime")
local Types = require("../Guns/Types")

export type Key = { at: number, place: string }
export type Share = { at: number, share: number }
export type Lean = { at: number, turn: Vector3, move: Vector3? }

export type Timeline = {
	poseIn: number, -- gun tipped over to show the magazine well
	poseOut: { number }, -- from, to: gun back on target
	tip: number?, -- how much of that pose; all of it without one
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
	lift: { Share }?, -- how far a bolt handle is turned up
	tossed: { number }?, -- the old magazine is still in the hand from, to; then it's thrown away
	stowed: { number }?, -- while it rides along it's in the pouch from, to, and the hand is free
	push: { Lean }?, -- what the hand's own pushing and pulling does to the gun, on top of `lean`
}

export type Kind = Types.ReloadKind | "check" | "held" | "look" | "chamber"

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

local STILL = v(0, 0, 0)

-- Rolled so the right side shows, where the handle and the port are.
local SHOW_RIGHT = v(-4, -6, 58)

-- Clearing a jam ------------------------------------------------------------

-- A dud: the hand takes hold, breaks the bolt loose and throws the round out.
local dudLeft: Timeline = {
	poseIn = 0.18,
	poseOut = { 0.7, 0.97 },
	hand = keys(0, "handguard", 0.36, "charge", 0.68, "charge", 0.94, "handguard"),
	carry = NEVER,
	charge = shares(0.39, 0, 0.45, 0.2, 0.475, 0.2, 0.56, 1, 0.61, 1, 0.635, 0),
	eject = 0.55,
	sounds = sounds(0.42, "chamberBack", 0.6, "eject", 0.635, "boltRelease"),
	bumps = {
		{ at = 0.45, turn = v(14, 0, 4) },
		{ at = 0.56, turn = v(38, -6, 0) },
		{ at = 0.635, turn = v(-38, 10, 0) },
	},
	lean = {
		{ at = 0.2, turn = v(0, 0, 0) },
		{ at = 0.4, turn = v(1, 2, 8) },
		{ at = 0.56, turn = v(4, -2, 10) },
		{ at = 0.66, turn = v(-1, 0, 5) },
		{ at = 0.9, turn = v(0, 0, 0) },
	},
}

-- With the handle on the right the firing hand does it, and the gun is rolled so
-- it can be seen.
local function rolled(from: number, till: number): { Lean }
	return {
		{ at = 0.04, turn = v(0, 0, 0) },
		{ at = from, turn = SHOW_RIGHT },
		{ at = till, turn = SHOW_RIGHT },
		{ at = 0.95, turn = v(0, 0, 0) },
	}
end

local dudRight = with(dudLeft, {
	hand = keys(0, "handguard", 1, "handguard"),
	right = keys(0, "grip", 0.06, "grip", 0.36, "charge", 0.66, "charge", 0.9, "grip"),
	lean = rolled(0.34, 0.66),
})

-- An empty case stands in the port: a look, a hard pull, and the gun is thrown
-- over so it drops out.
local SHAKE = v(-2, -4, -26)
local caseLeft: Timeline = {
	poseIn = 0.16,
	poseOut = { 0.74, 0.97 },
	hand = keys(0, "handguard", 0.2, "handguard", 0.42, "charge", 0.72, "charge", 0.95, "handguard"),
	carry = NEVER,
	charge = shares(0.45, 0, 0.52, 1, 0.68, 1, 0.7, 0),
	eject = 0.6,
	sounds = sounds(0.46, "chamberBack", 0.64, "eject", 0.7, "boltRelease"),
	bumps = {
		{ at = 0.52, turn = v(50, -10, 0) },
		{ at = 0.6, turn = v(0, 0, -70) },
		{ at = 0.65, turn = v(0, 0, 50) },
		{ at = 0.7, turn = v(-38, 10, 0) },
	},
	lean = {
		{ at = 0, turn = v(0, 0, 0) },
		{ at = 0.18, turn = v(6, -20, 30), move = v(-0.12, 0, 0.12) },
		{ at = 0.32, turn = v(6, -22, 34), move = v(-0.12, 0, 0.12) },
		{ at = 0.52, turn = v(4, -4, 20) },
		{ at = 0.6, turn = SHAKE },
		{ at = 0.66, turn = SHAKE },
		{ at = 0.9, turn = v(0, 0, 0) },
	},
}
local caseRight = with(caseLeft, {
	hand = keys(0, "handguard", 1, "handguard"),
	right = keys(0, "grip", 0.16, "grip", 0.42, "charge", 0.72, "charge", 0.93, "grip"),
	lean = {
		{ at = 0, turn = v(0, 0, 0) },
		{ at = 0.22, turn = SHOW_RIGHT },
		{ at = 0.52, turn = SHOW_RIGHT },
		{ at = 0.6, turn = v(-2, -4, 14) },
		{ at = 0.68, turn = v(-3, -6, 34) },
		{ at = 0.93, turn = v(0, 0, 0) },
	},
})

-- The bolt won't come: two pulls that only move the gun, and one with all there is.
local stuckLeft: Timeline = {
	poseIn = 0.12,
	poseOut = { 0.8, 0.98 },
	hand = keys(0, "handguard", 0.22, "charge", 0.78, "charge", 0.96, "handguard"),
	carry = NEVER,
	charge = shares(
		0.25,
		0,
		0.29,
		0.12,
		0.33,
		0.12,
		0.37,
		0.03,
		0.43,
		0.03,
		0.47,
		0.2,
		0.51,
		0.2,
		0.55,
		0.1,
		0.61,
		0.1,
		0.65,
		0.3,
		0.67,
		0.3,
		0.7,
		1,
		0.74,
		1,
		0.755,
		0
	),
	eject = 0.7,
	sounds = sounds(0.29, "stuckPull", 0.47, "stuckPull", 0.66, "chamberBack", 0.755, "boltRelease"),
	bumps = {
		{ at = 0.29, turn = v(24, -4, 6) },
		{ at = 0.47, turn = v(32, 6, -8) },
		{ at = 0.65, turn = v(20, 0, 0) },
		{ at = 0.7, turn = v(60, -12, 10) },
		{ at = 0.755, turn = v(-42, 12, 0) },
	},
	lean = {
		{ at = 0.12, turn = v(0, 0, 0) },
		{ at = 0.24, turn = v(0, 2, 8) },
		{ at = 0.31, turn = v(5, -3, 11), move = v(0, 0, 0.05) },
		{ at = 0.4, turn = v(0, 2, 8) },
		{ at = 0.49, turn = v(7, -4, 13), move = v(0, 0.01, 0.07) },
		{ at = 0.58, turn = v(-1, 3, 8), move = v(0, -0.02, -0.03) },
		{ at = 0.67, turn = v(8, -4, 14), move = v(0, 0.01, 0.08) },
		{ at = 0.72, turn = v(3, -2, 10), move = v(0, 0, 0.03) },
		{ at = 0.92, turn = v(0, 0, 0) },
	},
}
local stuckRight = with(stuckLeft, {
	hand = keys(0, "handguard", 1, "handguard"),
	right = keys(0, "grip", 0.04, "grip", 0.23, "charge", 0.78, "charge", 0.95, "grip"),
	lean = {
		{ at = 0.02, turn = v(0, 0, 0) },
		{ at = 0.22, turn = SHOW_RIGHT },
		{ at = 0.31, turn = SHOW_RIGHT + v(4, -3, 3), move = v(0, 0, 0.05) },
		{ at = 0.4, turn = SHOW_RIGHT },
		{ at = 0.49, turn = SHOW_RIGHT + v(6, -4, 5), move = v(0, 0, 0.07) },
		{ at = 0.58, turn = SHOW_RIGHT + v(-2, 2, -2), move = v(0, 0, -0.03) },
		{ at = 0.67, turn = SHOW_RIGHT + v(6, -4, 5), move = v(0, 0, 0.08) },
		{ at = 0.76, turn = SHOW_RIGHT },
		{ at = 0.97, turn = v(0, 0, 0) },
	},
})

-- Two rounds pushed into each other: the magazine has to come out before the
-- bolt can throw them, and after it's back in the first round has to be brought up.
local feedLeft: Timeline = {
	poseIn = 0.09,
	poseOut = { 0.9, 0.995 },
	hand = keys(
		0,
		"handguard",
		0.1,
		"seated",
		0.12,
		"seated",
		0.17,
		"below",
		0.24,
		"pouch",
		0.255,
		"pouch",
		0.355,
		"charge",
		0.55,
		"charge",
		0.65,
		"pouch",
		0.665,
		"pouch",
		0.74,
		"below",
		0.775,
		"seated",
		0.795,
		"seated",
		0.865,
		"charge",
		0.92,
		"charge",
		0.995,
		"handguard"
	),
	carry = { 0.12, 0.775 },
	stowed = { 0.255, 0.665 },
	charge = shares(
		0.365,
		0,
		0.385,
		0.4,
		0.395,
		0.4,
		0.42,
		1,
		0.435,
		1,
		0.445,
		0,
		0.47,
		0,
		0.5,
		1,
		0.53,
		1,
		0.54,
		0,
		0.875,
		0,
		0.9,
		1,
		0.91,
		1,
		0.918,
		0
	),
	eject = 0.42,
	sounds = sounds(
		0.12,
		"magOutLoaded",
		0.38,
		"chamberBack",
		0.43,
		"eject",
		0.445,
		"boltRelease",
		0.48,
		"chamberBack",
		0.54,
		"boltRelease",
		0.775,
		"magIn",
		0.88,
		"chamberBack",
		0.918,
		"boltRelease"
	),
	bumps = {
		{ at = 0.12, turn = v(-30, 0, 14) },
		{ at = 0.385, turn = v(16, 0, 6) },
		{ at = 0.42, turn = v(40, -8, 0) },
		{ at = 0.445, turn = v(-30, 8, 0) },
		{ at = 0.5, turn = v(38, -8, 0) },
		{ at = 0.54, turn = v(-34, 8, 0) },
		{ at = 0.775, turn = v(55, 0, -25) },
		{ at = 0.9, turn = v(34, -6, 0) },
		{ at = 0.918, turn = v(-38, 14, 16) },
	},
	lean = {
		{ at = 0.06, turn = v(0, 0, 0) },
		{ at = 0.16, turn = v(5, 3, -10) },
		{ at = 0.26, turn = v(-2, -4, 24) }, -- a look down the port
		{ at = 0.42, turn = v(3, -4, 20) },
		{ at = 0.54, turn = v(0, -4, 22) },
		{ at = 0.64, turn = v(1, 0, 4) },
		{ at = 0.76, turn = v(6, 2, -6) },
		{ at = 0.88, turn = v(2, 0, 6) },
		{ at = 0.98, turn = v(0, 0, 0) },
	},
}

-- The other hand keeps the magazine at the well while this one racks.
local feedRight = with(feedLeft, {
	hand = keys(
		0,
		"handguard",
		0.1,
		"seated",
		0.125,
		"seated",
		0.18,
		"below",
		0.52,
		"below",
		0.59,
		"seated",
		0.62,
		"seated",
		0.76,
		"handguard"
	),
	right = keys(
		0,
		"grip",
		0.16,
		"grip",
		0.27,
		"charge",
		0.5,
		"charge",
		0.59,
		"grip",
		0.66,
		"grip",
		0.76,
		"charge",
		0.85,
		"charge",
		0.96,
		"grip"
	),
	carry = { 0.125, 0.59 },
	stowed = NEVER,
	charge = shares(
		0.29,
		0,
		0.31,
		0.4,
		0.32,
		0.4,
		0.345,
		1,
		0.36,
		1,
		0.375,
		0,
		0.41,
		0,
		0.44,
		1,
		0.475,
		1,
		0.49,
		0,
		0.775,
		0,
		0.81,
		1,
		0.83,
		1,
		0.84,
		0
	),
	eject = 0.345,
	sounds = sounds(
		0.125,
		"magOutLoaded",
		0.3,
		"chamberBack",
		0.36,
		"eject",
		0.375,
		"chamberForward",
		0.42,
		"chamberBack",
		0.49,
		"chamberForward",
		0.59,
		"magIn",
		0.785,
		"chamberBack",
		0.84,
		"chamberForward"
	),
	bumps = {
		{ at = 0.125, turn = v(-30, 0, 14) },
		{ at = 0.31, turn = v(16, 0, 6) },
		{ at = 0.345, turn = v(38, -8, 0) },
		{ at = 0.375, turn = v(-30, 8, 0) },
		{ at = 0.44, turn = v(36, -8, 0) },
		{ at = 0.49, turn = v(-36, 8, 0) },
		{ at = 0.59, turn = v(50, 0, -22) },
		{ at = 0.81, turn = v(32, -10, 0) },
		{ at = 0.84, turn = v(-42, 15, 20) },
	},
	lean = {
		{ at = 0.08, turn = v(0, 0, 0) },
		{ at = 0.18, turn = v(5, 3, -8) },
		-- Drawn in, or the handle is too far for a hand while the other one is busy.
		{ at = 0.26, turn = v(-3, -5, 40), move = v(0, -0.02, 0.08) },
		{ at = 0.49, turn = v(-3, -5, 40), move = v(0, -0.02, 0.08) },
		{ at = 0.58, turn = v(6, 2, -6) },
		{ at = 0.64, turn = v(4, 0, 0) },
		{ at = 0.76, turn = SHOW_RIGHT },
		{ at = 0.84, turn = SHOW_RIGHT },
		{ at = 0.98, turn = v(0, 0, 0) },
	},
})
local feedRock = with(feedRight, {
	hand = keys(
		0,
		"handguard",
		0.1,
		"seated",
		0.12,
		"seated",
		0.155,
		"rocked",
		0.17,
		"rocked",
		0.2,
		"below",
		0.51,
		"below",
		0.55,
		"rocked",
		0.565,
		"rocked",
		0.6,
		"seated",
		0.62,
		"seated",
		0.76,
		"handguard"
	),
	carry = { 0.12, 0.6 },
	rock = ROCK,
})
local feedRockLeft = with(feedLeft, { rock = ROCK })

-- A belt lies crooked: the cover goes up, the hand sweeps the tray clean, the
-- handle throws out the rest and the belt is laid in again.
local feedBelt: Timeline = {
	poseIn = 0.09,
	poseOut = { 0.86, 0.99 },
	hand = keys(
		0,
		"handguard",
		0.03,
		"handguard",
		0.13,
		"cover",
		0.24,
		"cover",
		0.33,
		"tray",
		0.36,
		"tray",
		0.41,
		"cover",
		0.46,
		"tray",
		0.68,
		"tray",
		0.73,
		"cover",
		0.82,
		"cover",
		0.95,
		"handguard"
	),
	right = keys(0, "grip", 0.42, "grip", 0.5, "charge", 0.6, "charge", 0.68, "grip"),
	charge = shares(0.51, 0, 0.55, 1, 0.565, 1, 0.595, 0),
	open = shares(0.15, 0, 0.23, 1, 0.73, 1, 0.78, 0),
	eject = 0.38,
	carry = NEVER,
	sounds = sounds(
		0.16,
		"open",
		0.35,
		"belt",
		0.52,
		"chamberBack",
		0.595,
		"chamberForward",
		0.66,
		"belt",
		0.78,
		"close"
	),
	bumps = {
		{ at = 0.23, turn = v(14, 0, 0) },
		{ at = 0.36, turn = v(-8, 6, 12) },
		{ at = 0.4, turn = v(6, -8, -14) },
		{ at = 0.55, turn = v(22, 0, 0) },
		{ at = 0.595, turn = v(-18, 0, 5) },
		{ at = 0.78, turn = v(-48, 0, 8) },
	},
	lean = {
		{ at = 0, turn = v(0, 0, 0) },
		{ at = 0.14, turn = v(-14, 0, 22) },
		{ at = 0.42, turn = v(-14, 0, 22) },
		{ at = 0.5, turn = v(-8, -3, 38) },
		{ at = 0.6, turn = v(-8, -3, 38) },
		{ at = 0.68, turn = v(-14, 0, 22) },
		{ at = 0.8, turn = v(-14, 0, 22) },
		{ at = 0.96, turn = v(0, 0, 0) },
	},
}

-- What has no recording of a palm on metal or of a round falling.
local function plain(line: Timeline): Timeline
	local list = {}
	for _, sound in line.sounds do
		if sound.name ~= "eject" then
			table.insert(list, { at = sound.at, name = if sound.name == "tap" then "dry" else sound.name })
		end
	end
	return with(line, { sounds = list })
end

-- A pump or a bolt is worked as after a shot, only slower.
local dudPump: Timeline = {
	poseIn = 0.2,
	poseOut = { 0.72, 0.97 },
	hand = keys(0, "handguard", 1, "handguard"),
	carry = NEVER,
	cycle = { 0.15, 0.85 },
	eject = 0.41,
	sounds = sounds(0.3, "chamberBack", 0.68, "chamberForward"),
	bumps = { { at = 0.42, turn = v(35, 0, 0) }, { at = 0.72, turn = v(-35, 0, 0) } },
	lean = {
		{ at = 0, turn = v(0, 0, 0) },
		{ at = 0.3, turn = v(0, 0, 40) },
		{ at = 0.6, turn = v(0, 0, 40) },
		{ at = 0.95, turn = v(0, 0, 0) },
	},
}

local stuckPump = with(stuckLeft, {
	hand = keys(0, "handguard", 1, "handguard"),
	charge = shares(
		0.2,
		0,
		0.27,
		0.1,
		0.33,
		0.1,
		0.38,
		0.02,
		0.42,
		0.02,
		0.47,
		0.18,
		0.52,
		0.18,
		0.56,
		0.08,
		0.6,
		0.08,
		0.65,
		0.3,
		0.67,
		0.3,
		0.71,
		1,
		0.76,
		1,
		0.83,
		0
	),
	poseOut = { 0.84, 0.99 },
	eject = 0.71,
	sounds = sounds(0.27, "stuckPull", 0.47, "stuckPull", 0.67, "chamberBack", 0.8, "chamberForward"),
	bumps = {
		{ at = 0.27, turn = v(24, -4, 6) },
		{ at = 0.47, turn = v(32, 6, -8) },
		{ at = 0.71, turn = v(60, -12, 10) },
		{ at = 0.83, turn = v(-40, 8, 0) },
	},
})

local dudBolt: Timeline = {
	poseIn = 0.16,
	poseOut = { 0.74, 0.97 },
	hand = keys(0, "handguard", 1, "handguard"),
	carry = NEVER,
	cycle = { 0.1, 0.95 },
	eject = 0.48,
	sounds = sounds(0.3, "boltUp", 0.42, "chamberBack", 0.66, "chamberForward", 0.76, "boltDown"),
	bumps = { { at = 0.49, turn = v(25, 0, 0) }, { at = 0.695, turn = v(-25, 0, 0) } },
	lean = {
		{ at = 0, turn = v(0, 0, 0) },
		{ at = 0.2, turn = v(0, 0, 45) },
		{ at = 0.75, turn = v(0, 0, 45) },
		{ at = 1, turn = v(0, 0, 0) },
	},
}

-- The handle has to be worked up bit by bit before it comes back at all.
local stuckBolt: Timeline = {
	poseIn = 0.12,
	poseOut = { 0.84, 0.99 },
	hand = keys(0, "handguard", 1, "handguard"),
	right = keys(0, "grip", 0.04, "grip", 0.2, "charge", 0.84, "charge", 0.97, "grip"),
	carry = NEVER,
	lift = shares(
		0.22,
		0,
		0.27,
		0.28,
		0.31,
		0.28,
		0.35,
		0.1,
		0.39,
		0.1,
		0.44,
		0.55,
		0.48,
		0.55,
		0.54,
		1,
		0.79,
		1,
		0.84,
		0
	),
	charge = shares(0.56, 0, 0.59, 0.12, 0.62, 0.12, 0.67, 1, 0.71, 1, 0.78, 0),
	eject = 0.67,
	sounds = sounds(
		0.27,
		"stuckHit",
		0.44,
		"stuckHit",
		0.53,
		"boltUp",
		0.62,
		"chamberBack",
		0.74,
		"chamberForward",
		0.83,
		"boltDown"
	),
	bumps = {
		{ at = 0.27, turn = v(4, 0, 24) },
		{ at = 0.44, turn = v(4, 0, 34) },
		{ at = 0.54, turn = v(0, 0, 22) },
		{ at = 0.59, turn = v(18, 0, 0) },
		{ at = 0.67, turn = v(48, -10, 0) },
		{ at = 0.78, turn = v(-28, 6, 0) },
		{ at = 0.84, turn = v(-8, 0, -28) },
	},
	lean = {
		{ at = 0, turn = v(0, 0, 0) },
		{ at = 0.19, turn = v(0, 0, 36) },
		{ at = 0.29, turn = v(0, 0, 43) },
		{ at = 0.37, turn = v(0, 0, 36) },
		{ at = 0.46, turn = v(0, 0, 46) },
		{ at = 0.58, turn = v(0, 0, 40) },
		{ at = 0.68, turn = v(5, -3, 42), move = v(0, 0, 0.07) },
		{ at = 0.8, turn = v(-1, 0, 38) },
		{ at = 0.98, turn = v(0, 0, 0) },
	},
}

-- A look at the port, to see what is wrong: the muzzle swings out to the right
-- and the gun is laid over.
local lookPort: Timeline = {
	tip = 0,
	poseIn = 0.25,
	poseOut = { 0.72, 1 },
	hand = keys(0, "handguard", 1, "handguard"),
	carry = NEVER,
	sounds = {},
	bumps = {},
	lean = {
		{ at = 0.02, turn = v(0, 0, 0) },
		{ at = 0.3, turn = v(14, -38, 24), move = v(-0.3, 0.2, 0.05) },
		{ at = 0.48, turn = v(18, -42, 34), move = v(-0.32, 0.22, 0.02) },
		{ at = 0.68, turn = v(15, -39, 27), move = v(-0.3, 0.2, 0.05) },
		{ at = 0.97, turn = v(0, 0, 0) },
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

-- A pistol's is hidden in both fists, and that behind the grip of a long gun is off
-- the screen: it comes all the way out and is held up before the eyes.
local checkHeld: Timeline = with(checkMagazine, {
	hand = keys(
		0,
		"handguard",
		0.2,
		"seated",
		0.24,
		"seated",
		0.33,
		"below",
		0.44,
		"shown",
		0.58,
		"shown",
		0.67,
		"below",
		0.74,
		"seated",
		0.8,
		"seated",
		1,
		"handguard"
	),
})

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

-- Looking into the chamber ---------------------------------------------------

-- The bolt is drawn back only far enough to see brass, then eased home.
local chamberLeft: Timeline = {
	poseIn = 0.22,
	poseOut = { 0.76, 1 },
	hand = keys(0, "handguard", 0.3, "charge", 0.73, "charge", 0.97, "handguard"),
	carry = NEVER,
	charge = shares(0.33, 0, 0.42, 0.27, 0.64, 0.3, 0.7, 0),
	sounds = sounds(0.35, "chamberBack", 0.69, "boltRelease"),
	bumps = { { at = 0.42, turn = v(10, -2, 3) }, { at = 0.7, turn = v(-16, 4, 0) } },
	lean = {
		{ at = 0.1, turn = v(0, 0, 0) },
		{ at = 0.32, turn = v(2, 8, 60) },
		{ at = 0.45, turn = v(6, 14, 108), move = v(0, 0.03, 0.03) },
		{ at = 0.64, turn = v(6, 14, 109), move = v(0, 0.03, 0.03) },
		{ at = 0.73, turn = v(2, 8, 60) },
		{ at = 0.96, turn = v(0, 0, 0) },
	},
}
local chamberRight = with(chamberLeft, {
	hand = keys(0, "handguard", 1, "handguard"),
	right = keys(0, "grip", 0.04, "grip", 0.3, "charge", 0.73, "charge", 0.95, "grip"),
	lean = {
		{ at = 0.02, turn = v(0, 0, 0) },
		{ at = 0.28, turn = v(2, -4, 26) },
		{ at = 0.45, turn = v(8, -6, 32), move = v(0, 0.03, 0.03) },
		{ at = 0.64, turn = v(8, -6, 33), move = v(0, 0.03, 0.03) },
		{ at = 0.74, turn = v(2, -4, 26) },
		{ at = 0.97, turn = v(0, 0, 0) },
	},
})
local chamberPump = with(chamberLeft, {
	hand = keys(0, "handguard", 1, "handguard"),
	charge = shares(0.3, 0, 0.42, 0.25, 0.64, 0.27, 0.72, 0),
	sounds = sounds(0.33, "chamberBack", 0.69, "chamberForward"),
})
local chamberBolt = with(chamberRight, {
	right = keys(0, "grip", 0.03, "grip", 0.22, "charge", 0.8, "charge", 0.97, "grip"),
	lift = shares(0.23, 0, 0.31, 1, 0.72, 1, 0.79, 0),
	charge = shares(0.34, 0, 0.44, 0.3, 0.62, 0.32, 0.71, 0),
	sounds = sounds(0.25, "boltUp", 0.37, "chamberBack", 0.67, "chamberForward", 0.77, "boltDown"),
	lean = {
		{ at = 0, turn = v(0, 0, 0) },
		{ at = 0.21, turn = v(0, 0, 20) },
		{ at = 0.45, turn = v(5, -2, 24), move = v(0, 0.02, 0.06) },
		{ at = 0.62, turn = v(5, -2, 25), move = v(0, 0.02, 0.06) },
		{ at = 0.78, turn = v(0, 0, 20) },
		{ at = 0.98, turn = v(0, 0, 0) },
	},
})

-- Box magazines -------------------------------------------------------------

-- A half-full one goes back into the pouch. The bolt never moves.
local swap: Timeline = {
	poseIn = 0.15,
	poseOut = { 0.72, 0.97 },
	hand = keys(
		0,
		"handguard",
		0.205,
		"seated",
		0.24,
		"seated",
		0.305,
		"below",
		0.42,
		"pouch",
		0.45,
		"pouch",
		0.59,
		"below",
		0.65,
		"seated",
		0.7,
		"seated",
		0.9,
		"handguard"
	),
	carry = { 0.24, 0.65 },
	sounds = sounds(0.24, "magOutLoaded", 0.65, "magIn"),
	bumps = { { at = 0.24, turn = v(-25, 0, 10) }, { at = 0.65, turn = v(55, 0, -25) } },
	lean = {
		{ at = 0.15, turn = v(0, 0, 0) },
		{ at = 0.315, turn = v(5, 3, -8) },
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
		0.195,
		"seated",
		0.23,
		"seated",
		0.285,
		"rocked",
		0.33,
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
	carry = { 0.23, 0.69 },
	rock = ROCK,
	sounds = sounds(0.23, "magOutLoaded", 0.69, "magIn"),
	bumps = {
		{ at = 0.24, turn = v(-30, 0, 10) },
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
	0.15,
	"seated",
	0.178,
	"seated",
	0.225,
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
	carry = { 0.178, 0.464 },
	sounds = sounds(0.178, "magOut", 0.464, "magIn", 0.75, "chamberBack", 0.84, "chamberForward"),
	bumps = {
		{ at = 0.178, turn = v(-25, 0, 10) },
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
	carry = { 0.178, 0.464 },
	charge = shares(0.65, 0, 0.71, 1, 0.735, 1, 0.75, 0),
	sounds = sounds(0.178, "magOut", 0.464, "magIn", 0.655, "chamberBack", 0.75, "chamberForward"),
	bumps = {
		{ at = 0.178, turn = v(-25, 0, 10) },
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
	bumps = { { at = 0.43, turn = v(5, 0, -3) }, { at = 0.55, turn = v(18, 0, -8) } },
	lean = { { at = 0, turn = TUBE } },
	-- The gun is pushed away until the round snaps past its catch, and comes back.
	push = {
		{ at = 0.42, turn = STILL },
		{ at = 0.55, turn = v(1.4, 0, -1.2), move = v(0, 0.018, -0.03) },
		{ at = 0.67, turn = v(-0.5, 0, 0.4), move = v(0, -0.005, 0.006) },
		{ at = 0.8, turn = STILL },
	},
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
	carry = { 0.178, 0.464 },
	sounds = sounds(
		0.178,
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
		{ at = 0.178, turn = v(-25, 0, 10) },
		{ at = 0.464, turn = v(55, 0, -25) },
		{ at = 0.785, turn = v(25, 0, 0) },
		{ at = 0.905, turn = v(-20, 0, 0) },
	},
	lean = swap.lean,
}

-- Weight --------------------------------------------------------------------

-- Every magazine catches on the edge of the well, and the gun goes with the hand
-- that pulls or pushes it: down with the old one, up when the new one meets the
-- catch. Added by rule, so no move forgets it.
local TUG, SHOVE = 0.035, 0.045 -- studs

local function weighed(line: Timeline): Timeline
	local out, home = line.carry[1], line.carry[2]
	local hand: { Key } = {}
	for i, key in line.hand do
		local before = line.hand[i - 1]
		local from, to = if before then before.place else nil, key.place
		if before and (from == "seated" and to == "below" or from == "below" and to == "seated") then
			local span = key.at - before.at
			local first, last = 0.3, 0.45
			if to == "seated" then
				first, last = 0.5, 0.7
			end
			table.insert(hand, { at = before.at + span * first, place = "mouth" })
			table.insert(hand, { at = before.at + span * last, place = "mouth" })
		end
		table.insert(hand, key)
	end
	local up = if line.pull then -1 else 1
	local push: { Lean } = {
		{ at = out - 0.02, turn = STILL },
		{ at = out + 0.015, turn = v(-1.6, 0, 2) * up, move = v(0, -TUG * up, 0.01) },
		{ at = out + 0.05, turn = v(0.7, 0, -1) * up, move = v(0, 0.35 * TUG * up, 0) },
		{ at = out + 0.085, turn = STILL },
		{ at = home - 0.03, turn = STILL },
		{ at = home + 0.004, turn = v(1.5, 0, -2.4) * up, move = v(0, SHOVE * up, 0.012) },
		{ at = home + 0.04, turn = v(-0.7, 0, 0.8) * up, move = v(0, -0.3 * SHOVE * up, 0) },
		{ at = home + 0.075, turn = STILL },
	}
	if line.drop then
		table.move(push, 5, 8, 1)
		for _ = 1, 4 do
			table.remove(push)
		end
	end
	return with(line, { hand = hand, push = push })
end

-- The old magazine isn't put away but thrown aside, and everything after it is
-- hurried. Up to there the two are the same second for second, so a second press
-- can still turn one into the other (GunState.HURRY).
local FAST = 0.75 -- of the usual time, as in Guns/Loading
local TO_POUCH, IN_POUCH, BACK = 0.67, 0.5, 0.7 -- how much sooner each way is done

local function fast(line: Timeline): Timeline
	local letGo, reached, took = 0, 0, 0
	for _, key in line.hand do
		if key.place == "pouch" and reached == 0 then
			reached = key.at
		elseif key.place == "pouch" then
			took = key.at
		elseif key.place == "below" and letGo == 0 then
			letGo = key.at
		end
	end
	local home = line.carry[2]
	local at = { 0, letGo, reached, took, home, 1 }
	local new = { 0, letGo, 0, 0, 0, FAST }
	new[3] = new[2] + (at[3] - at[2]) * TO_POUCH
	new[4] = new[3] + (at[4] - at[3]) * IN_POUCH
	new[5] = new[4] + (at[5] - at[4]) * BACK
	local function warp(t: number): number
		for i = 2, #at do
			if t <= at[i] or i == #at then
				return (new[i - 1] + (t - at[i - 1]) / (at[i] - at[i - 1]) * (new[i] - new[i - 1])) / FAST
			end
		end
		return 1
	end
	local function all(list: { any }): any
		local moved = {}
		for i, key in list do
			moved[i] = table.clone(key)
			moved[i].at = warp(key.at)
		end
		return moved
	end
	return with(line, {
		poseIn = warp(line.poseIn),
		poseOut = { warp(line.poseOut[1]), warp(line.poseOut[2]) },
		hand = all(line.hand),
		tossed = { warp(line.carry[1]), warp(letGo) },
		drop = warp(letGo),
		carry = { warp(took), warp(home) },
		sounds = all(line.sounds),
		bumps = all(line.bumps),
		lean = all(line.lean or {}),
		push = all(line.push or {}),
		cycle = if line.cycle then { warp(line.cycle[1]), warp(line.cycle[2]) } else nil,
	})
end

local reloads: { [string]: { [Kind]: Timeline } } = {
	catch = {
		loaded = swap,
		empty = catchEmpty,
		dud = dudLeft,
		case = caseLeft,
		stuck = stuckLeft,
		chamber = chamberLeft,
		feed = feedLeft,
		check = checkMagazine,
		held = checkHeld,
	},
	rockCatch = {
		loaded = rockSwap,
		empty = rockCatchEmpty,
		dud = dudLeft,
		case = caseLeft,
		stuck = stuckLeft,
		chamber = chamberLeft,
		feed = feedRockLeft,
		check = with(checkMagazine, { rock = ROCK }),
		held = with(checkHeld, { rock = ROCK }),
	},
	rock = {
		loaded = rockSwap,
		empty = rockEmpty,
		dud = dudRight,
		case = caseRight,
		stuck = stuckRight,
		chamber = chamberRight,
		feed = feedRock,
		check = with(checkMagazine, { rock = ROCK }),
		held = with(checkHeld, { rock = ROCK }),
	},
	-- It stayed open, handle and all: a short tug lets it go.
	rockOpen = {
		loaded = rockSwap,
		empty = with(rockEmpty, {
			bolt = 0.8,
			charge = shares(0, 1, 0.825, 1, 0.84, 0),
			sounds = sounds(0.15, "magOut", 0.55, "magIn", 0.835, "boltRelease"),
		}),
		dud = dudRight,
		case = caseRight,
		stuck = stuckRight,
		chamber = chamberRight,
		feed = feedRock,
		check = with(checkMagazine, { rock = ROCK }),
		held = with(checkHeld, { rock = ROCK }),
	},
	rightHandle = {
		loaded = swap,
		empty = rightHandleEmpty,
		dud = dudRight,
		case = caseRight,
		stuck = stuckRight,
		chamber = chamberRight,
		feed = feedRight,
		check = checkMagazine,
		held = checkHeld,
	},
	leftHandle = {
		loaded = swap,
		empty = with(leftHandleEmpty, { bolt = 0.735 }),
		dud = dudLeft,
		case = caseLeft,
		stuck = stuckLeft,
		chamber = chamberLeft,
		feed = feedLeft,
		check = checkMagazine,
		held = checkHeld,
	},
	leftHandleOpen = {
		loaded = swap,
		empty = with(leftHandleEmpty, {
			bolt = 0.735,
			charge = shares(0, 1, 0.735, 1, 0.75, 0),
			sounds = sounds(0.178, "magOut", 0.464, "magIn", 0.75, "boltRelease"),
		}),
		dud = dudLeft,
		case = caseLeft,
		stuck = stuckLeft,
		chamber = chamberLeft,
		feed = feedLeft,
		check = checkMagazine,
		held = checkHeld,
	},
	slap = {
		loaded = swap,
		empty = slapEmpty,
		dud = dudLeft,
		case = caseLeft,
		stuck = stuckLeft,
		chamber = chamberLeft,
		feed = feedLeft,
		check = checkMagazine,
		held = checkHeld,
	},
	-- The magazine lies on top and shows its rounds.
	topMagazine = {
		loaded = with(swap, { pull = TOP }),
		empty = with(leftHandleEmpty, { pull = TOP }),
		dud = dudLeft,
		case = caseLeft,
		stuck = stuckLeft,
		chamber = chamberLeft,
		feed = with(feedLeft, { pull = TOP }),
		check = with(checkSeated, { hand = keys(0, "handguard", 1, "handguard") }),
	},
	boltMagazine = {
		loaded = swap,
		empty = boltEmpty,
		dud = dudBolt,
		stuck = stuckBolt,
		chamber = chamberBolt,
		check = checkMagazine,
		held = checkHeld,
	},
	beltBox = {
		loaded = beltLoaded,
		empty = beltEmpty,
		dud = plain(dudRight),
		case = plain(caseRight),
		stuck = plain(stuckRight),
		chamber = plain(chamberRight),
		feed = feedBelt,
		check = checkSeated,
	},
	pistolMagazine = {
		loaded = swap,
		empty = pistolEmpty,
		dud = dudLeft,
		case = caseLeft,
		stuck = stuckLeft,
		chamber = chamberLeft,
		feed = feedLeft,
		check = checkMagazine,
		held = checkHeld,
	},
	pistolRack = {
		loaded = swap,
		empty = pistolRackEmpty,
		dud = dudLeft,
		case = caseLeft,
		stuck = stuckLeft,
		chamber = chamberLeft,
		feed = feedLeft,
		check = checkMagazine,
		held = checkHeld,
	},
	pistolPull = {
		loaded = swap,
		empty = pistolPullEmpty,
		dud = dudLeft,
		case = caseLeft,
		stuck = stuckLeft,
		chamber = chamberLeft,
		feed = feedLeft,
		check = checkMagazine,
		held = checkHeld,
	},
	tube = {
		open = tubeOpen,
		openEmpty = tubeOpen,
		first = tubeFirst,
		round = tubeRound,
		clip = tubeRound,
		close = tubeClose,
		dud = plain(dudRight),
		case = plain(caseRight),
		stuck = plain(stuckRight),
		chamber = plain(chamberRight),
		check = checkSeated,
	},
	pumpTube = {
		open = tubeOpen,
		openEmpty = pumpOpenEmpty,
		first = pumpFirst,
		round = tubeRound,
		clip = tubeRound,
		close = tubeClose,
		dud = dudPump,
		stuck = stuckPump,
		chamber = chamberPump,
		check = checkSeated,
	},
	clip = {
		open = clipOpen,
		round = leaning(dropIn, BOLT_OPEN),
		clip = leaning(clipIn, BOLT_OPEN),
		close = clipClose,
		dud = dudBolt,
		stuck = stuckBolt,
		chamber = chamberBolt,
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
		check = checkOpen,
	},
}

for name, kinds in reloads do
	for _, kind in { "loaded", "empty", "feed", "check", "held" } :: { Kind } do
		local line = kinds[kind]
		if line and line.carry ~= NEVER then
			kinds[kind] = weighed(line)
		end
	end
	if kinds.loaded and name ~= "beltBox" then
		kinds.fast = fast(kinds.loaded)
	end
	if kinds.dud then
		kinds.look = lookPort
	end
	for kind, line in table.clone(kinds) do
		kinds[kind] = with(line, { sounds = OnTime.sounds(line, name == "clip", name == "pumpTube") })
	end
end

return reloads
