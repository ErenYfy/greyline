--!strict
-- Builds a weapon model with its mods, in "handle space" (the Handle part sits
-- at the origin, -Z points out of the muzzle, +Y is up). Used by the raid
-- viewmodel and by the mod panel's picture.
--
-- Parts form a tree (WeaponMods): `mods` is the flattened payload, slot path
-- -> part id ("handguard/rail_bottom" = "grip_vert_post").
--
-- Art assets win when present:
--   ReplicatedStorage.Assets.Weapons.<itemId>  Model, PrimaryPart "Handle", with
--     Attachments Muzzle, AimPoint, RightGrip, LeftGrip and Mount_<slot name>
--     for its root slots (optic, barrel, handguard, stock, ...).
--   ReplicatedStorage.Assets.Mods.<partId>     Model with an Attachment "Mount"
--     that is snapped onto the parent's Mount_<slot name> (the parent part's
--     model, else the nearest drawn ancestor, else the weapon). A part with
--     child slots exposes Mount_<child slot name> for them. Optional overrides
--     inside a part: AimPoint (optics), Muzzle (barrels, muzzle devices),
--     LeftGrip (handguards, foregrips), Light / Laser (tactical devices).
--   Factory parts (the weapon's defaultParts) without their own art are part
--     of the weapon model and are not drawn again; nor are those with art
--     whose group the weapon art has (baked in). Weapon parts with a "Group"
--     attribute naming a slot path ("stock", "barrel", "barrel/gasblock") or
--     "irons" (the irons slot; art parts SightFront/SightRear get it) /
--     "muzzleDevice" (the muzzle slot) are hidden when that slot no longer
--     holds its factory part. Folding irons also hide under an optic.
--   Parts named or attributed (Attribute "Move") Slide, Bolt or Pump are moved
--   by the viewmodel when the action cycles (BoltHandle counts as Bolt).
--   Detail rework: meshes named exactly after a GunParts role (Magazine,
--   ChargingHandle, Bolt, BoltCatch, MagRelease, Selector, Trigger, Slide,
--   SlideStop, BoltHandle, Pump, LoadingPort, ActionRelease) are listed in
--   `roles`, with any parts welded under them; optional Handle attachments
--   MagWell and Port become `magWell` / `port`.
-- Without assets a procedural stand-in is built from shaped parts.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ArtAssets = require(ReplicatedStorage.Shared.ArtAssets)
local GunParts = require(ReplicatedStorage.Shared.GunParts)
local Types = require(ReplicatedStorage.Shared.Types)
local WeaponArt = require(ReplicatedStorage.Shared.WeaponArt)
local WeaponMods = require(ReplicatedStorage.Shared.WeaponMods)
local Weapons = require(ReplicatedStorage.Shared.Weapons)

-- A point on the gun: which part it rides on and where on that part.
export type Point = { index: number, offset: CFrame }

export type Gun = {
	model: Model,
	itemId: string,
	parts: { BasePart },
	offsets: { CFrame }, -- each part relative to the handle
	moving: { [string]: { number } }, -- "Slide" | "Bolt" | "Pump" -> part indices
	-- GunParts role -> part indices (the named weapon mesh and anything under
	-- it; never parts of fitted mods). Empty for guns without the names.
	roles: { [string]: { number } },
	muzzle: Point,
	aim: Point,
	rightGrip: Point,
	leftGrip: Point,
	light: Point?,
	laser: Point?,
	port: Point?, -- ejection port centre (rig point Port), if the art has it
	magWell: Point?, -- magazine well opening (rig point MagWell), if the art has it
	optic: Types.ModDef?, -- the main ADS optic, if any (WeaponMods.mainOptic)
	opticParts: { number }, -- indices (into parts) of the main optic's own pieces
	fromAsset: boolean,
	length: number, -- studs from stock to muzzle, for framing pictures
	-- Where each slot of the part tree sits, filled or empty (slot path ->
	-- handle-space position), for the gunsmith's click points. A filled slot
	-- uses its drawn part (or the weapon art pieces of its group), an empty one
	-- its mount point; slots with neither sit near their parent slot.
	slotPoints: { [string]: Vector3 },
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
local WOOD = Color3.fromRGB(104, 64, 38)

local METAL = Enum.Material.Metal
local PLASTIC = Enum.Material.SmoothPlastic
local WOODEN = Enum.Material.Wood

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
	b.add("Barrel", "Cyl", v(0.055, 0.055, 0.06), at(0, 0.11, -0.36), DARK, METAL, "barrel")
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
	b.point("Mount_barrel", h, at(0, 0.11, -0.33))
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
	b.point("Mount_foregrip", shroud, at(0, -0.07, -0.8))
	b.point("Mount_tactical", shroud, at(0.1, 0.03, -0.8))
	b.point("Mount_stock", h, at(0, 0, 0.42))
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
	local hg = b.add(
		"Handguard",
		"Block",
		v(0.24, 0.24, 1.0 * s),
		at(0, 0.01, -1.0 * s),
		furniture,
		nil,
		"handguard"
	)
	b.add("HandguardRail", "Block", v(0.1, 0.04, 1.0 * s), at(0, 0.15, -1.0 * s), DARK, METAL, "handguard")
	local barrelEnd = -1.5 * s - 0.75 * s
	b.add("BarrelInner", "Cyl", v(0.075, 0.075, 1.0 * s), at(0, 0.03, -1.0 * s), DARK, METAL, "barrel")
	b.add("Barrel", "Cyl", v(0.075, 0.075, 0.8 * s), at(0, 0.03, -1.5 * s - 0.35 * s), DARK, METAL, "barrel")
	b.add(
		"MuzzleDevice",
		"Cyl",
		v(0.1, 0.1, 0.18),
		at(0, 0.03, barrelEnd - 0.09),
		DARK,
		METAL,
		"muzzleDevice"
	)
	b.add("GasBlock", "Block", v(0.1, 0.1, 0.08), at(0, 0.05, -1.55 * s), DARK, METAL, "barrel/gasblock")
	if long then
		b.add("Mag", "Block", v(0.15, 0.42, 0.3), at(0, -0.38, -0.28, 0.05), DARK, METAL)
	else
		b.add("Mag", "Block", v(0.14, 0.55, 0.26), at(0, -0.42, -0.27, 0.2), DARK, METAL)
	end
	b.add("Grip", "Block", v(0.13, 0.36, 0.18), at(0, -0.33, 0.4, -0.35), furniture, nil, "pistolgrip")
	b.add("TriggerGuard", "Block", v(0.04, 0.03, 0.3), at(0, -0.2, 0.15), DARK, METAL)
	b.add("Trigger", "Block", v(0.025, 0.08, 0.03), at(0, -0.16, 0.18), DARK, METAL)
	b.add("ChargingHandle", "Block", v(0.16, 0.035, 0.08), at(0, 0.11, 0.5 * s), DARK, METAL, "charging")
	b.add("BufferTube", "Cyl", v(0.12, 0.12, 0.7), at(0, 0.02, 0.85 * s), DARK, METAL)
	if long then
		b.add("Stock", "Block", v(0.18, 0.38, 0.75), at(0, -0.08, 1.1), furniture, nil, "stock")
		b.add("CheekRest", "Block", v(0.13, 0.08, 0.42), at(0, 0.15, 1.05), furniture, nil, "stock")
	else
		b.add("Stock", "Block", v(0.17, 0.3, 0.45), at(0, -0.06, 1.12), furniture, nil, "stock")
		b.add("StockCheek", "Wedge", v(0.15, 0.08, 0.4), at(0, 0.13, 1.1), furniture, nil, "stock")
	end
	local pad = b.add(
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
	b.point("RightGrip", h, at(0, -0.33, 0.38)) -- on the receiver: the grip part may be swapped
	b.point("LeftGrip", hg, at(0, -0.14, -0.95 * s))
	-- Root slots sit on the receiver; the factory handguard / barrel / stock
	-- carry the mounts for their own child slots (hidden with them when swapped).
	b.point("Mount_optic", h, at(0, 0.175, -0.05))
	b.point("Mount_barrel", h, at(0, 0.03, -0.5 * s))
	b.point("Mount_handguard", h, at(0, 0.01, -0.5 * s))
	b.point("Mount_pistolgrip", h, at(0, -0.17, 0.33))
	b.point("Mount_charging", h, at(0, 0.11, 0.5 * s))
	b.point("Mount_stock", h, at(0, 0.02, 0.55 * s))
	b.point("Mount_muzzle", h, at(0, 0.03, barrelEnd))
	b.point("Mount_gasblock", h, at(0, 0.05, -1.55 * s))
	b.point("Mount_rail_bottom", hg, at(0, -0.12, -1.05 * s))
	b.point("Mount_rail_right", hg, at(0.12, 0.01, -1.25 * s))
	b.point("Mount_extension", hg, at(0, 0.01, -1.5 * s))
	b.point("Mount_buttpad", pad, at(0, -0.07, if long then 1.52 else 1.39))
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
	b.point("Mount_extension", h, at(0, -0.07, -1.25))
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
	b.point("Mount_tactical", fore, at(0.11, -0.14, -0.85))
end

-- Batch 2 ---------------------------------------------------------------------

-- A magazine bent forward in `count` straight pieces, from its top at (y, z).
local function curvedMag(
	b: Builder,
	y: number,
	z: number,
	seg: number,
	count: number,
	tilt: number,
	bend: number,
	width: number,
	depth: number
): BasePart
	local parts: { BasePart } = {}
	for i = 1, count do
		local a = tilt + bend * (i - 1)
		local dy, dz = -math.cos(a) * seg, -math.sin(a) * seg
		table.insert(
			parts,
			b.add("Mag", "Block", v(width, seg + 0.01, depth), at(0, y + dy / 2, z + dz / 2, a), DARK, METAL)
		)
		y += dy
		z += dz
	end
	return parts[1]
end

-- Handguns share the P9 layout: a slide on a frame, the grip leaning back.
-- `len` is the slide length, `grip` the grip height, `magOut` how far the
-- magazine sticks out under it. With `barrelGroup` the barrel is a slot part.
local function handgun(
	b: Builder,
	len: number,
	grip: number,
	magOut: number,
	slideColor: Color3,
	frameColor: Color3,
	barrelGroup: string?
): BasePart
	local h = b.handle
	local front = -len / 2
	local frame = b.add("Frame", "Block", v(0.12, 0.12, len * 0.92), at(0, -0.02, 0.02), frameColor)
	local slide = b.add("Slide", "Block", v(0.125, 0.15, len), at(0, 0.11, 0), slideColor, METAL)
	slide:SetAttribute("Move", "Slide")
	local cut = b.add("SlideSerrations", "Block", v(0.13, 0.1, 0.12), at(0, 0.11, len / 2 - 0.1), DARK, METAL)
	cut:SetAttribute("Move", "Slide")
	b.add("Port", "Block", v(0.13, 0.05, 0.16), at(0, 0.15, -0.05), DARK, METAL)
	local barrel =
		b.add("Barrel", "Cyl", v(0.055, 0.055, 0.06), at(0, 0.11, front - 0.01), DARK, METAL, barrelGroup)
	-- The grip's top sits under the rear of the slide and leans back 0.3 rad.
	local gy = -0.07 - 0.955 * grip / 2
	local gz = len * 0.22 + 0.296 * grip / 2
	local g = b.add("Grip", "Block", v(0.12, grip, 0.19), at(0, gy, gz, -0.3), frameColor)
	b.add(
		"Mag",
		"Block",
		v(0.125, magOut, 0.2),
		g.CFrame * CFrame.new(0, -grip / 2 - magOut / 2, 0.01),
		DARK,
		METAL
	)
	b.add("TriggerGuard", "Block", v(0.03, 0.03, 0.2), at(0, -0.15, -0.07), frameColor)
	b.add("Trigger", "Block", v(0.02, 0.08, 0.03), at(0, -0.11, -0.01), DARK, METAL)
	b.add("RearSight", "Block", v(0.11, 0.04, 0.04), at(0, 0.205, len / 2 - 0.04), DARK, METAL, "irons")
	b.add("FrontSight", "Block", v(0.03, 0.04, 0.03), at(0, 0.195, front + 0.04), DARK, METAL, "irons")
	b.point("AimPoint", h, at(0, 0.215, len / 2 - 0.06))
	b.point("Muzzle", h, at(0, 0.11, front - 0.05))
	b.point("RightGrip", g, at(0, gy + 0.02, gz - 0.02))
	b.point("LeftGrip", g, at(-0.05, gy - 0.03, gz - 0.05))
	b.point("Mount_optic", slide, at(0, 0.185, len * 0.11))
	b.point("Mount_irons", h, at(0, 0.185, len / 2 - 0.04))
	b.point("Mount_tactical", frame, at(0, -0.1, front + 0.14))
	if barrelGroup then
		b.point("Mount_barrel", h, at(0, 0.11, front + 0.03))
		b.point("Mount_muzzle", barrel, at(0, 0.11, front - 0.04))
	end
	return g
end

builders.p9c_ember = function(b: Builder)
	handgun(b, 0.6, 0.34, 0.05, STEEL, POLY, "barrel")
end

builders.k45p_thorn = function(b: Builder)
	local g = handgun(b, 0.82, 0.42, 0.04, STEEL, GREY, "barrel")
	b.add("GripPanels", "Block", v(0.135, 0.3, 0.15), g.CFrame, WOOD, WOODEN)
	b.add("Hammer", "Block", v(0.05, 0.06, 0.05), at(0, 0.15, 0.43, 0.4), DARK, METAL)
	b.add("Bushing", "Cyl", v(0.09, 0.09, 0.02), at(0, 0.11, -0.41), STEEL, METAL)
end

builders.hn57_wisp = function(b: Builder)
	local g = handgun(b, 0.78, 0.46, 0.06, GREY, OLIVE, "barrel")
	b.add("GripTexture", "Block", v(0.125, 0.28, 0.16), g.CFrame, POLY)
	b.add("TriggerGuardFront", "Block", v(0.11, 0.05, 0.08), at(0, -0.12, -0.2), OLIVE)
end

builders.kp18_kestrel = function(b: Builder)
	local h = b.handle
	local g = handgun(b, 0.66, 0.36, 0.05, STEEL, POLY, nil)
	-- Long 20-round magazine well below the grip.
	b.add(
		"MagExtension",
		"Block",
		v(0.11, 0.3, 0.17),
		g.CFrame * CFrame.new(0, -0.36 / 2 - 0.2, 0.01),
		DARK,
		METAL
	)
	b.add("Selector", "Block", v(0.02, 0.04, 0.08), at(-0.065, 0.0, 0.18), DARK, METAL)
	b.add("StockLug", "Block", v(0.06, 0.08, 0.05), at(0, -0.12, 0.36), DARK, METAL)
	b.point("Mount_muzzle", h, at(0, 0.11, -0.37))
	b.point("Mount_stock", h, at(0, -0.1, 0.38))
end

builders.r357_lantern = function(b: Builder)
	local h = b.handle
	b.add("Frame", "Block", v(0.12, 0.2, 0.36), at(0, 0.04, 0.02), STEEL, METAL)
	b.add("TopStrap", "Block", v(0.1, 0.05, 0.34), at(0, 0.165, 0), STEEL, METAL)
	b.add("Cylinder", "Cyl", v(0.22, 0.22, 0.2), at(0, 0.06, -0.03), STEEL, METAL)
	for i = 0, 2 do
		b.add(
			"CylinderFlute",
			"Block",
			v(0.23, 0.03, 0.12),
			at(0, 0.06, -0.03) * CFrame.Angles(0, 0, i * math.pi / 3),
			DARK,
			METAL
		)
	end
	b.add("Barrel", "Cyl", v(0.08, 0.08, 0.5), at(0, 0.12, -0.4), STEEL, METAL, "barrel")
	b.add("BarrelLug", "Block", v(0.07, 0.07, 0.46), at(0, 0.06, -0.38), STEEL, METAL, "barrel")
	b.add("BarrelRib", "Block", v(0.04, 0.03, 0.5), at(0, 0.17, -0.4), STEEL, METAL, "barrel")
	b.add("Hammer", "Block", v(0.04, 0.09, 0.06), at(0, 0.18, 0.2, 0.4), DARK, METAL)
	b.add("Grip", "Block", v(0.12, 0.36, 0.17), at(0, -0.2, 0.25, -0.35), WOOD, WOODEN, "pistolgrip")
	b.add("TriggerGuard", "Block", v(0.03, 0.03, 0.2), at(0, -0.1, -0.02), STEEL, METAL)
	b.add("Trigger", "Block", v(0.02, 0.08, 0.03), at(0, -0.05, 0.02), DARK, METAL)
	b.add("FrontSight", "Block", v(0.025, 0.06, 0.06), at(0, 0.21, -0.6), DARK, METAL, "irons")
	b.add("RearSight", "Block", v(0.08, 0.04, 0.05), at(0, 0.215, 0.13), DARK, METAL, "irons")
	b.point("AimPoint", h, at(0, 0.235, 0.11))
	b.point("Muzzle", h, at(0, 0.12, -0.67))
	b.point("RightGrip", h, at(0, -0.18, 0.24)) -- on the frame: the grip may be swapped
	b.point("LeftGrip", h, at(-0.05, -0.24, 0.2))
	b.point("Mount_barrel", h, at(0, 0.12, -0.15))
	b.point("Mount_irons", h, at(0, 0.19, 0.13))
	b.point("Mount_pistolgrip", h, at(0, -0.06, 0.18))
end

builders.t9_hornet = function(b: Builder)
	local h = b.handle
	b.add("Receiver", "Block", v(0.16, 0.2, 0.95), at(0, 0.02, -0.05), STEEL, METAL)
	b.add("Port", "Block", v(0.165, 0.07, 0.22), at(0, 0.04, -0.1), DARK, METAL)
	local bolt = b.add("Bolt", "Block", v(0.17, 0.05, 0.12), at(0, 0.04, -0.08), STEEL, METAL)
	bolt:SetAttribute("Move", "Bolt")
	b.add("CockingTube", "Cyl", v(0.07, 0.07, 0.5), at(0, 0.08, -0.77), STEEL, METAL)
	b.add("CockingHandle", "Block", v(0.08, 0.03, 0.03), at(-0.06, 0.08, -0.9), DARK, METAL)
	local hg = b.add("Handguard", "Block", v(0.17, 0.15, 0.45), at(0, -0.03, -0.75), POLY, nil, "handguard")
	b.add("Barrel", "Cyl", v(0.06, 0.06, 0.25), at(0, 0, -1.0), DARK, METAL)
	b.add("TriLug", "Cyl", v(0.08, 0.08, 0.06), at(0, 0, -1.09), DARK, METAL)
	curvedMag(b, -0.08, -0.3, 0.17, 3, 0.1, 0.12, 0.1, 0.15)
	b.add("TriggerHousing", "Block", v(0.13, 0.1, 0.4), at(0, -0.13, 0.15), POLY)
	local grip = b.add("Grip", "Block", v(0.12, 0.32, 0.17), at(0, -0.3, 0.28, -0.3), POLY)
	b.add("TriggerGuard", "Block", v(0.03, 0.03, 0.2), at(0, -0.24, 0.08), POLY)
	b.add("Stock", "Block", v(0.15, 0.28, 0.74), at(0, -0.04, 0.8), POLY, nil, "stock")
	b.add("ButtPad", "Block", v(0.16, 0.32, 0.05), at(0, -0.05, 1.19), RUBBER, nil, "stock")
	-- Drum rear sight and a hooded front post on the cocking tube.
	local aimY = 0.235
	b.add("RearSightBase", "Block", v(0.09, 0.05, 0.1), at(0, 0.14, 0.3), DARK, METAL, "irons")
	b.add("RearDrum", "CylX", v(0.1, 0.12, 0.12), at(0, 0.19, 0.3), DARK, METAL, "irons")
	b.add("FrontSightBase", "Block", v(0.05, 0.06, 0.04), at(0, 0.14, -0.93), DARK, METAL, "irons")
	b.add(
		"FrontPost",
		"Block",
		v(0.02, aimY - 0.17, 0.02),
		at(0, (aimY + 0.17) / 2, -0.93),
		DARK,
		METAL,
		"irons"
	)
	b.add("FrontHoodL", "Block", v(0.015, 0.11, 0.04), at(-0.04, 0.2, -0.93), DARK, METAL, "irons")
	b.add("FrontHoodR", "Block", v(0.015, 0.11, 0.04), at(0.04, 0.2, -0.93), DARK, METAL, "irons")
	b.point("AimPoint", h, at(0, aimY, 0.28))
	b.point("Muzzle", h, at(0, 0, -1.13))
	b.point("RightGrip", grip, at(0, -0.29, 0.27))
	b.point("LeftGrip", hg, at(0, -0.11, -0.75))
	b.point("Mount_mount", h, at(0, 0.12, -0.02))
	b.point("Mount_irons", h, at(0, 0.12, 0.3))
	b.point("Mount_muzzle", h, at(0, 0, -1.12))
	b.point("Mount_handguard", h, at(0, -0.03, -0.52))
	b.point("Mount_stock", h, at(0, 0.02, 0.43))
end

builders.pp9_sable = function(b: Builder)
	local h = b.handle
	b.add("Receiver", "Block", v(0.16, 0.2, 0.75), at(0, 0.02, -0.05), STEEL, METAL)
	b.add("TopCover", "Block", v(0.15, 0.06, 0.55), at(0, 0.14, 0.04), STEEL, METAL)
	local bolt = b.add("ChargingHandle", "CylX", v(0.1, 0.04, 0.04), at(0.12, 0.06, -0.1), DARK, METAL)
	bolt:SetAttribute("Move", "Bolt")
	b.add("Dovetail", "Block", v(0.02, 0.06, 0.4), at(-0.09, 0.02, 0.05), DARK, METAL)
	b.add("Barrel", "Cyl", v(0.065, 0.065, 0.35), at(0, 0, -0.6), STEEL, METAL)
	local hg = b.add("Handguard", "Block", v(0.15, 0.12, 0.3), at(0, -0.05, -0.58), POLY)
	b.add("FrontSightBase", "Block", v(0.06, 0.1, 0.06), at(0, 0.07, -0.72), STEEL, METAL)
	curvedMag(b, -0.08, -0.22, 0.17, 2, 0.06, 0.1, 0.1, 0.15)
	local grip = b.add("Grip", "Block", v(0.12, 0.32, 0.17), at(0, -0.27, 0.22, -0.3), POLY)
	b.add("TriggerGuard", "Block", v(0.03, 0.03, 0.2), at(0, -0.12, 0.02), STEEL, METAL)
	-- Side-folding skeleton stock, shown open.
	b.add("StockHinge", "Block", v(0.12, 0.1, 0.06), at(0, 0.0, 0.35), DARK, METAL, "stock")
	b.add("StockTop", "Block", v(0.04, 0.04, 0.65), at(0, 0.03, 0.68), DARK, METAL, "stock")
	b.add("StockLow", "Block", v(0.04, 0.04, 0.66), at(0, -0.13, 0.68, 0.1), DARK, METAL, "stock")
	b.add("ButtPlate", "Block", v(0.14, 0.3, 0.05), at(0, -0.07, 1.02), RUBBER, nil, "stock")
	local aimY = 0.2
	b.add(
		"RearSight",
		"Block",
		v(0.1, aimY - 0.12, 0.12),
		at(0, (aimY + 0.12) / 2, -0.3),
		DARK,
		METAL,
		"irons"
	)
	b.add(
		"FrontPost",
		"Block",
		v(0.02, aimY - 0.12, 0.02),
		at(0, (aimY + 0.12) / 2, -0.72),
		DARK,
		METAL,
		"irons"
	)
	b.point("AimPoint", h, at(0, aimY, 0.25))
	b.point("Muzzle", h, at(0, 0, -0.79))
	b.point("RightGrip", grip, at(0, -0.26, 0.21))
	b.point("LeftGrip", hg, at(0, -0.12, -0.6))
	b.point("Mount_mount", h, at(0, 0.17, 0.05))
	b.point("Mount_irons", h, at(0, 0.12, -0.3))
	b.point("Mount_muzzle", h, at(0, 0, -0.775))
	b.point("Mount_stock", h, at(0, 0, 0.33))
	b.point("Mount_tactical", hg, at(0, -0.11, -0.62))
end

builders.pdw57_gale = function(b: Builder)
	local h = b.handle
	b.add("Body", "Block", v(0.22, 0.26, 1.2), at(0, -0.03, 0.25), POLY)
	b.add("Nose", "Block", v(0.18, 0.16, 0.15), at(0, 0, -0.42), POLY)
	b.add("Barrel", "Cyl", v(0.06, 0.06, 0.12), at(0, 0, -0.54), DARK, METAL)
	-- 50 rounds lying along the top, under the ring sight.
	local mag = b.add("Mag", "Block", v(0.18, 0.07, 0.85), at(0, 0.135, 0.2), Color3.fromRGB(40, 44, 46))
	mag.Transparency = 0.25
	local fore = b.add("FingerLoop", "Block", v(0.14, 0.2, 0.12), at(0, -0.25, -0.2), POLY)
	local grip = b.add("Grip", "Block", v(0.13, 0.3, 0.16), at(0, -0.3, 0.3, -0.25), POLY)
	b.add("TriggerLoop", "Block", v(0.1, 0.04, 0.45), at(0, -0.37, 0.05), POLY)
	b.add("Trigger", "Block", v(0.02, 0.08, 0.03), at(0, -0.22, 0.05), DARK, METAL)
	local bolt = b.add("ChargingHandle", "Block", v(0.04, 0.04, 0.08), at(0.12, 0.04, 0), DARK, METAL)
	bolt:SetAttribute("Move", "Bolt")
	b.add("ButtPad", "Block", v(0.2, 0.28, 0.04), at(0, -0.03, 0.87), RUBBER)
	b.point("AimPoint", h, at(0, 0.29, 0.1)) -- the ring sight is a part (optic slot)
	b.point("Muzzle", h, at(0, 0, -0.61))
	b.point("RightGrip", grip, at(0, -0.29, 0.29))
	b.point("LeftGrip", fore, at(0, -0.3, -0.2))
	b.point("Mount_optic", h, at(0, 0.17, -0.1))
	b.point("Mount_muzzle", h, at(0, 0, -0.6))
	b.point("Mount_rail_left", h, at(-0.11, -0.03, -0.25) * CFrame.Angles(0, 0, math.pi))
	b.point("Mount_rail_right", h, at(0.11, -0.03, -0.25))
end

-- Varnhold receivers: "74" (5.45), "47" (7.62, wood) and "12" (shotgun:
-- box magazine, thick barrel, no gas tube slot, no factory muzzle device).
local function vk(b: Builder, kind: string)
	local h = b.handle
	local wood = kind == "47"
	local shotgun = kind == "12"
	local furniture = if wood then WOOD else POLY
	local furnMat = if wood then WOODEN else nil
	local barrelEnd = if shotgun then -1.55 else -1.7
	local bore = if shotgun then 0.1 else 0.07
	local tubeGroup = if shotgun then nil else "gastube"
	local aimY = 0.21
	b.add("Receiver", "Block", v(0.17, 0.2, 1.0), at(0, -0.01, 0), STEEL, METAL)
	b.add("DustCover", "Block", v(0.16, 0.07, 0.82), at(0, 0.125, 0.08), STEEL, METAL, "dustcover")
	b.add("DustCoverRib", "Block", v(0.1, 0.02, 0.78), at(0, 0.165, 0.09), DARK, METAL, "dustcover")
	b.add("Dovetail", "Block", v(0.02, 0.06, 0.4), at(-0.095, 0.0, 0.1), DARK, METAL)
	local bolt = b.add("ChargingHandle", "CylX", v(0.12, 0.04, 0.04), at(0.13, 0.04, 0.15), DARK, METAL)
	bolt:SetAttribute("Move", "Bolt")
	b.add("Selector", "Block", v(0.015, 0.05, 0.3), at(0.09, 0.02, 0.22), DARK, METAL)
	b.add("RearSightBase", "Block", v(0.12, 0.06, 0.16), at(0, 0.12, -0.42), STEEL, METAL)
	b.add(
		"RearSight",
		"Block",
		v(0.1, aimY - 0.15, 0.12),
		at(0, (aimY + 0.15) / 2, -0.42),
		DARK,
		METAL,
		"irons"
	)
	local barrelLen = -0.5 - barrelEnd
	b.add("Barrel", "Cyl", v(bore, bore, barrelLen), at(0, 0, -0.5 - barrelLen / 2), STEEL, METAL)
	b.add("GasBlock", "Block", v(0.09, 0.16, 0.08), at(0, 0.06, -1.3), STEEL, METAL)
	b.add("GasTube", "Cyl", v(0.07, 0.07, 0.78), at(0, 0.11, -0.9), STEEL, METAL, tubeGroup)
	b.add("UpperGuard", "Block", v(0.12, 0.09, 0.4), at(0, 0.12, -0.72), furniture, furnMat, tubeGroup)
	local hg =
		b.add("Handguard", "Block", v(0.18, 0.16, 0.48), at(0, -0.03, -0.76), furniture, furnMat, "handguard")
	b.add("FrontSightBase", "Block", v(0.08, 0.1, 0.08), at(0, 0.07, barrelEnd + 0.12), STEEL, METAL)
	local fz = barrelEnd + 0.12
	b.add(
		"FrontPost",
		"Block",
		v(0.02, aimY - 0.12, 0.02),
		at(0, (aimY + 0.12) / 2, fz),
		DARK,
		METAL,
		"irons"
	)
	b.add("FrontEarL", "Block", v(0.015, 0.09, 0.04), at(-0.04, 0.16, fz), STEEL, METAL, "irons")
	b.add("FrontEarR", "Block", v(0.015, 0.09, 0.04), at(0.04, 0.16, fz), STEEL, METAL, "irons")
	local muzzleZ = barrelEnd - 0.01
	if kind == "74" then
		b.add("Brake", "Cyl", v(0.1, 0.1, 0.2), at(0, 0, barrelEnd - 0.1), STEEL, METAL, "muzzleDevice")
		b.add(
			"BrakePorts",
			"Block",
			v(0.105, 0.03, 0.08),
			at(0, 0.03, barrelEnd - 0.13),
			DARK,
			nil,
			"muzzleDevice"
		)
		muzzleZ = barrelEnd - 0.21
	elseif kind == "47" then
		b.add("Slant", "Cyl", v(0.09, 0.09, 0.12), at(0, 0, barrelEnd - 0.06), STEEL, METAL, "muzzleDevice")
		b.add(
			"SlantCut",
			"Wedge",
			v(0.09, 0.04, 0.06),
			at(0, 0.02, barrelEnd - 0.12),
			STEEL,
			METAL,
			"muzzleDevice"
		)
		muzzleZ = barrelEnd - 0.13
	end
	if shotgun then
		b.add("Mag", "Block", v(0.15, 0.3, 0.32), at(0, -0.26, -0.3, 0.05), DARK, METAL)
	else
		curvedMag(b, -0.1, -0.3, 0.2, 3, 0.12, if wood then 0.2 else 0.12, 0.11, 0.2)
	end
	b.add("Grip", "Block", v(0.12, 0.34, 0.17), at(0, -0.28, 0.32, -0.32), POLY, nil, "pistolgrip")
	b.add("TriggerGuard", "Block", v(0.03, 0.03, 0.22), at(0, -0.13, 0.12), STEEL, METAL)
	b.add("Trigger", "Block", v(0.02, 0.08, 0.03), at(0, -0.1, 0.15), DARK, METAL)
	local stock =
		b.add("Stock", "Block", v(0.15, 0.26, 0.8), at(0, -0.1, 0.9, 0.1), furniture, furnMat, "stock")
	b.add("StockComb", "Wedge", v(0.13, 0.06, 0.5), at(0, 0.06, 0.82, 0.1), furniture, furnMat, "stock")
	b.add("ButtPlate", "Block", v(0.16, 0.3, 0.04), at(0, -0.14, 1.32, 0.1), STEEL, METAL, "stock")
	b.point("AimPoint", h, at(0, aimY, 0.25))
	b.point("Muzzle", h, at(0, 0, muzzleZ))
	b.point("RightGrip", h, at(0, -0.28, 0.3)) -- on the receiver: the grip part may be swapped
	b.point("LeftGrip", hg, at(0, -0.12, -0.8))
	b.point("Mount_dustcover", h, at(0, 0.09, 0.49))
	b.point("Mount_mount", h, at(0, 0.18, 0.05))
	b.point("Mount_irons", h, at(0, 0.15, -0.42))
	b.point("Mount_muzzle", h, at(0, 0, barrelEnd))
	if not shotgun then
		b.point("Mount_gastube", h, at(0, 0.11, -0.51))
	end
	b.point("Mount_handguard", h, at(0, -0.03, -0.52))
	b.point("Mount_pistolgrip", h, at(0, -0.11, 0.3))
	b.point("Mount_stock", h, at(0, -0.03, 0.5))
	-- Child slots of the factory furniture (gone with it when swapped).
	b.point("Mount_rail_bottom", hg, at(0, -0.11, -0.8))
	b.point("Mount_buttpad", stock, at(0, -0.14, 1.34))
end

builders.vk74_stray = function(b: Builder)
	vk(b, "74")
end

builders.vk47_bastion = function(b: Builder)
	vk(b, "47")
end

builders.vs12_brute = function(b: Builder)
	vk(b, "12")
end

-- Batch 3 stand-ins until their art lands: the VK variants share the VK
-- layout (same slot paths), the service pistols the handgun one. Other
-- batch 3 guns use the plain carbine shape.
builders.vk556_marten = function(b: Builder)
	vk(b, "74")
end

builders.vk74k_spur = function(b: Builder)
	vk(b, "74")
end

builders.bg9_gallant = function(b: Builder)
	handgun(b, 0.84, 0.4, 0.04, STEEL, POLY, "barrel")
end

builders.dp45_rampart = function(b: Builder)
	handgun(b, 0.8, 0.44, 0.04, POLY, POLY, "barrel")
end

builders.vs9_hush = function(b: Builder)
	local h = b.handle
	local aimY = 0.25
	b.add("Receiver", "Block", v(0.17, 0.2, 0.8), at(0, -0.01, 0.05), STEEL, METAL)
	b.add("TopCover", "Block", v(0.16, 0.07, 0.62), at(0, 0.125, 0.12), STEEL, METAL)
	b.add("Dovetail", "Block", v(0.02, 0.06, 0.35), at(-0.095, 0, 0.1), DARK, METAL)
	local bolt = b.add("ChargingHandle", "CylX", v(0.12, 0.04, 0.04), at(0.13, 0.04, 0.2), DARK, METAL)
	bolt:SetAttribute("Move", "Bolt")
	-- The fat integral suppressor runs from the receiver to the muzzle.
	b.add("Can", "Cyl", v(0.19, 0.19, 1.05), at(0, 0, -0.88), DARK, METAL)
	b.add("CanCap", "Cyl", v(0.17, 0.17, 0.03), at(0, 0, -1.41), STEEL, METAL)
	local hg = b.add("Handguard", "Block", v(0.23, 0.21, 0.42), at(0, -0.02, -0.58), POLY, nil, "handguard")
	b.add(
		"RearSight",
		"Block",
		v(0.1, aimY - 0.09, 0.12),
		at(0, (aimY + 0.09) / 2, -0.28),
		DARK,
		METAL,
		"irons"
	)
	b.add("FrontSightBase", "Block", v(0.05, 0.06, 0.06), at(0, 0.12, -1.3), DARK, METAL)
	b.add(
		"FrontPost",
		"Block",
		v(0.02, aimY - 0.15, 0.02),
		at(0, (aimY + 0.15) / 2, -1.3),
		DARK,
		METAL,
		"irons"
	)
	curvedMag(b, -0.1, -0.2, 0.18, 2, 0.08, 0.06, 0.11, 0.17)
	b.add("Grip", "Block", v(0.12, 0.34, 0.17), at(0, -0.28, 0.33, -0.32), POLY, nil, "pistolgrip")
	b.add("TriggerGuard", "Block", v(0.03, 0.03, 0.22), at(0, -0.13, 0.13), STEEL, METAL)
	b.add("StockTop", "Block", v(0.04, 0.05, 0.75), at(0, 0.02, 0.82), DARK, METAL, "stock")
	b.add("StockLow", "Block", v(0.04, 0.05, 0.76), at(0, -0.155, 0.825, 0.12), DARK, METAL, "stock")
	local pad = b.add("ButtPlate", "Block", v(0.14, 0.32, 0.05), at(0, -0.08, 1.21), RUBBER, nil, "stock")
	b.point("AimPoint", h, at(0, aimY, 0.25))
	b.point("Muzzle", h, at(0, 0, -1.43))
	b.point("RightGrip", h, at(0, -0.28, 0.31))
	b.point("LeftGrip", hg, at(0, -0.13, -0.6))
	b.point("Mount_mount", h, at(0, 0.17, 0.1))
	b.point("Mount_irons", h, at(0, 0.09, -0.28))
	b.point("Mount_handguard", h, at(0, -0.02, -0.36))
	b.point("Mount_pistolgrip", h, at(0, -0.11, 0.31))
	b.point("Mount_stock", h, at(0, 0, 0.45))
	b.point("Mount_rail_bottom", hg, at(0, -0.125, -0.6))
	b.point("Mount_buttpad", pad, at(0, -0.08, 1.24))
end

builders.dg556_falke = function(b: Builder)
	local h = b.handle
	local aimY = 0.22
	b.add("Body", "Block", v(0.22, 0.26, 1.3), at(0, -0.05, 0.45), OLIVE)
	b.add("Rail", "Block", v(0.1, 0.05, 1.2), at(0, 0.11, 0.3), DARK, METAL)
	b.add("Port", "Block", v(0.225, 0.07, 0.2), at(0, 0.0, 0.6), DARK, METAL)
	local bolt = b.add("ChargingHandle", "Block", v(0.04, 0.04, 0.08), at(-0.12, 0.03, -0.05), DARK, METAL)
	bolt:SetAttribute("Move", "Bolt")
	local barrel = b.add("Barrel", "Cyl", v(0.075, 0.075, 0.95), at(0, 0, -0.675), DARK, METAL, "barrel")
	b.add("BarrelCollar", "Cyl", v(0.12, 0.12, 0.12), at(0, 0, -0.26), STEEL, METAL, "barrel")
	-- The magazine goes in behind the grip; a closed loop guards the trigger.
	b.add("Mag", "Block", v(0.13, 0.42, 0.24), at(0, -0.36, 0.72, 0.12), DARK, METAL)
	local grip = b.add("Grip", "Block", v(0.13, 0.34, 0.17), at(0, -0.3, 0.32, -0.25), OLIVE)
	b.add("TriggerLoop", "Block", v(0.1, 0.04, 0.42), at(0, -0.45, 0.14), OLIVE)
	b.add("LoopFront", "Block", v(0.08, 0.26, 0.05), at(0, -0.32, -0.06), OLIVE)
	b.add("Trigger", "Block", v(0.02, 0.08, 0.03), at(0, -0.23, 0.16), DARK, METAL)
	b.add("ButtPad", "Block", v(0.22, 0.3, 0.05), at(0, -0.06, 1.12), RUBBER)
	b.add(
		"RearSight",
		"Block",
		v(0.1, aimY - 0.135, 0.06),
		at(0, (aimY + 0.135) / 2, 0.55),
		DARK,
		METAL,
		"irons"
	)
	b.add(
		"FrontSight",
		"Block",
		v(0.03, aimY - 0.135, 0.04),
		at(0, (aimY + 0.135) / 2, -0.25),
		DARK,
		METAL,
		"irons"
	)
	b.point("AimPoint", h, at(0, aimY, 0.6))
	b.point("Muzzle", h, at(0, 0, -1.17))
	b.point("RightGrip", grip, at(0, -0.29, 0.31))
	b.point("LeftGrip", h, at(0, -0.22, -0.12))
	b.point("Mount_optic", h, at(0, 0.135, 0.2))
	b.point("Mount_irons", h, at(0, 0.135, 0.55))
	b.point("Mount_barrel", h, at(0, 0, -0.2))
	b.point("Mount_rail_bottom", h, at(0, -0.18, -0.12))
	b.point("Mount_rail_right", h, at(0.11, -0.05, -0.1))
	b.point("Mount_muzzle", barrel, at(0, 0, -1.15))
end

builders.dw308_talon = function(b: Builder)
	local h = b.handle
	local aimY = 0.27
	b.add("Receiver", "Block", v(0.16, 0.2, 1.05), at(0, 0, -0.075), STEEL, METAL)
	b.add("Port", "Block", v(0.165, 0.07, 0.24), at(0, 0.03, -0.15), DARK, METAL)
	local bolt = b.add("Bolt", "Block", v(0.17, 0.05, 0.12), at(0, 0.03, -0.12), STEEL, METAL)
	bolt:SetAttribute("Move", "Bolt")
	b.add("CockingTube", "Cyl", v(0.08, 0.08, 0.85), at(0, 0.11, -1.02), STEEL, METAL)
	b.add("CockingHandle", "Block", v(0.08, 0.03, 0.03), at(-0.07, 0.11, -1.2), DARK, METAL)
	local hg = b.add("Handguard", "Block", v(0.22, 0.2, 0.62), at(0, -0.01, -0.92), POLY, nil, "handguard")
	b.add("Barrel", "Cyl", v(0.075, 0.075, 1.3), at(0, -0.01, -1.25), DARK, METAL)
	b.add("FlashHider", "Cyl", v(0.1, 0.1, 0.18), at(0, -0.01, -1.99), DARK, METAL, "muzzleDevice")
	b.add("Mag", "Block", v(0.13, 0.46, 0.22), at(0, -0.32, -0.3, 0.08), DARK, METAL)
	b.add("Grip", "Block", v(0.13, 0.34, 0.17), at(0, -0.3, 0.32, -0.3), POLY, nil, "pistolgrip")
	b.add("TriggerHousing", "Block", v(0.14, 0.1, 0.4), at(0, -0.14, 0.2), POLY, nil, "pistolgrip")
	local stock = b.add("Stock", "Block", v(0.16, 0.28, 0.85), at(0, -0.05, 0.88), POLY, nil, "stock")
	b.add("ButtPad", "Block", v(0.17, 0.3, 0.05), at(0, -0.05, 1.33), RUBBER, nil, "stock")
	-- Drum rear sight on the receiver, hooded post on the cocking tube.
	b.add("RearSightBase", "Block", v(0.1, 0.06, 0.12), at(0, 0.13, 0.35), DARK, METAL, "irons")
	b.add("RearDrum", "CylX", v(0.1, 0.13, 0.13), at(0, 0.205, 0.35), DARK, METAL, "irons")
	b.add(
		"FrontPost",
		"Block",
		v(0.02, aimY - 0.15, 0.02),
		at(0, (aimY + 0.15) / 2, -1.45),
		DARK,
		METAL,
		"irons"
	)
	b.add("FrontHoodL", "Block", v(0.015, 0.14, 0.04), at(-0.045, 0.21, -1.45), DARK, METAL, "irons")
	b.add("FrontHoodR", "Block", v(0.015, 0.14, 0.04), at(0.045, 0.21, -1.45), DARK, METAL, "irons")
	b.point("AimPoint", h, at(0, aimY, 0.3))
	b.point("Muzzle", h, at(0, -0.01, -2.09))
	b.point("RightGrip", h, at(0, -0.3, 0.3))
	b.point("LeftGrip", hg, at(0, -0.11, -0.92))
	b.point("Mount_optic", h, at(0, 0.1, -0.1))
	b.point("Mount_irons", h, at(0, 0.1, 0.35))
	b.point("Mount_muzzle", h, at(0, -0.01, -1.9))
	b.point("Mount_handguard", h, at(0, -0.01, -0.6))
	b.point("Mount_pistolgrip", h, at(0, -0.1, 0.3))
	b.point("Mount_stock", h, at(0, 0, 0.45))
	b.point("Mount_rail_bottom", hg, at(0, -0.11, -1.0))
	b.point("Mount_buttpad", stock, at(0, -0.05, 1.36))
end

builders.vd54_steppe = function(b: Builder)
	local h = b.handle
	local aimY = 0.22
	b.add("Receiver", "Block", v(0.17, 0.2, 1.0), at(0, -0.01, 0), STEEL, METAL)
	b.add("DustCover", "Block", v(0.16, 0.07, 0.82), at(0, 0.125, 0.08), STEEL, METAL)
	b.add("Dovetail", "Block", v(0.02, 0.06, 0.4), at(-0.095, 0, 0.1), DARK, METAL)
	local bolt = b.add("ChargingHandle", "CylX", v(0.12, 0.04, 0.04), at(0.13, 0.04, 0.15), DARK, METAL)
	bolt:SetAttribute("Move", "Bolt")
	b.add("RearSightBase", "Block", v(0.12, 0.06, 0.16), at(0, 0.12, -0.42), STEEL, METAL)
	b.add(
		"RearSight",
		"Block",
		v(0.1, aimY - 0.15, 0.12),
		at(0, (aimY + 0.15) / 2, -0.42),
		DARK,
		METAL,
		"irons"
	)
	b.add("Barrel", "Cyl", v(0.07, 0.07, 1.85), at(0, 0, -1.425), STEEL, METAL)
	b.add("GasTube", "Cyl", v(0.07, 0.07, 0.62), at(0, 0.11, -0.82), STEEL, METAL)
	b.add("GasBlock", "Block", v(0.09, 0.15, 0.08), at(0, 0.06, -1.15), STEEL, METAL)
	local hg = b.add("Handguard", "Block", v(0.19, 0.24, 0.6), at(0, 0.03, -0.82), WOOD, WOODEN, "handguard")
	b.add("FrontSightBase", "Block", v(0.07, 0.1, 0.08), at(0, 0.07, -2.15), STEEL, METAL)
	b.add(
		"FrontPost",
		"Block",
		v(0.02, aimY - 0.12, 0.02),
		at(0, (aimY + 0.12) / 2, -2.15),
		DARK,
		METAL,
		"irons"
	)
	b.add("FlashHider", "Cyl", v(0.09, 0.09, 0.25), at(0, 0, -2.475), STEEL, METAL, "muzzleDevice")
	curvedMag(b, -0.1, -0.25, 0.15, 2, 0.08, 0.08, 0.12, 0.22)
	-- Thumbhole skeleton stock: the grip is its front leg.
	local grip = b.add("Grip", "Block", v(0.12, 0.32, 0.16), at(0, -0.27, 0.4, -0.25), WOOD, WOODEN)
	b.add("TriggerGuard", "Block", v(0.03, 0.03, 0.22), at(0, -0.13, 0.17), STEEL, METAL)
	b.add("StockComb", "Block", v(0.12, 0.1, 0.75), at(0, 0.05, 0.88), WOOD, WOODEN, "stock")
	b.add("StockLow", "Block", v(0.12, 0.08, 0.75), at(0, -0.38, 0.85), WOOD, WOODEN, "stock")
	b.add("Butt", "Block", v(0.14, 0.5, 0.1), at(0, -0.14, 1.25), WOOD, WOODEN, "stock")
	local pad = b.add("ButtPad", "Block", v(0.15, 0.52, 0.04), at(0, -0.14, 1.32), RUBBER, nil, "stock")
	b.point("AimPoint", h, at(0, aimY, 0.25))
	b.point("Muzzle", h, at(0, 0, -2.61))
	b.point("RightGrip", grip, at(0, -0.26, 0.39))
	b.point("LeftGrip", hg, at(0, -0.1, -0.85))
	b.point("Mount_mount", h, at(0, 0.18, 0.05))
	b.point("Mount_irons", h, at(0, 0.15, -0.42))
	b.point("Mount_muzzle", h, at(0, 0, -2.35))
	b.point("Mount_handguard", h, at(0, 0.03, -0.52))
	b.point("Mount_stock", h, at(0, 0, 0.5))
	b.point("Mount_rail_bottom", hg, at(0, -0.1, -0.85))
	b.point("Mount_buttpad", pad, at(0, -0.14, 1.34))
end

builders.vm91_ploughman = function(b: Builder)
	local h = b.handle
	local aimY = 0.2
	b.add("Receiver", "Cyl", v(0.14, 0.14, 0.7), at(0, 0.03, 0.05), STEEL, METAL)
	b.add("Barrel", "Cyl", v(0.08, 0.08, 2.0), at(0, 0.03, -1.3), STEEL, METAL)
	b.add("MagBox", "Block", v(0.12, 0.14, 0.3), at(0, -0.22, -0.05), STEEL, METAL)
	b.add("TriggerGuard", "Block", v(0.03, 0.03, 0.2), at(0, -0.24, 0.2), STEEL, METAL)
	b.add("Trigger", "Block", v(0.02, 0.08, 0.03), at(0, -0.2, 0.22), DARK, METAL)
	local boltBody = b.add("BoltBody", "Cyl", v(0.1, 0.1, 0.15), at(0, 0.03, 0.45), STEEL, METAL)
	boltBody:SetAttribute("Move", "Bolt")
	local bolt = b.add("BoltHandle", "CylX", v(0.2, 0.035, 0.035), at(0.12, 0.03, 0.3), STEEL, METAL)
	bolt:SetAttribute("Move", "Bolt")
	local knob = b.add("BoltKnob", "Ball", v(0.07, 0.07, 0.07), at(0.23, 0.03, 0.3), STEEL, METAL)
	knob:SetAttribute("Move", "Bolt")
	-- The full-length wooden stock (forend, bands and butt) is the stock slot.
	b.add("Forend", "Block", v(0.17, 0.16, 1.6), at(0, -0.04, -1.0), WOOD, WOODEN, "stock")
	b.add("UpperGuard", "Block", v(0.12, 0.05, 0.5), at(0, 0.09, -0.65), WOOD, WOODEN, "stock")
	b.add("Bed", "Block", v(0.16, 0.2, 0.4), at(0, -0.08, 0.15), WOOD, WOODEN, "stock")
	b.add("Wrist", "Block", v(0.14, 0.16, 0.4), at(0, -0.12, 0.5, 0.25), WOOD, WOODEN, "stock")
	b.add("Butt", "Block", v(0.16, 0.36, 0.65), at(0, -0.22, 0.95, 0.12), WOOD, WOODEN, "stock")
	local plate =
		b.add("ButtPlate", "Block", v(0.17, 0.38, 0.04), at(0, -0.26, 1.28, 0.12), STEEL, METAL, "stock")
	b.add("BandFront", "Block", v(0.19, 0.2, 0.04), at(0, -0.01, -1.6), STEEL, METAL, "stock")
	b.add("BandRear", "Block", v(0.19, 0.2, 0.04), at(0, -0.01, -0.95), STEEL, METAL, "stock")
	b.add("RearSightBase", "Block", v(0.1, 0.06, 0.18), at(0, 0.09, -0.4), STEEL, METAL)
	b.add(
		"RearLeaf",
		"Block",
		v(0.08, aimY - 0.12, 0.05),
		at(0, (aimY + 0.12) / 2, -0.4),
		DARK,
		METAL,
		"irons"
	)
	b.add(
		"FrontPost",
		"Block",
		v(0.02, aimY - 0.07, 0.02),
		at(0, (aimY + 0.07) / 2, -2.22),
		DARK,
		METAL,
		"irons"
	)
	b.add("FrontHoodL", "Block", v(0.015, 0.12, 0.05), at(-0.04, 0.14, -2.22), STEEL, METAL, "irons")
	b.add("FrontHoodR", "Block", v(0.015, 0.12, 0.05), at(0.04, 0.14, -2.22), STEEL, METAL, "irons")
	b.point("AimPoint", h, at(0, aimY, 0.25))
	b.point("Muzzle", h, at(0, 0.03, -2.32))
	b.point("RightGrip", h, at(0, -0.18, 0.48))
	b.point("LeftGrip", h, at(0, -0.12, -0.9))
	b.point("Mount_stock", h, at(0, -0.05, 0.4))
	b.point("Mount_irons", h, at(0, 0.12, -0.4))
	b.point("Mount_mount", h, at(0, 0.11, 0.0))
	b.point("Mount_muzzle", h, at(0, 0.03, -2.3))
	b.point("Mount_buttpad", plate, at(0, -0.26, 1.3))
end

builders.hn308_vantage = function(b: Builder)
	local h = b.handle
	b.add("Receiver", "Cyl", v(0.16, 0.16, 0.85), at(0, 0.03, 0), STEEL, METAL)
	b.add("Rail", "Block", v(0.1, 0.04, 0.9), at(0, 0.13, -0.05), DARK, METAL)
	local barrel = b.add("Barrel", "Cyl", v(0.11, 0.11, 1.0), at(0, 0.03, -0.92), DARK, METAL, "barrel")
	b.add("BarrelTaper", "Cyl", v(0.085, 0.085, 0.85), at(0, 0.03, -1.845), DARK, METAL, "barrel")
	b.add("Mag", "Block", v(0.12, 0.16, 0.26), at(0, -0.26, -0.05), DARK, METAL)
	b.add("TriggerGuard", "Block", v(0.03, 0.03, 0.22), at(0, -0.25, 0.2), DARK, METAL)
	local bolt = b.add("BoltHandle", "CylX", v(0.22, 0.04, 0.04), at(0.15, 0.03, 0.3), DARK, METAL)
	bolt:SetAttribute("Move", "Bolt")
	local knob = b.add("BoltKnob", "Ball", v(0.08, 0.08, 0.08), at(0.27, 0.0, 0.3), DARK, METAL)
	knob:SetAttribute("Move", "Bolt")
	-- Hunting stock: forend, grip and butt in one piece.
	b.add("Forend", "Block", v(0.18, 0.18, 1.0), at(0, -0.1, -0.75), OLIVE, nil, "stock")
	b.add("Bed", "Block", v(0.18, 0.2, 0.9), at(0, -0.1, 0.05), OLIVE, nil, "stock")
	b.add("Grip", "Block", v(0.13, 0.32, 0.17), at(0, -0.33, 0.4, -0.3), OLIVE, nil, "stock")
	b.add("Butt", "Block", v(0.17, 0.4, 0.8), at(0, -0.14, 1.05), OLIVE, nil, "stock")
	b.add("Cheek", "Block", v(0.12, 0.08, 0.5), at(0, 0.1, 1.0), OLIVE, nil, "stock")
	local pad = b.add("ButtPad", "Block", v(0.18, 0.42, 0.05), at(0, -0.14, 1.47), RUBBER, nil, "stock")
	b.point("AimPoint", h, at(0, 0.32, 0.3)) -- no irons: over the optic rail
	b.point("Muzzle", h, at(0, 0.03, -2.29))
	b.point("RightGrip", h, at(0, -0.31, 0.38))
	b.point("LeftGrip", h, at(0, -0.2, -0.6))
	b.point("Mount_optic", h, at(0, 0.15, -0.05))
	b.point("Mount_barrel", h, at(0, 0.03, -0.42))
	b.point("Mount_stock", h, at(0, -0.02, 0.43))
	b.point("Mount_tactical", h, at(0.1, -0.1, -0.9))
	b.point("Mount_muzzle", barrel, at(0, 0.03, -2.27))
	b.point("Mount_buttpad", pad, at(0, -0.14, 1.5))
end

builders.b20_coach = function(b: Builder)
	local h = b.handle
	b.add("Action", "Block", v(0.22, 0.2, 0.32), at(0, 0, 0.06), STEEL, METAL)
	b.add("TopLever", "Block", v(0.04, 0.02, 0.1), at(0.02, 0.11, 0.18), DARK, METAL)
	b.add("BarrelL", "Cyl", v(0.1, 0.1, 1.5), at(-0.05, 0.03, -0.85), DARK, METAL, "barrel")
	b.add("BarrelR", "Cyl", v(0.1, 0.1, 1.5), at(0.05, 0.03, -0.85), DARK, METAL, "barrel")
	b.add("Rib", "Block", v(0.04, 0.03, 1.5), at(0, 0.09, -0.85), DARK, METAL, "barrel")
	b.add(
		"Bead",
		"Ball",
		v(0.03, 0.03, 0.03),
		at(0, 0.12, -1.57),
		Color3.fromRGB(200, 196, 180),
		METAL,
		"barrel"
	)
	local fore = b.add("Forend", "Block", v(0.16, 0.1, 0.55), at(0, -0.07, -0.45), WOOD, WOODEN)
	b.add("HammerL", "Block", v(0.03, 0.08, 0.05), at(-0.05, 0.12, 0.2, 0.4), DARK, METAL)
	b.add("HammerR", "Block", v(0.03, 0.08, 0.05), at(0.05, 0.12, 0.2, 0.4), DARK, METAL)
	b.add("TriggerGuard", "Block", v(0.03, 0.03, 0.24), at(0, -0.14, 0.12), DARK, METAL)
	b.add("Triggers", "Block", v(0.02, 0.08, 0.06), at(0, -0.1, 0.12), DARK, METAL)
	b.add("Wrist", "Block", v(0.14, 0.17, 0.45), at(0, -0.1, 0.42, 0.3), WOOD, WOODEN, "stock")
	b.add("Butt", "Block", v(0.16, 0.36, 0.7), at(0, -0.2, 0.95, 0.12), WOOD, WOODEN, "stock")
	b.add("ButtPad", "Block", v(0.17, 0.38, 0.05), at(0, -0.24, 1.32, 0.12), RUBBER, nil, "stock")
	b.point("AimPoint", h, at(0, 0.13, 0.25))
	b.point("Muzzle", h, at(0, 0.03, -1.62))
	b.point("RightGrip", h, at(0, -0.2, 0.42))
	b.point("LeftGrip", fore, at(0, -0.12, -0.45))
	b.point("Mount_barrel", h, at(0, 0.03, -0.1))
	b.point("Mount_stock", h, at(0, -0.03, 0.22))
end

builders.lmg556_anvil = function(b: Builder)
	local h = b.handle
	local aimY = 0.3
	b.add("Receiver", "Block", v(0.2, 0.28, 1.0), at(0, 0, 0), STEEL, METAL)
	b.add("FeedCover", "Block", v(0.19, 0.06, 0.55), at(0, 0.17, 0.15), DARK, METAL)
	b.add("CoverRail", "Block", v(0.1, 0.04, 0.45), at(0, 0.22, 0.12), DARK, METAL)
	b.add("FeedTray", "Block", v(0.06, 0.1, 0.12), at(-0.13, 0.08, -0.1), DARK, METAL)
	local bolt = b.add("ChargingHandle", "Block", v(0.06, 0.04, 0.1), at(0.12, 0.04, -0.3), DARK, METAL)
	bolt:SetAttribute("Move", "Bolt")
	local barrel = b.add("Barrel", "Cyl", v(0.09, 0.09, 1.6), at(0, 0, -1.3), DARK, METAL, "barrel")
	b.add("FlashHider", "Cyl", v(0.11, 0.11, 0.16), at(0, 0, -2.18), DARK, METAL, "barrel")
	b.add("CarryHandle", "Block", v(0.05, 0.05, 0.35), at(0, 0.2, -0.7), POLY, nil, "barrel")
	b.add("CarryPostF", "Block", v(0.04, 0.15, 0.04), at(0, 0.12, -0.85), DARK, METAL, "barrel")
	b.add("CarryPostR", "Block", v(0.04, 0.15, 0.04), at(0, 0.12, -0.55), DARK, METAL, "barrel")
	b.add("FrontSightBase", "Block", v(0.06, 0.22, 0.06), at(0, 0.12, -1.75), DARK, METAL, "barrel")
	b.add("GasTube", "Cyl", v(0.06, 0.06, 0.9), at(0, -0.09, -1.0), DARK, METAL)
	b.add("GasBlock", "Block", v(0.08, 0.14, 0.08), at(0, -0.05, -1.45), DARK, METAL)
	local hg = b.add("Handguard", "Block", v(0.2, 0.14, 0.5), at(0, -0.1, -0.78), POLY, nil, "handguard")
	b.add("HeatShield", "Block", v(0.16, 0.04, 0.5), at(0, 0.08, -0.78), DARK, METAL, "handguard")
	-- Bipod folded forward under the gas block.
	b.add("BipodClamp", "Block", v(0.1, 0.06, 0.08), at(0, -0.15, -1.45), DARK, METAL, "bipod")
	b.add("BipodLegL", "Block", v(0.03, 0.03, 0.6), at(-0.05, -0.17, -1.77), DARK, METAL, "bipod")
	b.add("BipodLegR", "Block", v(0.03, 0.03, 0.6), at(0.05, -0.17, -1.77), DARK, METAL, "bipod")
	b.add("BoxMag", "Block", v(0.24, 0.36, 0.34), at(-0.04, -0.33, -0.15), OLIVE)
	local grip = b.add("Grip", "Block", v(0.13, 0.34, 0.17), at(0, -0.3, 0.35, -0.3), POLY)
	b.add("TriggerGuard", "Block", v(0.03, 0.03, 0.22), at(0, -0.17, 0.17), DARK, METAL)
	local stock = b.add("Stock", "Block", v(0.16, 0.3, 0.75), at(0, -0.05, 0.88), POLY, nil, "stock")
	b.add("ButtPad", "Block", v(0.17, 0.32, 0.05), at(0, -0.05, 1.28), RUBBER, nil, "stock")
	b.add("RearSight", "Block", v(0.1, aimY - 0.2, 0.06), at(0, (aimY + 0.2) / 2, 0.4), DARK, METAL, "irons")
	b.add(
		"FrontPost",
		"Block",
		v(0.02, aimY - 0.23, 0.02),
		at(0, (aimY + 0.23) / 2, -1.75),
		DARK,
		METAL,
		"irons"
	)
	b.point("AimPoint", h, at(0, aimY, 0.35))
	b.point("Muzzle", h, at(0, 0, -2.28))
	b.point("RightGrip", grip, at(0, -0.29, 0.34))
	b.point("LeftGrip", hg, at(0, -0.17, -0.8))
	b.point("Mount_optic", h, at(0, 0.24, 0.1))
	b.point("Mount_irons", h, at(0, 0.2, 0.4))
	b.point("Mount_barrel", h, at(0, 0, -0.5))
	b.point("Mount_handguard", h, at(0, -0.03, -0.52))
	b.point("Mount_stock", h, at(0, 0, 0.5))
	b.point("Mount_bipod", h, at(0, -0.12, -1.45))
	b.point("Mount_muzzle", barrel, at(0, 0, -2.26))
	b.point("Mount_rail_bottom", hg, at(0, -0.17, -0.9))
	b.point("Mount_buttpad", stock, at(0, -0.05, 1.31))
end

builders.vp54_thresher = function(b: Builder)
	local h = b.handle
	local aimY = 0.25
	b.add("Receiver", "Block", v(0.18, 0.24, 1.0), at(0, 0, -0.05), STEEL, METAL)
	b.add("FeedCover", "Block", v(0.17, 0.05, 0.7), at(0, 0.145, 0.05), DARK, METAL)
	b.add("Dovetail", "Block", v(0.02, 0.06, 0.35), at(-0.1, 0, 0.1), DARK, METAL)
	local bolt = b.add("ChargingHandle", "Block", v(0.06, 0.04, 0.1), at(0.12, -0.02, -0.35), DARK, METAL)
	bolt:SetAttribute("Move", "Bolt")
	local barrel = b.add("Barrel", "Cyl", v(0.09, 0.09, 1.7), at(0, 0.02, -1.4), DARK, METAL, "barrel")
	b.add("CarryHandle", "Block", v(0.04, 0.04, 0.3), at(0, 0.17, -0.75), POLY, nil, "barrel")
	b.add("CarryPost", "Block", v(0.04, 0.12, 0.04), at(0, 0.1, -0.75), DARK, METAL, "barrel")
	b.add("GasCylinder", "Cyl", v(0.07, 0.07, 1.1), at(0, -0.08, -1.15), DARK, METAL, "barrel")
	b.add("GasBlock", "Block", v(0.08, 0.16, 0.08), at(0, -0.03, -1.7), DARK, METAL, "barrel")
	b.add("FrontSightBase", "Block", v(0.06, 0.14, 0.06), at(0, 0.11, -2.1), DARK, METAL, "barrel")
	b.add("FlashHider", "Cyl", v(0.11, 0.11, 0.2), at(0, 0.02, -2.35), DARK, METAL, "muzzleDevice")
	b.add("BipodClamp", "Block", v(0.1, 0.06, 0.08), at(0, -0.15, -1.7), DARK, METAL, "bipod")
	b.add("BipodLegL", "Block", v(0.03, 0.03, 0.6), at(-0.05, -0.17, -2.02), DARK, METAL, "bipod")
	b.add("BipodLegR", "Block", v(0.03, 0.03, 0.6), at(0.05, -0.17, -2.02), DARK, METAL, "bipod")
	b.add("BeltBox", "Block", v(0.2, 0.3, 0.32), at(0.04, -0.3, -0.2), OLIVE)
	local grip = b.add("Grip", "Block", v(0.13, 0.34, 0.17), at(0, -0.29, 0.33, -0.3), POLY)
	b.add("TriggerGuard", "Block", v(0.03, 0.03, 0.22), at(0, -0.15, 0.15), DARK, METAL)
	b.add("StockTop", "Block", v(0.05, 0.06, 0.8), at(0, 0.02, 0.85), DARK, METAL, "stock")
	b.add("StockLow", "Block", v(0.05, 0.06, 0.82), at(0, -0.2, 0.85, 0.2), DARK, METAL, "stock")
	local pad = b.add("ButtPlate", "Block", v(0.15, 0.38, 0.06), at(0, -0.12, 1.27), RUBBER, nil, "stock")
	b.add(
		"RearSight",
		"Block",
		v(0.1, aimY - 0.17, 0.12),
		at(0, (aimY + 0.17) / 2, -0.45),
		DARK,
		METAL,
		"irons"
	)
	b.add(
		"FrontPost",
		"Block",
		v(0.02, aimY - 0.18, 0.02),
		at(0, (aimY + 0.18) / 2, -2.1),
		DARK,
		METAL,
		"irons"
	)
	b.add("FrontHoodL", "Block", v(0.015, 0.1, 0.04), at(-0.04, 0.21, -2.1), DARK, METAL, "irons")
	b.add("FrontHoodR", "Block", v(0.015, 0.1, 0.04), at(0.04, 0.21, -2.1), DARK, METAL, "irons")
	b.point("AimPoint", h, at(0, aimY, 0.3))
	b.point("Muzzle", h, at(0, 0.02, -2.46))
	b.point("RightGrip", grip, at(0, -0.28, 0.32))
	b.point("LeftGrip", h, at(0, -0.14, -0.65))
	b.point("Mount_mount", h, at(0, 0.17, 0.05))
	b.point("Mount_irons", h, at(0, 0.17, -0.45))
	b.point("Mount_barrel", h, at(0, 0.02, -0.55))
	b.point("Mount_stock", h, at(0, 0, 0.45))
	b.point("Mount_bipod", h, at(0, -0.12, -1.7))
	b.point("Mount_muzzle", barrel, at(0, 0.02, -2.25))
	b.point("Mount_buttpad", pad, at(0, -0.12, 1.3))
end

-- Anything unknown gets a plain carbine shape.
local function generic(b: Builder)
	rifle(b, false)
end

-- Helpers --------------------------------------------------------------------

local function findAttachment(root: Instance, name: string): Attachment?
	for _, d in root:GetDescendants() do
		if d:IsA("Attachment") and d.Name == name then
			return d
		end
	end
	return nil
end

-- Snap a part model so its "Mount" attachment sits on `target` (world CFrame).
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

-- Fallback part shapes, built relative to the mount (-Z forward) ---------------

local function isSuppressor(def: Types.ModDef): boolean
	return (def.loudness ~= nil and def.loudness < 0.7) or string.sub(def.id, 1, 5) == "supp_"
end

local function isHeavyStock(def: Types.ModDef): boolean
	return (def.ergonomics or 0) < 0 or string.find(def.id, "heavy", 1, true) ~= nil
end

local function hasTag(def: Types.ModDef, tag: string): boolean
	return def.tags ~= nil and table.find(def.tags, tag) ~= nil
end

local function hasChild(def: Types.ModDef, name: string): boolean
	for _, s in def.slots or {} do
		if s.name == name then
			return true
		end
	end
	return false
end

-- Where a child slot sits on a fallback part (relative to the part's mount),
-- for shapes that don't place Mount_<child> themselves.
local function childOffset(def: Types.ModDef, name: string, len: number): CFrame
	if name == "muzzle" then
		return if def.slot == "barrel" then at(0, 0, -len) else at(0, 0, -0.1)
	elseif name == "gasblock" then
		return at(0, 0.03, -len * 0.65)
	elseif name == "rail_top" then
		return at(0, 0.14, -len * 0.5)
	elseif name == "rail_bottom" then
		return at(0, -0.12, -len * 0.55)
	elseif name == "rail_left" then
		return at(-0.12, 0, -len * 0.7) * CFrame.Angles(0, 0, math.pi)
	elseif name == "rail_right" then
		return at(0.12, 0, -len * 0.7)
	elseif name == "extension" then
		return at(0, 0, -len)
	elseif name == "buttpad" then
		if def.slot == "stock" and isHeavyStock(def) then
			return at(0, -0.08, 0.87)
		end
		return at(0, -0.08, 0.76)
	elseif name == "piggyback" then
		return at(0, if (def.magnification or 1) > 2 then 0.26 else 0.2, 0)
	elseif name == "optic" then
		return at(0, 0.12, 0)
	elseif name == "mlok_bottom" then
		return at(0, -0.12, -len * 0.45)
	elseif name == "mlok_left" then
		return at(-0.12, 0, -len * 0.6) * CFrame.Angles(0, 0, math.pi)
	elseif name == "mlok_right" then
		return at(0.12, 0, -len * 0.6)
	elseif name == "bipod" then
		return at(0, -0.12, -len * 0.85)
	elseif name == "rail" then
		return at(0, -0.04, 0)
	elseif name == "pistolgrip" then
		return at(0, -0.14, -0.2)
	elseif name == "stock" then
		-- Stock adapters: the stock goes on behind them.
		return at(0, 0, 0.12)
	end
	return CFrame.identity
end

-- `slotName` is the slot the part sits in ("mlok_left", "stock", ...).
local function fallbackPart(b: Builder, def: Types.ModDef, mount: CFrame, slotName: string)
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
	local len = def.length or 1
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
		elseif mag <= 1 and hasTag(def, "mini_dot") and def.id ~= "optic_rd_pip" then
			local body = add("MicroBase", "Block", v(0.08, 0.03, 0.1), at(0, 0.015, 0), DARK, METAL)
			add("MicroHood", "Block", v(0.08, 0.07, 0.03), at(0, 0.06, -0.04), DARK, METAL)
			point("AimPoint", body, at(0, 0.065, 0.02))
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
			local scopeLen = if long then 1.1 else 0.8
			local bell = if long then 0.22 else 0.17
			add("RingFront", "Block", v(0.12, 0.14, 0.06), at(0, 0.07, -0.15), DARK, METAL)
			add("RingRear", "Block", v(0.12, 0.14, 0.06), at(0, 0.07, 0.15), DARK, METAL)
			local tube = add("ScopeTube", "Cyl", v(0.12, 0.12, scopeLen), at(0, 0.17, 0), DARK, METAL)
			add("ScopeBell", "Cyl", v(bell, bell, 0.22), at(0, 0.17, -scopeLen / 2 - 0.08), DARK, METAL)
			add("ScopeEyepiece", "Cyl", v(0.15, 0.15, 0.16), at(0, 0.17, scopeLen / 2 + 0.05), DARK, METAL)
			add("ScopeTurret", "CylY", v(0.07, 0.07, 0.07), at(0, 0.25, 0), DARK, METAL)
			add("ScopeTurretSide", "CylX", v(0.07, 0.07, 0.07), at(0.08, 0.17, 0), DARK, METAL)
			point("AimPoint", tube, at(0, 0.17, scopeLen / 2 + 0.15))
		end
	elseif slot == "muzzle" then
		if def.slots ~= nil then
			-- Thread adapter: a short collar that carries the next device.
			local collar = add("Adapter", "Cyl", v(0.09, 0.09, 0.1), at(0, 0, -0.05), STEEL, METAL)
			point("Muzzle", collar, at(0, 0, -0.1))
		elseif isSuppressor(def) then
			local can = add("Suppressor", "Cyl", v(0.16, 0.16, 0.65), at(0, 0, -0.33), DARK, METAL)
			point("Muzzle", can, at(0, 0, -0.67))
		else
			local device = add("MuzzleDevice", "Cyl", v(0.1, 0.1, 0.2), at(0, 0, -0.1), DARK, METAL)
			add("MuzzlePorts", "Block", v(0.105, 0.03, 0.1), at(0, 0.03, -0.12), RUBBER)
			point("Muzzle", device, at(0, 0, -0.21))
		end
	elseif slot == "barrel" then
		local barrel = add("Barrel", "Cyl", v(0.075, 0.075, len), at(0, 0, -len / 2), DARK, METAL)
		add("BarrelCrown", "Cyl", v(0.085, 0.085, 0.04), at(0, 0, -len + 0.02), STEEL, METAL)
		point("Muzzle", barrel, at(0, 0, -len - 0.02))
	elseif slot == "gasblock" then
		add("GasBlock", "Block", v(0.1, 0.1, 0.08), at(0, 0.02, 0), DARK, METAL)
		if hasTag(def, "gas_tall") then
			add("SightPost", "Block", v(0.04, 0.16, 0.04), at(0, 0.15, 0), DARK, METAL)
		end
	elseif slot == "handguard" then
		local body = add("Handguard", "Block", v(0.24, 0.22, len), at(0, 0, -len / 2), POLY)
		add("HandguardRail", "Block", v(0.1, 0.04, len), at(0, 0.13, -len / 2), DARK, METAL)
		for i = 1, math.max(1, math.floor(len / 0.25)) do
			add("Vent", "Block", v(0.245, 0.03, 0.08), at(0, 0.02, -i * 0.22 + 0.06), DARK)
		end
		point("LeftGrip", body, at(0, -0.13, -len * 0.55))
	elseif slot == "rail_ext" then
		add("RailExtension", "Block", v(0.25, 0.22, len), at(0, 0, -len / 2), POLY)
		add("RailExtensionTop", "Block", v(0.1, 0.04, len), at(0, 0.13, -len / 2), DARK, METAL)
	elseif slot == "pistolgrip" then
		local tilt = if (def.adsTime or 0) < 0 then -0.15 else -0.35
		local g = add("PistolGrip", "Block", v(0.13, 0.36, 0.18), at(0, -0.17, 0.07, tilt), POLY)
		if (def.ergonomics or 0) >= 4 then
			add("PalmSwell", "Block", v(0.15, 0.14, 0.1), at(0, -0.2, 0.12, tilt), RUBBER)
		end
		point("RightGrip", g, at(0, -0.16, 0.05))
	elseif slot == "stock" then
		if hasChild(def, "stock") then
			-- Stock adapter: a short block and tube that carry another stock.
			add("StockAdapter", "Block", v(0.14, 0.16, 0.12), at(0, 0, 0.06), DARK, METAL)
			add("AdapterTube", "Cyl", v(0.11, 0.11, 0.45), at(0, 0.01, 0.3), DARK, METAL)
		elseif isHeavyStock(def) then
			add("HeavyStock", "Block", v(0.18, 0.38, 0.8), at(0, -0.07, 0.42), POLY)
			add("HeavyStockPad", "Block", v(0.19, 0.42, 0.06), at(0, -0.08, 0.84), RUBBER)
		elseif def.slots == nil then
			add("LightStockTop", "Block", v(0.06, 0.06, 0.7), at(0, 0.03, 0.37), DARK, METAL)
			add("LightStockLow", "Block", v(0.06, 0.06, 0.6), at(0, -0.17, 0.45, 0.2), DARK, METAL)
			add("LightStockPad", "Block", v(0.14, 0.32, 0.05), at(0, -0.08, 0.73), RUBBER)
		else
			add("Stock", "Block", v(0.17, 0.3, 0.6), at(0, -0.06, 0.44), POLY)
			add("StockCheek", "Wedge", v(0.15, 0.08, 0.4), at(0, 0.13, 0.45), POLY)
		end
	elseif slot == "buttpad" then
		local thick = if (def.recoil or 0) <= -0.03 then 0.08 else 0.04
		add("ButtPad", "Block", v(0.19, 0.36, thick), at(0, 0, thick / 2), RUBBER)
	elseif slot == "charging" then
		add("ChargingHandle", "Block", v(0.16, 0.035, 0.08), at(0, 0, 0), DARK, METAL)
		if (def.ergonomics or 0) > 0 then
			add("ChargingLatch", "Block", v(0.08, 0.04, 0.06), at(-0.1, 0, 0.01), DARK, METAL)
		end
	elseif slot == "mount" then
		local optic = if def.slots then def.slots[1] else nil
		if optic ~= nil and optic.secondary then
			-- Offset mount: the dot sits beside the main sight, turned 45 degrees.
			local arm = add("OffsetArm", "Block", v(0.1, 0.04, 0.08), at(0.06, 0.03, 0), DARK, METAL)
			b.point(`Mount_{optic.name}`, arm, mount * at(0.1, 0.06, 0) * CFrame.Angles(0, 0, -math.pi / 4))
		else
			add("Riser", "Block", v(0.11, 0.12, 0.22), at(0, 0.06, 0), DARK, METAL)
		end
	elseif slot == "foregrip" then
		if string.find(def.id, "angle", 1, true) then
			local g = add("AngledGrip", "Wedge", v(0.1, 0.1, 0.3), at(0, -0.06, 0.02), POLY)
			point("LeftGrip", g, at(0, -0.08, 0.08))
		else
			local g = add("VerticalGrip", "Block", v(0.1, 0.3, 0.11), at(0, -0.15, 0), POLY)
			point("LeftGrip", g, at(0, -0.2, 0))
		end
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
	elseif slot == "dustcover" then
		-- Receiver cover, from the rear of the receiver forward.
		local dlen = def.length or 0.82
		add("DustCover", "Block", v(0.16, 0.07, dlen), at(0, 0.035, -dlen / 2), STEEL, METAL)
		if hasChild(def, "rail_top") then
			local rail =
				add("CoverRail", "Block", v(0.1, 0.05, dlen * 0.8), at(0, 0.095, -dlen * 0.45), DARK, METAL)
			point("Mount_rail_top", rail, at(0, 0.12, -dlen * 0.45))
		else
			add("CoverRib", "Block", v(0.1, 0.02, dlen * 0.95), at(0, 0.075, -dlen / 2), DARK, METAL)
		end
	elseif slot == "gastube" then
		-- Tube over the barrel with the upper guard on its rear half.
		local glen = def.length or 0.78
		add("GasTube", "Cyl", v(0.07, 0.07, glen), at(0, 0, -glen / 2), STEEL, METAL)
		if hasChild(def, "rail_top") then
			local rail =
				add("TubeRail", "Block", v(0.12, 0.07, glen * 0.6), at(0, 0.03, -glen * 0.3), DARK, METAL)
			point("Mount_rail_top", rail, at(0, 0.065, -glen * 0.3))
		else
			add("UpperGuard", "Block", v(0.12, 0.09, glen * 0.5), at(0, 0.01, -glen * 0.25), POLY)
		end
	elseif slot == "bipod" then
		-- Clamp with both legs folded forward.
		add("BipodClamp", "Block", v(0.1, 0.06, 0.08), at(0, -0.03, 0), DARK, METAL)
		add("BipodLegL", "Block", v(0.03, 0.03, 0.55), at(-0.045, -0.06, -0.29), DARK, METAL)
		add("BipodLegR", "Block", v(0.03, 0.03, 0.55), at(0.045, -0.06, -0.29), DARK, METAL)
		add("BipodFeet", "Block", v(0.12, 0.03, 0.04), at(0, -0.06, -0.56), RUBBER)
	elseif slot == "rail_seg" then
		-- Short rail panel on a handguard face; Mount_rail sits on its outer
		-- face, in the mount's own frame (side slots point out along +X).
		local rlen = def.length or 0.25
		local side = string.find(slotName, "left", 1, true) ~= nil
			or string.find(slotName, "right", 1, true) ~= nil
		local top = string.find(slotName, "top", 1, true) ~= nil
		if side then
			local panel = add("RailPanel", "Block", v(0.04, 0.08, rlen), at(0.02, 0, 0), DARK, METAL)
			point("Mount_rail", panel, at(0.04, 0, 0))
		elseif top then
			local panel = add("RailPanel", "Block", v(0.08, 0.04, rlen), at(0, 0.02, 0), DARK, METAL)
			point("Mount_rail", panel, at(0, 0.04, 0))
		else
			local panel = add("RailPanel", "Block", v(0.08, 0.04, rlen), at(0, -0.02, 0), DARK, METAL)
			point("Mount_rail", panel, at(0, -0.04, 0))
		end
	else
		add("Part", "Block", v(0.1, 0.1, 0.1), CFrame.identity, DARK, METAL)
	end
	-- Mounts for child slots the shape didn't place itself.
	for _, child in def.slots or {} do
		if findAttachment(b.model, `Mount_{child.name}`) == nil then
			b.point(`Mount_{child.name}`, b.handle, mount * childOffset(def, child.name, len))
		end
	end
end

-- Other attachment names to try when a host has no Mount_<slot name>
-- (art made before the part tree used one mount per slot type).
local MOUNT_ALIASES: { [string]: { string } } = {
	foregrip = { "grip" },
	rail_bottom = { "foregrip", "grip" },
	rail_left = { "tactical" },
	rail_right = { "tactical" },
	rail_top = { "tactical" },
	extension = { "handguard" },
	pistolgrip = { "stock" },
}

-- Optic lenses ("Lens" parts) are clear glass with a faint blue coat, so the
-- world shows through them when aiming.
local LENS_TINT = Color3.fromRGB(150, 190, 215)
local function glass(model: Model)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") and d.Name == "Lens" then
			for _, look in d:GetChildren() do
				if look:IsA("SurfaceAppearance") then
					look:Destroy()
				end
			end
			d.Material = Enum.Material.Glass
			d.Color = LENS_TINT
			d.Transparency = 0.86
			d.Reflectance = 0.15
			d.CastShadow = false
		end
	end
end

-- Weapon art pieces that are the iron sights (Group "irons").
local IRON_PARTS: { [string]: boolean } = { SightFront = true, SightRear = true }

-- Build the gun for `itemId` with its part tree (flattened: slot path -> part id).
function GunModel.build(itemId: string, mods: { [string]: string }?): Gun
	local fitted: { [string]: string } = mods or {}
	local fromAsset = false

	local asset = ArtAssets.find("Weapons", itemId)
	local model: Model
	local handle: BasePart
	if asset ~= nil and asset.PrimaryPart ~= nil then
		fromAsset = true
		model = asset:Clone()
		prepare(model)
		glass(model)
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

	-- Factory parts are drawn by the weapon model itself. A slot path "changed"
	-- when it, or a slot above it, no longer holds its factory part: the
	-- weapon's own pieces for it (Group attribute) are hidden.
	local defaults = WeaponMods.defaultsOf(itemId)
	local function changed(path: string): boolean
		local prefix = ""
		for segment in string.gmatch(path, "[^/]+") do
			prefix = if prefix == "" then segment else `{prefix}/{segment}`
			if fitted[prefix] ~= defaults[prefix] then
				return true
			end
		end
		return false
	end
	local muzzlePath = "muzzle"
	if Weapons.get(itemId) ~= nil then
		for _, s in WeaponMods.slotTree(WeaponMods.build(itemId)) do
			if s.slot.name == "muzzle" then
				muzzlePath = s.path
				break
			end
		end
	end
	-- Iron sights: weapons with an "irons" slot show their own sights only
	-- while that slot holds the factory part, and folding sights lie down
	-- (hidden) under an optic. Weapons without the slot lose them to an optic.
	local tree = WeaponMods.fromFlat(itemId, fitted)
	local stats = Weapons.get(itemId)
	local hasIronSlot = stats ~= nil and Weapons.hasSlot(stats, "irons")
	local function ironsHidden(): boolean
		if not hasIronSlot then
			return changed("optic")
		end
		if changed("irons") then
			return true
		end
		local ironsId = fitted.irons
		if ironsId == nil then
			return true
		end
		local irons = WeaponMods.get(ironsId)
		local folding = irons ~= nil and irons.tags ~= nil and table.find(irons.tags, "folding") ~= nil
		return folding and (WeaponMods.mainOptic(tree)) ~= nil
	end
	local hideIrons = ironsHidden()
	-- Groups the weapon art has pieces for (its baked factory parts).
	local artGroups: { [string]: boolean } = {}
	-- Centre of the weapon pieces still shown per slot path (gunsmith markers).
	local groupSum: { [string]: Vector3 } = {}
	local groupCount: { [string]: number } = {}
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			if fromAsset and IRON_PARTS[d.Name] then
				d:SetAttribute("Group", "irons")
			end
			local group = d:GetAttribute("Group") :: string?
			if group ~= nil then
				if fromAsset then
					artGroups[group] = true
				end
				local hide = if group == "irons"
					then hideIrons
					else changed(if group == "muzzleDevice" then muzzlePath else group)
				if hide then
					d:Destroy()
				else
					local key = if group == "muzzleDevice" then muzzlePath else group
					groupSum[key] = (groupSum[key] or Vector3.zero) + d.Position
					groupCount[key] = (groupCount[key] or 0) + 1
				end
			end
		end
	end

	-- Parts, down the tree. Each lands in its own sub-model (kept out of the gun
	-- model until the end, so lookups on `model` only see the weapon's own points).
	local drawn: { [string]: Model } = {}
	local subModels: { Model } = {}
	local order: { Model } = {}

	local function mountFor(path: string, slot: Types.SlotDef): Attachment?
		local names = { `Mount_{slot.name}` }
		for _, t in slot.types do
			table.insert(names, `Mount_{t}`)
		end
		for _, alias in MOUNT_ALIASES[slot.name] or {} do
			table.insert(names, `Mount_{alias}`)
		end
		local segments = string.split(path, "/")
		local hosts: { Instance } = {}
		for depth = #segments - 1, 1, -1 do
			local host = drawn[table.concat(segments, "/", 1, depth)]
			if host ~= nil then
				table.insert(hosts, host)
			end
		end
		table.insert(hosts, model)
		for _, host in hosts do
			for _, name in names do
				local a = findAttachment(host, name)
				if a ~= nil then
					return a
				end
			end
		end
		return nil
	end

	for _, e in WeaponMods.walk(tree) do
		local def = WeaponMods.get(e.part.defId)
		local partAsset = ArtAssets.find("Mods", e.part.defId)
		local hasArt = partAsset ~= nil
		local factory = not changed(e.path)
		local inWeaponArt = factory and not WeaponArt.FACTORY_NOT_IN_ART[e.part.defId]
		-- A factory part baked into the weapon art (its group is there) isn't
		-- drawn again from its own Mods art.
		local baked = WeaponArt.bakedInWeapon(e.part.defId, factory, e.path, e.slot.name, artGroups)
		if def == nil or (not hasArt and inWeaponArt) or baked then
			continue -- unknown, or a factory part the weapon model already shows
		end
		local mount = mountFor(e.path, e.slot)
		if mount == nil then
			continue
		end
		local sub: Model
		if partAsset ~= nil then
			sub = partAsset:Clone()
			prepare(sub)
			glass(sub)
			snap(sub, mount.WorldCFrame)
		else
			sub = Instance.new("Model")
			local sb = builder(sub, Vector3.new(0.05, 0.05, 0.05))
			sb.handle.CFrame = mount.WorldCFrame
			fallbackPart(sb, def, mount.WorldCFrame, e.slot.name)
		end
		sub.Name = `Part_{(string.gsub(e.path, "/", "_"))}`
		sub:SetAttribute("Path", e.path)
		drawn[e.path] = sub
		table.insert(subModels, sub)
		table.insert(order, sub)
	end
	-- Click points for every slot (before the part models join the gun, so
	-- mount lookups still see only the weapon's own points).
	local slotPoints: { [string]: Vector3 } = {}
	local nearParent: { [string]: number } = {}
	for _, s in WeaponMods.slotTree(tree) do
		local sub = drawn[s.path]
		local count = groupCount[s.path]
		local point: Vector3? = nil
		if sub ~= nil then
			point = (sub:GetBoundingBox()).Position
		elseif s.part ~= nil and count ~= nil and count > 0 then
			point = groupSum[s.path] / count
		else
			local mount = mountFor(s.path, s.slot)
			if mount ~= nil then
				point = mount.WorldPosition
			end
		end
		if point == nil then
			-- No art for it: stack it just above the slot it hangs on.
			local segments = string.split(s.path, "/")
			local parentPath = table.concat(segments, "/", 1, #segments - 1)
			local base = slotPoints[parentPath] or handle.Position
			local k = (nearParent[parentPath] or 0) + 1
			nearParent[parentPath] = k
			point = base + Vector3.new(0, 0.12 * k, 0)
		end
		slotPoints[s.path] = point :: Vector3
	end
	for _, sub in subModels do
		sub.Parent = model
	end
	local optic, opticPath = WeaponMods.mainOptic(tree)
	local opticModel = if opticPath then drawn[opticPath] else nil

	-- Collect parts and their offsets from the handle.
	local parts: { BasePart } = {}
	local offsets: { CFrame } = {}
	local indexOf: { [BasePart]: number } = {}
	local moving: { [string]: { number } } = {}
	local roles: { [string]: { number } } = {}
	local handleCf = handle.CFrame
	local function inModel(d: Instance): boolean
		for _, sub in subModels do
			if d:IsDescendantOf(sub) then
				return true
			end
		end
		return false
	end
	-- The move kind / role of a part: its own, else the nearest weapon part
	-- above it (pieces welded under a named mesh move with it).
	local function inherited(d: BasePart): (string?, string?)
		local move: string? = nil
		local role: string? = nil
		local node: Instance? = d
		while node ~= nil and node ~= model and node:IsA("BasePart") do
			move = move or (node:GetAttribute("Move") :: string?) or GunParts.moveKind(node.Name)
			role = role or GunParts.roleOf(node.Name)
			node = node.Parent
		end
		return move, role
	end
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			table.insert(parts, d)
			local offset: CFrame = handleCf:ToObjectSpace(d.CFrame)
			table.insert(offsets, offset)
			indexOf[d] = #parts
			local move, role = inherited(d)
			if role ~= nil and inModel(d) then
				role = nil -- a fitted part's own pieces are never the weapon's
			end
			if move ~= nil then
				local list: { number } = moving[move] or {}
				moving[move] = list
				table.insert(list, #parts)
			end
			if role ~= nil then
				local list: { number } = roles[role] or {}
				roles[role] = list
				table.insert(list, #parts)
			end
		end
	end

	local opticParts: { number } = {}
	if opticModel == nil and optic ~= nil then
		-- The factory optic is baked into the weapon art (its Group).
		for i, p in parts do
			if p:GetAttribute("Group") == opticPath then
				table.insert(opticParts, i)
			end
		end
	end
	if opticModel ~= nil then
		for i, p in parts do
			if p:IsDescendantOf(opticModel) then
				table.insert(opticParts, i)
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
	-- The last (deepest, latest) drawn part that has this point, e.g. the
	-- muzzle of a suppressor on an adapter on a barrel.
	local function lastPoint(name: string): Point?
		for i = #order, 1, -1 do
			local p = pointOf(order[i], name)
			if p ~= nil then
				return p
			end
		end
		return nil
	end
	local function firstPoint(name: string): Point?
		for _, sub in order do
			local p = pointOf(sub, name)
			if p ~= nil then
				return p
			end
		end
		return nil
	end
	-- Weapon points come from outside the part sub-models.
	local function findOwn(name: string): Point?
		for _, d in model:GetDescendants() do
			if d:IsA("Attachment") and d.Name == name and not inModel(d) then
				local parent = d.Parent
				local index = if parent and parent:IsA("BasePart") then indexOf[parent] else nil
				if index ~= nil then
					return { index = index, offset = d.CFrame }
				end
			end
		end
		return nil
	end
	local function ownPoint(name: string, default: CFrame): Point
		return findOwn(name) or { index = indexOf[handle] or 1, offset = default }
	end

	local gun: Gun = {
		model = model,
		itemId = itemId,
		parts = parts,
		offsets = offsets,
		moving = moving,
		roles = roles,
		muzzle = lastPoint("Muzzle") or ownPoint("Muzzle", CFrame.new(0, 0, -2)),
		aim = pointOf(opticModel, "AimPoint") or ownPoint("AimPoint", CFrame.new(0, 0.25, 0.3)),
		rightGrip = ownPoint("RightGrip", CFrame.new(0, -0.3, 0.35)),
		leftGrip = lastPoint("LeftGrip") or ownPoint("LeftGrip", CFrame.new(0, -0.15, -0.9)),
		light = firstPoint("Light"),
		laser = firstPoint("Laser"),
		port = findOwn("Port"),
		magWell = findOwn("MagWell"),
		optic = optic,
		opticParts = opticParts,
		fromAsset = fromAsset,
		length = 1,
		slotPoints = slotPoints,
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
