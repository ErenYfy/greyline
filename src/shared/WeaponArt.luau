--!strict
-- How to rig imported gun meshes. Pure data module.
--
-- Art arrives as a plain imported Model (MeshParts named after the Blender
-- objects) under ReplicatedStorage.Assets.Weapons.<itemId>. AssetRig scales it
-- to real size, colours each part, adds an invisible "Handle" at the trigger
-- and the attachments GunModel expects.
--
-- Numbers come from each gun's art/weapons/<id>/rig.json, measured in Blender:
-- metres, +X towards the muzzle, +Z up, +Y to the gun's left. Points are
-- mapped through the bounding box, so the import's own scale and axes don't
-- matter. The sight line runs from RearAperture to FrontPost.

export type Vec = { number } -- x, y, z in Blender metres

export type Rig = {
	bboxMin: Vec,
	bboxMax: Vec,
	points: { [string]: Vec },
	-- Optional (rig.json "groups"): factory-part mesh name -> slot path that
	-- hides it. AssetRig sets it as the mesh's "Group" attribute when the
	-- import didn't carry one.
	groups: { [string]: string }?,
}

export type PartLook = {
	color: { number }, -- RGB 0-255
	material: string, -- Enum.Material name
}

local WeaponArt = {}

WeaponArt.STUDS_PER_METRE = 3.57

-- Rig point -> attachment name on the Handle.
local attachments: { [string]: string } = {
	Muzzle = "Muzzle",
	PistolGrip = "RightGrip",
	Handguard = "LeftGrip",
	Mount_optic = "Mount_optic",
	Mount_muzzle = "Mount_muzzle",
	Mount_grip = "Mount_grip",
	Mount_stock = "Mount_stock",
	Mount_handguard = "Mount_handguard",
	Mount_tactical = "Mount_tactical",
	-- Detail rework (optional): centre of the magazine well opening (mag seat
	-- and support hand during the swap) and the ejection port centre (casings).
	MagWell = "MagWell",
	Port = "Port",
}
WeaponArt.ATTACHMENTS = attachments

local looks: { [string]: PartLook } = {
	Receiver = { color = { 34, 35, 37 }, material = "Metal" },
	Magazine = { color = { 44, 45, 47 }, material = "SmoothPlastic" },
	Muzzle = { color = { 40, 40, 42 }, material = "Metal" },
	SightFront = { color = { 28, 28, 30 }, material = "Metal" },
	SightRear = { color = { 28, 28, 30 }, material = "Metal" },
	ChargingHandle = { color = { 28, 28, 30 }, material = "Metal" },
	Slide = { color = { 30, 31, 33 }, material = "Metal" },
	Bolt = { color = { 52, 53, 55 }, material = "Metal" },
	Pump = { color = { 40, 41, 43 }, material = "SmoothPlastic" },
	-- Detail rework moving parts (textured art keeps its own look).
	BoltCatch = { color = { 28, 28, 30 }, material = "Metal" },
	MagRelease = { color = { 28, 28, 30 }, material = "Metal" },
	Selector = { color = { 28, 28, 30 }, material = "Metal" },
	Trigger = { color = { 28, 28, 30 }, material = "Metal" },
	SlideStop = { color = { 28, 28, 30 }, material = "Metal" },
	BoltHandle = { color = { 30, 31, 33 }, material = "Metal" },
	LoadingPort = { color = { 32, 33, 35 }, material = "Metal" },
}
WeaponArt.LOOKS = looks
local defaultLook: PartLook = { color = { 36, 37, 39 }, material = "Metal" }
WeaponArt.DEFAULT_LOOK = defaultLook

