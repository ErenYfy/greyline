--!strict
-- Timelines and curves for the procedural weapon animations (first-person
-- viewmodel and the third-person body pose). Pure module: no Roblox types,
-- so the timing is tested under Lune.
--
-- Durations never come from here: a reload lasts exactly what the server says
-- (Weapons reloadTime, + chamberTime when the chamber is empty; the server
-- sends the total in WeaponState.reloadSeconds). This module only splits that
-- time into phases, following the Eastern War study (design/references,
-- section 13): over ~3 s a rifle reload tips the gun up and right so the
-- magwell faces the camera, swaps the mag, works the action when empty and
-- comes back down.
--
-- What happens inside the phases depends on the weapon's reload profile
-- (Weapons reloadStyle / rackStyle / magReleaseStyle):
--   tactical (round chambered, mag retained):
--     raise, grab (hand on the mag, release pressed), pull (old mag out in
--     the hand), fetch (down to the rig, back with the new mag: both in hand),
--     insert, tug (tap and tug), stow (old mag into the rig), lower
--   empty (the old mag is dropped):
--     raise, [lock], release (thumb / paddle: the mag falls), fetch, insert,
--     tug, rack, lower
--   rack (no spare mag, or a pump): raise, rack, lower
--   belt (LMG): raise, lidOpen, release, fetch, insert, belt, lidClose,
--     [rack], lower
-- "lock" is the first half of the action work on guns that lock it open
-- before the swap (HK-style hook, bolt-actions); "rack" is the rest.
-- `plan.events` are the moments the client turns into sounds, kicks and
-- camera shake (mag seat, bolt release...).
--
-- Motion quality: hand moves arrive with a small overshoot (`reach`), big
-- gun moves start with a small counter-move (`anticipate`), and the client
-- runs the gun pose and the impact kicks through damped springs (`spring`)
-- whose stiffness comes from the weapon's weight (`inertia`).

local WeaponAnim = {}

