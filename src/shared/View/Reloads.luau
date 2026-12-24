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
	pull: Vector3?, -- which way the magazine comes out, when that isn't down
}

-- Slap the magazine, rack the stuck round out. The same for every gun with one.
local jam: Timeline = {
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
		jam = jam,
	},
	-- Rifles with a handle on the bolt: it's pulled after an empty magazine.
	chargedMagazine = {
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
				{ at = 0.7, place = "seated" },
				{ at = 0.9, place = "handguard" },
			},
			carry = { 0.22, 0.645 },
			sounds = {
				{ at = 0.21, name = "magOutLoaded" },
				{ at = 0.635, name = "magIn" },
			},
			bumps = {
				{ at = 0.22, turn = Vector3.new(-25, 0, 10) },
				{ at = 0.645, turn = Vector3.new(55, 0, -25) },
			},
		},
		empty = {
			poseIn = 0.12,
			poseOut = { 0.76, 0.97 },
			hand = {
				{ at = 0.0, place = "handguard" },
				{ at = 0.137, place = "seated" },
				{ at = 0.158, place = "seated" },
				{ at = 0.209, place = "below" },
				{ at = 0.302, place = "pouch" },
				{ at = 0.324, place = "pouch" },
				{ at = 0.425, place = "below" },
				{ at = 0.464, place = "seated" },
				{ at = 0.504, place = "seated" },
				{ at = 0.62, place = "charge" },
				{ at = 0.65, place = "charge" },
				{ at = 0.71, place = "charge" },
				{ at = 0.74, place = "charge" },
				{ at = 0.92, place = "handguard" },
			},
			carry = { 0.158, 0.464 },
			charge = { 0.65, 0.71, 0.74 },
			sounds = {
				{ at = 0.15, name = "magOut" },
				{ at = 0.455, name = "magIn" },
				{ at = 0.65, name = "chamberBack" },
				{ at = 0.735, name = "chamberForward" },
			},
			bumps = {
				{ at = 0.158, turn = Vector3.new(-25, 0, 10) },
				{ at = 0.464, turn = Vector3.new(55, 0, -25) },
				{ at = 0.72, turn = Vector3.new(-30, 20, 30) },
			},
		},
		jam = jam,
	},
	pistolMagazine = {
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
				{ at = 0.7, place = "seated" },
				{ at = 0.9, place = "handguard" },
			},
			carry = { 0.22, 0.645 },
			sounds = {
				{ at = 0.21, name = "magOutLoaded" },
				{ at = 0.635, name = "magIn" },
			},
			bumps = {
				{ at = 0.22, turn = Vector3.new(-25, 0, 10) },
				{ at = 0.645, turn = Vector3.new(55, 0, -25) },
			},
		},
		empty = {
			poseIn = 0.12,
			poseOut = { 0.74, 0.95 },
			hand = {
				{ at = 0, place = "handguard" },
				{ at = 0.06, place = "handguard" },
				{ at = 0.27, place = "pouch" },
				{ at = 0.32, place = "pouch" },
				{ at = 0.52, place = "below" },
				{ at = 0.6, place = "seated" },
				{ at = 0.66, place = "seated" },
				{ at = 0.86, place = "handguard" },
			},
			carry = { 0.29, 0.6 },
			drop = 0.12,
			bolt = 0.75,
			sounds = {
				{ at = 0.11, name = "magOut" },
				{ at = 0.59, name = "magIn" },
				{ at = 0.74, name = "boltRelease" },
			},
			bumps = {
				{ at = 0.12, turn = Vector3.new(15, 0, 0) },
				{ at = 0.6, turn = Vector3.new(40, 0, -15) },
				{ at = 0.75, turn = Vector3.new(-30, 0, 10) },
			},
		},
		jam = jam,
	},
	-- The magazine lies on top.
	topMagazine = {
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
				{ at = 0.7, place = "seated" },
				{ at = 0.9, place = "handguard" },
			},
			carry = { 0.22, 0.645 },
			pull = Vector3.new(0, 0.42, 0.1),
			sounds = {
				{ at = 0.21, name = "magOutLoaded" },
				{ at = 0.635, name = "magIn" },
			},
			bumps = {
				{ at = 0.22, turn = Vector3.new(-25, 0, 10) },
				{ at = 0.645, turn = Vector3.new(55, 0, -25) },
			},
		},
		empty = {
			poseIn = 0.12,
			poseOut = { 0.76, 0.97 },
			hand = {
				{ at = 0.0, place = "handguard" },
				{ at = 0.137, place = "seated" },
				{ at = 0.158, place = "seated" },
				{ at = 0.209, place = "below" },
				{ at = 0.302, place = "pouch" },
				{ at = 0.324, place = "pouch" },
				{ at = 0.425, place = "below" },
				{ at = 0.464, place = "seated" },
				{ at = 0.504, place = "seated" },
				{ at = 0.62, place = "charge" },
				{ at = 0.65, place = "charge" },
				{ at = 0.71, place = "charge" },
				{ at = 0.74, place = "charge" },
				{ at = 0.92, place = "handguard" },
			},
			carry = { 0.158, 0.464 },
			charge = { 0.65, 0.71, 0.74 },
			pull = Vector3.new(0, 0.42, 0.1),
			sounds = {
				{ at = 0.15, name = "magOut" },
				{ at = 0.455, name = "magIn" },
				{ at = 0.65, name = "chamberBack" },
				{ at = 0.735, name = "chamberForward" },
			},
			bumps = {
				{ at = 0.158, turn = Vector3.new(-25, 0, 10) },
				{ at = 0.464, turn = Vector3.new(55, 0, -25) },
				{ at = 0.72, turn = Vector3.new(-30, 20, 30) },
			},
		},
		jam = jam,
	},
	-- A box with a belt. The same moves, only slower: the gun is heavy.
	beltBox = {
		loaded = {
			poseIn = 0.12,
			poseOut = { 0.76, 0.97 },
			hand = {
				{ at = 0.0, place = "handguard" },
				{ at = 0.137, place = "seated" },
				{ at = 0.158, place = "seated" },
				{ at = 0.209, place = "below" },
				{ at = 0.302, place = "pouch" },
				{ at = 0.324, place = "pouch" },
				{ at = 0.425, place = "below" },
				{ at = 0.464, place = "seated" },
				{ at = 0.504, place = "seated" },
				{ at = 0.62, place = "charge" },
				{ at = 0.65, place = "charge" },
				{ at = 0.71, place = "charge" },
				{ at = 0.74, place = "charge" },
				{ at = 0.92, place = "handguard" },
			},
			carry = { 0.158, 0.464 },
			charge = { 0.65, 0.71, 0.74 },
			sounds = {
				{ at = 0.15, name = "magOutLoaded" },
				{ at = 0.455, name = "magIn" },
				{ at = 0.65, name = "chamberBack" },
				{ at = 0.735, name = "chamberForward" },
			},
			bumps = {
				{ at = 0.158, turn = Vector3.new(-15, 0, 6) },
				{ at = 0.464, turn = Vector3.new(30, 0, -12) },
				{ at = 0.72, turn = Vector3.new(-15, 10, 15) },
			},
		},
		empty = {
			poseIn = 0.12,
			poseOut = { 0.76, 0.97 },
			hand = {
				{ at = 0.0, place = "handguard" },
				{ at = 0.137, place = "seated" },
				{ at = 0.158, place = "seated" },
				{ at = 0.209, place = "below" },
				{ at = 0.302, place = "pouch" },
				{ at = 0.324, place = "pouch" },
				{ at = 0.425, place = "below" },
				{ at = 0.464, place = "seated" },
				{ at = 0.504, place = "seated" },
				{ at = 0.62, place = "charge" },
				{ at = 0.65, place = "charge" },
				{ at = 0.71, place = "charge" },
				{ at = 0.74, place = "charge" },
				{ at = 0.92, place = "handguard" },
			},
			carry = { 0.158, 0.464 },
			charge = { 0.65, 0.71, 0.74 },
			sounds = {
				{ at = 0.15, name = "magOut" },
				{ at = 0.455, name = "magIn" },
				{ at = 0.65, name = "chamberBack" },
				{ at = 0.735, name = "chamberForward" },
			},
			bumps = {
				{ at = 0.158, turn = Vector3.new(-25, 0, 10) },
				{ at = 0.464, turn = Vector3.new(55, 0, -25) },
				{ at = 0.72, turn = Vector3.new(-30, 20, 30) },
			},
		},
		jam = jam,
	},
}

return reloads
