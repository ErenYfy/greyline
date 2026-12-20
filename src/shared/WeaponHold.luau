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
	-- Low ready while moving (BRM5 breakdown section 7): the pose at full
	-- blend, relative to the hip. nil when the gun opts out.
	lowReady: Pose?,
	-- Heavy gun (Eastern War study section 13): the low ready dips deeper.
	lowCarry: boolean,
}

type Tuned = {
	hip: Pose,
	eye: number,
	twoHand: Offset?,
	scopeShift: Offset?,
	lowCarry: boolean?,
	lowReady: boolean?, -- false: never carried at low ready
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
	lowReady: boolean?, -- false: never carried at low ready
}

local function pose(x: number, y: number, z: number, pitch: number, yaw: number, roll: number): Pose
	return { x = x, y = y, z = z, pitch = pitch, yaw = yaw, roll = roll }
end

-- Long guns sit low right, almost level and pointing nearly straight ahead
-- (pitch 1, yaw 12, roll 2), like the Black Hawk Rescue Mission 5 hip hold:
-- strong turn-in so the muzzle points at the screen centre.
local SCOPE_SHIFT: Offset = { x = 0.07, y = -0.11, z = -0.14 }

-- Tuned in Studio. Keep these exactly as tuned; derive new guns instead.
-- 2026-12-20 BRM5 fit: long guns moved 0.15 in, 0.08 up and 0.19 closer so the
-- optic and muzzle land where the reference hip frame has them (the barrel is
-- zeroed on the crosshair in Viewmodel, so yaw/pitch here only set the roll).
local TUNED: { [string]: Tuned } = {
	p9_warden = {
		hip = pose(0.31, -0.45, -0.95, 4, 6, 3),
		eye = 1.05,
		twoHand = { x = -0.2, y = -0.05, z = 0.05 },
	},
	k45_bramble = { hip = pose(0.28, -0.55, -0.66, 1, 5, 2), eye = 0.42 },
	ar556_sentry = { hip = pose(0.29, -0.56, -0.66, 1, 5, 2), eye = 0.4 },
	-- The shotgun's high comb fills the view from closer in.
	m12_harrow = { hip = pose(0.29, -0.56, -0.71, 1, 5, 2), eye = 0.85 },
	sr308_longrun = { hip = pose(0.3, -0.57, -0.71, 1, 5, 2), eye = 0.4 },
	-- The long bolt gun rides lower and further out so its scope doesn't sit
	-- in front of the eye at the hip. Not carried low: it's a precision rifle
	-- the player walks with scoped up.
	b338_ridge = {
		hip = pose(0.28, -0.6, -0.76, 1, 4, 2),
		eye = 0.4,
		scopeShift = { x = 0.04, y = -0.05, z = -0.14 },
		lowCarry = false,
		lowReady = false,
	},
}
WeaponHold.TUNED_IDS =
	{ "p9_warden", "k45_bramble", "ar556_sentry", "m12_harrow", "sr308_longrun", "b338_ridge" }

