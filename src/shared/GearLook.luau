--!strict
-- Worn gear on a blocky R15 body: plate carriers, chest rigs, helmets and
-- backpacks built from shaped parts and welded on, so others see what someone
-- carries. Looks only: the parts don't collide, can't be hit and weigh nothing.
-- Shapes are fractions of the body part they sit on, so any body scale works.
-- Imported art (Assets.Gear.<item id>, GearArt) replaces an item's stand-in
-- when it exists; the block pieces below are the stand-ins. A colour variant
-- (ItemVariants.luau) borrows its base's art and stand-in, recoloured to its
-- tint: stand-in pieces in the base's colour, and art meshes marked tint-ready
-- (attribute Tint = true, a neutral ColorMap tinted by SurfaceAppearance.Color).
-- Camo prints are never tinted onto art (GearArt.artTint): until a camo
-- variant has its own albedo it shows the base's art as it is.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GearArt = require("./GearArt")
local GearParts = require("./GearParts")
local Items = require("./Items")

local GearLook = {}

-- One fitted modular part (GearMods.lookParts): on the shell worn in `on`
-- (always "helmet"), at the Attachment named `slot`.
export type PartLook = { on: string, slot: string, id: string, active: boolean? }

export type Loadout = {
	helmet: string?,
	armor: string?,
	rig: string?,
	backpack: string?,
	-- Fitted helmet parts (GearMods.lookParts).
	parts: { PartLook }?,
	-- Cosmetic layers (no gameplay): ids from COSMETIC below. headset,
	-- faceCover, eyewear, armband and melee come from the equipped item's
	-- `look` (EquipSlots.wornLooks), else the operator preset.
	helmetAddon: string?,
	headset: string?,
	faceCover: string?,
	eyewear: string?,
	armband: string?,
	melee: string?,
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
local GLASS = Color3.fromRGB(120, 150, 160)
local BLACK = Color3.fromRGB(24, 24, 24)
local SAND = Color3.fromRGB(150, 132, 100)
local LENS = Color3.fromRGB(40, 44, 40)
local CLEAR = Color3.fromRGB(200, 210, 214)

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

-- Parametrised stand-ins for the Phase 4e roster (same item id keeps working
-- when real meshes arrive). Options pick which panels a piece shows, so the
-- look matches the item's coverage: side panels, stomach flaps, shoulder guards.
local OLIVE = Color3.fromRGB(84, 90, 62)
local GREY = Color3.fromRGB(98, 100, 98)
local NAVY = Color3.fromRGB(44, 50, 64)
local TAN = Color3.fromRGB(160, 140, 104)
local WOODLAND = Color3.fromRGB(70, 78, 56)
local STEEL = Color3.fromRGB(90, 92, 88)
-- Our camo prints' main colours (ItemVariants.TINTS).
local VELDT = Color3.fromRGB(128, 118, 88)
local MOSSGRID = Color3.fromRGB(78, 92, 62)
local ASHGRID = Color3.fromRGB(132, 136, 128)

local function append(list: { Piece }, more: { Piece }): { Piece }
	for _, piece in more do
		table.insert(list, piece)
	end
	return list
end

type VestOpts = {
	sides: boolean?, -- side panels / plates
	stomach: boolean?, -- panels down over the lower torso
	back: boolean?, -- false = front plate only
	thick: number?, -- plate depth as a fraction of the torso (soft ~0.1, plates ~0.18)
	shoulders: boolean?, -- shoulder guards on the upper arms
	collar: boolean?,
}

-- Body armor without pouches: soft vests, plate vests and heavy suits.
local function vest(color: Color3, o: VestOpts): { Piece }
	local d = o.thick or 0.12
	local list: { Piece } = {
		p("UpperTorso", v(0.8, 0.78, d), v(0, -0.05, -1.08), color, FABRIC),
		p("UpperTorso", v(0.18, 0.08, 1.15), v(-0.45, 0.98, 0), color, FABRIC),
		p("UpperTorso", v(0.18, 0.08, 1.15), v(0.45, 0.98, 0), color, FABRIC),
	}
	if o.back ~= false then
		table.insert(list, p("UpperTorso", v(0.8, 0.78, d), v(0, -0.05, 1.08), color, FABRIC))
	end
	if o.sides then
		table.insert(list, p("UpperTorso", v(d * 0.8, 0.55, 1.1), v(-1.02, -0.25, 0), color, FABRIC))
		table.insert(list, p("UpperTorso", v(d * 0.8, 0.55, 1.1), v(1.02, -0.25, 0), color, FABRIC))
	else
		-- Just elastic side straps.
		table.insert(list, p("UpperTorso", v(0.04, 0.12, 1.1), v(-1.0, -0.4, 0), STRAP, FABRIC))
		table.insert(list, p("UpperTorso", v(0.04, 0.12, 1.1), v(1.0, -0.4, 0), STRAP, FABRIC))
	end
	if o.stomach then
		table.insert(list, p("LowerTorso", v(0.78, 0.7, d * 1.2), v(0, 0.1, -1.1), color, FABRIC))
		if o.back ~= false then
			table.insert(list, p("LowerTorso", v(0.78, 0.7, d * 1.2), v(0, 0.1, 1.1), color, FABRIC))
		end
		if o.sides then
			table.insert(list, p("LowerTorso", v(d, 0.6, 1.1), v(-1.04, 0.1, 0), color, FABRIC))
			table.insert(list, p("LowerTorso", v(d, 0.6, 1.1), v(1.04, 0.1, 0), color, FABRIC))
		end
	end
	if o.collar then
		table.insert(list, p("UpperTorso", v(0.9, 0.16, 1.2), v(0, 1.12, 0), color, FABRIC))
	end
	if o.shoulders then
		table.insert(list, p("LeftUpperArm", v(1.25, 0.5, 1.25), v(0, 0.5, 0), color, FABRIC))
		table.insert(list, p("RightUpperArm", v(1.25, 0.5, 1.25), v(0, 0.5, 0), color, FABRIC))
	end
	return list
end

type CarrierOpts = {
	heavy: boolean?,
	rows: number?, -- rows of mag pouches (default 1)
	stomach: boolean?, -- lower front flap
	slick: boolean?, -- no pouches at all
}

-- Armored rigs / plate carriers: the plate carrier stand-in plus extras.
local function carrier(color: Color3, o: CarrierOpts): { Piece }
	local list = plateCarrier(color, o.heavy == true)
	if o.slick then
		-- Strip the pouch row and flaps (the last six pieces magRow added
		-- come right after the 12 base pieces).
		local kept: { Piece } = {}
		for i, piece in list do
			if i <= 12 or i > 18 then
				table.insert(kept, piece)
			end
		end
		list = kept
	end
	for row = 2, o.rows or 1 do
		append(list, magRow(-0.36 + (row - 1) * 0.5, color, 1.42))
	end
	if o.stomach and not o.heavy then
		table.insert(list, p("LowerTorso", v(0.7, 0.5, 0.14), v(0, 0.2, -1.12), color, FABRIC))
	end
	return list
end

-- Plain chest rigs: `cols` x `rows` pouches across the chest, optional belt.
local function chestRig(color: Color3, cols: number, rows: number, belt: boolean): { Piece }
	local list: { Piece } = {
		p("UpperTorso", v(0.84, 0.12 + 0.3 * rows, 0.12), v(0, -0.55 + 0.15 * rows, -1.16), color, FABRIC),
		p("UpperTorso", v(0.16, 0.08, 1.2), v(-0.5, 0.98, 0), STRAP, FABRIC),
		p("UpperTorso", v(0.16, 0.08, 1.2), v(0.5, 0.98, 0), STRAP, FABRIC),
		-- X harness on the back.
		p("UpperTorso", v(0.12, 1.2, 0.06), v(0, 0, 1.08), STRAP, FABRIC, { angle = v(0, 0, 35) }),
		p("UpperTorso", v(0.12, 1.2, 0.06), v(0, 0, 1.08), STRAP, FABRIC, { angle = v(0, 0, -35) }),
	}
	local w = 0.84 / cols
	for c = 1, cols do
		local x = -0.84 + (c - 0.5) * 2 * w
		for r = 1, rows do
			local y = -0.55 + (r - 1) * 0.55
			table.insert(list, p("UpperTorso", v(w * 0.85, 0.28, 0.16), v(x, y, -1.4), color, FABRIC))
		end
	end
	if belt then
		table.insert(list, p("LowerTorso", v(1.08, 0.3, 1.1), v(0, 0.2, 0), STRAP, FABRIC))
	end
	return list
end

type PackOpts = {
	w: number, -- body width, height and depth in studs (UpperTorso is 2 x 1.6 x 1)
	h: number,
	d: number,
	y: number, -- body centre height on the torso, studs
	pockets: number?, -- stacked front pockets
	molle: boolean?, -- webbing rows across the face
	sides: boolean?, -- big side pouches (rucksack)
	lid: boolean?, -- top lid over the main bag
}

-- One UpperTorso piece from a size and centre in studs.
local function torsoPiece(size: Vector3, at: Vector3, color: Color3, angle: Vector3?): Piece
	return p(
		"UpperTorso",
		v(size.X / 2, size.Y / 1.6, size.Z),
		v(at.X, at.Y / 0.8, at.Z / 0.5),
		color,
		FABRIC,
		{
			angle = angle,
		}
	)
end

-- Backpacks (gear-modular-requests.md section 13): high and tight on the
-- back, about torso width. Body and pockets in `color` (variants repaint
-- them), straps and webbing in STRAP.
local function backpack(color: Color3, o: PackOpts): { Piece }
	local back = 0.54 -- the pack's inner face, just off the torso's back
	local z = back + o.d / 2
	local outer = back + o.d
	local top = o.y + o.h / 2
	local list: { Piece } = {
		torsoPiece(Vector3.new(o.w, o.h, o.d), Vector3.new(0, o.y, z), color),
		-- Shoulder straps over the top and down the front of the chest.
		torsoPiece(Vector3.new(0.18, 0.08, 1.1), Vector3.new(-0.42, 0.78, 0.02), STRAP),
		torsoPiece(Vector3.new(0.18, 0.08, 1.1), Vector3.new(0.42, 0.78, 0.02), STRAP),
		torsoPiece(Vector3.new(0.16, 0.9, 0.05), Vector3.new(-0.42, 0.3, -0.54), STRAP),
		torsoPiece(Vector3.new(0.16, 0.9, 0.05), Vector3.new(0.42, 0.3, -0.54), STRAP),
		-- Grab handle.
		torsoPiece(Vector3.new(0.24, 0.06, 0.1), Vector3.new(0, top + 0.03, back + 0.08), STRAP),
	}
	local pockets = o.pockets or 1
	local ph = o.h * 0.5 / pockets
	for i = 1, pockets do
		local y = o.y - o.h / 2 + 0.12 + (i - 0.5) * ph
		table.insert(
			list,
			torsoPiece(Vector3.new(o.w * 0.72, ph * 0.9, 0.14), Vector3.new(0, y, outer + 0.07), color)
		)
	end
	if o.molle then
		for i = 0, 2 do
			local y = o.y + o.h * 0.08 + i * 0.12
			table.insert(
				list,
				torsoPiece(Vector3.new(o.w * 0.9, 0.03, 0.02), Vector3.new(0, y, outer + 0.01), STRAP)
			)
		end
	end
	if o.sides then
		for _, sx in { -1, 1 } do
			local x = sx * (o.w / 2 + 0.1)
			table.insert(
				list,
				torsoPiece(Vector3.new(0.2, o.h * 0.55, o.d * 0.8), Vector3.new(x, o.y - 0.1, z), color)
			)
		end
	else
		-- Side compression straps.
		for _, sx in { -1, 1 } do
			local x = sx * (o.w / 2 + 0.01)
			table.insert(list, torsoPiece(Vector3.new(0.02, 0.06, o.d * 0.9), Vector3.new(x, o.y, z), STRAP))
		end
	end
	if o.lid then
		table.insert(
			list,
			torsoPiece(Vector3.new(o.w * 1.02, 0.16, o.d * 1.05), Vector3.new(0, top + 0.04, z + 0.02), color)
		)
	end
	return list
end

-- A battle belt with pouches all round (no chest piece).
local function battleBelt(color: Color3): { Piece }
	local list: { Piece } = {
		p("LowerTorso", v(1.1, 0.32, 1.12), v(0, 0.2, 0), color, FABRIC),
		p("LowerTorso", v(0.08, 0.15, 0.08), v(0, 0.2, -1.14), Color3.fromRGB(120, 120, 120), METAL),
	}
	for _, x in { -0.75, -0.4, 0.4, 0.75 } do
		table.insert(list, p("LowerTorso", v(0.16, 0.45, 0.22), v(x, -0.05, -1.2), color, FABRIC))
	end
	table.insert(list, p("LowerTorso", v(0.22, 0.5, 0.35), v(1.14, -0.1, 0.2), color, FABRIC))
	table.insert(list, p("LowerTorso", v(0.22, 0.5, 0.35), v(-1.14, -0.1, 0.2), color, FABRIC))
	table.insert(list, p("LowerTorso", v(0.4, 0.4, 0.2), v(0, -0.05, 1.2), color, FABRIC))
	return list
end

-- A cartridge bandolier across the chest.
local function bandolier(color: Color3): { Piece }
	return {
		p("UpperTorso", v(0.2, 1.5, 0.1), v(0, -0.05, -1.12), color, FABRIC, { angle = v(0, 0, 38) }),
		p("UpperTorso", v(0.2, 1.5, 0.1), v(0, -0.05, 1.12), color, FABRIC, { angle = v(0, 0, -38) }),
		p("UpperTorso", v(0.24, 0.3, 0.16), v(-0.25, -0.15, -1.26), color, FABRIC, { angle = v(0, 0, 38) }),
		p("UpperTorso", v(0.24, 0.3, 0.16), v(0.25, 0.3, -1.26), color, FABRIC, { angle = v(0, 0, 38) }),
	}
end

-- Boonie hat: soft crown, wide floppy brim, chin cord.
local function boonie(color: Color3): { Piece }
	return {
		p("Head", v(1.04, 0.34, 1.04), v(0, 0.84, 0), color, FABRIC),
		p("Head", v(1.6, 0.04, 1.6), v(0, 0.54, 0), color, FABRIC), -- brim
		p("Head", v(1.06, 0.07, 1.06), v(0, 0.62, 0), color, FABRIC), -- band
		p("Head", v(0.03, 0.6, 0.03), v(-0.9, 0, -0.2), STRAP, FABRIC), -- chin cord
		p("Head", v(0.03, 0.6, 0.03), v(0.9, 0, -0.2), STRAP, FABRIC),
	}
end

-- Knit watch cap with a folded cuff.
local function beanie(color: Color3): { Piece }
	return {
		p("Head", v(1.06, 0.42, 1.06), v(0, 0.8, 0), color, FABRIC),
		p("Head", v(1.1, 0.16, 1.1), v(0, 0.5, 0), color, FABRIC), -- cuff
	}
end

-- Wool beret: headband, a flat crown pulled down to the right, badge over
-- the left eye.
local function beret(color: Color3): { Piece }
	return {
		p("Head", v(1.08, 0.1, 1.08), v(0, 0.58, 0), STRAP, FABRIC), -- band
		p("Head", v(1.2, 0.16, 1.14), v(0.12, 0.8, 0.02), color, FABRIC, { angle = v(0, 0, -12) }),
		p("Head", v(0.12, 0.14, 0.04), v(-0.42, 0.72, -1.1), Color3.fromRGB(176, 150, 92), METAL), -- badge
	}
end

-- Patrol cap: tall flat-topped crown, short stiff brim, camo blotches.
local function patrolCap(color: Color3): { Piece }
	return {
		p("Head", v(1.06, 0.44, 1.06), v(0, 0.8, 0), color, FABRIC),
		p("Head", v(1.0, 0.04, 1.0), v(0, 1.18, 0), color, FABRIC), -- flat top
		p("Head", v(0.84, 0.06, 0.4), v(0, 0.56, -1.32), color, FABRIC, { angle = v(-8, 0, 0) }), -- brim
		p("Head", v(0.3, 0.16, 0.02), v(-0.32, 0.9, -1.07), OLIVE, FABRIC),
		p("Head", v(0.26, 0.12, 0.02), v(0.36, 0.7, -1.07), COYOTE, FABRIC),
	}
end

-- Ball cap worn backwards: brim over the nape, strap gap on the forehead.
local function capBack(color: Color3): { Piece }
	return {
		p("Head", v(1.06, 0.36, 1.06), v(0, 0.78, 0), color, FABRIC),
		p("Head", v(0.8, 0.06, 0.4), v(0, 0.66, 1.32), color, FABRIC), -- brim at the back
		p("Head", v(0.32, 0.08, 0.02), v(0, 0.56, -1.07), STRAP, FABRIC), -- strap gap
		p("Head", v(0.1, 0.04, 0.1), v(0, 1.1, 0), color, FABRIC), -- button
	}
end

type HelmetOpts = {
	-- bump: thin vented shell. high: high-cut ballistic (ears open, rails).
	-- full: shell down over the ears, rails. mid: ACH-style mid-cut in a cloth
	-- cover, over the ears, no rails. pasgt: deep kevlar with a front lip
	-- and low nape. sphere: deep round steel, low over ears and nape.
	-- pot: steel pot with a flared rim.
	cut: ("bump" | "high" | "full" | "mid" | "pasgt" | "sphere" | "pot")?,
	visor: boolean?, -- clear visor over the face
	shield: boolean?, -- thick ballistic face shield
	mask: boolean?, -- one-piece dark visor over the whole face
	mandible: boolean?, -- jaw guard
	faceplate: boolean?, -- solid steel faceplate
}

local function helmet(color: Color3, o: HelmetOpts): { Piece }
	local cut = o.cut or "high"
	local list: { Piece }
	if cut == "pot" then
		list = {
			p("Head", v(1.14, 0.46, 1.14), v(0, 0.78, 0), color, METAL),
			p("Head", v(1.4, 0.05, 1.4), v(0, 0.4, 0), color, METAL), -- rim
			p("Head", v(0.04, 0.5, 0.04), v(-0.9, 0.1, -0.2), STRAP, FABRIC), -- chin strap
			p("Head", v(0.04, 0.5, 0.04), v(0.9, 0.1, -0.2), STRAP, FABRIC),
		}
	elseif cut == "mid" then
		list = {
			p("Head", v(1.12, 0.46, 1.12), v(0, 0.74, 0.02), color, FABRIC), -- covered shell
			p("Head", v(0.94, 0.12, 0.94), v(0, 1.14, 0.02), color, FABRIC), -- crown
			p("Head", v(0.12, 0.55, 0.95), v(-1.08, 0.1, 0.05), color, FABRIC), -- over the ears
			p("Head", v(0.12, 0.55, 0.95), v(1.08, 0.1, 0.05), color, FABRIC),
			p("Head", v(1.1, 0.3, 0.26), v(0, 0.3, 0.86), color, FABRIC), -- nape
			p("Head", v(1.16, 0.05, 1.16), v(0, 0.62, 0.02), BLACK, FABRIC), -- elastic band
		}
	elseif cut == "pasgt" then
		list = {
			p("Head", v(1.16, 0.5, 1.16), v(0, 0.74, 0.02), color, FABRIC), -- deep covered dome
			p("Head", v(0.96, 0.12, 0.96), v(0, 1.16, 0.02), color, FABRIC),
			p("Head", v(1.0, 0.06, 0.2), v(0, 0.5, -1.1), color, FABRIC), -- front lip
			p("Head", v(0.12, 0.65, 0.95), v(-1.1, 0.05, 0.05), color, FABRIC), -- ears
			p("Head", v(0.12, 0.65, 0.95), v(1.1, 0.05, 0.05), color, FABRIC),
			p("Head", v(1.14, 0.45, 0.26), v(0, 0.15, 0.9), color, FABRIC), -- low nape
		}
	elseif cut == "sphere" then
		list = {
			p("Head", v(1.2, 0.55, 1.2), v(0, 0.72, 0.02), color, METAL), -- deep round dome
			p("Head", v(1.0, 0.14, 1.0), v(0, 1.2, 0.02), color, METAL),
			p("Head", v(0.12, 0.7, 1.0), v(-1.12, 0, 0.05), color, METAL), -- low over the ears
			p("Head", v(0.12, 0.7, 1.0), v(1.12, 0, 0.05), color, METAL),
			p("Head", v(1.18, 0.55, 0.26), v(0, 0.05, 0.92), color, METAL), -- nape
			p("Head", v(0.04, 0.5, 0.04), v(-0.95, -0.4, -0.3), STRAP, FABRIC), -- chin strap
			p("Head", v(0.04, 0.5, 0.04), v(0.95, -0.4, -0.3), STRAP, FABRIC),
		}
	elseif cut == "bump" then
		list = {
			p("Head", v(1.06, 0.38, 1.08), v(0, 0.8, 0.02), color, PLASTIC),
			p("Head", v(0.2, 0.08, 0.5), v(-0.4, 1.16, 0), DARK, PLASTIC), -- vents
			p("Head", v(0.2, 0.08, 0.5), v(0.4, 1.16, 0), DARK, PLASTIC),
		}
	else
		list = {
			p("Head", v(1.08, 0.4, 1.1), v(0, 0.78, 0.02), color, PLASTIC),
			p("Head", v(0.9, 0.12, 0.9), v(0, 1.14, 0.02), color, PLASTIC),
			p("Head", v(1.1, 0.3, 0.26), v(0, 0.3, 0.86), color, PLASTIC),
			p("Head", v(0.05, 0.07, 0.62), v(-1.1, 0.62, 0), DARK, METAL),
			p("Head", v(0.05, 0.07, 0.62), v(1.1, 0.62, 0), DARK, METAL),
			p("Head", v(0.2, 0.12, 0.06), v(0, 0.78, -1.14), DARK, METAL),
			p("Head", v(0.26, 0.16, 0.1), v(0, 0.9, 1.14), DARK, PLASTIC),
		}
		if cut == "full" then
			-- Shell comes down over the ears.
			table.insert(list, p("Head", v(0.12, 0.5, 0.9), v(-1.08, 0.12, 0.05), color, PLASTIC))
			table.insert(list, p("Head", v(0.12, 0.5, 0.9), v(1.08, 0.12, 0.05), color, PLASTIC))
		end
	end
	if o.visor then
		local glass = p(
			"Head",
			v(1.16, 0.7, 0.05),
			v(0, -0.05, -1.24),
			GLASS,
			Enum.Material.Glass,
			{ transparency = 0.55 }
		)
		table.insert(list, glass)
	end
	if o.shield then
		local shield = p(
			"Head",
			v(1.1, 0.62, 0.1),
			v(0, 0.02, -1.26),
			LENS,
			Enum.Material.Glass,
			{ transparency = 0.35 }
		)
		table.insert(list, shield)
	end
	if o.mask then
		local mask = p(
			"Head",
			v(1.14, 0.95, 0.1),
			v(0, -0.15, -1.22),
			LENS,
			Enum.Material.Glass,
			{ transparency = 0.15 }
		)
		table.insert(list, mask)
	end
	if o.mandible then
		table.insert(list, p("Head", v(1.1, 0.3, 0.3), v(0, -0.62, -0.95), color, PLASTIC))
	end
	if o.faceplate then
		table.insert(list, p("Head", v(1.08, 0.48, 0.14), v(0, 0.25, -1.2), STEEL, METAL))
		table.insert(list, p("Head", v(0.9, 0.06, 0.15), v(0, 0.12, -1.24), BLACK, METAL)) -- eye slit
		table.insert(list, p("Head", v(1.0, 0.36, 0.14), v(0, -0.5, -1.16), STEEL, METAL))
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
	rig_strap = chestRig(OLIVE, 4, 1, false),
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
	-- Ballistic Helmet (colour variants hc1, bulwark, arc3 borrow it).
	helmet_ballistic = helmet(OLIVE, { cut = "high" }),
	-- Phase 4e helmets.
	-- Colour bases are drawn in their item's tint (Items.luau), so variants
	-- can repaint them: helmet_visor borrows hc4_shield, ventline tidewater.
	helmet_fieldcap = boonie(WOODLAND),
	helmet_halo_visor = helmet(GREY, { cut = "full", mask = true }),
	helmet_steelpot = helmet(OLIVE, { cut = "pot" }),
	helmet_picket = helmet(NAVY, { cut = "full", visor = true }),
	helmet_tidewater = helmet(GREY, { cut = "bump" }),
	helmet_hc4_shield = helmet(OLIVE, { cut = "mid", shield = true }),
	helmet_ridge6 = helmet(RANGER, { cut = "mid" }),
	helmet_ridge6_mandible = helmet(RANGER, { cut = "mid", mandible = true }),
	helmet_anvil = helmet(DARK, { cut = "full", mandible = true, faceplate = true }),
	helmet_pasgt = helmet(WOODLAND, { cut = "pasgt" }),
	helmet_sphere = helmet(OLIVE, { cut = "sphere" }),
	helmet_beanie = beanie(BLACK),
	-- Soft headwear in their item's tint (beret variants repaint the crown).
	helmet_beret = beret(Color3.fromRGB(110, 34, 40)),
	helmet_patrolcap = patrolCap(Color3.fromRGB(128, 118, 88)),
	helmet_cap_back = capBack(BLACK),
	-- 2026-12-20 helmet batch (stand-ins until their art lands).
	helmet_varrow_hc = helmet(GREY, { cut = "high" }),
	helmet_eldmark_ridgeback = helmet(TAN, { cut = "high" }),
	helmet_ashby_cs = helmet(TAN, { cut = "full" }),
	helmet_kordava_k47 = helmet(OLIVE, { cut = "full" }),
	helmet_varrow_sf = helmet(TAN, { cut = "high" }),
	helmet_wrenfold_caiman = helmet(TAN, { cut = "high" }),
	helmet_calder_railback = helmet(COYOTE, { cut = "high" }),
	helmet_varrow_mt = helmet(GREY, { cut = "high" }),
	helmet_clearholt_warden = helmet(TAN, { cut = "mid" }),
	helmet_eldmark_lb = helmet(SAND, { cut = "high" }),
	helmet_eldmark_lw = helmet(COYOTE, { cut = "pasgt" }),
	helmet_kordava_k28 = helmet(OLIVE, { cut = "sphere" }),
	helmet_kordava_lynx = helmet(BLACK, { cut = "full" }),
	helmet_wrenfold_caiman_bump = helmet(TAN, { cut = "bump" }),
	helmet_varrow_hc_carbon = helmet(GREY, { cut = "high" }),
	-- 2026-12-21 art batch (stand-ins until their art lands).
	hat_ballcap = {
		p("Head", v(1.06, 0.36, 1.06), v(0, 0.78, 0), RANGER, FABRIC),
		p("Head", v(0.8, 0.06, 0.4), v(0, 0.66, -1.32), RANGER, FABRIC),
	},
	carrier_hollowmere_slick = carrier(VELDT, { slick = true }),
	carrier_strake_ranger = carrier(RANGER, { slick = true }),
	carrier_strake_lv = carrier(VELDT, {}),
	carrier_grimwald_jump = carrier(VELDT, {}),
	carrier_hollowmere_lasercut = carrier(VELDT, {}),
	carrier_grimwald_assaulter = carrier(VELDT, { rows = 2 }),
	armor_grimwald_ot2 = vest(WOODLAND, { thick = 0.14, sides = true, stomach = true }),
	armor_grimwald_iv = vest(ASHGRID, { thick = 0.2, sides = true, stomach = true, collar = true }),
	armor_grimwald_k45 = vest(MOSSGRID, { thick = 0.22, sides = true, stomach = true, collar = true }),
	rig_hollowmere_micro = chestRig(VELDT, 3, 1, false),
	rig_strake_ak5 = chestRig(RANGER, 5, 1, false),
	rig_hollowmere_mk3 = chestRig(VELDT, 5, 2, true),
	carrier_strake_op6 = carrier(COYOTE, {}),
	rig_grimwald_t56 = chestRig(OLIVE, 5, 1, false),
	rig_grimwald_harrier = battleBelt(OLIVE),
	pack_grimwald_trizip = backpack(COYOTE, { w = 1.35, h = 1.3, d = 0.45, y = -0.05, pockets = 1 }),
	pack_strake_longgun = backpack(COYOTE, { w = 1.3, h = 1.45, d = 0.45, y = -0.05, molle = true }),
	-- Phase 4e body armor.
	armor_undercover = vest(BLACK, { thick = 0.06 }),
	armor_beat2 = vest(NAVY, { thick = 0.1, sides = true, stomach = true }),
	armor_featherline = vest(TAN, { thick = 0.12 }),
	armor_flak9 = vest(OLIVE, { thick = 0.14, sides = true, stomach = true, collar = true }),
	armor_gatekeeper = vest(GREY, { thick = 0.14, sides = true, stomach = true }),
	armor_slab = vest(DARK, { thick = 0.18, back = false }),
	armor_pi4 = vest(RANGER, { thick = 0.18, stomach = true }),
	armor_kiln = vest(SAND, { thick = 0.24, stomach = true, shoulders = true }),
	armor_pi5s = vest(COYOTE, { thick = 0.2, sides = true, stomach = true }),
	armor_rampart = vest(WOODLAND, { thick = 0.22, sides = true, stomach = true, collar = true }),
	armor_citadel = vest(
		DARK,
		{ thick = 0.24, sides = true, stomach = true, collar = true, shoulders = true }
	),
	-- Phase 4e plain chest rigs.
	rig_bandolier = bandolier(COYOTE),
	rig_beltline = battleBelt(RANGER),
	rig_minnow = chestRig(BLACK, 3, 1, false),
	rig_fieldman = chestRig(WOODLAND, 5, 2, true),
	rig_recce = chestRig(TAN, 6, 1, false),
	rig_split6 = chestRig(RANGER, 6, 2, true),
	rig_brigand = chestRig(OLIVE, 4, 2, true),
	rig_haul4 = chestRig(COYOTE, 4, 2, true),
	rig_packmule = chestRig(GREY, 6, 2, true),
	-- Phase 4e armored rigs / plate carriers.
	carrier_patrolman = carrier(NAVY, { stomach = true }),
	carrier_lpv2 = carrier(TAN, {}),
	carrier_drift3 = carrier(GREY, {}),
	carrier_lowline4 = carrier(BLACK, { slick = true }),
	carrier_rook = carrier(BLACK, { stomach = true }),
	carrier_phalanx = carrier(OLIVE, { rows = 2, stomach = true }),
	carrier_trench5 = carrier(WOODLAND, { stomach = true }),
	carrier_breacher = carrier(BLACK, { rows = 2, stomach = true }),
	carrier_hold6 = carrier(RANGER, { heavy = true, rows = 2 }),
	-- Backpacks (types 1-5 of gear-modular-requests.md section 13).
	daypack = backpack(RANGER, { w = 1.3, h = 1.25, d = 0.32, y = -0.05 }),
	pack_medic = backpack(COYOTE, { w = 1.3, h = 1.1, d = 0.4, y = 0, molle = true }),
	pack_assault = backpack(COYOTE, { w = 1.4, h = 1.35, d = 0.5, y = 0, molle = true }),
	pack_patrol = backpack(BLACK, { w = 1.35, h = 1.4, d = 0.45, y = -0.05, pockets = 2 }),
	pack_ruck = backpack(BLACK, { w = 1.45, h = 1.5, d = 0.55, y = -0.1, sides = true, lid = true }),
}

