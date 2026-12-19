--!strict
-- Builds a weapon model with its mods, in "handle space" (the Handle part sits
-- at the origin, -Z points out of the muzzle, +Y is up). Used by the raid
-- viewmodel and by the mod panel's picture.
--
-- Art assets win when present:
--   ReplicatedStorage.Assets.Weapons.<itemId>  Model, PrimaryPart "Handle", with
--     Attachments Muzzle, AimPoint, RightGrip, LeftGrip and Mount_<slot>
--     (slot = optic | muzzle | grip | stock | handguard | tactical).
--   ReplicatedStorage.Assets.Mods.<modId>      Model with an Attachment "Mount"
--     that is snapped onto the weapon's Mount_<slot>. Optional overrides inside a
--     mod: AimPoint (optics), Muzzle (muzzle devices), LeftGrip (foregrips),
--     Light / Laser (tactical devices).
--   Parts named or attributed (Attribute "Move") Slide, Bolt or Pump are moved
--   by the viewmodel when the action cycles.
-- Without assets a procedural stand-in is built from shaped parts.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Types = require(ReplicatedStorage.Shared.Types)
local WeaponMods = require(ReplicatedStorage.Shared.WeaponMods)

-- A point on the gun: which part it rides on and where on that part.
export type Point = { index: number, offset: CFrame }

export type Gun = {
	model: Model,
	itemId: string,
	parts: { BasePart },
	offsets: { CFrame }, -- each part relative to the handle
	moving: { [string]: { number } }, -- "Slide" | "Bolt" | "Pump" -> part indices
	muzzle: Point,
	aim: Point,
	rightGrip: Point,
	leftGrip: Point,
	light: Point?,
	laser: Point?,
	optic: Types.ModDef?, -- the fitted optic, if any
	fromAsset: boolean,
	length: number, -- studs from stock to muzzle, for framing pictures
}

local GunModel = {}

local STEEL = Color3.fromRGB(44, 45, 47)
local DARK = Color3.fromRGB(30, 31, 32)
local POLY = Color3.fromRGB(38, 39, 40)
local GREY = Color3.fromRGB(58, 59, 60)
local TAN = Color3.fromRGB(118, 102, 78)
local OLIVE = Color3.fromRGB(70, 74, 56)
local RUBBER = Color3.fromRGB(22, 22, 22)
local GLASS = Color3.fromRGB(70, 96, 110)

local METAL = Enum.Material.Metal
local PLASTIC = Enum.Material.SmoothPlastic

type Shape = "Block" | "Cyl" | "CylY" | "CylX" | "Wedge" | "Ball"

type Builder = {
	model: Model,
	handle: BasePart,
	add: (
		name: string,
		shape: Shape,
		size: Vector3,
		cf: CFrame,
		color: Color3,
		material: Enum.Material?,
		group: string?
	) -> BasePart,
	point: (name: string, on: BasePart, at: CFrame) -> Attachment,
}

local function newPart(shape: Shape): BasePart
	if shape == "Wedge" then
		return Instance.new("WedgePart")
	end
	local p = Instance.new("Part")
	if shape == "Cyl" or shape == "CylY" or shape == "CylX" then
		p.Shape = Enum.PartType.Cylinder
	elseif shape == "Ball" then
		p.Shape = Enum.PartType.Ball
	end
	return p
end

local function setup(p: BasePart)
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Massless = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
end

-- Sizes are given as (width, height, length) along X, Y, Z for every shape;
-- cylinders are turned so their axis runs along Z (Cyl), Y (CylY) or X (CylX).
local function builder(model: Model, handleSize: Vector3): Builder
	local handle = Instance.new("Part")
	handle.Name = "Handle"
	handle.Size = handleSize
	handle.Transparency = 1
	handle.CFrame = CFrame.identity
	setup(handle)
	handle.Parent = model
	model.PrimaryPart = handle

	local function add(
		name: string,
		shape: Shape,
		size: Vector3,
		cf: CFrame,
		color: Color3,
		material: Enum.Material?,
		group: string?
	): BasePart
		local p = newPart(shape)
		p.Name = name
		if shape == "Cyl" then
			p.Size = Vector3.new(size.Z, size.X, size.Y)
			p.CFrame = cf * CFrame.Angles(0, math.pi / 2, 0)
		elseif shape == "CylY" then
			p.Size = Vector3.new(size.Y, size.X, size.Z)
			p.CFrame = cf * CFrame.Angles(0, 0, math.pi / 2)
		else
			p.Size = size
			p.CFrame = cf
		end
		p.Color = color
		p.Material = material or PLASTIC
		if material == METAL then
			p.Reflectance = 0.02
		end
		if group then
			p:SetAttribute("Group", group)
		end
		setup(p)
		p.Parent = model
		return p
	end
	local function point(name: string, on: BasePart, where: CFrame): Attachment
		local a = Instance.new("Attachment")
		a.Name = name
		a.CFrame = on.CFrame:ToObjectSpace(where)
		a.Parent = on
		return a
	end
	return { model = model, handle = handle, add = add, point = point }
