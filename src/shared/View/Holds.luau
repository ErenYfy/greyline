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
	-- With a stock: grip to butt the poses are for. A longer gun is held further
	-- out, so the butt stays in the shoulder.
	pull: number?,
	-- Eye to rear sight while aiming. With a stock it's to the butt, because the
	-- cheek is on the stock and the sight wherever the gun has it.
	eyeRelief: number,
	support: Vector3, -- the arm's end, measured from the point below
	supportAt: string, -- the point of the gun the other hand holds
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
		pull = 0.86,
		eyeRelief = 0.479,
		support = Vector3.new(-0.13, -0.10, 0.02),
		supportAt = "Handguard",
		right = { shoulder = Vector3.new(0.95, -1.35, 0.35), pole = Vector3.new(0.7, -1, 0.2) },
		left = { shoulder = Vector3.new(-0.55, -1.75, -0.15), pole = Vector3.new(-0.35, -1, 0.1) },
		leftAimed = { shoulder = Vector3.new(-0.75, -1.65, -0.2), pole = Vector3.new(-0.5, -1, 0.1) },
	},
	pistol = {
		hip = { grip = Vector3.new(0.24, -0.62, -1.35), turn = Vector3.new(0, 0, 0) },
		sprint = { grip = Vector3.new(0.22, -0.98, -1.05), turn = Vector3.new(-18, 24, 0) },
		reload = { grip = Vector3.new(0.30, -0.50, -1.15), turn = Vector3.new(18, 10, -18) },
		wall = { grip = Vector3.new(0.30, -0.80, -0.95), turn = Vector3.new(40, 8, 0) },
		eyeRelief = 1.55,
		support = Vector3.new(-0.16, -0.06, -0.06),
		supportAt = "PistolGrip",
		right = { shoulder = Vector3.new(0.95, -1.35, 0.15), pole = Vector3.new(0.7, -1, 0.2) },
		left = { shoulder = Vector3.new(-0.75, -1.45, 0.05), pole = Vector3.new(-0.5, -1, 0.1) },
		leftAimed = { shoulder = Vector3.new(-0.85, -1.4, 0.05), pole = Vector3.new(-0.6, -1, 0.1) },
	},
}

return holds
