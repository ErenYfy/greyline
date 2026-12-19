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

-- Rig point -> attachment name on the Handle. Every Mount_<slot> point passes
-- through under its own name too (see attachmentName).
local attachments: { [string]: string } = {
	Muzzle = "Muzzle",
	PistolGrip = "RightGrip",
	Handguard = "LeftGrip",
	-- Detail rework (optional): centre of the magazine well opening (mag seat
	-- and support hand during the swap) and the ejection port centre (casings).
	MagWell = "MagWell",
	Port = "Port",
}
WeaponArt.ATTACHMENTS = attachments

local function isMount(key: string): boolean
	return string.match(key, "^Mount_.+") ~= nil
end

-- The Handle attachment a weapon rig point becomes, or nil (sight points,
-- Trigger: used for placement only).
function WeaponArt.attachmentName(key: string): string?
	return attachments[key] or (if isMount(key) then key else nil)
end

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
	ActionRelease = { color = { 28, 28, 30 }, material = "Metal" },
}
WeaponArt.LOOKS = looks
local defaultLook: PartLook = { color = { 36, 37, 39 }, material = "Metal" }
WeaponArt.DEFAULT_LOOK = defaultLook

-- Material suffix of a "<Role>_<Mat>" mesh name -> look, for names not listed
-- in LOOKS (no suffix = dark steel, DEFAULT_LOOK).
local suffixLooks: { [string]: PartLook } = {
	Wood = { color = { 96, 64, 40 }, material = "Wood" },
	Poly = { color = { 32, 32, 34 }, material = "SmoothPlastic" },
	Rubber = { color = { 24, 24, 25 }, material = "Rubber" },
	Olive = { color = { 76, 80, 54 }, material = "SmoothPlastic" },
	Tan = { color = { 150, 128, 96 }, material = "SmoothPlastic" },
}
WeaponArt.SUFFIX_LOOKS = suffixLooks

-- The flat look for a mesh: its exact name in LOOKS, else its material
-- suffix ("Handguard_Wood", "Stock_Poly_Rear"), else DEFAULT_LOOK. AssetRig
-- only applies it to untextured parts (no SurfaceAppearance or TextureID).
function WeaponArt.lookOf(name: string): PartLook
	local exact = looks[name]
	if exact ~= nil then
		return exact
	end
	for suffix in string.gmatch(name, "_(%a+)") do
		local l = suffixLooks[suffix]
		if l ~= nil then
			return l
		end
	end
	return defaultLook