end

local function at(x: number, y: number, z: number, rx: number?): CFrame
	return CFrame.new(x, y, z) * CFrame.Angles(rx or 0, 0, 0)
end

local function v(x: number, y: number, z: number): Vector3
	return Vector3.new(x, y, z)
end

-- Procedural stand-ins ------------------------------------------------------

local builders: { [string]: (b: Builder) -> () } = {}

builders.p9_warden = function(b: Builder)
	local h = b.handle
	local frame = b.add("Frame", "Block", v(0.12, 0.12, 0.66), at(0, -0.02, 0.02), POLY)
	local slide = b.add("Slide", "Block", v(0.125, 0.15, 0.72), at(0, 0.11, 0), STEEL, METAL)
	slide:SetAttribute("Move", "Slide")
	local cut = b.add("SlideSerrations", "Block", v(0.13, 0.1, 0.12), at(0, 0.11, 0.26), DARK, METAL)
	cut:SetAttribute("Move", "Slide")
	b.add("Barrel", "Cyl", v(0.055, 0.055, 0.06), at(0, 0.11, -0.36), DARK, METAL)
	b.add("Port", "Block", v(0.13, 0.05, 0.16), at(0, 0.15, -0.05), DARK, METAL)
	local grip = b.add("Grip", "Block", v(0.12, 0.42, 0.19), at(0, -0.27, 0.22, -0.3), POLY)
	b.add("Mag", "Block", v(0.125, 0.05, 0.2), at(0, -0.48, 0.29, -0.3), DARK, METAL)
	b.add("TriggerGuard", "Block", v(0.03, 0.03, 0.2), at(0, -0.15, -0.07), POLY)
	b.add("Trigger", "Block", v(0.02, 0.08, 0.03), at(0, -0.11, -0.01), DARK, METAL)
	b.add("RearSight", "Block", v(0.11, 0.04, 0.04), at(0, 0.205, 0.32), DARK, METAL, "irons")
	b.add("FrontSight", "Block", v(0.03, 0.04, 0.03), at(0, 0.195, -0.32), DARK, METAL, "irons")
	b.point("AimPoint", h, at(0, 0.215, 0.3))
	b.point("Muzzle", h, at(0, 0.11, -0.4))
	b.point("RightGrip", grip, at(0, -0.25, 0.2))
	b.point("LeftGrip", grip, at(-0.05, -0.3, 0.17))
	b.point("Mount_optic", slide, at(0, 0.185, 0.08))
	b.point("Mount_muzzle", h, at(0, 0.11, -0.39))
	b.point("Mount_tactical", frame, at(0, -0.1, -0.22))
end

