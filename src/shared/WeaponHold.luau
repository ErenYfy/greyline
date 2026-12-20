--!strict
-- First-person holds: where each gun sits at the hip (camera space), how far
-- its sight sits from the eye when aiming, where the support hand goes on
-- handguns, and whether it is carried low while moving. Pure module (numbers
-- only, no Roblox types) so every weapon's hold is tested under Lune;
-- Viewmodel turns a Pose into a CFrame.
--
-- Six guns were tuned by eye in Studio (TUNED). Every other gun derives its
-- hold from the closest tuned one by class (DERIVED: `from` plus small
-- deltas), with the forward distance and height scaled by the gun's length
-- (its inventory width in cells, Items.luau) against the tuned gun's. A gun
-- in neither table falls back to the tuned gun of its animation family.
--
-- Owner's rules: blocky R15 arms; handguns two-handed on the grip, low
-- centre; long guns close and high at the hip, low right; sights dead centre
-- when aiming (Viewmodel lines the AimPoint up, so that holds for any hold).

local Items = require("./Items")
local Weapons = require("./Weapons")

local WeaponHold = {}

-- Camera-space pose of the gun's handle: studs (+X right, +Y up, -Z ahead)
-- and degrees, applied as CFrame.new(x, y, z) * CFrame.Angles(pitch, yaw, roll).
export type Pose = { x: number, y: number, z: number, pitch: number, yaw: number, roll: number }
export type Offset = { x: number, y: number, z: number }

export type Hold = {
	itemId: string,
	from: string, -- the tuned gun this hold comes from (itself for tuned guns)
	hip: Pose,
	-- Eye relief over iron sights when aiming, studs (optics set their own).
	eye: number,
	-- Handguns: the support hand relative to the firing hand on the grip.
	twoHand: Offset?,
	-- Extra hip offset (camera space, applied before the hip) when a
	-- magnified optic is fitted: further out, lower and right.
	scopeShift: Offset,
	-- Carried low while moving (heavy guns, Eastern War study section 13).
	lowCarry: boolean,
}

type Tuned = {
	hip: Pose,
	eye: number,
	twoHand: Offset?,
	scopeShift: Offset?,
	lowCarry: boolean?,
}

type Derived = {
	from: string,
	-- Added to the tuned hip after length scaling.
	dx: number?,
	dy: number?,
	dz: number?,
	dpitch: number?,
	dyaw: number?,
	droll: number?,
	eye: number?, -- replaces the tuned eye relief
	lowCarry: boolean?, -- overrides the weight rule
}

local function pose(x: number, y: number, z: number, pitch: number, yaw: number, roll: number): Pose
	return { x = x, y = y, z = z, pitch = pitch, yaw = yaw, roll = roll }
end

-- Long guns sit low and just right of centre, turned in a little so the
-- muzzle points near the screen centre (3, 5, 3 degrees of turn-in).
local SCOPE_SHIFT: Offset = { x = 0.07, y = -0.11, z = -0.14 }

-- Tuned in Studio. Keep these exactly as tuned; derive new guns instead.
local TUNED: { [string]: Tuned } = {
	p9_warden = {
		hip = pose(0.06, -0.4, -1.8, 2, 4, 2),
		eye = 1.25,
		twoHand = { x = -0.2, y = -0.05, z = 0.05 },
	},
	k45_bramble = { hip = pose(0.19, -0.46, -0.8, 3, 11, 5), eye = 0.42 },
	ar556_sentry = { hip = pose(0.2, -0.47, -0.8, 3, 11, 5), eye = 0.4 },
	-- The shotgun's high comb fills the view from closer in.
	m12_harrow = { hip = pose(0.2, -0.47, -0.85, 3, 11, 5), eye = 0.85 },
	sr308_longrun = { hip = pose(0.21, -0.48, -0.85, 3, 11, 5), eye = 0.4 },
	-- The long bolt gun rides lower and further out so its scope doesn't sit
	-- in front of the eye at the hip. Not carried low: it's a precision rifle
	-- the player walks with scoped up.
	b338_ridge = {
		hip = pose(0.25, -0.56, -0.9, 4, 10, 5),
		eye = 0.4,
		scopeShift = { x = 0.04, y = -0.05, z = -0.14 },
		lowCarry = false,
	},
}
WeaponHold.TUNED_IDS =
	{ "p9_warden", "k45_bramble", "ar556_sentry", "m12_harrow", "sr308_longrun", "b338_ridge" }

