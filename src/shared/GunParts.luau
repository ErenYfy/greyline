--!strict
-- Named moving parts of the gun art (detail rework, docs/art/batch2-art-requests.md
-- 1.4): which mesh names are which part, how each one moves, and how far.
-- Pure module: no Roblox types, so it is tested under Lune.
--
-- The reworked guns export their moving pieces as separate mesh objects with
-- origins at their pivots (the Studio import keeps them as the MeshPart's
-- PivotOffset). Names are matched exactly; anything else falls back to the
-- older name heuristics in WeaponAnims. Pieces welded under a named part
-- (children of that MeshPart) belong to it and move with it.
--
-- Motions are in handle space (GunModel): +X the gun's right, +Y up, +Z back
-- towards the shooter (the muzzle is -Z). The art's axes map as
-- Blender +X (muzzle) -> -Z, +Y (left) -> -X, +Z (up) -> +Y.
-- "Back along the bore" is +Z; "about the axis across the gun" is X.

local GunParts = {}

export type Role =
	"Magazine"
	| "ChargingHandle"
	| "Bolt"
	| "BoltCatch"
	| "MagRelease"
	| "Selector"
	| "Trigger"
	| "Slide"
	| "SlideStop"
	| "BoltHandle"
	| "Pump"
	| "LoadingPort"
	| "ActionRelease"

-- Viewmodel's action kinds (GunModel.moving).
export type MoveKind = "Slide" | "Bolt" | "Pump"

export type Axis = "X" | "Y" | "Z"
-- slide: `amount` studs along the axis; turn: `amount` radians about the
-- axis through the part's pivot. Both at full travel (1).
export type Motion = { kind: "slide" | "turn", axis: Axis, amount: number }

-- Travel kinds (studs, full stroke): handle = charging handle, carrier = the
-- bolt carrier behind the port, slide = pistol slide, bolt = bolt-action
-- bolt, pump = shotgun fore-end.
export type TravelKind = "handle" | "carrier" | "slide" | "bolt" | "pump"

local ROLES: { Role } = {
	"Magazine",
	"ChargingHandle",
	"Bolt",
	"BoltCatch",
	"MagRelease",
	"Selector",
	"Trigger",
	"Slide",
	"SlideStop",
	"BoltHandle",
	"Pump",
	"LoadingPort",
	"ActionRelease",
}
GunParts.ROLES = ROLES

local roleSet: { [string]: Role } = {}
for _, r in ROLES do
	roleSet[r] = r
end

-- The rig.json points of the rework that become Handle attachments.
GunParts.POINTS = { "MagWell", "Port" }

-- The role a mesh name stands for (exact, case-sensitive), or nil.
function GunParts.roleOf(name: string): Role?
	return roleSet[name]
end

-- Which viewmodel action moves a part of this name: Slide, Bolt, Pump, and
-- BoltHandle (the bolt-action bolt that lifts and slides) as Bolt.
function GunParts.moveKind(name: string): MoveKind?
	if name == "Slide" or name == "Bolt" or name == "Pump" then
		return name
	elseif name == "BoltHandle" then
		return "Bolt"
	end
	return nil
end

local DEFAULT_TRAVEL: { [TravelKind]: number } = {
	handle = 0.2,
	carrier = 0.2,
	slide = 0.12,
	bolt = 0.32,
	pump = 0.3,
}
GunParts.DEFAULT_TRAVEL = DEFAULT_TRAVEL

-- Per gun, studs at real size (3.57 studs per metre). The carrier rides with
-- the charging handle, so the two match where both exist.
local TRAVEL: { [string]: { [TravelKind]: number } } = {
	ar556_sentry = { handle = 0.2, carrier = 0.2 }, -- ~56 mm
	sr308_longrun = { handle = 0.23, carrier = 0.23 }, -- longer .308 stroke
	k45_bramble = { handle = 0.18, carrier = 0.18 }, -- HK-style tube handle
	p9_warden = { slide = 0.12 }, -- ~34 mm
	b338_ridge = { bolt = 0.34 }, -- long magnum bolt throw
	m12_harrow = { pump = 0.3 },
	-- Batch 2. AK-style long-stroke carrier, its handle on the right (one
	-- mesh): ~78 mm back, the handle rides with it.
	vk74_stray = { handle = 0.28, carrier = 0.28 },
	vk47_bastion = { handle = 0.28, carrier = 0.28 },
	t9_hornet = { handle = 0.16 }, -- side handle on the cocking tube, ~45 mm
	p9c_ember = { slide = 0.11 }, -- compact slide, ~31 mm
	pdw57_gale = { handle = 0.16 }, -- short tabs on both sides of the receiver
	vs9_hush = { handle = 0.26, carrier = 0.26 }, -- carrier with its handle, as the VK
	vd54_steppe = { handle = 0.32, carrier = 0.32 }, -- full-length 7.62x54R stroke
}

