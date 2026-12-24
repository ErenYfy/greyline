--!strict
-- Reload timelines, as shares of the reload's length, so a faster reload keeps
-- its rhythm. Each works for every gun that loads the same way.
local Types = require("../Guns/Types")

export type Key = { at: number, place: string }

export type Timeline = {
	poseIn: number, -- gun tipped over to show the magazine well
	poseOut: { number }, -- from, to: gun back on target
	hand: { Key }, -- where the support hand is; it glides in between
	drop: number?, -- the old magazine falls free here
	carry: { number }, -- magazine rides in the hand from, to
	bolt: number?, -- the bolt goes home
	charge: { number }?, -- charging handle: taken, all the way back, let go
	sounds: { { at: number, name: string } },
	bumps: { { at: number, turn: Vector3 } }, -- small knocks on the gun, degrees per second
}

local reloads: { [string]: { [Types.ReloadKind]: Timeline } } = {
	boxMagazine = {
		loaded = {
			poseIn = 0.15,
			poseOut = { 0.72, 0.97 },
			hand = {
				{ at = 0, place = "handguard" },
				{ at = 0.19, place = "seated" },
				{ at = 0.22, place = "seated" },
				{ at = 0.29, place = "below" },
				{ at = 0.42, place = "pouch" },
				{ at = 0.45, place = "pouch" },
				{ at = 0.59, place = "below" },
				{ at = 0.645, place = "seated" },
				{ at = 0.70, place = "seated" },
				{ at = 0.90, place = "handguard" },
			},
			carry = { 0.22, 0.645 },
			sounds = { { at = 0.21, name = "magOutLoaded" }, { at = 0.635, name = "magIn" } },
			bumps = {
				{ at = 0.22, turn = Vector3.new(-25, 0, 10) },
				{ at = 0.645, turn = Vector3.new(55, 0, -25) },
			},
		},
		empty = {
			poseIn = 0.12,
			poseOut = { 0.72, 0.95 },
			hand = {
				{ at = 0, place = "handguard" },
				{ at = 0.06, place = "handguard" },
				{ at = 0.25, place = "pouch" },
				{ at = 0.29, place = "pouch" },
				{ at = 0.42, place = "below" },
				{ at = 0.47, place = "seated" },
				{ at = 0.51, place = "seated" },
				{ at = 0.61, place = "boltCatch" },
				{ at = 0.67, place = "boltCatch" },
				{ at = 0.88, place = "handguard" },
			},
			drop = 0.12,
			carry = { 0.27, 0.47 },
			bolt = 0.635,
			sounds = {
				{ at = 0.11, name = "magOut" },
				{ at = 0.46, name = "magIn" },
				{ at = 0.63, name = "boltRelease" },
			},
			bumps = {
				{ at = 0.12, turn = Vector3.new(15, 0, 0) },
				{ at = 0.47, turn = Vector3.new(55, 0, -25) },
				{ at = 0.635, turn = Vector3.new(-30, 20, 30) },
			},
		},
		-- Slap the magazine, rack the stuck round out.
		jam = {
			poseIn = 0.16,
			poseOut = { 0.74, 0.97 },
			hand = {
				{ at = 0, place = "handguard" },
				{ at = 0.17, place = "below" },
				{ at = 0.23, place = "seated" },
				{ at = 0.27, place = "seated" },
				{ at = 0.46, place = "charge" },
				{ at = 0.70, place = "charge" },
				{ at = 0.92, place = "handguard" },
			},
			carry = { 1, 1.1 },
			charge = { 0.48, 0.59, 0.64 },
			sounds = {
				{ at = 0.23, name = "magIn" },
				{ at = 0.55, name = "chamberBack" },
				{ at = 0.64, name = "boltRelease" },
			},
			bumps = {
				{ at = 0.23, turn = Vector3.new(60, 0, -20) },
				{ at = 0.59, turn = Vector3.new(35, 0, 0) },
				{ at = 0.65, turn = Vector3.new(-35, 10, 0) },
			},
		},
	},
}

return reloads