local rigs: { [string]: Rig } = {
	ar556_sentry = {
		bboxMin = { -0.362, -0.0414, -0.1699 },
		bboxMax = { 0.479, 0.0345, 0.1179 },
		points = {
			RearAperture = { -0.056, 0, 0.1104 },
			FrontPost = { 0.37, 0, 0.1104 },
			Muzzle = { 0.479, 0, 0.054 },
			PistolGrip = { -0.0586, 0, -0.053 },
			Handguard = { 0.26, 0, 0.033 },
			Trigger = { 0.004, 0, -0.0015 },
			Mount_optic = { -0.0042, 0, 0.083 },
			Mount_muzzle = { 0.436, 0, 0.054 },
			Mount_grip = { 0.34, 0, 0.033 },
			Mount_stock = { -0.265, 0, 0.054 },
			Mount_handguard = { 0.389, 0, 0.054 },
			Mount_tactical = { 0.301, -0.021, 0.054 },
			MagWell = { 0.0735, 0, -0.0198 },
			Port = { 0.045, -0.017, 0.054 },
		},
		groups = {
			Stock_Poly = "stock",
			Pad_Rubber = "stock",
			Grip_Poly = "pistolgrip",
			Handguard = "handguard",
			Muzzle = "muzzleDevice",
		},
	},
	p9_warden = {
		bboxMin = { -0.072, -0.0175, -0.0853 },
		bboxMax = { 0.122, 0.0175, 0.0485 },
		points = {
			RearAperture = { -0.0531, 0, 0.0485 },
			FrontPost = { 0.1054, 0, 0.0485 },
			Muzzle = { 0.122, 0, 0.034 },
			PistolGrip = { -0.043, 0, -0.0436 },
			Handguard = { 0.0324, 0, -0.004 },
			Trigger = { 0.0011, 0, 0 },
			Mount_optic = { -0.026, 0, 0.043 },
			Mount_muzzle = { 0.1195, 0, 0.034 },
			Mount_grip = { 0.059, 0, 0.002 },
			Mount_stock = { -0.0678, 0, 0.0176 },
			Mount_handguard = { 0.109, 0, 0.0123 },
			Mount_tactical = { 0.089, 0, 0.002 },
			MagWell = { -0.0505, 0, -0.079 },
			Port = { 0.014, -0.0135, 0.0362 },
		},
	},
	k45_bramble = {
		bboxMin = { -0.34, -0.03, -0.168 },
		bboxMax = { 0.26, 0.048, 0.1179 },
		points = {
			RearAperture = { -0.056, 0, 0.1104 },
			FrontPost = { 0.192, 0, 0.1104 },
			Muzzle = { 0.26, 0, 0.054 },
			PistolGrip = { -0.056, 0, -0.056 },
			Handguard = { 0.1673, 0, 0.025 },
			Trigger = { 0.003, 0, -0.0015 },
			Mount_optic = { 0.0049, 0, 0.083 },
			Mount_muzzle = { 0.233, 0, 0.054 },
			Mount_grip = { 0.1876, 0, 0.025 },
			Mount_stock = { -0.106, 0.017, 0.047 },
			Mount_handguard = { 0.216, 0, 0.054 },
			Mount_tactical = { 0.1783, -0.03, 0.046 },
			MagWell = { 0.059, 0, -0.031 },
			Port = { 0.0515, -0.021, 0.0505 },
		},
		groups = {
			Stock_Poly = "stock",
			Buttpad_Rubber = "stock",
			Muzzle = "muzzleDevice",
			SightFront = "irons",
			SightRear = "irons",
		},
	},
	m12_harrow = {
		bboxMin = { -0.367, -0.0264, -0.087 },
		bboxMax = { 0.625, 0.0264, 0.0758 },
		points = {
			RearAperture = { -0.012, 0, 0.072 },
			FrontPost = { 0.598, 0, 0.072 },
			Muzzle = { 0.625, 0, 0.052 },
			PistolGrip = { -0.0935, 0, -0.018 },
			Handguard = { 0.3754, 0, -0.0042 },
			Trigger = { 0.002, 0, 0 },
			Mount_optic = { 0.067, 0, 0.07 },
			Mount_muzzle = { 0.617, 0, 0.052 },
			Mount_grip = { 0.417, 0, -0.0042 },
			Mount_stock = { -0.0425, 0, 0.0385 },
			Mount_handguard = { 0.471, 0, 0.022 },
			Mount_tactical = { 0.5055, -0.0152, 0.037 },
			MagWell = { 0.181, 0, 0.022 },
			Port = { 0.1185, -0.019, 0.0495 },
		},
		groups = {
			Stock_Poly = "stock",
			StockHardware = "stock",
			StockPlate = "stock",
			Buttpad_Rubber = "stock",
			Grip_Rubber = "stock",
		},
	},
	sr308_longrun = {
		bboxMin = { -0.3925, -0.0419, -0.1493 },
		bboxMax = { 0.641, 0.034, 0.1179 },
		points = {
			RearAperture = { -0.056, 0, 0.1104 },
			FrontPost = { 0.484, 0, 0.1104 },
			Muzzle = { 0.641, 0, 0.054 },
			PistolGrip = { -0.0553, 0, -0.053 },
			Handguard = { 0.3695, 0, 0.033 },
			Trigger = { 0.004, 0, -0.0015 },
			Mount_optic = { -0.0042, 0, 0.083 },
			Mount_muzzle = { 0.5832, 0, 0.054 },
			Mount_grip = { 0.4105, 0, 0.033 },
			Mount_stock = { -0.29, 0, 0.054 },
			Mount_handguard = { 0.502, 0, 0.054 },
			Mount_tactical = { 0.4105, -0.021, 0.054 },
			MagWell = { 0.0815, 0, -0.02 },
			Port = { 0.054, -0.017, 0.053 },
		},
		groups = {
			Stock_Poly = "stock",
			Handguard = "handguard",
			Muzzle = "muzzleDevice",
		},
	},
	b338_ridge = {
		bboxMin = { -0.3767, -0.0803, -0.1058 },
		bboxMax = { 0.875, 0.028, 0.0895 },
		points = {
			RearAperture = { -0.0463, 0, 0.125 },
			FrontPost = { 0.1567, 0, 0.125 },
			Muzzle = { 0.875, 0, 0.054 },
			PistolGrip = { -0.0555, 0, -0.0535 },
			Handguard = { 0.3995, 0, 0.029 },
			Trigger = { 0.004, 0, -0.0015 },
			Mount_optic = { 0.0045, 0, 0.085 },
			Mount_muzzle = { 0.785, 0, 0.054 },
			Mount_grip = { 0.4405, 0, 0.029 },
			Mount_stock = { -0.101, 0, 0.037 },
			Mount_handguard = { 0.532, 0, 0.054 },
			Mount_tactical = { 0.441, -0.025, 0.054 },
			MagWell = { 0.0875, 0, -0.013 },
			Port = { 0.068, -0.02, 0.058 },
		},
		groups = {
			Stock_Poly = "stock",
			Muzzle = "muzzleDevice",
		},
	},
}