builders.k45_bramble = function(b: Builder)
	local h = b.handle
	b.add("Receiver", "Block", v(0.2, 0.3, 1.05), at(0, 0, -0.1), GREY)
	b.add("Rail", "Block", v(0.09, 0.04, 0.9), at(0, 0.17, -0.1), DARK, METAL)
	local shroud = b.add("Shroud", "Block", v(0.18, 0.2, 0.35), at(0, 0.03, -0.8), POLY)
	b.add("Barrel", "Cyl", v(0.07, 0.07, 0.2), at(0, 0.05, -1.07), DARK, METAL, "muzzleDevice")
	b.add("LowerBlock", "Wedge", v(0.18, 0.14, 0.4), at(0, -0.21, -0.68, math.pi), GREY)
	local mag = b.add("Mag", "Block", v(0.11, 0.52, 0.17), at(0, -0.4, -0.38, 0.08), DARK, METAL)
	local grip = b.add("Grip", "Block", v(0.12, 0.36, 0.17), at(0, -0.32, 0.18, -0.28), POLY)
	b.add("TriggerGuard", "Block", v(0.03, 0.03, 0.24), at(0, -0.19, -0.02), POLY)
	b.add("ChargingHandle", "Block", v(0.06, 0.04, 0.1), at(-0.12, 0.08, -0.4), DARK, METAL)
	b.add("StockBarL", "Block", v(0.03, 0.03, 0.65), at(0.06, -0.02, 0.75), DARK, METAL, "stock")
	b.add("StockBarR", "Block", v(0.03, 0.03, 0.65), at(-0.06, -0.02, 0.75), DARK, METAL, "stock")
	b.add("ButtPlate", "Block", v(0.16, 0.3, 0.05), at(0, -0.06, 1.08), RUBBER, nil, "stock")
	b.add("RearSight", "Block", v(0.1, 0.07, 0.05), at(0, 0.225, 0.25), DARK, METAL, "irons")
	b.add("FrontSight", "Block", v(0.03, 0.07, 0.03), at(0, 0.205, -0.5), DARK, METAL, "irons")
	b.point("AimPoint", h, at(0, 0.24, 0.24))
	b.point("Muzzle", h, at(0, 0.05, -1.18))
	b.point("RightGrip", grip, at(0, -0.3, 0.16))
	b.point("LeftGrip", mag, at(0, -0.3, -0.36))
	b.point("Mount_optic", h, at(0, 0.19, -0.1))
	b.point("Mount_muzzle", h, at(0, 0.05, -1.17))
	b.point("Mount_grip", shroud, at(0, -0.07, -0.8))
	b.point("Mount_tactical", shroud, at(0.1, 0.03, -0.8))
	b.point("Mount_stock", h, at(0, 0, 0.42))
	b.point("Mount_handguard", shroud, at(0, 0.03, -0.8))
end

-- AR-pattern rifles share a layout; the DMR is longer and heavier.
local function rifle(b: Builder, long: boolean)
	local h = b.handle
	local s = if long then 1.12 else 1
	local furniture = if long then TAN else POLY
	b.add("Upper", "Block", v(0.2, 0.15, 1.0 * s), at(0, 0.06, 0), STEEL, METAL)
	b.add("Lower", "Block", v(0.18, 0.16, 0.8 * s), at(0, -0.09, 0.05), STEEL, METAL)
	b.add("Port", "Block", v(0.205, 0.08, 0.28), at(0, 0.05, -0.05), DARK, METAL)
	b.add("Rail", "Block", v(0.1, 0.04, 0.9 * s), at(0, 0.155, -0.05), DARK, METAL)
	local hg = b.add("Handguard", "Block", v(0.24, 0.24, 1.0 * s), at(0, 0.01, -1.0 * s), furniture)
	b.add("HandguardRail", "Block", v(0.1, 0.04, 1.0 * s), at(0, 0.15, -1.0 * s), DARK, METAL)
	local barrelEnd = -1.5 * s - 0.75 * s
	b.add("Barrel", "Cyl", v(0.075, 0.075, 0.8 * s), at(0, 0.03, -1.5 * s - 0.35 * s), DARK, METAL)
	b.add(
		"MuzzleDevice",
		"Cyl",
		v(0.1, 0.1, 0.18),
		at(0, 0.03, barrelEnd - 0.09),
		DARK,
		METAL,
		"muzzleDevice"
	)
	b.add("GasBlock", "Block", v(0.1, 0.1, 0.08), at(0, 0.05, -1.55 * s), DARK, METAL)
	if long then
		b.add("Mag", "Block", v(0.15, 0.42, 0.3), at(0, -0.38, -0.28, 0.05), DARK, METAL)
	else
		b.add("Mag", "Block", v(0.14, 0.55, 0.26), at(0, -0.42, -0.27, 0.2), DARK, METAL)
	end
	local grip = b.add("Grip", "Block", v(0.13, 0.36, 0.18), at(0, -0.33, 0.4, -0.35), furniture)
	b.add("TriggerGuard", "Block", v(0.04, 0.03, 0.3), at(0, -0.2, 0.15), DARK, METAL)
	b.add("Trigger", "Block", v(0.025, 0.08, 0.03), at(0, -0.16, 0.18), DARK, METAL)
	b.add("ChargingHandle", "Block", v(0.16, 0.035, 0.08), at(0, 0.11, 0.5 * s), DARK, METAL)
	b.add("BufferTube", "Cyl", v(0.12, 0.12, 0.7), at(0, 0.02, 0.85 * s), DARK, METAL, "stock")
	if long then
		b.add("Stock", "Block", v(0.18, 0.38, 0.75), at(0, -0.08, 1.1), furniture, nil, "stock")
		b.add("CheekRest", "Block", v(0.13, 0.08, 0.42), at(0, 0.15, 1.05), furniture, nil, "stock")
	else
		b.add("Stock", "Block", v(0.17, 0.3, 0.45), at(0, -0.06, 1.12), furniture, nil, "stock")
		b.add("StockCheek", "Wedge", v(0.15, 0.08, 0.4), at(0, 0.13, 1.1), furniture, nil, "stock")
	end
	b.add(
		"ButtPad",
		"Block",
		v(0.18, if long then 0.4 else 0.32, 0.05),
		at(0, -0.07, if long then 1.5 else 1.37),
		RUBBER,
		nil,
		"stock"
	)
	local aimY = if long then 0.27 else 0.26
	b.add(
		"RearSight",
		"Block",
		v(0.12, aimY - 0.15, 0.08),
		at(0, (aimY + 0.19) / 2, 0.35),
		DARK,
		METAL,
		"irons"
	)
	b.add(
		"FrontSight",
		"Block",
		v(0.05, aimY - 0.17, 0.05),
		at(0, (aimY + 0.17) / 2, -1.42 * s),
		DARK,
		METAL,
		"irons"
	)
	b.point("AimPoint", h, at(0, aimY, 0.3))
	b.point("Muzzle", h, at(0, 0.03, barrelEnd - 0.2))
	b.point("RightGrip", grip, at(0, -0.33, 0.38))
	b.point("LeftGrip", hg, at(0, -0.14, -0.95 * s))
	b.point("Mount_optic", h, at(0, 0.175, -0.05))
	b.point("Mount_muzzle", h, at(0, 0.03, barrelEnd))
	b.point("Mount_grip", hg, at(0, -0.12, -1.05 * s))
	b.point("Mount_tactical", hg, at(0.12, 0.01, -1.25 * s))
	b.point("Mount_stock", h, at(0, 0.02, 0.55 * s))
	b.point("Mount_handguard", hg, at(0, 0.01, -1.0 * s))