export type Style = "pistol" | "smg" | "rifle" | "battle" | "bolt" | "shotgun" | "lmg"
-- How rounds go in: box mag swap, shell by shell into a tube, belt box.
export type ReloadStyle = "mag" | "tube" | "belt"
-- How the action is worked:
--   boltCatch     AR family: palm slap on the bolt catch (left side)
--   rearHandle    T-handle at the rear, pulled straight back
--   sideHandle    AK-like: handle on the right, reached under the gun
--   hook          SMG tube handle up front: pulled and hooked open before
--                 the swap, slapped down after it
--   slideRelease  pistol: thumb on the slide stop (overhand rack if the
--                 slide isn't locked back)
--   boltAction    bolt up and back, forward and down
--   pump          pump action
export type RackStyle =
	"boltCatch"
	| "rearHandle"
	| "sideHandle"
	| "hook"
	| "slideRelease"
	| "boltAction"
	| "pump"
-- How the old mag is let go: firing-hand thumb button, support-hand paddle,
-- none (tube).
export type ReleaseStyle = "button" | "paddle" | "none"
export type Profile = { reload: ReloadStyle, rack: RackStyle, release: ReleaseStyle }

-- tactical: mag swap, round still chambered; empty: mag swap + rack;
-- rack: no mag to swap, only work the action (or the pump).
export type ReloadKind = "tactical" | "empty" | "rack"
export type PhaseName =
	"raise"
	| "grab"
	| "pull"
	| "release"
	| "lock"
	| "fetch"
	| "insert"
	| "tug"
	| "stow"
	| "lidOpen"
	| "belt"
	| "lidClose"
	| "rack"
	| "lower"
-- Where the support hand is (the client turns these into handle-space points):
--   rest  on the handguard / grip    mag    holding the seated mag
--   below holding a mag under the well    pouch  down at the chest rig
--   rack  on the charging handle / bolt / slide    catch  on the bolt catch
--   top   over the top (overhand slide rack, LMG lid)
export type Anchor = "rest" | "mag" | "below" | "pouch" | "rack" | "catch" | "top"
export type Phase = { name: PhaseName, from: number, to: number, handFrom: Anchor, handTo: Anchor }
export type EventName =
	"magRelease"
	| "magDrop"
	| "magOut"
	| "magGrab"
	| "magSeat"
	| "tap"
	| "tug"
	| "stow"
	| "handleBack"
	| "handleRelease"
	| "hook"
	| "boltRelease"
	| "slideRelease"
	| "boltBack"
	| "boltForward"
	| "lidOpen"
	| "lidSlap"
	| "beltIn"
	| "pump"
export type Event = { name: EventName, at: number }
export type Plan = {
	kind: ReloadKind,
	total: number,
	profile: Profile,
	-- The action motion used in the rack phase (a rack-only AR pulls the
	-- handle: there is no locked bolt to slap home).
	motion: RackStyle,
	lockedBack: boolean, -- pistol slide already locked open
	phases: { Phase },
	events: { Event }, -- sorted by time
}

export type MagSpot = "gun" | "hand" | "dropped" | "gone"

-- One sampled moment of a reload.
export type ReloadFrame = {
	phase: PhaseName?, -- nil once the plan is over
	u: number, -- 0..1 through the phase
	raise: number, -- blend into the style's reload hold pose (dips below 0 on anticipation)
	tiltPitch: number, -- -1..1 extra pitch on top of the hold (gun tips to meet the hand)
	tiltRoll: number, -- -1..1 extra roll (shaking the mag free, showing a side)
	hand: { [Anchor]: number }, -- support hand: weights of the anchors (sum to 1)
	handPull: number, -- 0..1: the hand follows the rack travel back
	handLift: number, -- -1..1: hand nudged up (tap) / down (tug, hook)
	slap: number, -- -1 wind-up .. 1 strike (bolt catch, hook slap)
	oldMag: MagSpot, -- the mag that was in the gun
	oldSlide: number, -- 0..1 how far it has slid out of the well (still in the gun)
	oldAside: number, -- 0..1 old mag shifted aside in the hand (both mags held)
	newMag: "none" | "hand" | "well",
	rack: number, -- 0..1 travel of the handle / slide / bolt / pump
	boltLift: number, -- 0..1 bolt handle up (bolt-actions)
	rightOnBolt: number, -- 0..1 firing hand on the bolt knob
	thumb: number, -- 0..1 firing-hand thumb press (mag button, slide stop)
	lid: number, -- 0..1 LMG feed cover open
}

-- Pose numbers per style: camera-space offset (studs) and angles (degrees)
-- of the reload hold; jolt in degrees; draw / holster seconds.
export type StyleSpec = {
	x: number,
	y: number,
	z: number,
	pitch: number,
	yaw: number,
	roll: number,
	jolt: number,
	draw: number,
	holster: number,
	rack: "handle" | "slide" | "bolt" | "pump",
}

local STYLES: { [Style]: StyleSpec } = {
	-- Turned ~30 deg left, raised: the mag well faces the camera.
	pistol = {
		x = -0.02,
		y = 0.05,
		z = 0.1,
		pitch = 22,
		yaw = 30,
		roll = 12,
		jolt = 1.5,
		draw = 0.3,
		holster = 0.22,
		rack = "slide",
	},
	smg = {
		x = 0.13,
		y = 0.02,
		z = -0.08,
		pitch = 45,
		yaw = -8,
		roll = -28,
		jolt = 1.5,
		draw = 0.38,
		holster = 0.28,
		rack = "handle",
	},
	-- BRM5 capture (frames 03): rolled ~30-40 deg clockwise, lifted right.
	rifle = {
		x = 0.14,
		y = 0.02,
		z = -0.1,
		pitch = 42,
		yaw = -8,
		roll = -30,
		jolt = 2,
		draw = 0.45,
		holster = 0.32,
		rack = "handle",
	},
	-- Heavier: lifts a little less, bigger jolt.
	battle = {
		x = 0.14,
		y = 0.01,
		z = -0.1,
		pitch = 38,
		yaw = -8,
		roll = -30,
		jolt = 3,
		draw = 0.5,
		holster = 0.35,
		rack = "handle",
	},
	-- The bolt stays on screen: rolled right, muzzle only a little up.
	bolt = {
		x = 0.04,
		y = 0.02,
		z = 0.1,
		pitch = 25,
		yaw = -6,
		roll = -28,
		jolt = 2.5,
		draw = 0.55,
		holster = 0.38,
		rack = "bolt",
	},
	-- Rolled so the loading port under the receiver faces the camera.
	shotgun = {
		x = 0.02,
		y = 0.03,
		z = 0.08,
		pitch = 14,
		yaw = -6,
		roll = 38,
		jolt = 1,
		draw = 0.45,
		holster = 0.32,
		rack = "pump",
	},
	-- Belt-fed: barely lifted (too heavy), rolled left so the lid is in view.
	lmg = {
		x = 0.1,
		y = 0.02,
		z = 0.02,
		pitch = 12,
		yaw = -10,
		roll = 18,
		jolt = 3.5,
		draw = 0.7,
		holster = 0.5,
		rack = "handle",
	},
}
WeaponAnim.STYLES = STYLES

WeaponAnim.RELOAD_STYLES = { "mag", "tube", "belt" } :: { ReloadStyle }
WeaponAnim.RACK_STYLES = {
	"boltCatch",
	"rearHandle",
	"sideHandle",
	"hook",
	"slideRelease",
	"boltAction",
	"pump",
} :: { RackStyle }
WeaponAnim.RELEASE_STYLES = { "button", "paddle", "none" } :: { ReleaseStyle }

-- Profile per anim style when the weapon data doesn't say.
local DEFAULT_PROFILES: { [Style]: Profile } = {
	pistol = { reload = "mag", rack = "slideRelease", release = "button" },
	smg = { reload = "mag", rack = "hook", release = "paddle" },
	rifle = { reload = "mag", rack = "boltCatch", release = "button" },
	battle = { reload = "mag", rack = "sideHandle", release = "paddle" },
	bolt = { reload = "mag", rack = "boltAction", release = "button" },
	shotgun = { reload = "tube", rack = "pump", release = "none" },
	lmg = { reload = "belt", rack = "sideHandle", release = "none" },
}
WeaponAnim.DEFAULT_PROFILES = DEFAULT_PROFILES

-- Inspect, mag check and chamber check lengths (client-only, no server timing).
WeaponAnim.INSPECT_SECONDS = 2.2
WeaponAnim.MAG_CHECK_SECONDS = 1.2
WeaponAnim.CHAMBER_CHECK_SECONDS = 1.4
WeaponAnim.THUMB_FLICK_SECONDS = 0.28
WeaponAnim.DRY_FIRE_SECONDS = 0.14
-- Casings and the dropped mag fall at real-world gravity in studs
-- (9.81 m/s^2 * 3.57 studs/m), slower than Roblox's game gravity.
WeaponAnim.GRAVITY = 35
WeaponAnim.CASING_LIFETIME = 0.6
WeaponAnim.DROP_LIFETIME = 0.8

-- ---------------------------------------------------------------------------
-- Curves

function WeaponAnim.ease(t: number): number
	local x = math.clamp(t, 0, 1)
	return x * x * (3 - 2 * x)
end

-- Progress (0..1, clamped) of t through [a, b].
function WeaponAnim.window(t: number, a: number, b: number): number
	if b <= a then
		return if t >= b then 1 else 0
	end
	return math.clamp((t - a) / (b - a), 0, 1)
end

-- Up, hold, down: 0 -> 1 over [a, a+rise], 1 until b-fall, 0 at b.
function WeaponAnim.envelope(t: number, a: number, b: number, rise: number, fall: number): number
	if t <= a or t >= b then
		return 0
	end
	local up = WeaponAnim.ease(WeaponAnim.window(t, a, a + rise))
	local down = 1 - WeaponAnim.ease(WeaponAnim.window(t, b - fall, b))
	return math.min(up, down)
end

-- Ease out with overshoot ("back" curve): 0 -> past 1 -> 1. `amount` ~1
-- overshoots by ~5%, 1.7 by ~10%.
function WeaponAnim.overshoot(t: number, amount: number): number
	local x = math.clamp(t, 0, 1) - 1
	return 1 + (amount + 1) * x * x * x + amount * x * x
end

-- Ease in-out with a small counter-move first (dips below 0 by ~`amount`/8).
function WeaponAnim.anticipate(t: number, amount: number): number
	local x = math.clamp(t, 0, 1)
	return WeaponAnim.ease(x) - amount * math.sin(math.pi * x) * (1 - x) * (1 - x)
end

-- A hand arriving somewhere: quick, a little past, settles.
function WeaponAnim.reach(t: number): number
	return WeaponAnim.overshoot(t, 1.1)
end

-- Impulse response: a damped wobble that starts at 0, peaks early and dies
-- out (`freq` Hz, `decay` 1/s).
function WeaponAnim.wobble(t: number, freq: number, decay: number): number
	if t <= 0 then
		return 0
	end
	return math.sin(2 * math.pi * freq * t) * math.exp(-decay * t)
end

-- Wind-up, strike, recover around `at` (0..1 phase time): -1 .. 1 .. 0.
function WeaponAnim.strike(u: number, at: number): number
	if u < at - 0.2 or u > at + 0.25 then
		return 0
	end
	if u < at - 0.07 then
		return -WeaponAnim.ease(WeaponAnim.window(u, at - 0.2, at - 0.07))
	elseif u < at then
		return -1 + 2 * WeaponAnim.ease(WeaponAnim.window(u, at - 0.07, at))
	end
	return 1 - WeaponAnim.ease(WeaponAnim.window(u, at, at + 0.25))
end

-- ---------------------------------------------------------------------------
-- Springs (the client steps them every frame)

export type Spring = { x: number, v: number, freq: number, damping: number }

-- `freq` in Hz; `damping` < 1 overshoots and settles, >= 1 doesn't.
function WeaponAnim.spring(freq: number, damping: number, x: number?): Spring
	return { x = x or 0, v = 0, freq = freq, damping = damping }
end

local SPRING_STEP = 1 / 240

-- Moves the spring towards `target` over `dt` seconds; returns its position.
function WeaponAnim.springStep(s: Spring, target: number, dt: number): number
	local w = 2 * math.pi * s.freq
	local left = math.clamp(dt, 0, 0.1)
	while left > 1e-9 do
		local h = math.min(SPRING_STEP, left)
		local a = w * w * (target - s.x) - 2 * s.damping * w * s.v
		s.v += a * h
		s.x += s.v * h
		left -= h
	end
	return s.x
end

-- A hit: the spring jumps away by about `amount` and swings back.
function WeaponAnim.springKick(s: Spring, amount: number)
	s.v += amount * 2 * math.pi * s.freq
end

-- How sluggish a weapon is to move (1 = a 3 kg rifle): heavier and less
-- ergonomic guns lag, swing further and settle slower.
function WeaponAnim.inertia(weightKg: number, ergonomics: number): number
	return math.clamp(0.75 + 0.085 * weightKg - 0.004 * (ergonomics - 50), 0.7, 1.6)
end

-- Spring constants for the gun's pose (reload hold, sprint) at an inertia.
function WeaponAnim.poseSpring(inertia: number): (number, number)
	local freq = 4.4 / inertia
	local damping = math.clamp(0.62 - 0.12 * (inertia - 1), 0.45, 0.75)
	return freq, damping
end

-- ---------------------------------------------------------------------------
-- Styles and profiles

type StyleStats = {
	animStyle: string?,
	reloadStyle: string?,
	rackStyle: string?,
	magReleaseStyle: string?,
	internalMag: boolean?,
	fireModes: { string }?,
	reloadTime: number,
}

-- Anim style for a weapon (Weapons.animStyle, else guessed from its stats).
function WeaponAnim.styleOf(stats: StyleStats): Style
	local s = stats.animStyle
	if s ~= nil and STYLES[s :: Style] ~= nil then
		return s :: Style
	end
	if stats.internalMag then
		return "shotgun"
	end
	local modes = stats.fireModes
	if modes ~= nil and table.find(modes, "bolt") ~= nil then
		return "bolt"
	end
	if stats.reloadTime < 2 then
		return "pistol"
	end
	return if stats.reloadTime >= 2.6 then "battle" else "rifle"
end

-- Reload profile: the weapon's own fields where valid, else its style's.
function WeaponAnim.profileOf(stats: StyleStats): Profile
	local base = DEFAULT_PROFILES[WeaponAnim.styleOf(stats)]
	local reload = stats.reloadStyle
	local rack = stats.rackStyle
	local release = stats.magReleaseStyle
	return {
		reload = if reload ~= nil
				and table.find(WeaponAnim.RELOAD_STYLES, reload :: ReloadStyle) ~= nil
			then reload :: ReloadStyle
			else base.reload,
		rack = if rack ~= nil and table.find(WeaponAnim.RACK_STYLES, rack :: RackStyle) ~= nil
			then rack :: RackStyle
			else base.rack,
		release = if release ~= nil
				and table.find(WeaponAnim.RELEASE_STYLES, release :: ReleaseStyle) ~= nil
			then release :: ReleaseStyle
			else base.release,
	}
end

-- True when the field names a known style (for data validation in tests).
function WeaponAnim.validProfileFields(stats: StyleStats): boolean
	return stats.reloadStyle ~= nil
		and table.find(WeaponAnim.RELOAD_STYLES, stats.reloadStyle :: ReloadStyle) ~= nil
		and stats.rackStyle ~= nil
		and table.find(WeaponAnim.RACK_STYLES, stats.rackStyle :: RackStyle) ~= nil
		and stats.magReleaseStyle ~= nil
		and table.find(WeaponAnim.RELEASE_STYLES, stats.magReleaseStyle :: ReleaseStyle) ~= nil
end

-- ---------------------------------------------------------------------------
-- Reload plans

local DEFAULT_PROFILE: Profile = DEFAULT_PROFILES.rifle

-- Phase shares (of the swap time; the rack takes the server's chamberTime).
local TACTICAL_SPLIT: { { name: PhaseName, share: number } } = {
	{ name = "raise", share = 0.1 },
	{ name = "grab", share = 0.08 },
	{ name = "pull", share = 0.1 },
	{ name = "fetch", share = 0.24 },
	{ name = "insert", share = 0.14 },
	{ name = "tug", share = 0.08 },
	{ name = "stow", share = 0.14 },
	{ name = "lower", share = 0.12 },
}
local EMPTY_SPLIT: { { name: PhaseName, share: number } } = {
	{ name = "raise", share = 0.1 },
	{ name = "release", share = 0.14 },
	{ name = "fetch", share = 0.3 },
	{ name = "insert", share = 0.18 },
	{ name = "tug", share = 0.1 },
	{ name = "lower", share = 0.18 },
}
local BELT_SPLIT: { { name: PhaseName, share: number } } = {
	{ name = "raise", share = 0.08 },
	{ name = "lidOpen", share = 0.1 },
	{ name = "release", share = 0.1 },
	{ name = "fetch", share = 0.26 },
	{ name = "insert", share = 0.14 },
	{ name = "belt", share = 0.12 },
	{ name = "lidClose", share = 0.1 },
	{ name = "lower", share = 0.1 },
}

-- Event times inside their phase (0..1). Shared by the plan's event list and
-- the sampled motion so sounds land on the motion.
local AT = {
	grabPress = 0.6,
	pullOut = 0.15,
	buttonPress = 0.1,
	buttonDrop = 0.35,
	paddlePress = 0.3,
	paddleDrop = 0.45,
	beltDrop = 0.35,
	grab = 0.5,
	seat = 0.8,
	tap = 0.25,
	tug = 0.6,
	stow = 0.85,
	lidOpen = 0.5,
	beltIn = 0.6,
	lidSlap = 0.55,
	handleBack = 0.45,
	handleRelease = 0.55,
	hookRelease = 0.62,
	hookSlap = 0.5,
	hookLock = 0.78,
	catch = 0.55,
	slideStop = 0.4,
	boltOpen = 0.45,
	boltClose = 0.35,
}
WeaponAnim.AT = AT

-- The action motion for this kind of reload.
local function motionFor(profile: Profile, kind: ReloadKind): RackStyle
	if profile.reload == "tube" then
		return "pump"
	end
	-- Nothing locked open on a rack-only: pull the handle instead of slapping.
	if kind == "rack" and profile.rack == "boltCatch" then
		return "rearHandle"
	end
	return profile.rack
end

-- Where the support hand works the action.
local function rackAnchor(motion: RackStyle, lockedBack: boolean, previous: Anchor): Anchor
	if motion == "boltCatch" then
		return "catch"
	elseif motion == "slideRelease" then
		return if lockedBack then "rest" else "top"
	elseif motion == "boltAction" then
		return previous -- the firing hand works the bolt
	elseif motion == "pump" then
		return "rest" -- the support hand is on the pump
	end
	return "rack"
end

-- Support hand at the end of each phase.
local function handTarget(name: PhaseName, kind: ReloadKind, profile: Profile, previous: Anchor): Anchor
	if name == "raise" then
		if profile.reload == "belt" then
			return "top"
		elseif kind == "tactical" or profile.release == "paddle" then
			return "mag"
		end
		return "below"
	elseif name == "grab" or name == "insert" or name == "tug" then
		return "mag"
	elseif name == "pull" or name == "fetch" then
		return "below"
	elseif name == "release" or name == "stow" then
		return "pouch"
	elseif name == "lidOpen" or name == "belt" or name == "lidClose" then
		return "top"
	elseif name == "lower" then
		return "rest"
	end
	return previous
end

local function eventsFor(p: Phase, plan: Plan): { Event }
	local list: { Event } = {}
	local function at(name: EventName, u: number)
		table.insert(list, { name = name, at = p.from + (p.to - p.from) * u })
	end
	local profile = plan.profile
	local n = p.name
	if n == "grab" then
		at("magRelease", AT.grabPress)
	elseif n == "pull" then
		at("magOut", AT.pullOut)
	elseif n == "release" then
		if profile.reload == "belt" then
			at("magDrop", AT.beltDrop)
		elseif profile.release == "paddle" then
			at("magRelease", AT.paddlePress)
			at("magDrop", AT.paddleDrop)
		else
			at("magRelease", AT.buttonPress)
			at("magDrop", AT.buttonDrop)
		end
	elseif n == "fetch" then
		at("magGrab", AT.grab)
	elseif n == "insert" then
		at("magSeat", AT.seat)
	elseif n == "tug" then
		at("tap", AT.tap)
		at("tug", AT.tug)
	elseif n == "stow" then
		at("stow", AT.stow)
	elseif n == "lidOpen" then
		at("lidOpen", AT.lidOpen)
	elseif n == "belt" then
		at("beltIn", AT.beltIn)
	elseif n == "lidClose" then
		at("lidSlap", AT.lidSlap)
	elseif n == "lock" then
		if plan.motion == "boltAction" then
			at("boltBack", AT.boltOpen)
		else
			at("handleBack", AT.handleBack)
			at("hook", AT.hookLock)
		end
	elseif n == "rack" then
		local m = plan.motion
		local afterLock = WeaponAnim.hasLock(plan)
		if m == "boltCatch" then
			at("boltRelease", AT.catch)
		elseif m == "slideRelease" then
			if plan.lockedBack then
				at("slideRelease", AT.slideStop)
			else
				at("handleBack", AT.handleBack)
				at("slideRelease", AT.handleRelease)
			end
		elseif m == "boltAction" then
			if afterLock then
				at("boltForward", AT.boltClose)
			else
				at("boltBack", 0.35)
				at("boltForward", 0.6)
			end
		elseif m == "pump" then
			at("pump", 0.05)
		elseif m == "hook" and afterLock then
			at("handleRelease", AT.hookSlap)
		else
			at("handleBack", AT.handleBack)
			at("handleRelease", if m == "hook" then AT.hookRelease else AT.handleRelease)
		end
	end
	return list
end

function WeaponAnim.hasLock(plan: Plan): boolean
	for _, p in plan.phases do
		if p.name == "lock" then
			return true
		end
	end
	return false
end

-- Splits `seconds` (the server's whole reload time) into phases.
-- `chamberSeconds` is the weapon's chamberTime: on an empty reload it is the
-- action work (lock + rack), on a rack-only reload the whole thing.
-- `lockedBack`: a pistol slide already open (fired dry).
function WeaponAnim.reloadPlan(
	kind: ReloadKind,
	seconds: number,
	chamberSeconds: number,
	profile: Profile?,
	lockedBack: boolean?
): Plan
	local total = math.max(0.05, seconds)
	local prof = profile or DEFAULT_PROFILE
	local swapKind: ReloadKind = if prof.reload == "tube" then "rack" else kind
	local motion = motionFor(prof, swapKind)
	local plan: Plan = {
		kind = swapKind,
		total = total,
		profile = prof,
		motion = motion,
		lockedBack = lockedBack == true,
		phases = {},
		events = {},
	}
	local t = 0
	local hand: Anchor = "rest"
	local function add(name: PhaseName, length: number, to: Anchor)
		table.insert(plan.phases, { name = name, from = t, to = t + length, handFrom = hand, handTo = to })
		t += length
		hand = to
	end

	if swapKind == "rack" then
		local first: Anchor = if motion == "pump" then "rest" else "below"
		add("raise", total * 0.25, first)
		add("rack", total * 0.5, rackAnchor(motion, plan.lockedBack, first))
		add("lower", total - t, "rest")
	else
		local rack = if swapKind == "empty" then math.clamp(chamberSeconds, 0, total * 0.45) else 0
		local split = if prof.reload == "belt"
			then BELT_SPLIT
			elseif swapKind == "tactical" then TACTICAL_SPLIT
			else EMPTY_SPLIT
		local swap = total - rack
		local lockFirst = rack > 0 and (motion == "hook" or motion == "boltAction")
		local lock = if lockFirst then rack * 0.5 else 0
		for _, s in split do
			if s.name == "lower" then
				if rack - lock > 0 then
					add("rack", rack - lock, rackAnchor(motion, plan.lockedBack, hand))
				end
				add("lower", total - t, "rest")
			else
				if s.name == "raise" and lock > 0 then
					-- Locked open at the shoulder, before the gun tips up (the
					-- SMG handle sits up front: no reaching past the face).
					add("lock", lock, if motion == "hook" then "rack" else hand)
				end
				add(s.name, swap * s.share, handTarget(s.name, swapKind, prof, hand))
			end
		end
	end
	-- Last phase ends exactly on the server's time.
	plan.phases[#plan.phases].to = total
	for _, p in plan.phases do
		for _, e in eventsFor(p, plan) do
			table.insert(plan.events, e)
		end
	end
	table.sort(plan.events, function(a: Event, b: Event): boolean
		return a.at < b.at
	end)
	return plan
end

-- Which kind of reload the client should show for a state change, when the
-- server didn't say: an empty chamber means the action has to be worked.
function WeaponAnim.kindFor(serverKind: string?, chambered: boolean): ReloadKind
	if serverKind == "tactical" or serverKind == "empty" or serverKind == "rack" then
		return serverKind
	end
	return if chambered then "tactical" else "empty"
end

-- Share of the reload hold kept while working the action, per motion.
local RACK_HOLD: { [RackStyle]: number } = {
	hook = 0.35,
	rearHandle = 0.7,
	sideHandle = 0.8,
}

local function blankFrame(): ReloadFrame
	return {
		phase = nil,
		u = 0,
		raise = 0,
		tiltPitch = 0,
		tiltRoll = 0,
		hand = { rest = 1 },
		handPull = 0,
		handLift = 0,
		slap = 0,
		oldMag = "gun",
		oldSlide = 0,
		oldAside = 0,
		newMag = "none",
		rack = 0,
		boltLift = 0,
		rightOnBolt = 0,
		thumb = 0,
		lid = 0,
	}
end

function WeaponAnim.phaseAt(plan: Plan, t: number): Phase?
	for _, p in plan.phases do
		if t >= p.from and t < p.to then
			return p
		end
	end
	return nil
end

local function blendHand(a: Anchor, b: Anchor, c: number): { [Anchor]: number }
	if a == b then
		return { [a] = 1 }
	end
	return { [a] = 1 - c, [b] = c }
end

-- Rack travel snapping home at `at` with a small bounce.
local function snapHome(u: number, at: number): number
	if u < at then
		return 1
	end
	local home = 1 - WeaponAnim.window(u, at, at + 0.06)
	return home + 0.07 * math.sin(math.pi * WeaponAnim.window(u, at + 0.06, at + 0.16))
end

-- Pull back over [a, b], hold, snap home at `release`.
local function pullRelease(u: number, a: number, b: number, release: number): number
	if u < a then
		return 0
	elseif u < b then
		return WeaponAnim.ease((u - a) / (b - a))
	end
	return snapHome(u, release)
end

local function rackPhase(f: ReloadFrame, plan: Plan, p: Phase, u: number)
	local m = plan.motion
	local afterLock = WeaponAnim.hasLock(plan)
	local reachEnd = 0.25
	if m == "boltCatch" then
		reachEnd = 0.42
		f.slap = WeaponAnim.strike(u, AT.catch)
		f.tiltRoll = -WeaponAnim.envelope(u, 0, 1, 0.3, 0.3)
	elseif m == "slideRelease" and plan.lockedBack then
		reachEnd = 0.3
		f.rack = snapHome(u, AT.slideStop)
		f.thumb = WeaponAnim.envelope(u, 0.15, 0.6, 0.22, 0.15)
	elseif m == "boltAction" then
		if afterLock then
			-- Bolt forward, then down; the hand leaves the knob.
			f.rack = 1 - WeaponAnim.ease(WeaponAnim.window(u, 0.08, AT.boltClose + 0.05))
			f.boltLift = 1 - WeaponAnim.ease(WeaponAnim.window(u, AT.boltClose + 0.05, 0.65))
			f.rightOnBolt = WeaponAnim.envelope(u, -0.01, 1, 0.1, 0.25)
		else
			local lift, travel, onBolt = WeaponAnim.boltCycle(u)
			f.boltLift, f.rack, f.rightOnBolt = lift, travel, onBolt
		end
	elseif m == "pump" then
		f.rack = WeaponAnim.pumpCycle(u)
		f.handPull = f.rack
	elseif m == "hook" and afterLock then
		-- The handle is hooked open: reach it, slap it down, it slams home.
		reachEnd = 0.38
		f.rack = snapHome(u, AT.hookSlap)
		f.handPull = WeaponAnim.reach(WeaponAnim.window(u, 0, reachEnd))
			* (1 - 0.6 * WeaponAnim.ease(WeaponAnim.window(u, AT.hookSlap, 1)))
		f.slap = WeaponAnim.strike(u, AT.hookSlap)
	else
		-- Handle (or overhand slide): reach, pull back, let it fly home.
		local release = if m == "hook" then AT.hookRelease else AT.handleRelease
		f.rack = pullRelease(u, reachEnd, AT.handleBack + 0.05, release)
		f.handPull = math.min(1, f.rack + (if u >= release then 1 else 0))
			* (1 - 0.5 * WeaponAnim.ease(WeaponAnim.window(u, release + 0.1, 1)))
		if m == "hook" then
			f.slap = WeaponAnim.strike(u, release)
		end
		f.tiltRoll = if m == "sideHandle" then WeaponAnim.envelope(u, 0, 1, 0.25, 0.3) else 0
		f.tiltPitch = -0.4 * WeaponAnim.envelope(u, reachEnd, 1, 0.2, 0.3)
	end
	f.hand = blendHand(p.handFrom, p.handTo, WeaponAnim.reach(WeaponAnim.window(u, 0, reachEnd)))
end

local function lockPhase(f: ReloadFrame, plan: Plan, p: Phase, u: number)
	if plan.motion == "boltAction" then
		-- Firing hand up to the knob: bolt up, then back; stays open.
		f.rightOnBolt = WeaponAnim.envelope(u, -0.01, 1.01, 0.15, 0.2)
		f.boltLift = WeaponAnim.ease(WeaponAnim.window(u, 0.1, 0.35))
		f.rack = WeaponAnim.ease(WeaponAnim.window(u, 0.38, 0.75))
		f.hand = blendHand(p.handFrom, p.handTo, WeaponAnim.reach(u))
		return
	end
	-- HK-style: pull the handle back and hook it up, let go.
	f.rack = WeaponAnim.ease(WeaponAnim.window(u, 0.35, 0.65))
	f.handPull = f.rack * (1 - WeaponAnim.ease(WeaponAnim.window(u, 0.85, 1)))
	f.handLift = 0.8 * WeaponAnim.envelope(u, 0.68, 1, 0.1, 0.15)
	f.hand = blendHand(p.handFrom, p.handTo, WeaponAnim.reach(WeaponAnim.window(u, 0, 0.35)))
	f.tiltPitch = -0.4 * WeaponAnim.envelope(u, 0.2, 1, 0.3, 0.3)
end

-- The reload at `t` seconds after it started.
function WeaponAnim.sampleReload(plan: Plan, t: number): ReloadFrame
	local f = blankFrame()
	if t < 0 or t >= plan.total then
		return f
	end
	local current: Phase? = nil
	local index = 0
	for i, p in plan.phases do
		if t >= p.from and t < p.to then
			current, index = p, i
			break
		end
	end
	if current == nil then
		return f
	end
	local p = current :: Phase
	local n = p.name
	f.phase = n
	local u = WeaponAnim.window(t, p.from, p.to)
	f.u = u
	-- How high the gun is held while the action is worked (a handle up front
	-- or at the rear is worked with the gun lower, away from the face).
	local rackHold = RACK_HOLD[plan.motion] or 1
	local before = if index > 1 then plan.phases[index - 1].name else nil
	if n == "raise" then
		f.raise = (if plan.kind == "rack" then rackHold else 1) * WeaponAnim.anticipate(u, 0.35)
	elseif n == "lower" then
		f.raise = (if before == "rack" then rackHold else 1) * (1 - WeaponAnim.anticipate(u, 0.25))
	elseif n == "lock" then
		f.raise = 0.15 * WeaponAnim.envelope(u, 0, 1.01, 0.3, 0.3)
	elseif n == "rack" and plan.kind ~= "rack" then
		f.raise = 1 + (rackHold - 1) * WeaponAnim.ease(WeaponAnim.window(u, 0, 0.3))
	elseif n == "rack" then
		f.raise = rackHold
	else
		f.raise = 1
	end
	f.hand = blendHand(p.handFrom, p.handTo, WeaponAnim.reach(u))

	-- Where both mags are, from the phases already done.
	local done: { [PhaseName]: boolean } = {}
	for i = 1, index - 1 do
		done[plan.phases[i].name] = true
	end
	local tactical = plan.kind == "tactical" and plan.profile.reload ~= "belt"
	if done.release then
		f.oldMag = "dropped"
	elseif done.stow then
		f.oldMag = "gone"
	elseif done.pull then
		f.oldMag = "hand"
		f.oldAside = 1
	end
	if done.insert then
		f.newMag = "well"
	end
	-- Action held open between the lock and the rack.
	if done.lock and not done.rack and n ~= "rack" then
		f.rack = 1
		f.boltLift = if plan.motion == "boltAction" then 1 else 0
	end
	-- LMG lid open between lidOpen and lidClose.
	if done.lidOpen and not done.lidClose then
		f.lid = 1
	end
	if plan.kind == "rack" then
		f.oldMag = "gun"
		f.newMag = "none"
	end

	if n == "grab" then
		f.thumb = if plan.profile.release == "button"
			then WeaponAnim.envelope(u, AT.grabPress - 0.2, 1, 0.15, 0.25)
			else 0
		f.tiltPitch = 0.3 * WeaponAnim.envelope(u, 0, 1, 0.4, 0.3)
	elseif n == "pull" then
		f.oldMag = "hand"
		f.hand = blendHand(p.handFrom, p.handTo, WeaponAnim.ease(u))
		f.tiltPitch = 0.3 * (1 - WeaponAnim.ease(u))
	elseif n == "release" then
		local press, drop = AT.buttonPress, AT.buttonDrop
		if plan.profile.reload == "belt" then
			press, drop = 0.15, AT.beltDrop
			f.lid = 1
		elseif plan.profile.release == "paddle" then
			press, drop = AT.paddlePress, AT.paddleDrop
		end
		if plan.profile.release == "button" and plan.profile.reload ~= "belt" then
			f.thumb = WeaponAnim.envelope(u, 0, press + 0.2, press, 0.15)
		end
		if u < drop then
			f.oldMag = "gun"
			f.oldSlide = WeaponAnim.ease(WeaponAnim.window(u, press, drop))
		else
			f.oldMag = "dropped"
		end
		-- The gun gives a little shake to free the mag.
		f.tiltRoll = 0.6 * WeaponAnim.wobble(u - press, 2.5, 6)
		if plan.profile.release == "paddle" or plan.profile.reload == "belt" then
			-- The hand goes to the mag (paddle / box) and stays until it falls.
			local grip: Anchor = if plan.profile.reload == "belt" then p.handFrom else "mag"
			if u < drop then
				f.hand = blendHand(p.handFrom, grip, WeaponAnim.reach(WeaponAnim.window(u, 0, press)))
			else
				f.hand = blendHand(grip, p.handTo, WeaponAnim.ease(WeaponAnim.window(u, drop, 1)))
			end
		else
			f.hand = blendHand(p.handFrom, p.handTo, WeaponAnim.ease(u))
		end
	elseif n == "fetch" then
		-- Down to the rig, a beat to grab, back up with the new mag.
		if u < 0.42 then
			f.hand = blendHand(p.handFrom, "pouch", WeaponAnim.ease(u / 0.42))
		elseif u < 0.55 then
			f.hand = { pouch = 1 }
		else
			f.hand = blendHand("pouch", p.handTo, WeaponAnim.reach((u - 0.55) / 0.45))
		end
		if u >= AT.grab then
			f.newMag = "hand"
		end
		if tactical then
			f.oldMag = "hand"
			f.oldAside = WeaponAnim.ease(WeaponAnim.window(u, 0, 0.4))
		end
	elseif n == "insert" then
		f.hand = blendHand(p.handFrom, p.handTo, WeaponAnim.reach(WeaponAnim.window(u, 0, AT.seat)))
		f.newMag = if u < AT.seat then "hand" else "well"
		f.tiltPitch = -0.5 * WeaponAnim.envelope(u, 0, AT.seat + 0.05, 0.4, 0.15)
	elseif n == "tug" then
		f.handLift = WeaponAnim.envelope(u, AT.tap - 0.15, AT.tap + 0.12, 0.15, 0.1)
			- WeaponAnim.envelope(u, AT.tug - 0.12, 1, 0.12, 0.3)
	elseif n == "stow" then
		f.hand = blendHand(p.handFrom, p.handTo, WeaponAnim.ease(u))
		f.oldMag = if u < AT.stow then "hand" else "gone"
		f.oldAside = 1
	elseif n == "lidOpen" then
		f.lid = WeaponAnim.overshoot(WeaponAnim.window(u, 0.35, 0.75), 1.2)
	elseif n == "belt" then
		f.lid = 1
		f.handLift = -0.5 * WeaponAnim.envelope(u, 0.3, 0.8, 0.15, 0.2)
	elseif n == "lidClose" then
		f.lid = 1 - WeaponAnim.ease(WeaponAnim.window(u, 0.25, AT.lidSlap))
		f.slap = WeaponAnim.strike(u, AT.lidSlap)
	elseif n == "lock" then
		lockPhase(f, plan, p, u)
	elseif n == "rack" then
		rackPhase(f, plan, p, u)
	end
	return f
end

-- Total weight on anchors other than the resting grip (0 = hand on the gun).
function WeaponAnim.handBusy(f: ReloadFrame): number
	return math.clamp(1 - (f.hand.rest or 0), 0, 1)
end

-- ---------------------------------------------------------------------------
-- Action cycles and small moves

-- Travel (0 home .. 1 fully back) of the charging handle / bolt / slide at
-- `u` (0..1) through a plain rack. A slide already locked back (pistol fired
-- dry) only drops forward on the slide release.
function WeaponAnim.rackTravel(u: number, lockedBack: boolean): number
	if lockedBack then
		return if u < 0.5 then 1 else 1 - WeaponAnim.window(u, 0.5, 0.58)
	end
	-- Hand reaches (0-0.25), pulls back (0.25-0.5), lets go: snaps home (0.55-0.62).
	if u < 0.25 then
		return 0
	elseif u < 0.5 then
		return WeaponAnim.ease((u - 0.25) / 0.25)
	elseif u < 0.55 then
		return 1
	end
	return 1 - WeaponAnim.window(u, 0.55, 0.62)
end

-- Bolt-action cycle after a shot, `u` 0..1 over the weapon's pumpTime:
-- returns (lift 0..1, travel 0..1, hand on the bolt 0..1).
function WeaponAnim.boltCycle(u: number): (number, number, number)
	if u <= 0 or u >= 1 then
		return 0, 0, 0
	end
	local hand = WeaponAnim.envelope(u, 0, 1, 0.15, 0.2)
	local lift = WeaponAnim.envelope(u, 0.12, 0.82, 0.13, 0.12)
	local travel = WeaponAnim.envelope(u, 0.25, 0.7, 0.2, 0.18)
	return lift, travel, hand
end

-- Pump cycle after a shot: travel 0..1 (back fast, forward fast, a beat between).
function WeaponAnim.pumpCycle(u: number): number
	if u <= 0 or u >= 1 then
		return 0
	end
	return WeaponAnim.envelope(u, 0, 1, 0.35, 0.4)
end

-- Slide (or bolt carrier) kick on a semi / auto shot: back and home in
-- `seconds`; `lockOpen` keeps it back once it got there (fired dry).
function WeaponAnim.slideKick(t: number, seconds: number, lockOpen: boolean): number
	if t <= 0 then
		return 0
	end
	local back = seconds * 0.35
	if t < back then
		return t / back
	end
	if lockOpen then
		return 1
	end
	return 1 - WeaponAnim.window(t, back, seconds)
end

-- One shell into a tube, `u` 0..1 over the weapon's reloadTime per shell:
-- (hand down at the rig 0..1, hand at the loading port 0..1, thumb push 0..1).
-- The push goes a little past home (the thumb follows the shell in).
WeaponAnim.SHELL_PUSH_AT = 0.86
function WeaponAnim.shellCycle(u: number): (number, number, number)
	local x = math.clamp(u, 0, 1)
	if x < 0.32 then
		return WeaponAnim.ease(x / 0.32), 0, 0
	elseif x < 0.66 then
		local up = WeaponAnim.reach((x - 0.32) / 0.34)
		return math.clamp(1 - up, 0, 1), math.clamp(up, 0, 1), 0
	end
	local push =
		math.clamp(WeaponAnim.overshoot(WeaponAnim.window(x, 0.68, WeaponAnim.SHELL_PUSH_AT), 1.4), 0, 1)
	return 0, 1, push
end

-- Draw (weapon comes up) / holster (goes down): 1 = fully away, 0 = ready.
-- The draw swings a little past ready (below 0) and settles.
function WeaponAnim.drawAway(t: number, seconds: number): number
	return 1 - WeaponAnim.overshoot(WeaponAnim.window(t, 0, seconds), 1.3)
end

function WeaponAnim.holsterAway(t: number, seconds: number): number
	return WeaponAnim.anticipate(WeaponAnim.window(t, 0, seconds), 0.3)
end

-- Inspect: (blend 0..1, turn -1..1): up, turned toward the camera, slowly
-- turned over, then back.
function WeaponAnim.inspect(t: number, seconds: number): (number, number)
	if t <= 0 or t >= seconds then
		return 0, 0
	end
	local blend = WeaponAnim.envelope(t, 0, seconds, seconds * 0.18, seconds * 0.2)
	local turn = math.sin(math.pi * 2 * WeaponAnim.window(t, seconds * 0.18, seconds * 0.8)) * 0.5
	return blend, turn
end

-- Mag check: (gun tilt 0..1, hand on the mag 0..1, mag pulled out 0..1).
function WeaponAnim.magCheck(t: number, seconds: number): (number, number, number)
	if t <= 0 or t >= seconds then
		return 0, 0, 0
	end
	local tilt = WeaponAnim.envelope(t, 0, seconds, seconds * 0.2, seconds * 0.2)
	local hand = WeaponAnim.envelope(t, seconds * 0.1, seconds * 0.9, seconds * 0.15, seconds * 0.15)
	local pull = WeaponAnim.envelope(t, seconds * 0.3, seconds * 0.75, seconds * 0.1, seconds * 0.12)
	return tilt, hand, pull
end

-- Chamber check: (gun tilt 0..1 to show the port, hand on the action 0..1,
-- action pulled 0..CHAMBER_PULL). The action only goes back a little: enough
-- to see brass, not enough to eject it.
WeaponAnim.CHAMBER_PULL = 0.35
function WeaponAnim.chamberCheck(t: number, seconds: number): (number, number, number)
	if t <= 0 or t >= seconds then
		return 0, 0, 0
	end
	local tilt = WeaponAnim.envelope(t, 0, seconds, seconds * 0.22, seconds * 0.22)
	local hand = WeaponAnim.envelope(t, seconds * 0.08, seconds * 0.88, seconds * 0.17, seconds * 0.15)
	local pull = WeaponAnim.envelope(t, seconds * 0.3, seconds * 0.72, seconds * 0.1, seconds * 0.08)
	return tilt, hand, pull * WeaponAnim.CHAMBER_PULL
end

-- Fire selector thumb flick: 0..1 out and back with a small rebound.
function WeaponAnim.thumbFlick(t: number): number
	local s = WeaponAnim.THUMB_FLICK_SECONDS
	if t <= 0 or t >= s then
		return 0
	end
	local x = t / s
	if x < 0.3 then
		return WeaponAnim.ease(x / 0.3)
	end
	-- Back past rest (a small rebound below 0) and settle.
	return 1 - WeaponAnim.overshoot((x - 0.3) / 0.7, 1.6)
end

-- Dry fire: trigger finger twitch, 0..1 and back.
function WeaponAnim.triggerTwitch(t: number): number
	return WeaponAnim.envelope(t, 0, WeaponAnim.DRY_FIRE_SECONDS, 0.03, 0.09)
end

-- Height (studs, negative = down) of a free-falling piece after `t` seconds,
-- thrown with vertical speed `vy` (studs/s).
function WeaponAnim.fall(t: number, vy: number): number
	return vy * t - 0.5 * WeaponAnim.GRAVITY * t * t
end

-- ---------------------------------------------------------------------------
-- Third person

-- Left shoulder (raise forward, sweep in) in degrees per support-hand anchor,
-- while the gun is up.
local BODY_LEFT: { [Anchor]: { number } } = {
	rest = { 30, 15 },
	mag = { 42, 28 },
	below = { 25, 24 },
	pouch = { -28, 6 },
	rack = { 58, 32 },
	catch = { 48, 30 },
	top = { 65, 26 },
}

-- Third-person pose for other players, degrees on the shoulders:
-- (right arm raise, left arm raise, left arm sweep in, right arm roll).
-- `kind` is the replicated WeaponAction attribute; `t` seconds since it
-- started. No weapon data on others: a generic rifle profile.
function WeaponAnim.bodyPose(kind: string?, t: number, seconds: number): (number, number, number, number)
	if kind == nil or seconds <= 0 then
		return 0, 0, 0, 0
	end
	if kind == "shell" then
		-- Loop per shell: left hand down to the rig and up to the gun.
		local u = (t % seconds) / seconds
		local down, port, push = WeaponAnim.shellCycle(u)
		return 35, 40 * port - 25 * down + 4 * push, 20 * port, 10
	end
	local plan = WeaponAnim.reloadPlan(
		if kind == "empty" or kind == "rack" then kind else "tactical",
		seconds,
		seconds * 0.2,
		{ reload = "mag", rack = "rearHandle", release = "button" }
	)
	local f = WeaponAnim.sampleReload(plan, t)
	local raise = math.clamp(f.raise, 0, 1)
	local left, sweep = 0, 0
	for anchor, w in f.hand do
		local a = BODY_LEFT[anchor]
		left += a[1] * w
		sweep += a[2] * w
	end
	-- Off the gun the arm hangs by the rig whatever the gun does.
	local onGun = 1 - (f.hand.pouch or 0)
	left = left * (raise * onGun + (1 - onGun)) + 12 * f.handLift + 10 * f.handPull
	sweep *= math.max(raise, 1 - onGun)
	-- Small kicks on the seat and the rack so the moment reads from afar.
	local kick = 0
	for _, e in plan.events do
		if t < plan.total and (e.name == "magSeat" or e.name == "handleRelease" or e.name == "tap") then
			kick += 6 * WeaponAnim.wobble(t - e.at, 4, 10)
		end
	end
	return 50 * raise + kick, left, sweep, 18 * raise * (1 - 0.5 * f.tiltPitch)
end

return WeaponAnim
