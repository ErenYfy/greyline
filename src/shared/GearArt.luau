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

local ItemsGear = require("./ItemsGear")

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
for _, def in ItemsGear do
	if def.look ~= nil and itemByLook[def.look] == nil then
		itemByLook[def.look] = def.id
	end
end

function GearArt.artId(id: string): string
	return itemByLook[id] or id
end

return table.freeze(GearArt)