-- Attachment art (ReplicatedStorage.Assets.Mods.<partId>), from
-- art/mods/<id>/rig.json. Same axes; the Blender origin is the mount point.
-- Points: Mount; EyeRear + EyeFront (optics); Muzzle; LeftGrip; Light; Laser.
local modRigs: { [string]: Rig } = {
	comp_556 = {
		bboxMin = { 0, -0.013, -0.013 },
		bboxMax = { 0.06, 0.013, 0.013 },
		points = {
			Mount = { 0, 0, 0 },
			Muzzle = { 0.06, 0, 0 },
		},
	},
	grip_angle_fin = {
		bboxMin = { -0.054, -0.0141, -0.07 },
		bboxMax = { 0.035, 0.0141, 0 },
		points = {
			Mount = { 0, 0, 0 },
			LeftGrip = { -0.015, 0, -0.04 },
		},
	},
	grip_vert_post = {
		bboxMin = { -0.0175, -0.017, -0.1 },
		bboxMax = { 0.0175, 0.017, 0 },
		points = {
			Mount = { 0, 0, 0 },
			LeftGrip = { 0, 0, -0.055 },
		},
	},
	optic_2x_prism = {
		bboxMin = { -0.05, -0.028, 0 },
		bboxMax = { 0.05, 0.0212, 0.062 },
		points = {
			Mount = { 0, 0, 0 },
			EyeRear = { -0.047, 0, 0.034 },
			EyeFront = { 0.047, 0, 0.034 },
		},
	},
	optic_4x_tube = {
		bboxMin = { -0.14, -0.0238, 0 },
		bboxMax = { 0.14, 0.0225, 0.0628 },
		points = {
			Mount = { 0, 0, 0 },
			EyeRear = { -0.1376, 0, 0.037 },
			EyeFront = { 0.1376, 0, 0.037 },
		},
	},
	optic_8x_long = {
		bboxMin = { -0.19, -0.0309, 0 },
		bboxMax = { 0.19, 0.0309, 0.0828 },
		points = {
			Mount = { 0, 0, 0 },
			EyeRear = { -0.1876, 0, 0.043 },
			EyeFront = { 0.1876, 0, 0.043 },
		},
	},
	optic_holo_box = {
		bboxMin = { -0.045, -0.0247, 0 },
		bboxMax = { 0.045, 0.0247, 0.0558 },
		points = {
			Mount = { 0, 0, 0 },
			EyeRear = { -0.01, 0, 0.037 },
			EyeFront = { -0.008, 0, 0.037 },
		},
	},
	optic_rd_pip = {
		bboxMin = { -0.025, -0.0161, 0 },
		bboxMax = { 0.025, 0.0161, 0.0346 },
		points = {
			Mount = { 0, 0, 0 },
			EyeRear = { 0.011, 0, 0.022 },
			EyeFront = { 0.013, 0, 0.022 },
		},
	},
	optic_ridge_6x = {
		bboxMin = { -0.165, -0.026, 0 },
		bboxMax = { 0.165, 0.026, 0.0718 },
		points = {
			Mount = { 0, 0, 0 },
			EyeRear = { -0.1626, 0, 0.04 },
			EyeFront = { 0.1626, 0, 0.04 },
		},
	},
	supp_308 = {
		bboxMin = { 0, -0.0225, -0.0225 },
		bboxMax = { 0.19, 0.0225, 0.0225 },
		points = {
			Mount = { 0, 0, 0 },
			Muzzle = { 0.19, 0, 0 },
		},
	},
	supp_556 = {
		bboxMin = { 0, -0.019, -0.019 },
		bboxMax = { 0.16, 0.019, 0.019 },
		points = {
			Mount = { 0, 0, 0 },
			Muzzle = { 0.16, 0, 0 },
		},
	},
	supp_9_45 = {
		bboxMin = { 0, -0.0175, -0.0175 },
		bboxMax = { 0.17, 0.0175, 0.0175 },
		points = {
			Mount = { 0, 0, 0 },
			Muzzle = { 0.17, 0, 0 },
		},
	},
	tac_laser = {
		bboxMin = { -0.035, -0.0187, 0 },
		bboxMax = { 0.035, 0.017, 0.031 },
		points = {
			Mount = { 0, 0, 0 },
			Laser = { 0.034, -0.007, 0.018 },
		},
	},
	tac_light = {
		bboxMin = { -0.055, -0.019, 0 },
		bboxMax = { 0.055, 0.019, 0.041 },
		points = {
			Mount = { 0, 0, 0 },
			Light = { 0.051, 0, 0.022 },
		},
	},
}

