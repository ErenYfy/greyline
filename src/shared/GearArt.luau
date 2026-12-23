--!strict
-- Imported 3D gear art (helmets, armor, rigs, packs, worn kit): the pure
-- rules GearLook uses to place it. Pure module (plain number tables, no
-- Roblox types), so it runs under Lune tests.
--
-- Art for an item lives in ReplicatedStorage.Assets.Gear.<art id> (assets/
-- Gear/<art id>.rbxm): a Model of MeshParts. Each MeshPart is named
-- "<R15 part>_<Role>" (Head_Shell, UpperTorso_Front, LeftUpperArm_Guard) or
-- carries an `Attach` attribute naming the R15 part; its pivot is the centre
-- of that body part, so PivotTo(bodyPart.CFrame) lands it. Sizes are modelled
-- for the standard blocky R15 body (R15_SIZES) and scaled to the real part.
-- Brief and Studio import steps: docs/art/gear-art-requests.md.

local Items = require("./Items")

local GearArt = {}

export type Vec3 = { x: number, y: number, z: number }

local function vec(x: number, y: number, z: number): Vec3
	return { x = x, y = y, z = z }
end
GearArt.vec = vec

-- Metres per stud (project-wide convention).
GearArt.STUD_M = 0.28

-- Standard blocky R15 part sizes the art is modelled for (studs). Head is the
-- visible blocky head (a ~1.2 stud cube), not the legacy 2x1x1 head part.
GearArt.R15_SIZES = table.freeze({
	Head = vec(1.2, 1.2, 1.2),
	UpperTorso = vec(2, 1.6, 1),
	LowerTorso = vec(2, 0.4, 1),
	LeftUpperArm = vec(1, 1.2, 1),
	RightUpperArm = vec(1, 1.2, 1),
	LeftLowerArm = vec(1, 1.1, 1),
	RightLowerArm = vec(1, 1.1, 1),
	LeftHand = vec(1, 0.3, 1),
	RightHand = vec(1, 0.3, 1),
	LeftUpperLeg = vec(1, 1.2, 1),
	RightUpperLeg = vec(1, 1.2, 1),
	LeftLowerLeg = vec(1, 1.2, 1),
	RightLowerLeg = vec(1, 1.2, 1),
	LeftFoot = vec(1, 0.3, 1),
	RightFoot = vec(1, 0.3, 1),
} :: { [string]: Vec3 })

function GearArt.isBodyPart(name: string): boolean
	return GearArt.R15_SIZES[name] ~= nil
end

-- The R15 part a gear mesh attaches to: its `Attach` attribute when that
-- names a body part, else the name up to the first "_", else the whole name.
-- nil when none of those is a body part (the mesh is skipped).
function GearArt.attachPart(meshName: string, attach: string?): string?
	if attach ~= nil and GearArt.isBodyPart(attach) then
		return attach
	end
	local cut = string.find(meshName, "_", 1, true)
	local prefix = if cut ~= nil then string.sub(meshName, 1, cut - 1) else meshName
	if GearArt.isBodyPart(prefix) then
		return prefix
	end
	return nil
end

-- Left/Right swapped, for exports that named the sides from the wrong view
-- (model attribute SwapSides, the same quirk as the first outfit exports).
function GearArt.swapSide(name: string): string
	if string.sub(name, 1, 4) == "Left" then
		return "Right" .. string.sub(name, 5)
	elseif string.sub(name, 1, 5) == "Right" then
		return "Left" .. string.sub(name, 6)
	end
	return name
end

-- Per-axis factor taking art modelled for the standard part to a body part of
-- `size` (studs). The head scales uniformly by height so helmets stay round;
-- a legacy 2x1x1 head part (much wider than tall) shows a ~1.2 stud head, so
-- its height of 1 counts as the standard head.
function GearArt.scale(partName: string, size: Vec3): Vec3
	local base = GearArt.R15_SIZES[partName]
	if base == nil then
		return vec(1, 1, 1)
	end
	if partName == "Head" then
		local legacy = size.x > size.y * 1.5
		local k = if legacy then size.y / 1 else size.y / base.y
		return vec(k, k, k)
	end
	return vec(size.x / base.x, size.y / base.y, size.z / base.z)
end

-- Extra fit for head gear, from the BRM5 reference shots (Eren 2026-12-20,
-- design/references/brm5/helmets): helmets are clearly wider than the head
-- and sit low, brim at the brows. Headsets stand proud of the head too,
-- but their art is modelled at that size (gear-modular-requests.md section
-- 9), so they get no extra scale. `scale` multiplies the head factor; `drop` (studs on the standard head) moves the
-- art down so the scaled-up dome doesn't ride higher.
GearArt.HEAD_FIT = table.freeze({
	helmet = table.freeze({ scale = 1.18, drop = 0.1 }),
	headset = table.freeze({ scale = 1, drop = 0 }),
} :: { [string]: { scale: number, drop: number } })

