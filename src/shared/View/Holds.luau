--!strict
-- How each kind of gun is held in first person. One entry serves every gun of
-- that kind: positions are for the pistol grip and the gun's own points do the
-- rest. Camera space in studs: +X right, +Y up, -Z forward.
-- `back` is where the back of the hand looks, if not at the eye (ArmPose.UP).
-- `wide` is how thick the arm is, if not as usual (ArmPose.WIDTH).
export type Arm = { shoulder: Vector3, pole: Vector3, back: Vector3?, wide: number? }

export type Pose = {
	grip: Vector3, -- where the pistol grip sits
	turn: Vector3, -- pitch, yaw, roll in degrees, on top of pointing at the middle of the view
}

export type Loading = { right: Arm, left: Arm, trigger: Vector3 }

export type Hold = {
	hip: Pose,
	sprint: Pose,
	reload: Pose,
	wall: Pose, -- muzzle against something
	away: Pose, -- just out of sight: slung, or down at the holster
	-- With a stock: grip to butt the poses are for. A longer gun is held further
	-- out, so the butt stays in the shoulder.
	pull: number?,
	-- Eye to rear sight while aiming. With a stock it's to the butt, because the
	-- cheek is on the stock and the sight wherever the gun has it.
	eyeRelief: number,
	-- How far ahead of the grip the other hand goes at most, or its arm wouldn't
	-- reach. Without one it closes around the grip too.
	reach: number?,
	-- The firing hand's end from the grip point, if not the usual (GunPose).
	trigger: Vector3?,
	support: Vector3, -- the arm's end, from the underside of the gun there, or from the grip
	magazine: Vector3, -- the same, from the left side of the magazine's foot
	right: Arm,
	left: Arm,
	leftAimed: Arm,
	rightAimed: Arm?,
	-- While loading: elbows out where the arms would hide a small gun.
	loading: Loading?,
}

-- For guns whose magazine or rounds the hands would hide in their kind's usual pose.
export type Load = { pose: Pose, arms: Loading }

local holds: { [string]: Hold } = {
	rifle = {
		hip = { grip = Vector3.new(0.37, -0.75, -0.76), turn = Vector3.new(0, 0, 0) },
		sprint = { grip = Vector3.new(0.26, -1.06, -0.80), turn = Vector3.new(4, 48, -12) },
		-- As in BRM5: muzzle up, top leaning away, and the arm comes in from the side.
		reload = { grip = Vector3.new(0.44, -0.71, -0.82), turn = Vector3.new(19, 0, -34) },
		wall = { grip = Vector3.new(0.46, -0.92, -0.62), turn = Vector3.new(38, 14, -18) },
		away = { grip = Vector3.new(0.30, -2.55, -0.35), turn = Vector3.new(-32, 30, -14) },
		pull = 0.86,
		eyeRelief = 0.479,
		reach = 0.98,
		support = Vector3.new(-0.07, -0.02, 0.02),
		magazine = Vector3.new(-0.05, 0.055, 0.02),
		right = { shoulder = Vector3.new(0.95, -1.35, 0.35), pole = Vector3.new(0.7, -1, 0.2) },
		left = { shoulder = Vector3.new(-0.55, -1.75, -0.15), pole = Vector3.new(-0.35, -1, 0.1) },
		leftAimed = { shoulder = Vector3.new(-0.75, -1.65, -0.2), pole = Vector3.new(-0.5, -1, 0.1) },
		-- The gun is turned up then, and from below the arm would show its blunt end.
		loading = {
			trigger = Vector3.new(-0.05, -0.02, -0.1),
			right = {
				shoulder = Vector3.new(0.95, -1, 0.44),
				pole = Vector3.new(0.3, -1, 0),
				back = Vector3.new(0, 1, 0.2),
			},
			left = {
				shoulder = Vector3.new(-1.1, -1.1, -0.52),
				pole = Vector3.new(-0.7, -1, 0.1),
				back = Vector3.new(-0.3, 1, 0),
			},
		},
	},
	pistol = {
		-- Near the middle: far to the side it looks turned left, though it points at
		-- the middle of the view. Its top leans away a little, so the grip and the hands
		-- around it show: from straight above the gloves were two flat slabs.
		hip = { grip = Vector3.new(0.4, -0.68, -1.24), turn = Vector3.new(0, 0, -11) },
		sprint = { grip = Vector3.new(0.3, -0.86, -1.2), turn = Vector3.new(-18, 24, 0) },
		-- Pointing across the view and lying over, with that arm coming in from the side: its
		-- foot and the magazine on the way to it show past the hand that holds it.
		reload = { grip = Vector3.new(0.36, -0.16, -1.2), turn = Vector3.new(30, 34, -48) },
		wall = { grip = Vector3.new(0.30, -0.80, -0.95), turn = Vector3.new(40, 8, 0) },
		away = { grip = Vector3.new(0.62, -2.3, -0.35), turn = Vector3.new(-62, -8, 6) },
		eyeRelief = 1.5,
		-- Both hands close around the grip from the sides, under the slide. The arms are
		-- slimmer than on a long gun, or the gloves are all one sees.
		trigger = Vector3.new(0.09, 0.05, -0.15),
		support = Vector3.new(-0.12, 0, -0.08),
		-- Most of it is in the grip: the palm pushes the foot.
		magazine = Vector3.new(0, -0.08, -0.04),
		right = {
			shoulder = Vector3.new(0.85, -0.95, 0.5),
			pole = Vector3.new(0, -1, 0),
			back = Vector3.yAxis,
			wide = 0.3,
		},
		left = {
			shoulder = Vector3.new(-0.4, -1.15, 0.4),
			pole = Vector3.new(0, -1, 0),
			back = Vector3.yAxis,
			wide = 0.3,
		},
		leftAimed = {
			shoulder = Vector3.new(-0.6, -0.5, 0.4),
			pole = Vector3.new(0, -1, 0),
			back = Vector3.yAxis,
			wide = 0.3,
		},
		rightAimed = {
			shoulder = Vector3.new(0.36, -0.5, 0.35),
			pole = Vector3.new(0, -1, 0),
			back = Vector3.yAxis,
			wide = 0.3,
		},
		loading = {
			trigger = Vector3.new(0.13, 0, -0.06),
			right = { shoulder = Vector3.new(1.2, -0.9, 0.3), pole = Vector3.new(1, -0.5, 0), wide = 0.3 },
			left = { shoulder = Vector3.new(-0.7, -1.5, -0.1), pole = Vector3.new(-0.4, -1, 0.1), wide = 0.3 },
		},
	},
}