end

builders.ar556_sentry = function(b: Builder)
	rifle(b, false)
end

builders.sr308_longrun = function(b: Builder)
	rifle(b, true)
end

builders.m12_harrow = function(b: Builder)
	local h = b.handle
	b.add("Receiver", "Block", v(0.19, 0.26, 0.85), at(0, 0, 0), STEEL, METAL)
	b.add("Port", "Block", v(0.195, 0.08, 0.3), at(0, 0.04, -0.05), DARK, METAL)
	b.add("Barrel", "Cyl", v(0.1, 0.1, 1.7), at(0, 0.07, -1.27), STEEL, METAL)
	b.add("Tube", "Cyl", v(0.1, 0.1, 1.25), at(0, -0.06, -1.05), DARK, METAL)
	b.add("TubeCap", "Cyl", v(0.11, 0.11, 0.06), at(0, -0.06, -1.7), DARK, METAL)
	local pump = b.add("Pump", "Block", v(0.2, 0.17, 0.55), at(0, -0.07, -0.95), POLY)
	pump:SetAttribute("Move", "Pump")
	for i = 0, 3 do
		local groove =
			b.add("PumpGroove", "Block", v(0.205, 0.02, 0.04), at(0, -0.07, -0.78 - i * 0.11), RUBBER)
		groove:SetAttribute("Move", "Pump")
	end
	b.add(
		"Bead",
		"Ball",
		v(0.035, 0.035, 0.035),
		at(0, 0.135, -2.08),
		Color3.fromRGB(200, 196, 180),
		METAL,
		"irons"
	)
	b.add("Stock", "Block", v(0.17, 0.3, 0.6), at(0, -0.11, 0.72, 0.1), POLY, nil, "stock")
	b.add("ButtPad", "Block", v(0.18, 0.36, 0.06), at(0, -0.15, 1.04, 0.1), RUBBER, nil, "stock")
	local grip = b.add("Grip", "Block", v(0.13, 0.3, 0.17), at(0, -0.27, 0.4, -0.35), POLY)
	b.add("TriggerGuard", "Block", v(0.03, 0.03, 0.22), at(0, -0.17, 0.15), DARK, METAL)
	b.add("Trigger", "Block", v(0.025, 0.08, 0.03), at(0, -0.14, 0.17), DARK, METAL)
	b.point("AimPoint", h, at(0, 0.15, 0.3))
	b.point("Muzzle", h, at(0, 0.07, -2.13))
	b.point("RightGrip", grip, at(0, -0.26, 0.38))
	b.point("LeftGrip", pump, at(0, -0.16, -0.95))
	b.point("Mount_optic", h, at(0, 0.13, 0))
	b.point("Mount_muzzle", h, at(0, 0.07, -2.12))
	b.point("Mount_stock", h, at(0, -0.02, 0.43))
	b.point("Mount_tactical", h, at(0.11, -0.07, -1.35))
