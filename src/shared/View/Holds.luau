--!strict
-- How each kind of gun is held in first person. One entry serves every gun of
-- that kind: positions are for the pistol grip and the gun's own points do the
-- rest. Camera space in studs: +X right, +Y up, -Z forward.
-- `back` is where the back of the hand looks, if not at the eye (ArmPose.UP).
export type Arm = { shoulder: Vector3, pole: Vector3, back: Vector3? }

export type Pose = {
	grip: Vector3, -- where the pistol grip sits
	turn: Vector3, -- pitch, yaw, roll in degrees, on top of pointing at the middle of the view
}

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
	loading: { right: Arm, left: Arm, trigger: Vector3 }?,
}

local holds: { [string]: Hold } = {
	rifle = {
		hip = { grip = Vector3.new(0.37, -0.75, -0.76), turn = Vector3.new(0, 0, 0) },
		sprint = { grip = Vector3.new(0.26, -1.06, -0.80), turn = Vector3.new(4, 48, -12) },
		reload = { grip = Vector3.new(0.50, -0.64, -0.88), turn = Vector3.new(13, 12, -38) },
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
				shoulder = Vector3.new(0.95, -1, 0.5),
				pole = Vector3.new(0.3, -1, 0),
				back = Vector3.new(0, 1, 0.2),
			},
			left = { shoulder = Vector3.new(-0.55, -1.75, -0.15), pole = Vector3.new(-0.35, -1, 0.1) },
		},
	},
	pistol = {
		-- Near the middle: far to the side it looks turned left, though it points at
		-- the middle of the view. Any closer and the gloves are all one sees.
		hip = { grip = Vector3.new(0.27, -0.69, -1.13), turn = Vector3.new(0, 0, 0) },
		sprint = { grip = Vector3.new(0.22, -0.98, -1.05), turn = Vector3.new(-18, 24, 0) },
		-- Pointing across the view: its left side shows past the hand that holds it.
		reload = { grip = Vector3.new(0.36, -0.28, -1.25), turn = Vector3.new(26, 55, -30) },
		wall = { grip = Vector3.new(0.30, -0.80, -0.95), turn = Vector3.new(40, 8, 0) },
		away = { grip = Vector3.new(0.62, -2.3, -0.35), turn = Vector3.new(-62, -8, 6) },
		eyeRelief = 1.2,
		-- The hands close in from both sides, low enough for the grip to show between
		-- them, and the eye looks down on their backs.
		trigger = Vector3.new(0.1, -0.08, -0.13),
		support = Vector3.new(-0.17, -0.12, -0.05),
		-- Most of it is in the grip: the palm pushes the foot.
		magazine = Vector3.new(0, 0, -0.08),
		right = {
			shoulder = Vector3.new(1.15, -0.9, 0.5),
			pole = Vector3.new(0.1, -1, 0),
			back = Vector3.yAxis,
		},
		left = {
			shoulder = Vector3.new(-0.5, -1.02, 0.5),
			pole = Vector3.new(0.2, -1, 0),
			back = Vector3.yAxis,
		},
		leftAimed = {
			shoulder = Vector3.new(-0.8, -0.85, 0.55),
			pole = Vector3.new(0.1, -1, 0),
			back = Vector3.yAxis,
		},
		rightAimed = {
			shoulder = Vector3.new(0.6, -0.8, 0.6),
			pole = Vector3.new(0.1, -1, 0),
			back = Vector3.yAxis,
		},
		loading = {
			trigger = Vector3.new(0.04, -0.02, -0.12),
			right = { shoulder = Vector3.new(1.05, -1.8, -0.1), pole = Vector3.new(0.7, -1, 0.2) },
			left = { shoulder = Vector3.new(-1.15, -1.45, -0.4), pole = Vector3.new(-1, -0.6, 0.1) },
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

return holds
