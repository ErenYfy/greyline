--!strict
-- Timelines and curves for the procedural weapon animations (first-person
-- viewmodel and the simple third-person body pose). Pure module: no Roblox
-- types, so the timing is tested under Lune.
--
-- Durations never come from here: a reload lasts exactly what the server says
-- (Weapons reloadTime, + chamberTime when the chamber is empty; the server
-- sends the total in WeaponState.reloadSeconds). This module only splits that
-- time into phases, following the Eastern War study (design/references,
-- section 13): over ~3 s a rifle reload is
--   raise 0.0-0.3   gun snaps up and right, muzzle ~60 deg up, ~20 deg roll
--   magOut 0.3-0.7  the old mag drops away
--   fetch 0.7-1.5   the support hand goes down to the rig and back with a mag
--   insert 1.5-2.0  mag seated with a small upward jolt
--   rack 2.0-2.5    empty reloads only: charging handle / bolt / slide release
--   lower 2.5-3.0   back to the hip
-- A tactical reload skips the rack (the server's chamberTime).

local WeaponAnim = {}

export type Style = "pistol" | "smg" | "rifle" | "battle" | "bolt" | "shotgun"
-- tactical: mag swap, round still chambered; empty: mag swap + rack;
-- rack: no mag to swap, only work the action (or the pump).
export type ReloadKind = "tactical" | "empty" | "rack"
export type PhaseName = "raise" | "magOut" | "fetch" | "insert" | "rack" | "lower"
export type Phase = { name: PhaseName, from: number, to: number }
export type Plan = { kind: ReloadKind, total: number, phases: { Phase } }

-- One sampled moment of a reload (all 0..1).
export type ReloadFrame = {
	phase: PhaseName?, -- nil once the plan is over
	raise: number, -- blend into the style's reload hold pose
	jolt: number, -- upward jolt envelope as the mag seats
	handAway: number, -- support hand down at the rig (off screen)
	handWell: number, -- support hand under the magwell (holding the new mag)
	handRack: number, -- hand on the charging handle / bolt / slide
	magOut: boolean, -- the old mag has left the gun
	magInHand: boolean, -- the new mag rides the support hand
	magInsert: number, -- 0 below the magwell .. 1 seated
	rack: number, -- 0..1 progress through the rack phase (see rackTravel)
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
		roll = -20,
		jolt = 1.5,
		draw = 0.38,
		holster = 0.28,
		rack = "handle",
	},
	rifle = {
		x = 0.14,
		y = 0.02,
		z = -0.1,
		pitch = 48,
		yaw = -8,
		roll = -20,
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
		pitch = 42,
		yaw = -8,
		roll = -22,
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
}
WeaponAnim.STYLES = STYLES

-- Inspect and mag check lengths (client-only, no server timing).
WeaponAnim.INSPECT_SECONDS = 2.2
WeaponAnim.MAG_CHECK_SECONDS = 1.2
-- Casings and the dropped mag fall at real-world gravity in studs
-- (9.81 m/s^2 * 3.57 studs/m), slower than Roblox's game gravity.
WeaponAnim.GRAVITY = 35
WeaponAnim.CASING_LIFETIME = 0.6
WeaponAnim.DROP_LIFETIME = 0.7

-- Shares of the mag-swap time (spec: 0.3, 0.4, 0.8, 0.5, 0.5 of 2.5 s).
local SPLIT = { raise = 0.12, magOut = 0.16, fetch = 0.32, insert = 0.2, lower = 0.2 }

-- Anim style for a weapon (Weapons.animStyle, else guessed from its stats).
function WeaponAnim.styleOf(stats: {
	animStyle: string?,
	internalMag: boolean?,
	fireModes: { string }?,
	reloadTime: number,
}): Style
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

local function phase(name: PhaseName, from: number, to: number): Phase
	return { name = name, from = from, to = to }
end

-- Splits `seconds` (the server's whole reload time) into phases.
-- `chamberSeconds` is the weapon's chamberTime: on an empty reload it is the
-- rack, on a rack-only reload the whole thing.
function WeaponAnim.reloadPlan(kind: ReloadKind, seconds: number, chamberSeconds: number): Plan
	local total = math.max(0.05, seconds)
	local phases: { Phase } = {}
	if kind == "rack" then
		table.insert(phases, phase("raise", 0, total * 0.25))
		table.insert(phases, phase("rack", total * 0.25, total * 0.75))
		table.insert(phases, phase("lower", total * 0.75, total))
		return { kind = kind, total = total, phases = phases }
	end
	local rack = if kind == "empty" then math.clamp(chamberSeconds, 0, total * 0.45) else 0
	local swap = total - rack
	local t = 0
	for _, name in { "raise", "magOut", "fetch", "insert" } :: { PhaseName } do
		local length = swap * (SPLIT :: any)[name]
		table.insert(phases, phase(name, t, t + length))
		t += length
	end
	if rack > 0 then
		table.insert(phases, phase("rack", t, t + rack))
		t += rack
	end
	table.insert(phases, phase("lower", t, total))
	return { kind = kind, total = total, phases = phases }
end

-- Which kind of reload the client should show for a state change, when the
-- server didn't say: an empty chamber means the action has to be worked.
function WeaponAnim.kindFor(serverKind: string?, chambered: boolean): ReloadKind
	if serverKind == "tactical" or serverKind == "empty" or serverKind == "rack" then
		return serverKind
	end
	return if chambered then "tactical" else "empty"
end

local function blankFrame(): ReloadFrame
	return {
		phase = nil,
		raise = 0,
		jolt = 0,
		handAway = 0,
		handWell = 0,
		handRack = 0,
		magOut = false,
		magInHand = false,
		magInsert = 1,
		rack = 0,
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

-- The reload at `t` seconds after it started.
function WeaponAnim.sampleReload(plan: Plan, t: number): ReloadFrame
	local f = blankFrame()
	if t < 0 or t >= plan.total then
		return f
	end
	local current = WeaponAnim.phaseAt(plan, t)
	if current == nil then
		return f
	end
	f.phase = current.name
	local u = WeaponAnim.window(t, current.from, current.to)
	local swaps = plan.kind ~= "rack"
	f.raise = if current.name == "raise"
		then WeaponAnim.ease(u)
		elseif current.name == "lower" then 1 - WeaponAnim.ease(u)
		else 1
	if swaps then
		f.magOut = current.name == "magOut"
			or current.name == "fetch"
			or (current.name == "insert" and u < 0.7)
		if current.name == "fetch" then
			-- Down to the rig (first 45%), back up with a mag under the magwell.
			if u < 0.45 then
				f.handAway = WeaponAnim.ease(u / 0.45)
			else
				local back = WeaponAnim.ease((u - 0.45) / 0.55)
				f.handAway = 1 - back
				f.handWell = back
				f.magInHand = true
				f.magInsert = 0
			end
		elseif current.name == "insert" then
			-- Push the mag home over 70%, then the hand returns to the handguard.
			f.magInHand = u < 0.7
			f.magInsert = WeaponAnim.ease(math.min(1, u / 0.7))
			f.handWell = if u < 0.7 then 1 else 1 - WeaponAnim.ease((u - 0.7) / 0.3)
			f.jolt = WeaponAnim.envelope(u, 0.6, 1, 0.1, 0.3)
		end
	end
	if current.name == "rack" then
		f.rack = u
		f.handRack = WeaponAnim.envelope(u, 0, 1, 0.2, 0.3)
	end
	return f
end

-- Travel (0 home .. 1 fully back) of the charging handle / bolt / slide at
-- `u` (0..1) through the rack phase. A slide already locked back (pistol
-- fired dry) only drops forward on the slide release.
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

-- Pump cycle after a shot: travel 0..1 (back and forward).
function WeaponAnim.pumpCycle(u: number): number
	if u <= 0 or u >= 1 then
		return 0
	end
	return WeaponAnim.envelope(u, 0, 1, 0.4, 0.45)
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
-- (hand down at the rig 0..1, hand at the loading port 0..1, push 0..1).
function WeaponAnim.shellCycle(u: number): (number, number, number)
	local x = math.clamp(u, 0, 1)
	if x < 0.35 then
		return WeaponAnim.ease(x / 0.35), 0, 0
	elseif x < 0.7 then
		local up = WeaponAnim.ease((x - 0.35) / 0.35)
		return 1 - up, up, 0
	end
	local push = WeaponAnim.ease(WeaponAnim.window(x, 0.7, 0.9))
	return 0, 1, push
end

-- Draw (weapon comes up) / holster (goes down): 1 = fully away, 0 = ready.
function WeaponAnim.drawAway(t: number, seconds: number): number
	return 1 - WeaponAnim.ease(WeaponAnim.window(t, 0, seconds))
end

function WeaponAnim.holsterAway(t: number, seconds: number): number
	return WeaponAnim.ease(WeaponAnim.window(t, 0, seconds))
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

-- Height (studs, negative = down) of a free-falling piece after `t` seconds,
-- thrown with vertical speed `vy` (studs/s).
function WeaponAnim.fall(t: number, vy: number): number
	return vy * t - 0.5 * WeaponAnim.GRAVITY * t * t
end

-- Third-person pose for other players, degrees on the shoulders:
-- (right arm raise, left arm raise, left arm sweep in). `kind` is the
-- replicated WeaponAction attribute; `t` seconds since it started.
function WeaponAnim.bodyPose(kind: string?, t: number, seconds: number): (number, number, number)
	if kind == nil or seconds <= 0 then
		return 0, 0, 0
	end
	if kind == "shell" then
		-- Loop per shell: left hand down to the rig and up to the gun.
		local u = (t % seconds) / seconds
		local down, port = WeaponAnim.shellCycle(u)
		return 35, 40 * port - 25 * down, 20 * port
	end
	local plan = WeaponAnim.reloadPlan(
		if kind == "empty" or kind == "rack" then kind else "tactical",
		seconds,
		seconds * 0.2
	)
	local f = WeaponAnim.sampleReload(plan, t)
	local right = 50 * f.raise
	local left = (45 * f.handWell + 30 * f.handRack) * f.raise - 30 * f.handAway
	return right, left, 25 * math.max(f.handWell, f.handRack)
end

return WeaponAnim
