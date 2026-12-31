--!strict
-- The one body everybody plays as: Roblox's plain blocky R15. All worn gear is
-- modelled around these blocks.
local Soldier = {}

Soldier.SKIN = Color3.fromRGB(201, 160, 130)

-- Studs. Every spawned body must have exactly these parts.
Soldier.SIZES = {
	Head = Vector3.new(1.2, 1.2, 1.2),
	UpperTorso = Vector3.new(2, 1.6, 1),
	LowerTorso = Vector3.new(2, 0.4, 1),
	LeftUpperArm = Vector3.new(1, 1.169, 1),
	RightUpperArm = Vector3.new(1, 1.169, 1),
	LeftLowerArm = Vector3.new(1, 1.052, 1),
	RightLowerArm = Vector3.new(1, 1.052, 1),
	LeftHand = Vector3.new(1, 0.3, 1),
	RightHand = Vector3.new(1, 0.3, 1),
	LeftUpperLeg = Vector3.new(1, 1.217, 1),
	RightUpperLeg = Vector3.new(1, 1.217, 1),
	LeftLowerLeg = Vector3.new(1, 1.193, 1),
	RightLowerLeg = Vector3.new(1, 1.193, 1),
	LeftFoot = Vector3.new(1, 0.3, 1),
	RightFoot = Vector3.new(1, 0.3, 1),
} :: { [string]: Vector3 }

-- Centres of the parts when standing still, from the centre of the upper torso.
Soldier.STANDING = {
	Head = Vector3.new(0, 1.4, 0),
	UpperTorso = Vector3.new(0, 0, 0),
	LowerTorso = Vector3.new(0, -1, 0),
	LeftUpperArm = Vector3.new(-1.5, 0.169, 0),
	RightUpperArm = Vector3.new(1.5, 0.169, 0),
	LeftLowerArm = Vector3.new(-1.5, -0.424, 0),
	RightLowerArm = Vector3.new(1.5, -0.424, 0),
	LeftHand = Vector3.new(-1.5, -1.05, 0),
	RightHand = Vector3.new(1.5, -1.05, 0),
	LeftUpperLeg = Vector3.new(-0.5, -1.621, 0),
	RightUpperLeg = Vector3.new(0.5, -1.621, 0),
	LeftLowerLeg = Vector3.new(-0.5, -2.401, 0),
	RightLowerLeg = Vector3.new(0.5, -2.401, 0),
	LeftFoot = Vector3.new(-0.5, -3.05, 0),
	RightFoot = Vector3.new(0.5, -3.05, 0),
} :: { [string]: Vector3 }

return Soldier