end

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
	vk74_stray = {
		bboxMin = { -0.37, -0.0534, -0.243 },
		bboxMax = { 0.57, 0.0316, 0.054 },
		points = {
			RearAperture = { 0.094, 0, 0.043 },
			FrontPost = { 0.466, 0, 0.043 },
			Muzzle = { 0.57, 0, 0 },
			PistolGrip = { -0.065, 0, -0.098 },
			Handguard = { 0.235, 0, -0.028 },
			Trigger = { 0.002, 0, -0.055 },
			Mount_dustcover = { 0, 0, 0.007 },
			Mount_mount = { -0.052, 0.024, -0.02 },
			Mount_muzzle = { 0.49, 0, 0 },
			Mount_gastube = { 0.16, 0, 0.024 },
			Mount_handguard = { 0.12, 0, 0 },
			Mount_pistolgrip = { -0.042, 0, -0.043 },
			Mount_stock = { -0.12, 0, -0.023 },
			MagWell = { 0.078, 0, -0.043 },
		},
		groups = {
			DustCover = "dustcover",
			GasTube_Poly = "gastube",
			Handguard_Poly = "handguard",
			Grip_Poly = "pistolgrip",
			Stock_Poly = "stock",
			Brake = "muzzleDevice",
			Muzzle = "muzzleDevice",
		},
	},
	t9_hornet = {
		bboxMin = { -0.3508, -0.0235, -0.175 },
		bboxMax = { 0.33, 0.0405, 0.108 },
		points = {
			RearAperture = { -0.09, 0, 0.094 },
			FrontPost = { 0.287, 0, 0.094 },
			Muzzle = { 0.33, 0, 0.05 },
			PistolGrip = { -0.062, 0, -0.043 },
			Handguard = { 0.198, 0, 0.022 },
			Trigger = { -0.002, 0, 0 },
			Mount_mount = { -0.003, 0, 0.066 },
			Mount_muzzle = { 0.313, 0, 0.05 },
			Mount_handguard = { 0.118, 0, 0.04 },
			Mount_stock = { -0.11, 0, 0.05 },
			MagWell = { 0.065, 0, -0.015 },
		},
		groups = {
			Handguard_Poly = "handguard",
			Stock_Poly = "stock",
		},
	},
	p9c_ember = {
		bboxMin = { -0.074, -0.0175, -0.091 },
		bboxMax = { 0.106, 0.0175, 0.0485 },
		points = {
			RearAperture = { -0.06, 0, 0.0485 },
			FrontPost = { 0.092, 0, 0.0485 },
			Muzzle = { 0.106, 0, 0.034 },
			PistolGrip = { -0.042, 0, -0.04 },
			Handguard = { 0.0324, 0, -0.004 },
			Trigger = { 0.003, 0, 0 },
			Mount_optic = { -0.019, 0, 0.043 },
			Mount_barrel = { 0.016, 0, 0.034 },
			Mount_tactical = { 0.069, 0, 0.002 },
			MagWell = { -0.051, 0, -0.079 },
			Port = { 0.03, -0.013, 0.035 },
		},
		groups = {
			Barrel = "barrel",
			Muzzle = "barrel",
		},
	},
	vk47_bastion = {
		bboxMin = { -0.37, -0.0534, -0.283 },
		bboxMax = { 0.5094, 0.0316, 0.054 },
		points = {
			RearAperture = { 0.094, 0, 0.043 },
			FrontPost = { 0.436, 0, 0.043 },
			Muzzle = { 0.501, 0, 0 },
			PistolGrip = { -0.065, 0, -0.098 },
			Handguard = { 0.235, 0, -0.029 },
			Trigger = { 0.002, 0, -0.055 },
			Mount_dustcover = { 0, 0, 0.007 },
			Mount_mount = { -0.052, 0.024, -0.02 },
			Mount_muzzle = { 0.46, 0, 0 },
			Mount_gastube = { 0.16, 0, 0.024 },
			Mount_handguard = { 0.12, 0, 0 },
			Mount_pistolgrip = { -0.042, 0, -0.043 },
			Mount_stock = { -0.12, 0, -0.023 },
			MagWell = { 0.078, 0, -0.043 },
		},
		groups = {
			DustCover = "dustcover",
			GasTube_Poly = "gastube",
			Handguard_Wood = "handguard",
			Grip_Poly = "pistolgrip",
			Stock_Wood = "stock",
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
	hg_vk_poly = {
		bboxMin = { 0, -0.022, -0.032 },
		bboxMax = { 0.23, 0.022, 0.009 },
		points = {
			Mount = { 0, 0, 0 },
			LeftGrip = { 0.115, 0, -0.028 },
		},
	},
	mount_claw_hornet = {
		bboxMin = { -0.06, -0.0225, -0.028 },
		bboxMax = { 0.06, 0.018, 0.022 },
		points = {
			Mount = { 0, 0, 0 },
			Mount_optic = { 0, 0, 0.022 },
		},
	},
	stock_vk_poly = {
		bboxMin = { -0.25, -0.02, -0.092 },
		bboxMax = { 0, 0.0316, 0.023 },
		points = {
			Mount = { 0, 0, 0 },
			Mount_buttpad = { -0.25, 0, -0.037 },
		},
	},
	barrel_p9c_thread = {
		bboxMin = { 0, -0.0125, -0.0069 },
		bboxMax = { 0.105, 0.0085, 0.0085 },
		points = {
			Mount = { 0, 0, 0 },
			Muzzle = { 0.105, 0, 0 },
			Mount_muzzle = { 0.105, 0, 0 },
		},
	},
	hg_vk_wood = {
		bboxMin = { 0, -0.022, -0.032 },
		bboxMax = { 0.23, 0.022, 0.008 },
		points = {
			Mount = { 0, 0, 0 },
			LeftGrip = { 0.115, 0, -0.029 },
		},
	},
	optic_dot_closed = {
		bboxMin = { -0.0225, -0.016, 0 },
		bboxMax = { 0.0225, 0.015, 0.0311 },
		points = {
			Mount = { 0, 0, 0 },
			EyeRear = { -0.001, 0, 0.017 },
			EyeFront = { 0.001, 0, 0.017 },
		},
	},
	stock_vk_wood = {
		bboxMin = { -0.25, -0.02, -0.0917 },
		bboxMax = { 0, 0.0316, 0.0238 },
		points = {
			Mount = { 0, 0, 0 },
			Mount_buttpad = { -0.25, 0, -0.037 },
		},
	},
}

-- Spare magazine art (ReplicatedStorage.Assets.Mags.<magId>), from
-- art/mags/<id>/rig.json. Origin and Mount = centre of the feed lips, body
-- hanging -Z, front towards +X. AssetRig rigs them like parts (a "Base" with a
-- "Mount" attachment); nothing draws them yet (the factory magazine is the
-- weapon's own "Magazine" mesh).
local magRigs: { [string]: Rig } = {
	mag_t9_15 = {
		bboxMin = { -0.017, -0.012, -0.12 },
		bboxMax = { 0.0242, 0.012, 0 },
		points = {
			Mount = { 0, 0, 0 },
		},
	},
	mag_t9_30 = {
		bboxMin = { -0.017, -0.012, -0.22 },
		bboxMax = { 0.0548, 0.012, 0 },
		points = {
			Mount = { 0, 0, 0 },
		},
	},
	mag_t9_50 = {
		bboxMin = { -0.0548, -0.031, -0.1798 },
		bboxMax = { 0.0548, 0.031, 0 },
		points = {
			Mount = { 0, 0, 0 },
		},
	},
	mag_vk74_30 = {
		bboxMin = { -0.038, -0.014, -0.223 },
		bboxMax = { 0.0842, 0.014, 0 },
		points = {
			Mount = { 0, 0, 0 },
		},
	},
	mag_vk74_45 = {
		bboxMin = { -0.038, -0.014, -0.293 },
		bboxMax = { 0.1148, 0.014, 0 },
		points = {
			Mount = { 0, 0, 0 },
		},
	},
	mag_p9_12 = {
		bboxMin = { -0.019, -0.0145, -0.1 },
		bboxMax = { 0.024, 0.0145, 0 },
		points = {
			Mount = { 0, 0, 0 },
		},
	},
	mag_p9_33 = {
		bboxMin = { -0.015, -0.0115, -0.25 },
		bboxMax = { 0.0319, 0.0115, 0 },
		points = {
			Mount = { 0, 0, 0 },
		},
	},
	mag_vk47_30 = {
		bboxMin = { -0.038, -0.015, -0.263 },
		bboxMax = { 0.1354, 0.015, 0 },
		points = {
			Mount = { 0, 0, 0 },
		},
	},
	mag_vk47_40 = {
		bboxMin = { -0.038, -0.015, -0.333 },
		bboxMax = { 0.1791, 0.015, 0 },
		points = {
			Mount = { 0, 0, 0 },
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

-- The attachment a part rig point becomes on its "Base", or nil. Child slot
-- seats (Mount_rail_top, Mount_muzzle, Mount_buttpad, ...) pass through under
-- their own names, so parts on parts snap to this part, not the weapon.
-- "Mount" itself is made separately (it is the Base's own frame).
function WeaponArt.modAttachmentName(key: string): string?
	return modAttachments[key] or (if isMount(key) then key else nil)
end

-- Factory parts the weapon art leaves out, drawn like any fitted part.
local factoryNotInArt: { [string]: boolean } = {
	optic_ridge_6x = true, -- the B-338 model has no scope
	optic_gale_ring = true, -- the PDW-57 ring sight is drawn as a part
}
WeaponArt.FACTORY_NOT_IN_ART = factoryNotInArt

-- The weapon art "Group" that holds the factory part of slot `path` (slot name
-- `slotName`): rig.json names the muzzle slot "muzzleDevice" and the iron
-- sights "irons", every other slot by its path.
function WeaponArt.groupFor(path: string, slotName: string): string
	if slotName == "muzzle" then
		return "muzzleDevice"
	elseif slotName == "irons" then
		return "irons"
	end
	return path
end

-- Whether a part's own Mods art is skipped because the weapon art already
-- shows it: the slot (and every slot above it) still holds its factory part
-- (`factory`) and the weapon art has pieces in that slot's group (`groups`:
-- the Group attributes found on the weapon model).
function WeaponArt.bakedInWeapon(
	partId: string,
	factory: boolean,
	path: string,
	slotName: string,
	groups: { [string]: boolean }
): boolean
	if not factory or factoryNotInArt[partId] then
		return false
	end
	return groups[WeaponArt.groupFor(path, slotName)] == true
end

function WeaponArt.getMod(partId: string): Rig?
	return modRigs[partId]
end

function WeaponArt.getMag(magId: string): Rig?
	return magRigs[magId]
end

function WeaponArt.get(itemId: string): Rig?
	return rigs[itemId]
end

local function sortedKeys(t: { [string]: Rig }): { string }
	local out: { string } = {}
	for id in t do
		table.insert(out, id)
	end
	table.sort(out)
	return out
end

-- Every weapon / part / magazine id with a rig, sorted.
function WeaponArt.weaponIds(): { string }
	return sortedKeys(rigs)
end

function WeaponArt.modIds(): { string }
	return sortedKeys(modRigs)
end

function WeaponArt.magIds(): { string }
	return sortedKeys(magRigs)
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