end

builders.b338_ridge = function(b: Builder)
	local h = b.handle
	b.add("Receiver", "Cyl", v(0.2, 0.2, 1.0), at(0, 0.02, 0), STEEL, METAL)
	b.add("Barrel", "Cyl", v(0.12, 0.12, 1.0), at(0, 0.03, -1.0), STEEL, METAL)
	b.add("BarrelTaper", "Cyl", v(0.09, 0.09, 1.3), at(0, 0.03, -2.15), STEEL, METAL)
	b.add("Brake", "Block", v(0.16, 0.12, 0.25), at(0, 0.03, -2.92), DARK, METAL, "muzzleDevice")
	b.add("Rail", "Block", v(0.1, 0.04, 0.9), at(0, 0.13, -0.05), DARK, METAL)
	local fore = b.add("Forend", "Block", v(0.2, 0.2, 1.2), at(0, -0.14, -0.6), OLIVE)
	b.add("Stock", "Block", v(0.18, 0.42, 0.9), at(0, -0.15, 1.0), OLIVE)
	b.add("Cheek", "Block", v(0.12, 0.1, 0.5), at(0, 0.11, 1.0), OLIVE)
	b.add("ButtPad", "Block", v(0.19, 0.46, 0.06), at(0, -0.15, 1.47), RUBBER)
	local grip = b.add("Grip", "Block", v(0.13, 0.34, 0.18), at(0, -0.36, 0.38, -0.3), OLIVE)
	b.add("TriggerGuard", "Block", v(0.03, 0.03, 0.22), at(0, -0.25, 0.17), DARK, METAL)
	b.add("Mag", "Block", v(0.14, 0.22, 0.3), at(0, -0.33, -0.1), DARK, METAL)
	local bolt = b.add("BoltHandle", "CylX", v(0.22, 0.04, 0.04), at(0.15, 0.03, 0.3), DARK, METAL)
	bolt:SetAttribute("Move", "Bolt")
	local knob = b.add("BoltKnob", "Ball", v(0.08, 0.08, 0.08), at(0.27, 0.0, 0.3), DARK, METAL)
	knob:SetAttribute("Move", "Bolt")
	b.add("BipodL", "Block", v(0.03, 0.03, 0.6), at(0.05, -0.26, -0.95), DARK, METAL)
	b.add("BipodR", "Block", v(0.03, 0.03, 0.6), at(-0.05, -0.26, -0.95), DARK, METAL)
	b.point("AimPoint", h, at(0, 0.22, 0.3))
	b.point("Muzzle", h, at(0, 0.03, -3.06))
	b.point("RightGrip", grip, at(0, -0.33, 0.36))
	b.point("LeftGrip", fore, at(0, -0.25, -0.5))
	b.point("Mount_optic", h, at(0, 0.15, -0.05))
	b.point("Mount_muzzle", h, at(0, 0.03, -2.8))
	b.point("Mount_grip", fore, at(0, -0.24, -0.75))
	b.point("Mount_tactical", fore, at(0.11, -0.14, -0.85))
end

-- Anything unknown gets a plain carbine shape.
local function generic(b: Builder)
	rifle(b, false)
end

-- Fallback mod shapes, built relative to the mount -----------------------------

local function isSuppressor(def: Types.ModDef): boolean
	return (def.loudness ~= nil and def.loudness < 0.7) or string.sub(def.id, 1, 5) == "supp_"
end