-- Batch 2: each from its closest tuned gun.
local DERIVED: { [string]: Derived } = {
	-- Handguns: two hands on the grip, low centre, like the P9.
	p9c_ember = { from = "p9_warden" },
	k45p_thorn = { from = "p9_warden", dy = -0.03, dz = -0.3 }, -- big full-size 1911 art: further out, a touch lower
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
	-- Battle rifle and marksman rifle, like the TF-308.
	dw308_talon = { from = "sr308_longrun" },
	vd54_steppe = { from = "sr308_longrun", dy = -0.01 },
	-- Bolt actions, like the B-338.
	vm91_ploughman = { from = "b338_ridge" },
	hn308_vantage = { from = "b338_ridge" },
	-- Shotguns, like the M12.
	-- Magazine-fed AK-pattern shotgun: low irons on the receiver, no high comb.
	vs12_brute = { from = "m12_harrow", eye = 0.45 },
	b20_coach = { from = "m12_harrow", dy = 0.01 }, -- slim double: rides a little higher
	-- Machine guns: TF-308 hold, heavier, so further out, lower and more right.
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
	-- Battle and marksman rifles, like the TF-308.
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
	local optOut = if d ~= nil and d.lowReady ~= nil
		then not d.lowReady
		elseif from == itemId and t.lowReady ~= nil then not t.lowReady
		else false
	local lowReady: Pose? = nil
	if not optOut then
		lowReady = WeaponHold.lowReadyPose(t.twoHand ~= nil, lowCarry)
	end
	local hold: Hold = {
		itemId = itemId,
		from = from,
		hip = hip,
		eye = (if d then d.eye else nil) or t.eye,
		twoHand = t.twoHand,
		scopeShift = t.scopeShift or SCOPE_SHIFT,
		lowReady = lowReady,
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
-- Low ready while moving (BRM5 breakdown section 7, frame e1_114): walking
-- with no shooting, aiming, reloading or busy hands for LOW_READY_DELAY, the
-- gun dips to the bottom centre, muzzle down and rolled in a little (rifle
-- optic at about 40% x, 86% y of the screen, from about 57% x, 66% y at the
-- hip). Any of those brings it straight back up; sprint keeps its own pose.

-- Long guns (rifles, SMGs, shotguns), relative to the hip pose (applied in
-- handle space after it): left towards the centre, down, a touch closer,
-- muzzle dipped and turned further in.
local LOW_READY: Pose = pose(-0.4, -0.15, 0.1, -10, 10, 8)
WeaponHold.LOW_READY = LOW_READY
-- Heavy guns (lowCarry) add this: lower still, muzzle further down.
local HEAVY_EXTRA: Pose = pose(0, -0.05, 0, -4, 0, 2)
WeaponHold.HEAVY_EXTRA = HEAVY_EXTRA
-- Handguns: a smaller dip, already near the centre so it mostly drops.
local LOW_READY_PISTOL: Pose = pose(-0.05, -0.1, 0.05, -8, 4, 4)
WeaponHold.LOW_READY_PISTOL = LOW_READY_PISTOL

-- Seconds with no shot, aim, reload or busy action before the gun dips.
WeaponHold.LOW_READY_DELAY = 0.5
-- Aim progress at or above this counts as aiming.
WeaponHold.AIM_THRESHOLD = 0.05

-- Spring frequencies (Hz): settling into low ready is slow and heavier guns
-- are slower; coming out (aiming, firing) is a snap.
WeaponHold.CARRY_IN_FREQ = 2.4
WeaponHold.CARRY_OUT_FREQ = 9

-- Spring overshoot is allowed but kept within these bounds.
WeaponHold.CARRY_MIN = -0.15
WeaponHold.CARRY_MAX = 1.15

-- The full low ready pose for a handgun (twoHand) or a long gun, heavy or not.
function WeaponHold.lowReadyPose(handgun: boolean, heavy: boolean): Pose
	if handgun then
		local p = LOW_READY_PISTOL
		return pose(p.x, p.y, p.z, p.pitch, p.yaw, p.roll)
	end
	local e = if heavy then HEAVY_EXTRA else pose(0, 0, 0, 0, 0, 0)
	return pose(
		LOW_READY.x + e.x,
		LOW_READY.y + e.y,
		LOW_READY.z + e.z,
		LOW_READY.pitch + e.pitch,
		LOW_READY.yaw + e.yaw,
		LOW_READY.roll + e.roll
	)
end

-- When the gun was last in use: `now` while aiming, firing (trigger held),
-- reloading or otherwise busy, else unchanged. The client keeps this per frame.
function WeaponHold.markActive(lastActive: number, now: number, aimProgress: number, busy: boolean): number
	if busy or aimProgress >= WeaponHold.AIM_THRESHOLD then
		return now
	end
	return lastActive
end

-- 1 while walking at the hip with the gun idle for LOW_READY_DELAY, else 0.
-- `idleFor` is seconds since the last shot or markActive.
function WeaponHold.carryTarget(
	hold: Hold,
	moving: boolean,
	sprinting: boolean,
	aimProgress: number,
	busy: boolean,
	idleFor: number
): number
	if
		hold.lowReady ~= nil
		and moving
		and not sprinting
		and not busy
		and aimProgress < WeaponHold.AIM_THRESHOLD
		and idleFor >= WeaponHold.LOW_READY_DELAY
	then
		return 1
	end
	return 0
end

-- Spring frequency for the carry blend: slow in, fast out.
function WeaponHold.carryFreq(current: number, target: number, inertia: number): number
	if target < current then
		return WeaponHold.CARRY_OUT_FREQ
	end
	return WeaponHold.CARRY_IN_FREQ / inertia
end

-- The hold's low ready pose at `blend` (clamped to the bounds above).
function WeaponHold.carryPose(hold: Hold, blend: number): Pose
	local full = hold.lowReady
	if full == nil then
		return pose(0, 0, 0, 0, 0, 0)
	end
	local b = math.clamp(blend, WeaponHold.CARRY_MIN, WeaponHold.CARRY_MAX)
	return pose(full.x * b, full.y * b, full.z * b, full.pitch * b, full.yaw * b, full.roll * b)
end

-- Sprint (BRM5 live capture 2026-12-20, frames 02/05): long guns drop to the
-- bottom centre and swing ~45 deg left so the muzzle points down-left and the
-- sight faces the camera; the support hand lets go (SUPPORT_DROP). Handguns
-- tuck low with the muzzle down and keep both hands on. Relative to the hip,
-- applied on top of it like the low ready.
WeaponHold.SPRINT = pose(-0.16, -0.26, 0.1, -6, 45, 10)
WeaponHold.SPRINT_HEAVY_EXTRA = pose(0, -0.05, 0.03, -3, 0, 0)
WeaponHold.SPRINT_PISTOL = pose(-0.02, -0.14, 0.06, -28, 10, 6)
-- Camera-space point the support hand drops to while sprinting with a long
-- gun (below the bottom-left edge of the screen).
WeaponHold.SUPPORT_DROP = { x = -0.75, y = -1.9, z = -0.45 } :: Offset

-- The hold's sprint pose at `blend` (0..1, may overshoot a little through
-- the spring).
function WeaponHold.sprintPose(hold: Hold, blend: number): Pose
	local full = if hold.twoHand ~= nil then WeaponHold.SPRINT_PISTOL else WeaponHold.SPRINT
	local e = if hold.twoHand == nil and hold.lowCarry
		then WeaponHold.SPRINT_HEAVY_EXTRA
		else pose(0, 0, 0, 0, 0, 0)
	local b = math.clamp(blend, -0.2, 1.2)
	return pose(
		(full.x + e.x) * b,
		(full.y + e.y) * b,
		(full.z + e.z) * b,
		(full.pitch + e.pitch) * b,
		(full.yaw + e.yaw) * b,
		(full.roll + e.roll) * b
	)
end

-- How far (0..1) the support hand has let go of the gun while sprinting.
-- Handguns keep both hands on.
function WeaponHold.supportRelease(hold: Hold, sprintBlend: number): number
	if hold.twoHand ~= nil then
		return 0
	end
	-- Lets go once the swing is well under way, grabs back early.
	return math.clamp((sprintBlend - 0.35) / 0.4, 0, 1)
end

return WeaponHold