function GunParts.travel(itemId: string?, kind: TravelKind): number
	local own = if itemId then TRAVEL[itemId] else nil
	local v = if own then own[kind] else nil
	return v or DEFAULT_TRAVEL[kind]
end

local function deg(d: number): number
	return math.rad(d)
end

-- How each part moves at full travel (handle space, see the top).
local MOTIONS: { [Role]: Motion } = {
	-- Straight back along the bore.
	ChargingHandle = { kind = "slide", axis = "Z", amount = 1 }, -- x travel(handle)
	Bolt = { kind = "slide", axis = "Z", amount = 1 }, -- x travel(carrier)
	Slide = { kind = "slide", axis = "Z", amount = 1 }, -- x travel(slide)
	Pump = { kind = "slide", axis = "Z", amount = 1 }, -- x travel(pump)
	-- Rocks about the bore line (art: "around X"); positive = top out to the
	-- left (bolt held), negative = top pressed in (released).
	BoltCatch = { kind = "turn", axis = "Z", amount = deg(7) },
	-- Button pressed in from the right towards the gun's left (art +Y).
	MagRelease = { kind = "slide", axis = "X", amount = -0.016 },
	-- Lever turns about the axis across the gun; amount per mode step.
	Selector = { kind = "turn", axis = "X", amount = deg(90) },
	-- Bottom of the blade swings back (towards +Z) about its top pin.
	Trigger = { kind = "turn", axis = "X", amount = deg(-9) },
	-- Front of the lever lifts into the slide notch.
	SlideStop = { kind = "turn", axis = "X", amount = deg(6) },
	-- Bolt-action handle: lifted about the bore (WeaponAnims' boltFrame), the
	-- travel back is travel(bolt).
	BoltHandle = { kind = "turn", axis = "Z", amount = deg(60) },
	-- Shell gate pushed up into the receiver as the shell goes in.
	LoadingPort = { kind = "slide", axis = "Y", amount = 0.025 },
	-- Pump gun's action release lever behind the trigger guard: pressed up
	-- (its rear end rocks up about the axis across the gun) to unlock the pump.
	ActionRelease = { kind = "turn", axis = "X", amount = deg(10) },
}

-- Per-gun overrides of a part's motion.
local MOTION_BY_GUN: { [string]: { [Role]: Motion } } = {
	-- DU-45: the release is a paddle behind the mag well, pushed forward
	-- and down (turns about the axis across the gun).
	k45_bramble = {
		MagRelease = { kind = "turn", axis = "X", amount = deg(14) },
		-- The lever rests to the rear (SAFE) and swings up and over.
		Selector = { kind = "turn", axis = "X", amount = deg(-80) },
	},
	-- TF-308 and AR share the lower; nothing to change.
	-- P9 frame safety: a short flick down, not a rifle lever's quarter turn.
	p9_warden = {
		Selector = { kind = "turn", axis = "X", amount = deg(35) },
	},
	-- B-338 safety lever beside the bolt shroud: forward to fire.
	b338_ridge = {
		Selector = { kind = "turn", axis = "X", amount = deg(45) },
	},
	-- M12 cross-bolt safety: a button pushed through from the right to fire.
	m12_harrow = {
		Selector = { kind = "slide", axis = "X", amount = -0.012 },
	},
	-- BX-P57: a dial under the trigger, turning about the upright axis.
	pdw57_gale = {
		Selector = { kind = "turn", axis = "Y", amount = deg(45) },
	},
	-- Long safety levers on the right that point forward: their front drops.
	vs9_hush = {
		Selector = { kind = "turn", axis = "X", amount = deg(-12) },
	},
	vd54_steppe = {
		Selector = { kind = "turn", axis = "X", amount = deg(-20) },
	},
}

function GunParts.motion(itemId: string?, role: Role): Motion?
	local own = if itemId then MOTION_BY_GUN[itemId] else nil
	local m = if own then own[role] else nil
	return m or MOTIONS[role]
end

-- Selector position per fire mode (steps of the Selector motion from the
-- art's rest pose, which is SAFE): semi one step, auto / burst two.
local SELECTOR_STEPS: { [string]: number } = {
	safe = 0,
	semi = 1,
	burst = 2,
	auto = 2,
	-- Manual actions have one fire position (safety off).
	bolt = 1,
	pump = 1,
}

-- Selector move for a fire mode (radians for a turn, studs for a slide); 0
-- for unknown modes or guns without a selector motion.
function GunParts.selectorTurn(itemId: string?, mode: string?): number
	local m = GunParts.motion(itemId, "Selector")
	if m == nil or mode == nil then
		return 0
	end
	return (SELECTOR_STEPS[mode] or 0) * m.amount
end

-- ---------------------------------------------------------------------------
-- The imported art, per gun (assets/Weapons/<id>.rbxm mesh names)

-- What drives a gun's Bolt mesh: the charging handle and the shots (AR,
-- SR, DU-45, VK), the pump through its action bars (M12), or the bolt-action
-- handle it is part of (B-338).
export type CarrierDriver = "handle" | "pump" | "bolt"

export type ArtRig = {
	-- Every mesh the import names (the Studio model's MeshPart names).
	meshes: { string },
	-- Of those, the moving ones (exact GunParts role names).
	moving: { Role },
	-- The Bolt mesh's driver; nil when the gun has no Bolt mesh.
	carrier: CarrierDriver?,
	-- false when the import put every mesh's pivot at the model origin
	-- (batch 2): turning parts then pivot on their own geometry instead.
	artPivots: boolean,
}

local ART: { [string]: ArtRig } = {
	ar556_sentry = {
		meshes = {
			"Barrel",
			"Bolt",
			"BoltCatch",
			"ChargingHandle",
			"Grip_Poly",
			"Handguard",
			"MagRelease",
			"Magazine",
			"Muzzle",
			"Pad_Rubber",
			"Receiver",
			"Selector",
			"SightFront",
			"SightRear",
			"Stock_Poly",
			"Trigger",
		},
		moving = { "Magazine", "ChargingHandle", "Bolt", "BoltCatch", "MagRelease", "Selector", "Trigger" },
		carrier = "handle",
		artPivots = true,
	},
	sr308_longrun = {
		meshes = {
			"Bolt",
			"BoltCatch",
			"ChargingHandle",
			"Grip_Poly",
			"Handguard",
			"MagRelease",
			"Magazine",
			"Muzzle",
			"Receiver",
			"Selector",
			"SightFront",
			"SightRear",
			"Stock_Poly",
			"Trigger",
		},
		moving = { "Magazine", "ChargingHandle", "Bolt", "BoltCatch", "MagRelease", "Selector", "Trigger" },
		carrier = "handle",
		artPivots = true,
	},
	k45_bramble = {
		meshes = {
			"Barrel",
			"Bolt",
			"Buttpad_Rubber",
			"ChargingHandle",
			"Handguard",
			"Lower_Poly",
			"MagRelease",
			"Magazine",
			"Muzzle",
			"Receiver",
			"ReceiverJoint",
			"Selector",
			"SightFront",
			"SightRear",
			"Stock_Poly",
			"Trigger",
		},
		moving = { "Magazine", "ChargingHandle", "Bolt", "MagRelease", "Selector", "Trigger" },
		carrier = "handle",
		artPivots = true,
	},
	p9_warden = {
		meshes = {
			"Barrel",
			"Grip_Rubber",
			"Guard_Poly",
			"Hardware",
			"MagRelease",
			"Magazine",
			"Muzzle",
			"Receiver",
			"Selector",
			"SightFront",
			"SightRear",
			"Slide",
			"SlideStop",
			"Trigger",
		},
		moving = { "Magazine", "Slide", "SlideStop", "MagRelease", "Selector", "Trigger" },
		artPivots = true,
	},
	b338_ridge = {
		meshes = {
			"Barrel",
			"Bolt",
			"BoltHandle",
			"Grip_Poly",
			"MagRelease",
			"Magazine",
			"Muzzle",
			"Receiver",
			"Selector",
			"SightFront",
			"SightRear",
			"Stock_Poly",
			"Trigger",
		},
		moving = { "Magazine", "Bolt", "BoltHandle", "MagRelease", "Selector", "Trigger" },
		carrier = "bolt",
		artPivots = true,
	},
	m12_harrow = {
		meshes = {
			"ActionRelease",
			"Barrel",
			"Bolt",
			"Buttpad_Rubber",
			"Grip_Rubber",
			"LoadingPort",
			"Magazine", -- the tube under the barrel: never leaves the gun
			"Muzzle",
			"Pump",
			"Receiver",
			"Selector",
			"SightFront",
			"SightRear",
			"StockHardware",
			"StockPlate",
			"Stock_Poly",
			"Trigger",
			"TriggerHousing",
		},
		moving = { "Pump", "Bolt", "LoadingPort", "ActionRelease", "Selector", "Trigger" },
		carrier = "pump",
		artPivots = true,
	},
	-- Batch 2.
	vk74_stray = {
		meshes = {
			"Barrel",
			"Bolt",
			"Brake",
			"DustCover", -- fixed on the receiver; the carrier runs under it
			"GasTube_Poly",
			"Grip_Poly",
			"Handguard_Poly",
			"Magazine",
			"Muzzle",
			"Receiver",
			"SightFront",
			"SightRear",
			"Stock_Poly",
			"Trigger",
		},
		moving = { "Magazine", "Bolt", "Trigger" },
		carrier = "handle",
		artPivots = false,
	},
	vk47_bastion = {
		meshes = {
			"Barrel",
			"Bolt",
			"DustCover",
			"GasTube_Poly",
			"Grip_Poly",
			"Handguard_Wood",
			"Magazine",
			"Muzzle",
			"Receiver",
			"SightFront",
			"SightRear",
			"Stock_Wood",
			"Trigger",
		},
		moving = { "Magazine", "Bolt", "Trigger" },
		carrier = "handle",
		artPivots = false,
	},
	t9_hornet = {
		meshes = {
			"Barrel",
			"ChargingHandle",
			"Handguard_Poly",
			"Lower_Poly",
			"Magazine",
			"Muzzle",
			"Receiver",
			"SightFront",
			"SightRear",
			"Stock_Poly",
			"Trigger",
		},
		moving = { "Magazine", "ChargingHandle", "Trigger" },
		artPivots = false,
	},
	p9c_ember = {
		meshes = {
			"Barrel",
			"Grip_Poly",
			"Guard_Poly",
			"Hardware",
			"Magazine",
			"Muzzle",
			"Receiver",
			"SightFront",
			"SightRear",
			"Slide",
			"Trigger",
		},
		moving = { "Magazine", "Slide", "Trigger" },
		artPivots = false,
	},
	pdw57_gale = { -- top-loading magazine
		meshes = {
			"Barrel",
			"ChargingHandle",
			"Lens",
			"Magazine",
			"Muzzle",
			"Optic_Ring",
			"Receiver",
			"Selector",
			"Shell_Poly",
			"Trigger",
		},
		moving = { "Magazine", "ChargingHandle", "Selector", "Trigger" },
		artPivots = true,
	},
	vs9_hush = { -- the grip is part of the stock
		meshes = {
			"Barrel",
			"Bolt",
			"Handguard_Poly",
			"Magazine",
			"Muzzle",
			"Receiver",
			"Selector",
			"SightFront",
			"SightRear",
			"Stock_Wood",
			"Trigger",
		},
		moving = { "Magazine", "Bolt", "Selector", "Trigger" },
		carrier = "handle",
		artPivots = true,
	},
	vd54_steppe = { -- the grip is part of the stock
		meshes = {
			"Barrel",
			"Bolt",
			"FlashHider",
			"Handguard_Wood",
			"Magazine",
			"Muzzle",
			"Receiver",
			"Selector",
			"SightFront",
			"SightRear",
			"Stock_Wood",
			"Trigger",
		},
		moving = { "Magazine", "Bolt", "Selector", "Trigger" },
		carrier = "handle",
		artPivots = true,
	},
}

-- Roles whose mesh stays on the gun on every reload (the M12's tube).
local FIXED_ON_GUN: { [string]: { [Role]: boolean } } = {
	m12_harrow = { Magazine = true },
}

-- Guns whose safety lever sits on the bolt shroud and travels with the bolt.
local SELECTOR_ON_BOLT: { [string]: boolean } = { b338_ridge = true }
-- Guns fed from above: the magazine lifts off the top.
local TOP_MAG: { [string]: boolean } = { pdw57_gale = true }

function GunParts.selectorOnBolt(itemId: string?): boolean
	return itemId ~= nil and SELECTOR_ON_BOLT[itemId] == true
end

function GunParts.topMag(itemId: string?): boolean
	return itemId ~= nil and TOP_MAG[itemId] == true
end

-- The imported art's parts for a gun, or nil (no art / stand-in model).
function GunParts.art(itemId: string): ArtRig?
	return ART[itemId]
end

-- Every gun with art data, sorted.
function GunParts.artIds(): { string }
	local out: { string } = {}
	for id in ART do
		table.insert(out, id)
	end
	table.sort(out)
	return out
end

-- What drives the gun's Bolt mesh (default the charging handle).
function GunParts.carrierDriver(itemId: string?): CarrierDriver
	local a = if itemId then ART[itemId] else nil
	return if a and a.carrier then a.carrier else "handle"
end

-- Whether a mesh's imported pivot (MeshPart PivotOffset) is its own hinge.
-- Guns without art data: trust a pivot when there is one.
function GunParts.artPivots(itemId: string?): boolean
	local a = if itemId then ART[itemId] else nil
	return if a then a.artPivots else true
end

-- A role mesh that stays on the gun (the M12's Magazine is its tube).
function GunParts.fixedOnGun(itemId: string?, role: Role): boolean
	local own = if itemId then FIXED_ON_GUN[itemId] else nil
	return own ~= nil and own[role] == true
end

-- ---------------------------------------------------------------------------
-- Small timed moves (0..1 of the part's motion at `t` seconds after it began)

local function smooth(x: number): number
	local c = math.clamp(x, 0, 1)
	return c * c * (3 - 2 * c)
end

GunParts.TRIGGER_SECONDS = 0.12
GunParts.PRESS_SECONDS = 0.32
GunParts.SELECTOR_SECONDS = 0.12
GunParts.SLAM_SECONDS = 0.05

-- Trigger pull on a shot or dry fire: back fast, a beat, forward (reset).
function GunParts.triggerPull(t: number): number
	local s = GunParts.TRIGGER_SECONDS
	if t <= 0 or t >= s then
		return 0
	end
	if t < 0.03 then
		return smooth(t / 0.03)
	elseif t < 0.05 then
		return 1
	end
	return 1 - smooth((t - 0.05) / (s - 0.05))
end

-- A button / paddle press: in, held while the mag drops free, out.
function GunParts.press(t: number): number
	local s = GunParts.PRESS_SECONDS
	if t <= 0 or t >= s then
		return 0
	end
	if t < 0.05 then
		return smooth(t / 0.05)
	elseif t < 0.22 then
		return 1
	end
	return 1 - smooth((t - 0.22) / (s - 0.22))
end

-- Selector between two positions: 0 (old) .. 1 (new).
function GunParts.selectorBlend(t: number): number
	return smooth(t / GunParts.SELECTOR_SECONDS)
end

-- A held-back bolt let go: 1 (back) .. 0 (home), slamming forward.
function GunParts.slam(t: number): number
	if t <= 0 then
		return 1
	end
	local x = math.clamp(t / GunParts.SLAM_SECONDS, 0, 1)
	return 1 - x * x
end

return GunParts