-- Art modelled at its real worn size on the R15 head (the one-item quality
-- samples, from Eren's reference shots): no extra helmet fit.
GearArt.TRUE_SIZE = table.freeze({
	helmet_tidewater_tn = true,
	-- 2026-12-20 helmet batch (same recipe as the tidewater sample).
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
	helmet_eldmark_lw = true,
	helmet_kordava_k28 = true,
	helmet_kordava_lynx = true,
	helmet_wrenfold_caiman_bump = true,
	helmet_varrow_hc_carbon = true,
	-- 2026-12-21 soft headwear (worn in the helmet slot).
	hat_beret = true,
	hat_patrol = true,
	hat_boonie = true,
	hat_watchcap = true,
	hat_ballcap = true,
} :: { [string]: boolean })

-- (scale, drop) for art of equip slot `slot` on body part `partName`
-- (`artId`: the art's item id, for TRUE_SIZE art).
function GearArt.headFit(slot: string, partName: string, artId: string?): (number, number)
	local fit = GearArt.HEAD_FIT[slot]
	if fit == nil or partName ~= "Head" or (artId ~= nil and GearArt.TRUE_SIZE[artId]) then
		return 1, 0
	end
	return fit.scale, fit.drop
end

-- Layering over body armor: rigs and backpacks are modelled over the bare
-- uniform. Their inner face sits RIG_CLEARANCE studs off the torso surface;
-- over armor whose outer face is `armorDepth` studs off the surface they move
-- out by the difference plus a small gap.
GearArt.RIG_CLEARANCE = 0.1
GearArt.LAYER_GAP = 0.02

function GearArt.layerShift(armorDepth: number?): number
	if armorDepth == nil then
		return 0
	end
	return math.max(0, armorDepth + GearArt.LAYER_GAP - GearArt.RIG_CLEARANCE)
end

-- How far (studs, along Z) a torso mesh moves for a layer shift: meshes whose
-- centre sits in front of the torso go forward (-Z), behind go back (+Z),
-- straps and belts around the middle stay.
GearArt.FRONT_BACK_SPLIT = 0.25

function GearArt.shiftZ(centreZ: number, shift: number): number
	if centreZ < -GearArt.FRONT_BACK_SPLIT then
		return -shift
	elseif centreZ > GearArt.FRONT_BACK_SPLIT then
		return shift
	end
	return 0
end

-- How far a torso mesh reaches out of the torso box, front or back (studs):
-- `centre` and `size` are the mesh's box relative to the part centre, `half`
-- the torso half depth. 0 for a mesh inside the box.
function GearArt.depthOut(centreZ: number, sizeZ: number, halfZ: number): number
	local front = -(centreZ - sizeZ / 2) - halfZ
	local back = (centreZ + sizeZ / 2) - halfZ
	return math.max(0, front, back)
end

-- Worn-kit slots get GearLook look ids; their art is filed under the item id
-- that has that look. Other ids (helmets, armor, rigs, packs, and preset-only
-- looks such as nvg_shroud or kneepads) are their own art id.
local itemByLook: { [string]: string } = {}
for _, def in Items.all() do
	if def.look ~= nil and itemByLook[def.look] == nil then
		itemByLook[def.look] = def.id
	end
end

function GearArt.artId(id: string): string
	return itemByLook[id] or id
end

-- Older items whose art is filed under another id: the 2026-12-21 batch
-- named its hats and backpacks itself, and each of these is the same product
-- in the same colour as an item (or colour variant) the game already had.
-- Item id -> art id (assets/Gear/<art id>.rbxm).
GearArt.ART_ALIAS = table.freeze({
	helmet_beret = "hat_beret",
	helmet_patrolcap = "hat_patrol",
	helmet_fieldcap_vd = "hat_boonie",
	helmet_beanie_cy = "hat_watchcap",
	daypack_vd = "pack_hollowmere_needle",
	pack_medic_vd = "pack_grimwald_medic",
	pack_assault_vd = "pack_grimwald_tripack",
	pack_patrol = "pack_grimwald_patrol3",
	pack_ruck = "pack_grimwald_bergen",
} :: { [string]: string })

local aliasOwner: { [string]: string } = {}
for itemId, artName in GearArt.ART_ALIAS do
	aliasOwner[artName] = itemId
end

-- The item an art id belongs to (itself unless aliased).
function GearArt.artOwner(artName: string): string
	return aliasOwner[artName] or artName
end

-- Colour variants (ItemVariants.luau) share their base's mesh: the art ids
-- to try for `id` (an item id, or a worn-kit look id), best first. A
-- variant's own art (its textures on the shared mesh) wins; else the base's
-- art, recoloured by `GearArt.artTint` (never for a camo print).
function GearArt.artIds(id: string): { string }
	local own = GearArt.artId(id)
	local base = Items.baseOf(own)
	local ownArt = GearArt.ART_ALIAS[own] or own
	local baseArt = GearArt.ART_ALIAS[base] or base
	if baseArt == ownArt then
		return { ownArt }
	end
	return { ownArt, baseArt }
end

-- The item whose stand-in look `id` borrows (its base for a colour variant).
function GearArt.lookId(id: string): string
	return Items.baseOf(id)
end

-- The colour (r, g, b 0-255) to repaint borrowed art and stand-ins with
-- when `id` (item or worn-kit look id) shows `fromId`'s look, and the colour
-- it repaints (the base's tint). nil when nothing changes: own look, or no
-- tints.
function GearArt.tint(id: string, fromId: string): ({ number }?, { number }?)
	local itemId = GearArt.artId(id)
	fromId = GearArt.artOwner(fromId)
	if fromId == id or fromId == itemId then
		return nil, nil
	end
	local def, from = Items.get(itemId), Items.get(fromId)
	if def == nil or from == nil or def.tint == nil or from.tint == nil then
		return nil, nil
	end
	return def.tint, from.tint
end

-- The colour to paint borrowed art (`fromId`'s mesh) with for `id`, or nil
-- to show it as it is. Like `GearArt.tint`, except that a camo print
-- (`camo`, ItemVariants.CAMO) is never a solid tint: a camo variant without
-- its own albedo shows the base's art untinted, and a solid variant of a
-- camo base shows the base's print rather than painting over it. Stand-ins
-- still use `GearArt.tint` (a camo's main colour is the closest block).
function GearArt.artTint(id: string, fromId: string): { number }?
	local to = GearArt.tint(id, fromId)
	if to == nil then
		return nil
	end
	local def, from = Items.get(GearArt.artId(id)), Items.get(GearArt.artOwner(fromId))
	if (def ~= nil and def.camo == true) or (from ~= nil and from.camo == true) then
		return nil
	end
	return to
end

-- Modular parts (GearMods) ---------------------------------------------------
-- A fitted helmet part is its own small art Model,
-- Assets.Gear.<part id>, whose pivot is the mount point. It lands on the
-- Attachment named after the slot ("NVG", "LightLeft") on the shell's art
-- (any mesh of it), else on the default mount below. Parts are modelled for
-- the standard R15 body like shells, and scale with the body part they hang
-- on. NVGs are modelled flipped DOWN (over the eyes); up = turned NVG_UP_ANGLE
-- degrees about the pivot's X axis (the hinge on the shroud).

GearArt.NVG_UP_ANGLE = 80

export type Mount = {
	at: string, -- R15 part the slot hangs on
	offset: Vec3, -- fraction of the part's half size (x right, y up, z back)
	size: Vec3, -- stand-in block, fraction of the part's size
	-- Where the stand-in sits with the part switched on / flipped down, if different.
	activeOffset: Vec3?,
	-- Largest box the art may fill (studs, standard R15 body), for the brief and the import check.
	maxSize: Vec3,
}

local function mount(at: string, offset: Vec3, size: Vec3, maxSize: Vec3, activeOffset: Vec3?): Mount
	return { at = at, offset = offset, size = size, maxSize = maxSize, activeOffset = activeOffset }
end

-- Default mount per slot name (the Attachment name on a shell).
GearArt.MOUNTS = table.freeze({
	-- Helmet (Head is 1.2 studs).
	Shroud = mount("Head", vec(0, 0.72, -1.12), vec(0.24, 0.14, 0.06), vec(0.35, 0.25, 0.12)),
	NVG = mount("Head", vec(0, 0.95, -1.25), vec(0.36, 0.14, 0.24), vec(0.6, 0.35, 0.45), vec(0, 0.3, -1.35)),
	LightLeft = mount("Head", vec(-1.08, 0.45, -0.3), vec(0.08, 0.1, 0.3), vec(0.15, 0.2, 0.45)),
	LightRight = mount("Head", vec(1.08, 0.45, -0.3), vec(0.08, 0.1, 0.3), vec(0.15, 0.2, 0.45)),
	Strobe = mount("Head", vec(0, 1.12, 0.35), vec(0.12, 0.06, 0.12), vec(0.2, 0.12, 0.2)),
	Counterweight = mount("Head", vec(0, 0.55, 1.15), vec(0.32, 0.22, 0.1), vec(0.45, 0.35, 0.2)),
	EarPro = mount("Head", vec(0, -0.05, 0), vec(1.12, 0.36, 0.36), vec(1.5, 0.6, 0.6)),
	Goggles = mount("Head", vec(0, 0.62, -1.08), vec(0.8, 0.16, 0.08), vec(1.3, 0.3, 0.35)),
	PatchFront = mount("Head", vec(0, 0.6, -1.13), vec(0.2, 0.12, 0.02), vec(0.3, 0.2, 0.04)),
	PatchSide = mount("Head", vec(-1.1, 0.6, 0.1), vec(0.02, 0.14, 0.24), vec(0.04, 0.2, 0.3)),
	Cover = mount("Head", vec(0, 0.8, 0), vec(1.12, 0.12, 1.12), vec(1.5, 0.7, 1.5)),
	-- Night vision mount on the shroud, and jaw armour under the visor line.
	Mount = mount("Head", vec(0, 0.75, -1.2), vec(0.18, 0.2, 0.1), vec(0.35, 0.5, 0.3)),
	Mandible = mount("Head", vec(0, -0.5, -1.1), vec(1.05, 0.45, 0.14), vec(1.7, 1.2, 1.1)),
	-- Armoured visor: up on the front of the dome, down over the face.
	Visor = mount("Head", vec(0, 0.85, -1.05), vec(1.0, 0.5, 0.1), vec(1.7, 1.0, 1.0), vec(0, 0, -1.15)),
} :: { [string]: Mount })

-- Part art in head space (2026-12-21 batch): modelled in place on a helmet,
-- every mesh pivoted at the head centre like a shell, so it is put on the
-- head as it is instead of on a slot Attachment. Flip parts are modelled UP;
-- switched on (NVG or visor down) the moving meshes turn `down` degrees
-- about the X axis through `hinge` (studs from the head centre, standard
-- head), the `fixed` meshes (the mount base on the shroud) stay.
export type HeadPart = {
	hinge: Vec3?,
	down: number?,
	fixed: { [string]: boolean }?,
	-- Meshes that also slide forward on the mount's arm when down (the
	-- helmet's `slide`, GearParts.FITS); `slidesAll` = every moving mesh.
	slides: { [string]: boolean }?,
	slidesAll: boolean?,
}

local BASE = table.freeze({ Head_Base = true })
local G24_HINGE = vec(0, 0.3093, -0.8894)

GearArt.HEAD_PARTS = table.freeze({
	hp_quad18_nvg = { hinge = vec(0, 0.425, -0.879), down = -126, fixed = BASE },
	hp_nvg_b7 = { hinge = vec(0, 0.532, -0.989), down = -155, fixed = BASE },
	hp_nvg_m14 = { hinge = vec(0, 0.446, -0.95), down = -162, fixed = BASE },
	hp_nvg_d31 = { hinge = vec(0, 0.446, -0.907), down = -124, fixed = BASE },
	-- The mount and what clips on it turn about the same hinge.
	hp_strake_g24 = {
		hinge = G24_HINGE,
		down = -118,
		fixed = table.freeze({ Head_Foot = true }),
		slides = table.freeze({ Head_Shoe = true }),
	},
	hp_thermal_mono = { hinge = G24_HINGE, down = -118, slidesAll = true },
	hp_faceshield_clear = {
		hinge = vec(0, 0.262, -0.1),
		down = -86,
		fixed = table.freeze({ Head_Clamp = true }),
	},
	hp_mandible = {},
	hp_lynx_visor = { hinge = vec(0, 0.175, -0.161), down = -70 },
	hp_light_k1 = {},
	hp_light_surge = {},
	hp_light_duo = {},
	hp_cover_caiman = {},
} :: { [string]: HeadPart })

-- Does mesh `meshName` of head-space part art turn when the part flips?
function GearArt.headPartMoves(part: HeadPart, meshName: string): boolean
	if part.hinge == nil or part.down == nil then
		return false
	end
	return not (part.fixed ~= nil and part.fixed[meshName] == true)
end

-- Does mesh `meshName` slide on the mount's arm when the part is down?
function GearArt.headPartSlides(part: HeadPart, meshName: string): boolean
	if not GearArt.headPartMoves(part, meshName) then
		return false
	end
	return part.slidesAll == true or (part.slides ~= nil and part.slides[meshName] == true)
end

-- The Attachment on a shell's art that a part in `slot` lands on.
function GearArt.attachmentName(slot: string): string
	return slot
end

-- Uniform scale for part art hung on body part `partName` of `size` (parts
-- keep their proportions: the head rule, else the part's height ratio).
function GearArt.partScale(partName: string, size: Vec3): number
	local k = GearArt.scale(partName, size)
	return k.y
end

return table.freeze(GearArt)
