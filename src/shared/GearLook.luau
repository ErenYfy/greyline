--!strict
-- Worn gear on a blocky R15 body: plate carriers, chest rigs, helmets and
-- backpacks built from shaped parts and welded on, so others see what someone
-- carries. Looks only: the parts don't collide, can't be hit and weigh nothing.
-- Shapes are fractions of the body part they sit on, so any body scale works.
-- Art assets can replace a look later (same item id); these are the stand-ins.

local GearLook = {}

export type Loadout = {
	helmet: string?,
	armor: string?,
	rig: string?,
	backpack: string?,
	-- Cosmetic layers (no gameplay): ids from COSMETIC below.
	helmetAddon: string?,
	headset: string?,
	faceCover: string?,
	eyewear: string?,
	kneepads: string?,
}

-- Matte plastic reads better than Roblox Fabric on dark gear at range
-- (Fabric's weave turns olive into black speckle); textured meshes replace these.
local FABRIC = Enum.Material.SmoothPlastic
local PLASTIC = Enum.Material.SmoothPlastic
local METAL = Enum.Material.Metal

local RANGER = Color3.fromRGB(96, 100, 74)
local COYOTE = Color3.fromRGB(118, 98, 72)
local DARK = Color3.fromRGB(38, 39, 36)
local STRAP = Color3.fromRGB(66, 64, 54)
local SHELL = Color3.fromRGB(88, 92, 72)
local GLASS = Color3.fromRGB(120, 150, 160)
local BLACK = Color3.fromRGB(24, 24, 24)
local SAND = Color3.fromRGB(150, 132, 100)
local LENS = Color3.fromRGB(40, 44, 40)

-- One piece: size as a fraction of the anchor part, offset as a fraction of
-- its half size (x right, y up, z back; -z is the front).
type Piece = {
	at: string, -- body part name
	size: Vector3,
	offset: Vector3,
	color: Color3,
	material: Enum.Material?,
	transparency: number?,
	shape: Enum.PartType?,
	angle: Vector3?, -- degrees
}

local function p(
	at: string,
	size: Vector3,
	offset: Vector3,
	color: Color3,
	material: Enum.Material?,
	extra: { transparency: number?, shape: Enum.PartType?, angle: Vector3? }?
): Piece
	return {
		at = at,
		size = size,
		offset = offset,
		color = color,
		material = material,
		transparency = extra and extra.transparency,
		shape = extra and extra.shape,
		angle = extra and extra.angle,
	}
end
local v = Vector3.new

-- Three magazine pouches in a row on the front of the torso at height y.
local function magRow(y: number, color: Color3, depth: number): { Piece }
	local list: { Piece } = {}
	for i = -1, 1 do
		table.insert(list, p("UpperTorso", v(0.24, 0.34, 0.2), v(i * 0.5, y, -depth), color, FABRIC))
		-- Flap.
		table.insert(list, p("UpperTorso", v(0.25, 0.08, 0.22), v(i * 0.5, y + 0.36, -depth), STRAP, FABRIC))
	end
	return list
end

local function plateCarrier(color: Color3, heavy: boolean): { Piece }
	local list: { Piece } = {
		-- Front and back plates.
		p("UpperTorso", v(0.82, 0.82, 0.18), v(0, -0.02, -1.12), color, FABRIC),
		p("UpperTorso", v(0.82, 0.82, 0.18), v(0, -0.02, 1.12), color, FABRIC),
		-- Side cummerbund.
		p("UpperTorso", v(0.1, 0.5, 1.15), v(-1.02, -0.3, 0), color, FABRIC),
		p("UpperTorso", v(0.1, 0.5, 1.15), v(1.02, -0.3, 0), color, FABRIC),
		-- Shoulder straps.
		p("UpperTorso", v(0.2, 0.1, 1.2), v(-0.45, 0.98, 0), color, FABRIC),
		p("UpperTorso", v(0.2, 0.1, 1.2), v(0.45, 0.98, 0), color, FABRIC),
		-- Admin pouch and radio.
		p("UpperTorso", v(0.36, 0.2, 0.12), v(0, 0.52, -1.34), STRAP, FABRIC),
		p("UpperTorso", v(0.14, 0.4, 0.14), v(-0.72, 0.42, -1.32), DARK, PLASTIC),
		p("UpperTorso", v(0.02, 0.4, 0.02), v(-0.78, 1.25, -1.32), DARK, PLASTIC),
		-- Drag handle on the back.
		p("UpperTorso", v(0.2, 0.08, 0.1), v(0, 0.9, 1.34), STRAP, FABRIC),
		-- Tourniquet on the shoulder strap and a patch.
		p("UpperTorso", v(0.1, 0.24, 0.1), v(0.45, 0.62, -1.3), BLACK, FABRIC),
		p("UpperTorso", v(0.2, 0.12, 0.02), v(0.5, 0.25, -1.34), SAND, FABRIC),
	}
	for _, piece in magRow(-0.36, color, 1.42) do
		table.insert(list, piece)
	end
	if heavy then
		-- Collar, shoulder guards and groin flap.
		table.insert(list, p("UpperTorso", v(0.9, 0.16, 1.2), v(0, 1.12, 0), color, FABRIC))
		table.insert(list, p("LeftUpperArm", v(1.25, 0.45, 1.25), v(0, 0.55, 0), color, FABRIC))
		table.insert(list, p("RightUpperArm", v(1.25, 0.45, 1.25), v(0, 0.55, 0), color, FABRIC))
		table.insert(list, p("LowerTorso", v(0.4, 0.7, 0.12), v(0, -0.6, -1.15), color, FABRIC))
	end
	return list
end

local LOOKS: { [string]: { Piece } } = {
	-- Armor.
	vest_soft = {
		p("UpperTorso", v(0.78, 0.74, 0.1), v(0, -0.08, -1.08), RANGER, FABRIC),
		p("UpperTorso", v(0.78, 0.74, 0.1), v(0, -0.08, 1.08), RANGER, FABRIC),
		p("UpperTorso", v(0.08, 0.6, 1.1), v(-1.02, -0.2, 0), RANGER, FABRIC),
		p("UpperTorso", v(0.08, 0.6, 1.1), v(1.02, -0.2, 0), RANGER, FABRIC),
		p("UpperTorso", v(0.18, 0.08, 1.15), v(-0.45, 0.98, 0), RANGER, FABRIC),
		p("UpperTorso", v(0.18, 0.08, 1.15), v(0.45, 0.98, 0), RANGER, FABRIC),
	},
	vest_plate = plateCarrier(RANGER, false),
	vest_heavy = plateCarrier(COYOTE, true),
	-- Rigs (sit over a vest if there is one; see `depth` below).
	rig_strap = {
		p("LowerTorso", v(1.08, 0.3, 1.1), v(0, 0.2, 0), STRAP, FABRIC),
		p("LowerTorso", v(0.22, 0.5, 0.2), v(-0.55, 0, -1.2), RANGER, FABRIC),
		p("LowerTorso", v(0.22, 0.5, 0.2), v(0.55, 0, -1.2), RANGER, FABRIC),
		p("LowerTorso", v(0.2, 0.55, 0.35), v(1.12, -0.1, 0.2), RANGER, FABRIC),
		p("LowerTorso", v(0.08, 0.15, 0.08), v(0, 0.2, -1.12), Color3.fromRGB(120, 120, 120), METAL),
	},
	rig_tactical = {
		p("UpperTorso", v(0.84, 0.36, 0.14), v(0, -0.5, -1.16), RANGER, FABRIC),
		p("UpperTorso", v(0.16, 0.08, 1.2), v(-0.5, 0.98, 0), STRAP, FABRIC),
		p("UpperTorso", v(0.16, 0.08, 1.2), v(0.5, 0.98, 0), STRAP, FABRIC),
		-- Mag pouches set into the rig.
		p("UpperTorso", v(0.18, 0.3, 0.16), v(-0.6, -0.45, -1.4), RANGER, FABRIC),
		p("UpperTorso", v(0.18, 0.3, 0.16), v(-0.2, -0.45, -1.4), RANGER, FABRIC),
		p("UpperTorso", v(0.18, 0.3, 0.16), v(0.2, -0.45, -1.4), RANGER, FABRIC),
		p("UpperTorso", v(0.18, 0.3, 0.16), v(0.6, -0.45, -1.4), RANGER, FABRIC),
		p("LowerTorso", v(1.08, 0.3, 1.1), v(0, 0.2, 0), STRAP, FABRIC),
	},
	-- Helmets.
	helmet_cap = {
		p("Head", v(1.06, 0.36, 1.06), v(0, 0.78, 0), RANGER, FABRIC),
		p("Head", v(0.8, 0.06, 0.4), v(0, 0.66, -1.32), RANGER, FABRIC),
	},
	helmet_ballistic = {
		p("Head", v(1.08, 0.4, 1.1), v(0, 0.78, 0.02), SHELL, PLASTIC), -- high-cut shell
		p("Head", v(0.9, 0.12, 0.9), v(0, 1.14, 0.02), SHELL, PLASTIC), -- crown
		p("Head", v(1.1, 0.3, 0.26), v(0, 0.3, 0.86), SHELL, PLASTIC), -- nape
		p("Head", v(0.05, 0.07, 0.62), v(-1.1, 0.62, 0), DARK, METAL), -- side rails
		p("Head", v(0.05, 0.07, 0.62), v(1.1, 0.62, 0), DARK, METAL),
		p("Head", v(0.2, 0.12, 0.06), v(0, 0.78, -1.14), DARK, METAL), -- NVG mount
		p("Head", v(0.26, 0.16, 0.1), v(0, 0.9, 1.14), DARK, PLASTIC), -- counterweight
	},
	helmet_visor = {
		p("Head", v(1.2, 0.52, 1.2), v(0, 0.72, 0.02), DARK, PLASTIC),
		p("Head", v(1.2, 0.4, 0.3), v(0, 0.12, 0.92), DARK, PLASTIC),
		p("Head", v(0.12, 0.5, 0.9), v(-1.1, 0.1, 0), DARK, PLASTIC),
		p("Head", v(0.12, 0.5, 0.9), v(1.1, 0.1, 0), DARK, PLASTIC),
		p(
			"Head",
			v(1.16, 0.7, 0.05),
			v(0, -0.05, -1.24),
			GLASS,
			Enum.Material.Glass,
			{ transparency = 0.55 }
		),
	},
	-- Backpacks.
	daypack = {
		p("UpperTorso", v(0.72, 0.78, 0.4), v(0, -0.05, 1.45), RANGER, FABRIC),
		p("UpperTorso", v(0.6, 0.3, 0.16), v(0, -0.35, 2.2), STRAP, FABRIC),
		p("UpperTorso", v(0.74, 0.1, 0.42), v(0, 0.75, 1.45), STRAP, FABRIC),
	},
}

-- Cosmetic layers.
local COSMETIC: { [string]: { Piece } } = {
	-- Face covers.
	balaclava = {
		p("Head", v(1.04, 0.5, 1.04), v(0, -0.5, 0), BLACK, FABRIC),
		p("Head", v(1.04, 0.3, 1.04), v(0, 0.72, 0), BLACK, FABRIC),
		p("Head", v(0.12, 0.2, 1.04), v(-0.92, 0.2, 0), BLACK, FABRIC),
		p("Head", v(0.12, 0.2, 1.04), v(0.92, 0.2, 0), BLACK, FABRIC),
		p("Head", v(1.04, 0.2, 0.3), v(0, 0.2, 0.75), BLACK, FABRIC),
		p("UpperTorso", v(0.5, 0.12, 0.6), v(0, 1.08, 0), BLACK, FABRIC),
	},
	shemagh = {
		p("Head", v(1.06, 0.48, 1.06), v(0, -0.52, 0), SAND, FABRIC),
		p("UpperTorso", v(0.62, 0.16, 0.7), v(0, 1.1, 0), SAND, FABRIC),
		p("UpperTorso", v(0.3, 0.3, 0.06), v(0.1, 0.62, -1.12), SAND, FABRIC, { angle = v(0, 0, 18) }),
	},
	-- Eyewear.
	glasses = {
		p("Head", v(0.78, 0.13, 0.06), v(0, 0.2, -1.06), LENS, Enum.Material.Glass, { transparency = 0.15 }),
		p("Head", v(0.04, 0.06, 0.9), v(-0.86, 0.24, -0.15), BLACK, PLASTIC),
		p("Head", v(0.04, 0.06, 0.9), v(0.86, 0.24, -0.15), BLACK, PLASTIC),
	},
	goggles = {
		p("Head", v(0.86, 0.24, 0.12), v(0, 0.2, -1.08), LENS, Enum.Material.Glass, { transparency = 0.1 }),
		p("Head", v(1.08, 0.12, 1.08), v(0, 0.2, 0.02), BLACK, FABRIC),
	},
	-- Comms headset with a boom mic.
	headset_comms = {
		p("Head", v(0.16, 0.42, 0.42), v(-1.08, 0.05, 0.05), BLACK, PLASTIC),
		p("Head", v(0.16, 0.42, 0.42), v(1.08, 0.05, 0.05), BLACK, PLASTIC),
		p("Head", v(1.18, 0.06, 0.12), v(0, 0.98, 0.05), BLACK, PLASTIC),
		p("Head", v(0.04, 0.04, 0.5), v(-1.02, -0.3, -0.6), BLACK, PLASTIC, { angle = v(0, -20, 0) }),
		p("Head", v(0.08, 0.06, 0.08), v(-0.55, -0.42, -1.08), BLACK, PLASTIC),
	},
	-- Helmet add-ons.
	nvg_shroud = {
		p("Head", v(0.24, 0.16, 0.08), v(0, 0.78, -1.22), DARK, METAL),
		p("Head", v(0.3, 0.18, 0.14), v(0, 0.92, 1.2), DARK, PLASTIC), -- battery pack
	},
	nvg_raised = {
		p("Head", v(0.24, 0.16, 0.08), v(0, 0.78, -1.22), DARK, METAL),
		p("Head", v(0.14, 0.14, 0.3), v(-0.14, 1.04, -1.2), BLACK, PLASTIC, { angle = v(55, 0, 0) }),
		p("Head", v(0.14, 0.14, 0.3), v(0.14, 1.04, -1.2), BLACK, PLASTIC, { angle = v(55, 0, 0) }),
		p("Head", v(0.3, 0.18, 0.14), v(0, 0.92, 1.2), DARK, PLASTIC),
	},
	-- Knee pads.
	kneepads = {
		p("LeftLowerLeg", v(0.8, 0.34, 0.3), v(0, 0.72, -1.12), BLACK, PLASTIC),
		p("RightLowerLeg", v(0.8, 0.34, 0.3), v(0, 0.72, -1.12), BLACK, PLASTIC),
	},
}

-- Front-facing pieces of a rig sit further out over a vest.
local OVER_VEST = 0.18

local SLOTS = { "armor", "rig", "helmet", "backpack" }
local COSMETIC_SLOTS = { "faceCover", "eyewear", "headset", "helmetAddon", "kneepads" }

-- Put the gear for `loadout` (item ids per slot) on `model`, replacing any
-- gear put on before. Unknown item ids show nothing.
function GearLook.apply(model: Model, loadout: Loadout)
	local old = model:FindFirstChild("Gear")
	if old ~= nil then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "Gear"
	local hasVest = loadout.armor ~= nil and LOOKS[loadout.armor] ~= nil
	local slots: { string } = table.clone(SLOTS)
	for _, slot in COSMETIC_SLOTS do
		table.insert(slots, slot)
	end
	for _, slot in slots do
		local id = (loadout :: any)[slot] :: string?
		local look = if id then (LOOKS[id] or COSMETIC[id]) else nil
		-- Helmet add-ons need a helmet with a mount.
		if slot == "helmetAddon" and loadout.helmet ~= "helmet_ballistic" then
			look = nil
		end
		if look == nil then
			continue
		end
		for _, piece in look do
			local anchor = model:FindFirstChild(piece.at)
			if anchor == nil or not anchor:IsA("BasePart") then
				continue
			end
			local half = anchor.Size / 2
			local offset = piece.offset
			if slot == "rig" and hasVest and piece.at == "UpperTorso" and offset.Z < -1 then
				offset = offset + Vector3.new(0, 0, -OVER_VEST)
			end
			local part = Instance.new("Part")
			part.Name = `{slot}_{id}`
			part.Shape = piece.shape or Enum.PartType.Block
			part.Size = piece.size * anchor.Size
			part.Color = piece.color
			part.Material = piece.material or FABRIC
			part.Transparency = piece.transparency or 0
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			part.Massless = true
			part.CastShadow = true
			local angle = piece.angle or Vector3.zero
			part.CFrame = anchor.CFrame
				* CFrame.new(offset * half)
				* CFrame.Angles(math.rad(angle.X), math.rad(angle.Y), math.rad(angle.Z))
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = anchor
			weld.Part1 = part
			weld.Parent = part
			part.Parent = folder
		end
	end
	folder.Parent = model
end

-- Item ids with a look, for tests.
function GearLook.has(id: string): boolean
	return LOOKS[id] ~= nil or COSMETIC[id] ~= nil
end

return table.freeze(GearLook)