local function fallbackMod(b: Builder, def: Types.ModDef, mount: CFrame)
	local function add(
		name: string,
		shape: Shape,
		size: Vector3,
		offset: CFrame,
		color: Color3,
		material: Enum.Material?
	): BasePart
		return b.add(name, shape, size, mount * offset, color, material)
	end
	local function point(name: string, on: BasePart, offset: CFrame)
		b.point(name, on, mount * offset)
	end
	local slot = def.slot
	if slot == "optic" then
		local mag = def.magnification or 1
		if mag <= 1 and def.reticle == "holo" then
			local body = add("HoloBase", "Block", v(0.13, 0.05, 0.28), at(0, 0.025, 0), DARK, METAL)
			add("HoloHood", "Block", v(0.17, 0.035, 0.26), at(0, 0.215, 0), DARK, METAL)
			add("HoloWallL", "Block", v(0.02, 0.17, 0.26), at(-0.075, 0.125, 0), DARK, METAL)
			add("HoloWallR", "Block", v(0.02, 0.17, 0.26), at(0.075, 0.125, 0), DARK, METAL)
			local glass = add(
				"HoloWindow",
				"Block",
				v(0.13, 0.13, 0.01),
				at(0, 0.125, -0.11),
				GLASS,
				Enum.Material.Glass
			)
			glass.Transparency = 0.7
			point("AimPoint", body, at(0, 0.125, 0.05))
		elseif mag <= 1 then
			local body = add("DotBase", "Block", v(0.1, 0.04, 0.18), at(0, 0.02, 0), DARK, METAL)
			add("DotTube", "Cyl", v(0.14, 0.14, 0.2), at(0, 0.11, 0), DARK, METAL)
			local glass =
				add("DotLens", "Cyl", v(0.11, 0.11, 0.01), at(0, 0.11, -0.1), GLASS, Enum.Material.Glass)
			glass.Transparency = 0.7
			point("AimPoint", body, at(0, 0.11, 0.02))
		elseif mag < 3 then
			local body = add("PrismBody", "Block", v(0.15, 0.17, 0.3), at(0, 0.11, 0), DARK, METAL)
			add("PrismObjective", "Cyl", v(0.12, 0.12, 0.08), at(0, 0.12, -0.18), DARK, METAL)
			add("PrismEyepiece", "Cyl", v(0.1, 0.1, 0.06), at(0, 0.12, 0.18), RUBBER)
			point("AimPoint", body, at(0, 0.12, 0.2))
		else
			local long = mag >= 6
			local len = if long then 1.1 else 0.8
			local bell = if long then 0.22 else 0.17
			add("RingFront", "Block", v(0.12, 0.14, 0.06), at(0, 0.07, -0.15), DARK, METAL)
			add("RingRear", "Block", v(0.12, 0.14, 0.06), at(0, 0.07, 0.15), DARK, METAL)
			local tube = add("ScopeTube", "Cyl", v(0.12, 0.12, len), at(0, 0.17, 0), DARK, METAL)
			add("ScopeBell", "Cyl", v(bell, bell, 0.22), at(0, 0.17, -len / 2 - 0.08), DARK, METAL)
			add("ScopeEyepiece", "Cyl", v(0.15, 0.15, 0.16), at(0, 0.17, len / 2 + 0.05), DARK, METAL)
			add("ScopeTurret", "CylY", v(0.07, 0.07, 0.07), at(0, 0.25, 0), DARK, METAL)
			add("ScopeTurretSide", "CylX", v(0.07, 0.07, 0.07), at(0.08, 0.17, 0), DARK, METAL)
			point("AimPoint", tube, at(0, 0.17, len / 2 + 0.15))
		end
	elseif slot == "muzzle" then
		if isSuppressor(def) then
			local can = add("Suppressor", "Cyl", v(0.16, 0.16, 0.65), at(0, 0, -0.33), DARK, METAL)
			point("Muzzle", can, at(0, 0, -0.67))
		else
			local device = add("MuzzleDevice", "Cyl", v(0.1, 0.1, 0.2), at(0, 0, -0.1), DARK, METAL)
			add("MuzzlePorts", "Block", v(0.105, 0.03, 0.1), at(0, 0.03, -0.12), RUBBER)
			point("Muzzle", device, at(0, 0, -0.21))
		end
	elseif slot == "grip" then
		if string.find(def.id, "angled", 1, true) then
			local g = add("AngledGrip", "Wedge", v(0.1, 0.1, 0.3), at(0, -0.06, 0.02), POLY)
			point("LeftGrip", g, at(0, -0.08, 0.08))
		else
			local g = add("VerticalGrip", "Block", v(0.1, 0.3, 0.11), at(0, -0.15, 0), POLY)
			point("LeftGrip", g, at(0, -0.2, 0))
		end
	elseif slot == "stock" then
		local heavy = (def.ergonomics or 0) < 0 or string.find(def.id, "heavy", 1, true) ~= nil
		if heavy then
			add("HeavyStock", "Block", v(0.18, 0.38, 0.8), at(0, -0.07, 0.42), POLY)
			add("HeavyStockPad", "Block", v(0.19, 0.42, 0.06), at(0, -0.08, 0.84), RUBBER)
		else
			add("LightStockTop", "Block", v(0.06, 0.06, 0.7), at(0, 0.03, 0.37), DARK, METAL)
			add("LightStockLow", "Block", v(0.06, 0.06, 0.6), at(0, -0.17, 0.45, 0.2), DARK, METAL)
			add("LightStockPad", "Block", v(0.14, 0.32, 0.05), at(0, -0.08, 0.73), RUBBER)
		end
	elseif slot == "handguard" then
		add("RailExtension", "Block", v(0.25, 0.24, 0.45), at(0, 0, -0.72), POLY)
		add("RailExtensionTop", "Block", v(0.1, 0.04, 0.45), at(0, 0.14, -0.72), DARK, METAL)
	elseif slot == "tactical" then
		if def.laser then
			local box = add("LaserBox", "Block", v(0.08, 0.08, 0.18), at(0.05, 0, 0), DARK, METAL)
			add(
				"LaserLens",
				"Cyl",
				v(0.02, 0.02, 0.01),
				at(0.05, 0.015, -0.09),
				Color3.fromRGB(200, 30, 30),
				Enum.Material.Neon
			)
			point("Laser", box, at(0.05, 0.015, -0.1))
		else
			local body = add("LightBody", "Cyl", v(0.09, 0.09, 0.28), at(0.06, 0, 0), DARK, METAL)
			add("LightHead", "Cyl", v(0.12, 0.12, 0.06), at(0.06, 0, -0.16), DARK, METAL)
			local lens = add(
				"LightLens",
				"Cyl",
				v(0.1, 0.1, 0.01),
				at(0.06, 0, -0.19),
				Color3.fromRGB(230, 230, 210),
				Enum.Material.Glass
			)
			lens.Transparency = 0.3
			point("Light", body, at(0.06, 0, -0.2))
		end
	end
