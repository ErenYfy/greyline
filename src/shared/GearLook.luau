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
}

local FABRIC = Enum.Material.Fabric
local PLASTIC = Enum.Material.SmoothPlastic
local METAL = Enum.Material.Metal

local RANGER = Color3.fromRGB(84, 88, 66)
local COYOTE = Color3.fromRGB(118, 98, 72)
local DARK = Color3.fromRGB(38, 39, 36)
local STRAP = Color3.fromRGB(56, 54, 46)
local SHELL = Color3.fromRGB(78, 82, 64)
local GLASS = Color3.fromRGB(120, 150, 160)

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
		p("Head", v(1.18, 0.5, 1.18), v(0, 0.72, 0.02), SHELL, PLASTIC),
		p("Head", v(1.2, 0.36, 0.3), v(0, 0.12, 0.92), SHELL, PLASTIC), -- nape
		p("Head", v(0.12, 0.3, 0.6), v(-1.08, 0.2, 0.15), SHELL, PLASTIC), -- ear covers
		p("Head", v(0.12, 0.3, 0.6), v(1.08, 0.2, 0.15), SHELL, PLASTIC),
		p("Head", v(0.06, 0.08, 0.7), v(-1.2, 0.55, 0), DARK, METAL), -- side rails
		p("Head", v(0.06, 0.08, 0.7), v(1.2, 0.55, 0), DARK, METAL),
		p("Head", v(0.26, 0.16, 0.1), v(0, 0.75, -1.22), DARK, METAL), -- NVG mount
		p("Head", v(0.3, 0.2, 0.14), v(0, 0.86, 1.2), DARK, PLASTIC), -- counterweight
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

-- Front-facing pieces of a rig sit further out over a vest.
local OVER_VEST = 0.18

local SLOTS = { "armor", "rig", "helmet", "backpack" }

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
	for _, slot in SLOTS do
		local id = (loadout :: any)[slot] :: string?
		local look = if id then LOOKS[id] else nil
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
	return LOOKS[id] ~= nil
end

return table.freeze(GearLook)