-- The hand that works a pump has to be on it, so that shoulder goes along.
local pump = table.clone(holds.rifle)
pump.reach = 1.8
pump.left = { shoulder = Vector3.new(-0.45, -1.55, -0.75), pole = Vector3.new(-0.35, -1, 0.1) }
pump.leftAimed = { shoulder = Vector3.new(-0.6, -1.45, -0.8), pole = Vector3.new(-0.5, -1, 0.1) }
if pump.loading then
	pump.loading = table.clone(pump.loading)
	pump.loading.left = pump.left
end
holds.pump = pump

-- A gun so short that both hands are right under it: held higher, leaning away, and
-- the other arm comes from the side, or it seems to float.
local pdw = table.clone(holds.rifle)
pdw.hip = { grip = Vector3.new(0.4, -0.6, -0.95), turn = Vector3.new(0, 0, -10) }
pdw.support = Vector3.new(-0.11, 0.04, -0.05)
pdw.left = { shoulder = Vector3.new(-0.9, -1.4, 0.1), pole = Vector3.new(-0.35, -1, 0.1) }
holds.pdw = pdw

-- By the way it is loaded (Guns/Drills), or by where the magazine is (GunPose.holdOf).
local loads: { [string]: Load } = {
	-- Bullpups: the hand on the grip comes from below, so it is ahead of the magazine.
	behind = {
		pose = { grip = Vector3.new(0.3, -0.25, -1.25), turn = Vector3.new(0, -20, -80) },
		arms = {
			trigger = Vector3.new(-0.05, -0.02, -0.1),
			right = { shoulder = Vector3.new(0.9, -1.8, -0.4), pole = Vector3.new(0.5, -1, 0) },
			left = {
				shoulder = Vector3.new(-1.1, -1.1, -0.52),
				pole = Vector3.new(-0.7, -1, 0.1),
				back = Vector3.new(-0.3, 1, 0),
			},
		},
	},
	-- The magazine goes into the grip, past the hand around it.
	inGrip = {
		pose = { grip = Vector3.new(0.35, -0.15, -1.2), turn = Vector3.new(35, -10, -60) },
		arms = {
			trigger = Vector3.new(-0.05, -0.02, -0.1),
			right = { shoulder = Vector3.new(0.9, -1.8, -0.4), pole = Vector3.new(0.5, -1, 0) },
			left = {
				shoulder = Vector3.new(-1.1, -1.1, -0.52),
				pole = Vector3.new(-0.7, -1, 0.1),
				back = Vector3.new(-0.3, 1, 0),
			},
		},
	},
	-- The rounds go in from behind, in plain sight; the palm on the rod comes from the side.
	cylinder = {
		pose = { grip = Vector3.new(0.42, -0.36, -1.22), turn = Vector3.new(32, 38, -26) },
		arms = {
			trigger = Vector3.new(0.13, 0.06, -0.12),
			right = { shoulder = Vector3.new(0.85, -1.3, 0.5), pole = Vector3.new(0.3, -1, 0), wide = 0.3 },
			left = { shoulder = Vector3.new(-0.7, -1.7, -1.6), pole = Vector3.new(-0.4, -1, 0.1), wide = 0.3 },
		},
	},
	-- The barrels' ends look at the eye, and the hand comes from the left of them.
	breakOpen = {
		pose = { grip = Vector3.new(0.44, -0.6, -0.9), turn = Vector3.new(30, 0, 10) },
		arms = {
			trigger = Vector3.new(-0.05, -0.02, -0.1),
			right = {
				shoulder = Vector3.new(0.95, -1, 0.44),
				pole = Vector3.new(0.3, -1, 0),
				back = Vector3.new(0, 1, 0.2),
			},
			left = {
				shoulder = Vector3.new(-1.5, -1.1, -1.2),
				pole = Vector3.new(-0.3, -1, 0),
				back = Vector3.new(0, 1, 0.2),
			},
		},
	},
	-- Its magazine lies on top: the hand carries it from below.
	topMagazine = {
		pose = { grip = Vector3.new(0.35, -0.7, -1.1), turn = Vector3.new(5, 30, 20) },
		arms = {
			trigger = Vector3.new(-0.05, -0.02, -0.1),
			right = {
				shoulder = Vector3.new(0.95, -1, 0.44),
				pole = Vector3.new(0.3, -1, 0),
				back = Vector3.new(0, 1, 0.2),
			},
			left = {
				shoulder = Vector3.new(-0.9, -1.5, -0.9),
				pole = Vector3.new(-0.5, -1, 0),
				back = Vector3.new(0, 1, 0.2),
			},
		},
	},
}

return { kinds = holds, loads = loads }