-- Batch 2: each from its closest tuned gun.
local DERIVED: { [string]: Derived } = {
	-- Handguns: two hands on the grip, low centre, like the P9.
	p9c_ember = { from = "p9_warden" },
	k45p_thorn = { from = "p9_warden", dy = -0.01 }, -- longer slide, a touch lower
	r357_lantern = { from = "p9_warden", dy = -0.01, dz = -0.03 }, -- the cylinder sits ahead of the hand
	kp18_kestrel = { from = "p9_warden", dy = -0.02 }, -- machine pistol: stick mag below
	hn57_wisp = { from = "p9_warden" },
	-- Submachine guns, like the K45 (length scaling brings the short ones in).
	t9_hornet = { from = "k45_bramble" },
	pp9_sable = { from = "k45_bramble" },
	pdw57_gale = { from = "k45_bramble", dy = 0.01 }, -- top-loading mag: no mag below to clear
	-- Assault rifles, like the AR.
	vk74_stray = { from = "ar556_sentry" },
	vk47_bastion = { from = "ar556_sentry" },
	-- Bullpup: the action is behind the grip, so the grip (handle) comes back
	-- towards the shoulder.
	dg556_falke = { from = "ar556_sentry", dz = 0.08, dy = 0.01 },
	vs9_hush = { from = "ar556_sentry" },
	-- Battle rifle and marksman rifle, like the SR-308.
	dw308_talon = { from = "sr308_longrun" },
	vd54_steppe = { from = "sr308_longrun", dy = -0.01 },
	-- Bolt actions, like the B-338.
	vm91_ploughman = { from = "b338_ridge" },
	hn308_vantage = { from = "b338_ridge" },
	-- Shotguns, like the M12.
	-- Magazine-fed AK-pattern shotgun: low irons on the receiver, no high comb.
	vs12_brute = { from = "m12_harrow", eye = 0.45 },
	b20_coach = { from = "m12_harrow", dy = 0.01 }, -- slim double: rides a little higher
	-- Machine guns: SR-308 hold, heavier, so further out, lower and more right.
	lmg556_anvil = { from = "sr308_longrun", dx = 0.02, dy = -0.03, dz = -0.03, dpitch = -1 },
	vp54_thresher = { from = "sr308_longrun", dx = 0.03, dy = -0.04, dz = -0.04, dpitch = -1 },
	-- Batch 3 (gunsmith batch).
	-- Handguns, like the P9.
	bg9_gallant = { from = "p9_warden", dy = -0.01 }, -- long slide, open top
	dp45_rampart = { from = "p9_warden" },
	-- Submachine guns and PDWs, like the K45 (length scaling brings them in).
	dk46_wasp = { from = "k45_bramble" },
	vp9_ferret = { from = "k45_bramble", dy = 0.01 }, -- tiny: no stock or mag to clear below
	km9_viper = { from = "k45_bramble" },
	vs21_lynx = { from = "k45_bramble" },
	-- The stub 5.45 carbine is held like an SMG.
	vku74_cinder = { from = "k45_bramble" },
	-- Assault rifles and carbines, like the AR.
	hn556_lance = { from = "ar556_sentry" },
	dk556_osprey = { from = "ar556_sentry" },
	dg55_harrier = { from = "ar556_sentry", eye = 0.45 }, -- sight up in the carry handle
	kx556_vigil = { from = "ar556_sentry" },
	kx300_vigil = { from = "ar556_sentry" },
	kr55_tannen = { from = "ar556_sentry" },
	vk556_marten = { from = "ar556_sentry" },
	vk74k_spur = { from = "ar556_sentry" },
	vs9m_murmur = { from = "ar556_sentry" },
	-- Bullpups: the grip (handle) comes back towards the shoulder, like the Falke.
	br556_corsair = { from = "ar556_sentry", dz = 0.08, dy = 0.01, eye = 0.45 }, -- carry-handle sights
	cb556_bulwark = { from = "ar556_sentry", dz = 0.08, dy = 0.01 },
	-- Battle and marksman rifles, like the SR-308.
	hn762_halberd = { from = "sr308_longrun" },
	hn65_pike = { from = "sr308_longrun" },
	dk762_gyr = { from = "sr308_longrun" },
	-- Bullpup marksman rifle: short, grip far back.
	vd54b_bittern = { from = "sr308_longrun", dz = 0.08, dy = 0.01 },
	-- Semi-auto tube shotgun, like the M12.
	cs12_drover = { from = "m12_harrow" },
}

-- Animation family -> tuned gun, for guns with no entry above.
local BY_STYLE: { [string]: string } = {
	pistol = "p9_warden",
	smg = "k45_bramble",
	rifle = "ar556_sentry",
	battle = "sr308_longrun",
	lmg = "sr308_longrun",
	bolt = "b338_ridge",
	shotgun = "m12_harrow",
}
local FALLBACK = "ar556_sentry"