end

-- Helpers --------------------------------------------------------------------

local function assetFolder(kind: string): Instance?
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	return if assets then assets:FindFirstChild(kind) else nil
end

local function findAttachment(root: Instance, name: string): Attachment?
	for _, d in root:GetDescendants() do
		if d:IsA("Attachment") and d.Name == name then
			return d
		end
	end
	return nil
end

-- Snap a mod model so its "Mount" attachment sits on `target` (world CFrame).
local function snap(model: Model, target: CFrame)
	local mount = findAttachment(model, "Mount")
	local mountCf = if mount then mount.WorldCFrame else model:GetPivot()
	model:PivotTo(target * mountCf:Inverse() * model:GetPivot())
end

local function prepare(root: Instance)
	for _, d in root:GetDescendants() do
		if d:IsA("BasePart") then
			setup(d)
		elseif d:IsA("Script") or d:IsA("LocalScript") then
			d:Destroy()
		end
	end
end

-- Build the gun for `itemId` with mods (slot -> mod item id).
function GunModel.build(itemId: string, mods: { [string]: string }?): Gun
	local fitted: { [string]: string } = mods or {}
	local fromAsset = false

	local weaponAssets = assetFolder("Weapons")
	local asset = if weaponAssets then weaponAssets:FindFirstChild(itemId) else nil
	local model: Model
	local handle: BasePart
	if asset ~= nil and asset:IsA("Model") and asset.PrimaryPart ~= nil then
		fromAsset = true
		model = asset:Clone()
		prepare(model)
		handle = model.PrimaryPart :: BasePart
		-- Put the handle at the origin.
		model:PivotTo(handle.CFrame:Inverse() * model:GetPivot())
	else
		model = Instance.new("Model")
		local b = builder(model, Vector3.new(0.2, 0.2, 0.4))
		handle = b.handle
		local build = builders[itemId] or generic
		build(b)
	end
	model.Name = "Gun"

	-- Hide stand-in pieces that a fitted mod replaces.
	local hideGroups: { [string]: boolean } = {
		irons = fitted.optic ~= nil,
		muzzleDevice = fitted.muzzle ~= nil,
		stock = fitted.stock ~= nil,
	}
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			local group = d:GetAttribute("Group") :: string?
			if group ~= nil and hideGroups[group] then
				d:Destroy()
			end
		end
	end

	-- Mods. Each lands in its own sub-model so its override points can be found.
	local modModels: { [string]: Model } = {}
	local optic: Types.ModDef? = nil
	local modAssets = assetFolder("Mods")
	for slot, modId in fitted do
		local def = WeaponMods.get(modId)
		local mount = findAttachment(model, `Mount_{slot}`)
		if def ~= nil and mount ~= nil then
			if slot == "optic" then
				optic = def
			end
			local sub: Model
			local modAsset = if modAssets then modAssets:FindFirstChild(modId) else nil
			if modAsset ~= nil and modAsset:IsA("Model") then
				sub = modAsset:Clone()
				prepare(sub)
				snap(sub, mount.WorldCFrame)
			else
				sub = Instance.new("Model")
				local sb = builder(sub, Vector3.new(0.05, 0.05, 0.05))
				sb.handle.CFrame = mount.WorldCFrame
				fallbackMod(sb, def, mount.WorldCFrame)
			end
			sub.Name = `Mod_{slot}`
			sub.Parent = model
			modModels[slot] = sub
		end
	end

	-- Collect parts and their offsets from the handle.
	local parts: { BasePart } = {}
	local offsets: { CFrame } = {}
	local indexOf: { [BasePart]: number } = {}
	local moving: { [string]: { number } } = {}
	local handleCf = handle.CFrame
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			table.insert(parts, d)
			local offset: CFrame = handleCf:ToObjectSpace(d.CFrame)
			table.insert(offsets, offset)
			indexOf[d] = #parts
			local move = (d:GetAttribute("Move") :: string?)
				or (if d.Name == "Slide" or d.Name == "Bolt" or d.Name == "Pump" then d.Name else nil)
			if move ~= nil then
				local list: { number } = moving[move] or {}
				moving[move] = list
				table.insert(list, #parts)
			end
		end
	end

	local function pointOf(root: Instance?, name: string): Point?
		if root == nil then
			return nil
		end
		local a = findAttachment(root, name)
		if a == nil then
			return nil
		end
		local parent = a.Parent
		local index = if parent and parent:IsA("BasePart") then indexOf[parent] else nil
		if index == nil then
			return nil
		end
		return { index = index, offset = a.CFrame }
	end
	-- Weapon points come from outside the mod sub-models.
	local function ownPoint(name: string, default: CFrame): Point
		for _, d in model:GetDescendants() do
			if d:IsA("Attachment") and d.Name == name then
				local inMod = false
				for _, sub in modModels do
					if d:IsDescendantOf(sub) then
						inMod = true
						break
					end
				end
				local parent = d.Parent
				local index = if parent and parent:IsA("BasePart") then indexOf[parent] else nil
				if not inMod and index ~= nil then
					return { index = index, offset = d.CFrame }
				end
			end
		end
		return { index = indexOf[handle] or 1, offset = default }
	end

	local gun: Gun = {
		model = model,
		itemId = itemId,
		parts = parts,
		offsets = offsets,
		moving = moving,
		muzzle = pointOf(modModels.muzzle, "Muzzle") or ownPoint("Muzzle", CFrame.new(0, 0, -2)),
		aim = pointOf(modModels.optic, "AimPoint") or ownPoint("AimPoint", CFrame.new(0, 0.25, 0.3)),
		rightGrip = ownPoint("RightGrip", CFrame.new(0, -0.3, 0.35)),
		leftGrip = pointOf(modModels.grip, "LeftGrip") or ownPoint("LeftGrip", CFrame.new(0, -0.15, -0.9)),
		light = pointOf(modModels.tactical, "Light"),
		laser = pointOf(modModels.tactical, "Laser"),
		optic = optic,
		fromAsset = fromAsset,
		length = 1,
	}
	local _, size = model:GetBoundingBox()
	gun.length = math.max(size.Z, 0.5)
	return gun
end

-- World CFrame of a point given every part's current CFrame.
function GunModel.pointCFrame(cframes: { CFrame }, point: Point): CFrame
	return cframes[point.index] * point.offset
end

-- A picture of the gun for UI: a ViewportFrame with the model and a side camera.
function GunModel.viewport(gun: Gun, parent: Instance): ViewportFrame
	local frame = Instance.new("ViewportFrame")
	frame.BackgroundTransparency = 1
	frame.Ambient = Color3.fromRGB(150, 150, 150)
	frame.LightColor = Color3.fromRGB(255, 250, 240)
	frame.LightDirection = Vector3.new(-0.4, -1, -0.3)
	gun.model.Parent = frame
	local cf, size = gun.model:GetBoundingBox()
	local camera = Instance.new("Camera")
	camera.FieldOfView = 30
	local distance = math.max(size.Z, size.Y * 2.2) / (2 * math.tan(math.rad(15))) * 1.08
	camera.CFrame = CFrame.lookAt(cf.Position + Vector3.new(distance, 0.05 * distance, 0), cf.Position)
	camera.Parent = frame
	frame.CurrentCamera = camera
	frame.Parent = parent
	return frame
end

return GunModel