-- Rig point -> attachment name on a mod's "Mount" part.
local modAttachments: { [string]: string } = {
	Muzzle = "Muzzle",
	LeftGrip = "LeftGrip",
	Light = "Light",
	Laser = "Laser",
}
WeaponArt.MOD_ATTACHMENTS = modAttachments

function WeaponArt.getMod(partId: string): Rig?
	return modRigs[partId]
end

function WeaponArt.get(itemId: string): Rig?
	return rigs[itemId]
end

-- Length of the gun along the barrel, in studs at real size.
function WeaponArt.length(rig: Rig): number
	return (rig.bboxMax[1] - rig.bboxMin[1]) * WeaponArt.STUDS_PER_METRE
end

-- A rig point as (forward, up, right) offsets from the bounding box centre,
-- in studs at real size.
function WeaponArt.offset(rig: Rig, point: Vec): (number, number, number)
	local s = WeaponArt.STUDS_PER_METRE
	local cx = (rig.bboxMin[1] + rig.bboxMax[1]) / 2
	local cy = (rig.bboxMin[2] + rig.bboxMax[2]) / 2
	local cz = (rig.bboxMin[3] + rig.bboxMax[3]) / 2
	return (point[1] - cx) * s, (point[3] - cz) * s, -(point[2] - cy) * s
end

return WeaponArt
