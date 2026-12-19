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
}

-- Per-gun overrides of a part's motion.
local MOTION_BY_GUN: { [string]: { [Role]: Motion } } = {
	-- K-45: the release is a paddle behind the mag well, pushed forward
	-- and down (turns about the axis across the gun).
	k45_bramble = {
		MagRelease = { kind = "turn", axis = "X", amount = deg(14) },
		Selector = { kind = "turn", axis = "X", amount = deg(80) },
	},
	-- SR-308 and AR share the lower; nothing to change.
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
}

-- Selector turn (radians) for a fire mode; 0 for modes without a lever
-- position (bolt, pump) or unknown ones.
function GunParts.selectorTurn(itemId: string?, mode: string?): number
	local m = GunParts.motion(itemId, "Selector")
	if m == nil or mode == nil then
		return 0
	end
	return (SELECTOR_STEPS[mode] or 0) * m.amount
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