-- Per inventory cell of length difference from the tuned gun: a longer gun
-- sits further out and a little lower (the tuned K45 -> AR -> SR -> B-338
-- step is about this). Handguns don't scale.
WeaponHold.Z_PER_CELL = -0.025
WeaponHold.Y_PER_CELL = -0.008
-- Guns at least this heavy (kg) carry low while moving.
WeaponHold.HEAVY_KG = 5

local function cells(itemId: string): number?
	local def = Items.get(itemId)
	return if def then def.width else nil
end

local function weightOf(itemId: string): number
	local def = Items.get(itemId)
	return if def then def.weight else 0
end

-- Which tuned gun a weapon's hold comes from, and its own deltas (if any).
local function sourceOf(itemId: string): (string, Derived?)
	if TUNED[itemId] ~= nil then
		return itemId, nil
	end
	local d = DERIVED[itemId]
	if d ~= nil then
		return d.from, d
	end
	local stats = Weapons.get(itemId)
	local style = if stats then stats.animStyle else nil
	return (if style then BY_STYLE[style] else nil) or FALLBACK, nil
end

local resolved: { [string]: Hold } = {}

function WeaponHold.resolve(itemId: string): Hold
	local cached = resolved[itemId]
	if cached ~= nil then
		return cached
	end
	local from, d = sourceOf(itemId)
	local t = TUNED[from]
	local base = t.hip
	local hip = pose(base.x, base.y, base.z, base.pitch, base.yaw, base.roll)
	if from ~= itemId and t.twoHand == nil then
		local own, theirs = cells(itemId), cells(from)
		if own ~= nil and theirs ~= nil then
			local diff = own - theirs
			hip.z += WeaponHold.Z_PER_CELL * diff
			hip.y += WeaponHold.Y_PER_CELL * diff
		end
	end
	if d ~= nil then
		hip.x += d.dx or 0
		hip.y += d.dy or 0
		hip.z += d.dz or 0
		hip.pitch += d.dpitch or 0
		hip.yaw += d.dyaw or 0
		hip.roll += d.droll or 0
	end
	local lowCarry: boolean
	if d ~= nil and d.lowCarry ~= nil then
		lowCarry = d.lowCarry
	elseif from == itemId and t.lowCarry ~= nil then
		lowCarry = t.lowCarry
	else
		lowCarry = weightOf(itemId) >= WeaponHold.HEAVY_KG
	end
	local hold: Hold = {
		itemId = itemId,
		from = from,
		hip = hip,
		eye = (if d then d.eye else nil) or t.eye,
		twoHand = t.twoHand,
		scopeShift = t.scopeShift or SCOPE_SHIFT,
		lowCarry = lowCarry,
	}
	resolved[itemId] = hold
	return hold
end

-- True when the weapon has its own tuned or derived hold (not the family fallback).
function WeaponHold.isExplicit(itemId: string): boolean
	return TUNED[itemId] ~= nil or DERIVED[itemId] ~= nil
end

-- ---------------------------------------------------------------------------
-- Low carry: heavy guns ride low while moving (optic top at ~75% of the
-- screen height instead of ~50%), muzzle dipped, rolled in a little.

-- The pose at full blend, relative to the hip pose.
local LOW_CARRY: Pose = pose(0.03, -0.24, 0.04, -8, 3, 6)
WeaponHold.LOW_CARRY = LOW_CARRY

-- Spring overshoot is allowed but kept within these bounds.
WeaponHold.CARRY_MIN = -0.15
WeaponHold.CARRY_MAX = 1.15

-- 1 while moving with a low-carry gun at the hip, else 0. Sprinting has its
-- own pose; aiming, reloading or busy hands bring the gun up.
function WeaponHold.carryTarget(
	hold: Hold,
	moving: boolean,
	sprinting: boolean,
	aimProgress: number,
	busy: boolean
): number
	if hold.lowCarry and moving and not sprinting and not busy and aimProgress < 0.05 then
		return 1
	end
	return 0
end

-- The low-carry pose at `blend` (clamped to the bounds above).
function WeaponHold.carryPose(blend: number): Pose
	local b = math.clamp(blend, WeaponHold.CARRY_MIN, WeaponHold.CARRY_MAX)
	return pose(
		LOW_CARRY.x * b,
		LOW_CARRY.y * b,
		LOW_CARRY.z * b,
		LOW_CARRY.pitch * b,
		LOW_CARRY.yaw * b,
		LOW_CARRY.roll * b
	)
end

return WeaponHold