-- Cosmetic layers: worn-kit looks (item `look` ids) and the operator
-- presets' stand-ins.

-- A block of a head wrap between half-size coordinates (-1..1 is the head;
-- cloth sits at 1.04, a snug 0.02 studs off the face).
local function wrap(
	x0: number,
	x1: number,
	y0: number,
	y1: number,
	z0: number,
	z1: number,
	color: Color3
): Piece
	return p(
		"Head",
		v((x1 - x0) / 2, (y1 - y0) / 2, (z1 - z0) / 2),
		v((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2),
		color,
		FABRIC
	)
end

local WRAP_OUT = 1.04 -- outer face of the cloth
local WRAP_IN = 0.92 -- inner face of a side, back or front panel

-- A full ring of cloth round the head from y0 to y1.
local function ring(y0: number, y1: number, color: Color3): Piece
	return wrap(-WRAP_OUT, WRAP_OUT, y0, y1, -WRAP_OUT, WRAP_OUT, color)
end

-- A ring from y0 to y1 open at the front except for `front` x spans.
local function holedRing(y0: number, y1: number, front: { { number } }, color: Color3, list: { Piece })
	table.insert(list, wrap(-WRAP_OUT, -WRAP_IN, y0, y1, -WRAP_IN, WRAP_OUT, color))
	table.insert(list, wrap(WRAP_IN, WRAP_OUT, y0, y1, -WRAP_IN, WRAP_OUT, color))
	table.insert(list, wrap(-WRAP_IN, WRAP_IN, y0, y1, WRAP_IN, WRAP_OUT, color))
	for _, span in front do
		table.insert(list, wrap(span[1], span[2], y0, y1, -WRAP_OUT, -WRAP_IN, color))
	end
end

-- Neck tube tucked into the collar.
local function neck(color: Color3): Piece
	return p("UpperTorso", v(0.5, 0.12, 0.6), v(0, 1.08, 0), color, FABRIC)
end

-- Open-face balaclava: crown, sides, back and chin, the whole face from
-- brows to mouth open.
local function balaclava(color: Color3): { Piece }
	local list = { ring(0.45, WRAP_OUT, color), ring(-WRAP_OUT, -0.75, color), neck(color) }
	holedRing(-0.75, 0.45, { { -WRAP_OUT, -0.7 }, { 0.7, WRAP_OUT } }, color, list)
	return list
end

-- Eye-slot balaclava: everything covered but a band across the eyes.
local function balaclavaSlot(color: Color3): { Piece }
	local list = { ring(0.4, WRAP_OUT, color), ring(-WRAP_OUT, 0.05, color), neck(color) }
	holedRing(0.05, 0.4, { { -WRAP_OUT, -0.72 }, { 0.72, WRAP_OUT } }, color, list)
	return list
end

-- Three-hole ski mask: two eye holes and a mouth hole.
local function skimask(color: Color3): { Piece }
	local list =
		{ ring(0.42, WRAP_OUT, color), ring(-0.3, 0.02, color), ring(-WRAP_OUT, -0.62, color), neck(color) }
	holedRing(0.02, 0.42, { { -WRAP_OUT, -0.62 }, { -0.14, 0.14 }, { 0.62, WRAP_OUT } }, color, list)
	holedRing(-0.62, -0.3, { { -WRAP_OUT, -0.3 }, { 0.3, WRAP_OUT } }, color, list)
	return list
end

-- Neck gaiter pulled up over the nose and mouth; `camo` adds blotches.
local function gaiter(color: Color3, camo: boolean): { Piece }
	local list = {
		wrap(-WRAP_OUT, WRAP_OUT, -WRAP_OUT, -0.05, -WRAP_OUT, WRAP_OUT, color),
		p("UpperTorso", v(0.56, 0.14, 0.64), v(0, 1.1, 0), color, FABRIC),
	}
	if camo then
		table.insert(list, wrap(-0.7, -0.2, -0.5, -0.2, -WRAP_OUT - 0.02, -WRAP_OUT, OLIVE))
		table.insert(list, wrap(0.25, 0.75, -0.85, -0.55, -WRAP_OUT - 0.02, -WRAP_OUT, COYOTE))
	end
	return list
end

local function shemagh(color: Color3): { Piece }
	return {
		p("Head", v(1.06, 0.48, 1.06), v(0, -0.52, 0), color, FABRIC),
		p("UpperTorso", v(0.62, 0.16, 0.7), v(0, 1.1, 0), color, FABRIC),
		p("UpperTorso", v(0.3, 0.3, 0.06), v(0.1, 0.62, -1.12), color, FABRIC, { angle = v(0, 0, 18) }),
	}
end

-- Rubber mask over the mouth with a filter each side; `full` covers the eyes
-- too, with two clear eye pieces.
local function gasMask(color: Color3, full: boolean): { Piece }
	local list = {
		p("Head", v(0.6, 0.36, 0.2), v(0, -0.5, -1.12), color, PLASTIC),
		p("Head", v(0.2, 0.24, 0.24), v(-0.6, -0.55, -1.2), DARK, PLASTIC),
		p("Head", v(0.2, 0.24, 0.24), v(0.6, -0.55, -1.2), DARK, PLASTIC),
		p("Head", v(1.04, 0.06, 1.04), v(0, -0.1, 0), STRAP, FABRIC),
	}
	if full then
		table.insert(list, p("Head", v(0.96, 0.4, 0.08), v(0, 0.2, -1.04), color, PLASTIC))
		for _, x in { -0.4, 0.4 } do
			table.insert(
				list,
				p(
					"Head",
					v(0.3, 0.22, 0.1),
					v(x, 0.2, -1.06),
					CLEAR,
					Enum.Material.Glass,
					{ transparency = 0.5 }
				)
			)
		end
	end
	return list
end

local function glasses(lens: Color3, frame: Color3, transparency: number): { Piece }
	return {
		p(
			"Head",
			v(0.78, 0.13, 0.06),
			v(0, 0.2, -1.06),
			lens,
			Enum.Material.Glass,
			{ transparency = transparency }
		),
		p("Head", v(0.04, 0.06, 0.9), v(-0.86, 0.24, -0.15), frame, PLASTIC),
		p("Head", v(0.04, 0.06, 0.9), v(0.86, 0.24, -0.15), frame, PLASTIC),
	}
end

local function goggles(lens: Color3, strap: Color3): { Piece }
	return {
		p("Head", v(0.86, 0.24, 0.12), v(0, 0.2, -1.08), lens, Enum.Material.Glass, { transparency = 0.1 }),
		p("Head", v(1.08, 0.12, 1.08), v(0, 0.2, 0.02), strap, FABRIC),
	}
end

-- Over-ear cups on a headband; `mic` adds the boom mic.
local function headset(color: Color3, cup: number, mic: boolean): { Piece }
	local list: { Piece } = {
		p("Head", v(0.16, cup, cup), v(-1.08, 0.05, 0.05), color, PLASTIC),
		p("Head", v(0.16, cup, cup), v(1.08, 0.05, 0.05), color, PLASTIC),
		p("Head", v(1.18, 0.06, 0.12), v(0, 0.98, 0.05), color, PLASTIC),
	}
	if mic then
		table.insert(
			list,
			p("Head", v(0.04, 0.04, 0.5), v(-1.02, -0.3, -0.6), BLACK, PLASTIC, { angle = v(0, -20, 0) })
		)
		table.insert(list, p("Head", v(0.08, 0.06, 0.08), v(-0.55, -0.42, -1.08), BLACK, PLASTIC))
	end
	return list
end

-- A band round the left upper arm.
local function armband(color: Color3): { Piece }
	return { p("LeftUpperArm", v(1.08, 0.22, 1.08), v(0, 0.2, 0), color, FABRIC) }
end

-- A sheathed blade or tool on the left hip, handle up. `length` is a
-- fraction of the lower torso's height.
local function sheath(color: Color3, length: number, head: Vector3?): { Piece }
	local list: { Piece } = {
		p("LowerTorso", v(0.1, length, 0.16), v(-1.08, -0.2 - length, -0.3), color, FABRIC),
		p("LowerTorso", v(0.08, 0.3, 0.1), v(-1.08, 0.1, -0.3), BLACK, PLASTIC), -- handle
	}
	if head ~= nil then
		-- Axe or hatchet head at the top of the haft.
		table.insert(list, p("LowerTorso", head, v(-1.08, 0.52, -0.55), STEEL, METAL))
	end
	return list
end

local AMBER = Color3.fromRGB(196, 140, 52)
local GOLD = Color3.fromRGB(176, 150, 92)

local COSMETIC: { [string]: { Piece } } = {
	-- Face covers.
	balaclava = balaclava(BLACK),
	balaclava_olive = balaclava(OLIVE),
	balaclava_tan = balaclava(TAN),
	balaclava_slot = balaclavaSlot(BLACK),
	skimask = skimask(BLACK),
	gaiter = gaiter(Color3.fromRGB(128, 118, 88), true),
	gaiter_coyote = gaiter(COYOTE, false),
	shemagh = shemagh(SAND),
	shemagh_olive = shemagh(OLIVE),
	halfmask = {
		p("Head", v(1.04, 0.5, 1.04), v(0, -0.5, 0), DARK, FABRIC),
		p("Head", v(0.5, 0.2, 0.12), v(0, -0.45, -1.1), BLACK, PLASTIC), -- filter
	},
	mask_steel = {
		p("Head", v(0.98, 0.9, 0.12), v(0, -0.1, -1.12), STEEL, METAL),
		p("Head", v(0.7, 0.06, 0.13), v(0, 0.22, -1.16), BLACK, METAL), -- eye slit
		p("Head", v(0.04, 0.06, 1.0), v(-0.98, 0.3, 0), STRAP, FABRIC),
		p("Head", v(0.04, 0.06, 1.0), v(0.98, 0.3, 0), STRAP, FABRIC),
	},
	mask_ballistic = {
		p("Head", v(1.02, 0.92, 0.16), v(0, -0.1, -1.12), DARK, PLASTIC),
		p("Head", v(0.3, 0.1, 0.17), v(-0.3, 0.22, -1.16), LENS, Enum.Material.Glass, { transparency = 0.2 }),
		p("Head", v(0.3, 0.1, 0.17), v(0.3, 0.22, -1.16), LENS, Enum.Material.Glass, { transparency = 0.2 }),
		p("Head", v(0.04, 0.06, 1.0), v(-0.98, 0.3, 0), BLACK, FABRIC),
		p("Head", v(0.04, 0.06, 1.0), v(0.98, 0.3, 0), BLACK, FABRIC),
	},
	-- Eyewear.
	glasses = glasses(LENS, BLACK, 0.15),
	glasses_clear = glasses(CLEAR, BLACK, 0.7),
	glasses_rim = glasses(CLEAR, Color3.fromRGB(74, 52, 40), 0.7),
	glasses_amber = glasses(AMBER, BLACK, 0.35),
	glasses_pilot = glasses(LENS, GOLD, 0.2),
	goggles = goggles(LENS, BLACK),
	goggles_tan = goggles(AMBER, TAN),
	-- Headsets: an earpiece, passive muffs, slim electronic cups, comms with a boom mic.
	headset_earbud = {
		p("Head", v(0.08, 0.12, 0.12), v(-1.04, 0.1, 0), BLACK, PLASTIC),
		p("Head", v(0.03, 0.4, 0.03), v(-1.02, -0.4, 0.2), BLACK, PLASTIC), -- coiled lead
	},
	headset_earpro = headset(OLIVE, 0.48, false),
	headset_slim = headset(BLACK, 0.36, false),
	headset_comms = headset(BLACK, 0.42, true),
	headset_comms_tan = headset(TAN, 0.42, true),
	headset_comms_olive = headset(RANGER, 0.44, true),
	-- 2026-12-21 art batch (stand-ins until their art lands; look = item id).
	headset_tolvane_bastion = headset(TAN, 0.44, true),
	headset_quillmere_c3 = headset(COYOTE, 0.4, true),
	headset_quillmere_c4 = headset(COYOTE, 0.42, true),
	headset_quillmere_c5 = headset(BLACK, 0.44, true),
	headset_strake_g1_mic = headset(OLIVE, 0.42, true),
	headset_strake_freeman = headset(COYOTE, 0.44, true),
	eyes_ostrin_roamer = glasses(CLEAR, Color3.fromRGB(74, 62, 54), 0.7),
	eyes_ostrin_diffract = glasses(LENS, BLACK, 0.2),
	eyes_ostrin_jshield = glasses(Color3.fromRGB(196, 150, 150), Color3.fromRGB(74, 62, 54), 0.5),
	eyes_lumivane_gk50 = goggles(CLEAR, OLIVE),
	eyes_ostrin_lowline = goggles(LENS, BLACK),
	eyes_lumivane_crossline = glasses(CLEAR, DARK, 0.6),
	eyes_ostrin_navigator = glasses(CLEAR, STEEL, 0.7),
	face_hollowmere_kv_open = balaclava(OLIVE),
	face_hollowmere_bala = balaclavaSlot(BLACK),
	face_hollowmere_ski = balaclavaSlot(BLACK),
	face_strake_respirator = gasMask(BLACK, false),
	face_strake_m50 = gasMask(BLACK, true),
	face_grimwald_gp5 = gasMask(Color3.fromRGB(176, 178, 166), true),
	-- Armbands.
	armband_red = armband(Color3.fromRGB(168, 44, 40)),
	armband_blue = armband(Color3.fromRGB(44, 78, 156)),
	armband_yellow = armband(Color3.fromRGB(196, 164, 40)),
	armband_white = armband(Color3.fromRGB(220, 220, 214)),
	-- Melee on the hip.
	melee_folder = { p("LowerTorso", v(0.08, 0.3, 0.14), v(-1.06, -0.1, -0.3), BLACK, FABRIC) },
	melee_knife = sheath(COYOTE, 0.5, nil),
	melee_machete = sheath(DARK, 1.1, nil),
	melee_hatchet = sheath(STRAP, 0.7, v(0.08, 0.22, 0.5)),
	melee_axe = sheath(BLACK, 0.9, v(0.08, 0.26, 0.6)),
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

-- Helmets with an NVG mount (helmet add-ons only show on these). Colour
-- variants count as their base (GearArt.lookId).
local MOUNTED: { [string]: boolean } = {
	helmet_ballistic = true,
	helmet_tidewater = true,
	helmet_hc4_shield = true,
	-- 2026-12-20 helmet batch: everything but the no-mount shells (LW, K-28, Lynx).
	helmet_varrow_hc = true,
	helmet_eldmark_ridgeback = true,
	helmet_ashby_cs = true,
	helmet_kordava_k47 = true,
	helmet_varrow_sf = true,
	helmet_wrenfold_caiman = true,
	helmet_calder_railback = true,
	helmet_varrow_mt = true,
	helmet_clearholt_warden = true,
	helmet_eldmark_lb = true,
	helmet_wrenfold_caiman_bump = true,
	helmet_varrow_hc_carbon = true,
}

-- Front-facing pieces of a rig sit further out over a vest.
local OVER_VEST = 0.18

local SLOTS = { "armor", "rig", "helmet", "backpack" }
local COSMETIC_SLOTS = { "faceCover", "eyewear", "headset", "armband", "melee", "helmetAddon", "kneepads" }

local function rgb(c: { number }): Color3
	return Color3.fromRGB(c[1], c[2], c[3])
end

local function sameColour(a: Color3, b: Color3): boolean
	local e = 0.5 / 255
	return math.abs(a.R - b.R) < e and math.abs(a.G - b.G) < e and math.abs(a.B - b.B) < e
end

-- The art Model for an item (or preset look) id and the art id it was filed
-- under (a colour variant without its own art shows its base's), or nil.
function GearLook.art(id: string): (Model?, string?)
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local gear = assets and assets:FindFirstChild("Gear")
	if gear == nil then
		return nil, nil
	end
	for _, artId in GearArt.artIds(id) do
		local art = gear:FindFirstChild(artId)
		if art ~= nil and art:IsA("Model") then
			return art, artId
		end
	end
	return nil, nil
end

-- The stand-in pieces for `id` (a colour variant borrows its base's) and
-- the colours to swap: pieces in `from` are drawn in `to`.
local function standIn(id: string): ({ Piece }?, Color3?, Color3?)
	local own = LOOKS[id] or COSMETIC[id]
	if own ~= nil then
		return own, nil, nil
	end
	local lookId = GearArt.lookId(id)
	local look = LOOKS[lookId]
	if look == nil then
		return nil, nil, nil
	end
	local to, from = GearArt.tint(id, lookId)
	return look, if from then rgb(from) else nil, if to then rgb(to) else nil
end

type ArtPiece = { mesh: BasePart, part: string }
local artCache: { [Model]: { ArtPiece } } = {}

-- The art's meshes with the R15 part each attaches to (imports can nest).
local function artPieces(art: Model): { ArtPiece }
	local cached = artCache[art]
	if cached ~= nil then
		return cached
	end
	local swap = art:GetAttribute("SwapSides") == true
	local list: { ArtPiece } = {}
	for _, d in art:GetDescendants() do
		if not d:IsA("BasePart") then
			continue
		end
		local attach = d:GetAttribute("Attach")
		local name = d.Name
		local attachName: string? = if typeof(attach) == "string" then attach else nil
		if swap then
			name = GearArt.swapSide(name)
			attachName = if attachName ~= nil then GearArt.swapSide(attachName) else nil
		end
		local part = GearArt.attachPart(name, attachName)
		if part ~= nil then
			table.insert(list, { mesh = d, part = part })
		end
	end
	artCache[art] = list
	return list
end

local TURN = CFrame.Angles(0, math.pi, 0)

local function cosmetic(part: BasePart)
	part.Anchored = false
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Massless = true
	part.CastShadow = true
end

-- Weld a copy of every art mesh onto its body part, scaled to that part.
-- Torso meshes move out by `shift` studs (front forward, back backward) to
-- sit over armor. Returns how far the art reaches out of the upper torso.
local function placeArt(
	model: Model,
	folder: Folder,
	slot: string,
	id: string,
	art: Model,
	shift: number,
	tint: Color3?
): number
	local turned = art:GetAttribute("Turn180") == true
	local depth = 0
	for _, piece in artPieces(art) do
		local body = model:FindFirstChild(piece.part)
		if body == nil or not body:IsA("BasePart") then
			continue
		end
		local k = GearArt.scale(piece.part, GearArt.vec(body.Size.X, body.Size.Y, body.Size.Z))
		local fitScale, fitDrop = GearArt.headFit(slot, piece.part, art.Name)
		local kv = Vector3.new(k.x, k.y, k.z) * fitScale
		local copy = piece.mesh:Clone()
		for _, child in copy:GetChildren() do
			if child:IsA("BasePart") then
				child:Destroy() -- nested meshes are placed on their own
			end
		end
		copy.Name = `{slot}_{id}_{piece.mesh.Name}`
		copy.Size = copy.Size * kv
		-- Slot attachments for fitted parts (GearArt.MOUNTS) scale with the mesh.
		for _, child in copy:GetChildren() do
			if child:IsA("Attachment") then
				child.CFrame = CFrame.new(child.CFrame.Position * kv) * child.CFrame.Rotation
			end
		end
		copy.PivotOffset = CFrame.new(copy.PivotOffset.Position * kv) * copy.PivotOffset.Rotation
		if turned then
			copy.PivotOffset = copy.PivotOffset * TURN:Inverse()
		end
		cosmetic(copy)
		if tint ~= nil and copy:GetAttribute("Tint") == true then
			copy.Color = tint
			for _, child in copy:GetChildren() do
				if child:IsA("SurfaceAppearance") then
					child.Color = tint
				end
			end
		end
		-- The mesh centre relative to the body part once pivoted onto it.
		local centre = copy.PivotOffset:Inverse().Position
		local dz = 0
		if piece.part == "UpperTorso" then
			dz = GearArt.shiftZ(centre.Z, shift)
			depth = math.max(depth, GearArt.depthOut(centre.Z + dz, copy.Size.Z, body.Size.Z / 2))
		end
		copy:PivotTo(body.CFrame * CFrame.new(0, -fitDrop * k.y, dz))
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = body
		weld.Part1 = copy
		weld.Parent = copy
		copy.Parent = folder
	end
	return depth
end

-- The Attachment named `slot` on the art placed for equipment slot `on`.
local function shellAttachment(folder: Folder, on: string, slot: string): Attachment?
	local name = GearArt.attachmentName(slot)
	local prefix = `{on}_`
	for _, child in folder:GetChildren() do
		if child:IsA("BasePart") and string.sub(child.Name, 1, #prefix) == prefix then
			local a = child:FindFirstChild(name)
			if a ~= nil and a:IsA("Attachment") then
				return a
			end
		end
	end
	return nil
end

local function weldTo(anchor: BasePart, part: BasePart)
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = anchor
	weld.Part1 = part
	weld.Parent = part
end

-- A helmet light that is on: a spotlight on a small invisible holder at
-- `at`, shining forward.
local function addBeam(folder: Folder, anchor: BasePart, at: CFrame, name: string)
	local holder = Instance.new("Part")
	holder.Name = `{name}_Beam`
	holder.Size = Vector3.new(0.05, 0.05, 0.05)
	holder.Transparency = 1
	cosmetic(holder)
	holder.CastShadow = false
	holder.CFrame = at
	local light = Instance.new("SpotLight")
	light.Face = Enum.NormalId.Front
	light.Angle = 45
	light.Range = 40
	light.Brightness = 3
	light.Parent = holder
	weldTo(anchor, holder)
	holder.Parent = folder
end

-- Part art modelled in head space (GearArt.HEAD_PARTS): every mesh onto the
-- head like a shell, moved to where this helmet takes it (`fit`); switched
-- on, the moving meshes turn about the hinge. `slide` (studs): how far the
-- device sits forward on the mount's arm when it is down.
local function placeHeadPart(
	folder: Folder,
	body: BasePart,
	name: string,
	art: Model,
	part: GearArt.HeadPart,
	active: boolean,
	fit: GearParts.Fit?,
	slide: number
)
	local k = GearArt.partScale("Head", GearArt.vec(body.Size.X, body.Size.Y, body.Size.Z))
	local base = body.CFrame
	local width = 1
	if fit ~= nil then
		base *= CFrame.new(0, (fit.up or 0) * k, (fit.back or 0) * k)
		width = fit.width or 1
	end
	local turn: CFrame? = nil
	local hinge, down = part.hinge, part.down
	if active and hinge ~= nil and down ~= nil then
		local at = base * CFrame.new(hinge.x * k, hinge.y * k, hinge.z * k)
		turn = at * CFrame.Angles(math.rad(down), 0, 0) * at:Inverse()
	end
	for _, piece in artPieces(art) do
		if piece.part ~= body.Name then
			continue
		end
		local copy = piece.mesh:Clone()
		for _, child in copy:GetChildren() do
			if child:IsA("BasePart") then
				child:Destroy() -- nested meshes are placed on their own
			end
		end
		copy.Size = copy.Size * k
		copy.PivotOffset = CFrame.new(copy.PivotOffset.Position * k) * copy.PivotOffset.Rotation
		cosmetic(copy)
		copy:PivotTo(base)
		if width ~= 1 then
			-- Meshes sit square to the head, so its X axis is one mesh axis.
			local side = copy.CFrame:VectorToObjectSpace(body.CFrame.RightVector)
			local grow = Vector3.new(math.abs(side.X), math.abs(side.Y), math.abs(side.Z)) * (width - 1)
			local off = body.CFrame:PointToObjectSpace(copy.Position)
			copy.Size *= Vector3.one + grow
			copy.CFrame += body.CFrame.RightVector * off.X * (width - 1)
		end
		if turn ~= nil and GearArt.headPartMoves(part, piece.mesh.Name) then
			copy.CFrame = turn * copy.CFrame
			if slide ~= 0 and GearArt.headPartSlides(part, piece.mesh.Name) then
				copy.CFrame += body.CFrame.LookVector * slide * k
			end
		end
		copy.Name = `{name}_{piece.mesh.Name}`
		weldTo(body, copy)
		copy.Parent = folder
	end
end

-- Fitted modular parts: each part's art (or a tiny block stand-in) on the
-- shell's Attachment named after its slot, else on the default mount.
local function placeParts(model: Model, folder: Folder, parts: { PartLook }, helmet: string?)
	local helmetBase = if helmet ~= nil then Items.baseOf(helmet) else nil
	local function fitOf(id: string): GearParts.Fit?
		local fits = GearParts.FITS[id]
		return if fits ~= nil and helmetBase ~= nil then fits[helmetBase] else nil
	end
	-- The mount's shoe goes where the device on it needs to be.
	local slide = 0
	for _, fitted in parts do
		local fit = fitOf(fitted.id)
		if fitted.slot == "NVG" and fit ~= nil then
			slide = fit.slide or 0
		end
	end
	for _, fitted in parts do
		local mount = GearArt.MOUNTS[fitted.slot]
		if mount == nil then
			continue
		end
		local body = model:FindFirstChild(mount.at)
		if body == nil or not body:IsA("BasePart") then
			continue
		end
		local name = `part_{fitted.on}_{fitted.slot}`
		local half = body.Size / 2
		local attachment = shellAttachment(folder, fitted.on, fitted.slot)
		local anchor: BasePart = body
		local at: CFrame
		if attachment ~= nil and attachment.Parent ~= nil and attachment.Parent:IsA("BasePart") then
			anchor = attachment.Parent :: BasePart
			at = attachment.WorldCFrame
		else
			local o = mount.offset
			at = body.CFrame * CFrame.new(o.x * half.X, o.y * half.Y, o.z * half.Z)
		end
		local isNvg = fitted.slot == "NVG"
		local art, artName = GearLook.art(fitted.id)
		local headPart = if artName ~= nil then GearArt.HEAD_PARTS[artName] else nil
		if art ~= nil and headPart ~= nil then
			placeHeadPart(folder, body, name, art, headPart, fitted.active == true, fitOf(fitted.id), slide)
		elseif art ~= nil then
			local copy = art:Clone()
			local k = GearArt.partScale(mount.at, GearArt.vec(body.Size.X, body.Size.Y, body.Size.Z))
			if math.abs(k - 1) > 1e-3 then
				copy:ScaleTo(copy:GetScale() * k)
			end
			-- NVG art is modelled flipped down; up turns it about the hinge.
			local flip = if isNvg and not fitted.active
				then CFrame.Angles(math.rad(GearArt.NVG_UP_ANGLE), 0, 0)
				else CFrame.identity
			copy:PivotTo(at * flip)
			for _, d in copy:GetDescendants() do
				if d:IsA("BasePart") then
					cosmetic(d)
					d.Name = `{name}_{d.Name}`
					weldTo(anchor, d)
					d.Parent = folder
				end
			end
			copy:Destroy()
		else
			-- Stand-in: one small block in the part's colour.
			local def = Items.get(fitted.id)
			local colour = if def ~= nil and def.tint ~= nil then rgb(def.tint) else DARK
			local o = if fitted.active and mount.activeOffset ~= nil then mount.activeOffset else nil
			local place = at
			if o ~= nil and attachment == nil then
				place = body.CFrame * CFrame.new(o.x * half.X, o.y * half.Y, o.z * half.Z)
			elseif isNvg and not fitted.active then
				place = place * CFrame.Angles(math.rad(-30), 0, 0)
			end
			local block = Instance.new("Part")
			block.Name = name
			block.Size = Vector3.new(mount.size.x, mount.size.y, mount.size.z) * body.Size
			block.Color = colour
			block.Material = if fitted.slot == "Goggles" then Enum.Material.Glass else FABRIC
			block.Transparency = if fitted.slot == "Goggles" then 0.3 else 0
			cosmetic(block)
			block.CFrame = place
			weldTo(anchor, block)
			block.Parent = folder
		end
		if fitted.active and (fitted.slot == "LightLeft" or fitted.slot == "LightRight") then
			addBeam(folder, anchor, at, name)
		end
	end
end

-- Put the gear for `loadout` (item ids per slot) on `model`, replacing any
-- gear put on before. Items with imported art show it; the rest show their
-- block stand-in. Unknown ids show nothing.
function GearLook.apply(model: Model, loadout: Loadout)
	local old = model:FindFirstChild("Gear")
	if old ~= nil then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "Gear"
	local hasVest = loadout.armor ~= nil
		and (standIn(loadout.armor) ~= nil or GearLook.art(loadout.armor) ~= nil)
	local helmetBase = if loadout.helmet ~= nil then GearArt.lookId(loadout.helmet) else nil
	-- How far worn layers reach out of the upper torso so far (studs); rigs
	-- and packs with art move out over it.
	local depth = 0
	local slots: { string } = table.clone(SLOTS)
	for _, slot in COSMETIC_SLOTS do
		table.insert(slots, slot)
	end
	for _, slot in slots do
		local id = (loadout :: any)[slot] :: string?
		if id == nil then
			continue
		end
		-- Helmet add-ons need a helmet with a mount.
		if slot == "helmetAddon" and not (helmetBase ~= nil and MOUNTED[helmetBase]) then
			continue
		end
		local art, artId = GearLook.art(id)
		if art ~= nil and artId ~= nil then
			local layered = slot == "rig" or slot == "backpack"
			local shift = if layered and depth > 0 then GearArt.layerShift(depth) else 0
			local to = GearArt.artTint(id, artId)
			local tint = if to ~= nil then rgb(to) else nil
			depth = math.max(depth, placeArt(model, folder, slot, id, art, shift, tint))
			continue
		end
		local look, fromColour, toColour = standIn(id)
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
			part.Color = if fromColour ~= nil
					and toColour ~= nil
					and sameColour(piece.color, fromColour)
				then toColour
				else piece.color
			part.Material = piece.material or FABRIC
			part.Transparency = piece.transparency or 0
			cosmetic(part)
			local angle = piece.angle or Vector3.zero
			part.CFrame = anchor.CFrame
				* CFrame.new(offset * half)
				* CFrame.Angles(math.rad(angle.X), math.rad(angle.Y), math.rad(angle.Z))
			if piece.at == "UpperTorso" and (slot == "armor" or slot == "rig") then
				depth = math.max(depth, GearArt.depthOut(offset.Z * half.Z, part.Size.Z, half.Z))
			end
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = anchor
			weld.Part1 = part
			weld.Parent = part
			part.Parent = folder
		end
	end
	local parts = loadout.parts
	if parts ~= nil then
		placeParts(model, folder, parts, loadout.helmet)
	end
	folder.Parent = model
end

-- Item ids with a look, for tests.
function GearLook.has(id: string): boolean
	return standIn(id) ~= nil
end

return table.freeze(GearLook)
