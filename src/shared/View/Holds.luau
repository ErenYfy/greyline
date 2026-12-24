--!strict
-- How each kind of gun is held in first person. One entry serves every gun of
-- that kind: positions are for the pistol grip and the gun's own points do the
-- rest. Camera space in studs: +X right, +Y up, -Z forward.
export type Arm = { shoulder: Vector3, pole: Vector3 }

export type Pose = {
	grip: Vector3, -- where the pistol grip sits
	turn: Vector3, -- pitch, yaw, roll in degrees, on top of pointing at the middle of the view
}

export type Hold = {
	hip: Pose,
	sprint: Pose,
	reload: Pose,
	wall: Pose, -- muzzle against something
	eyeRelief: number, -- eye to rear sight while aiming
	support: Vector3, -- the arm's end, measured from the handguard point
	right: Arm,
	left: Arm,
	leftAimed: Arm,
}

local holds: { [string]: Hold } = {
	rifle = {
		hip = { grip = Vector3.new(0.37, -0.75, -0.76), turn = Vector3.new(0, 0, 0) },
		sprint = { grip = Vector3.new(0.26, -1.06, -0.80), turn = Vector3.new(4, 48, -12) },
		reload = { grip = Vector3.new(0.50, -0.64, -0.88), turn = Vector3.new(13, 12, -38) },
		wall = { grip = Vector3.new(0.46, -0.92, -0.62), turn = Vector3.new(38, 14, -18) },
		eyeRelief = 0.46,
		support = Vector3.new(-0.13, -0.10, 0.02),
		right = { shoulder = Vector3.new(0.95, -1.35, 0.35), pole = Vector3.new(0.7, -1, 0.2) },
		left = { shoulder = Vector3.new(-0.55, -1.75, -0.15), pole = Vector3.new(-0.35, -1, 0.1) },
		leftAimed = { shoulder = Vector3.new(-0.75, -1.65, -0.2), pole = Vector3.new(-0.5, -1, 0.1) },
	},
}

return holds
