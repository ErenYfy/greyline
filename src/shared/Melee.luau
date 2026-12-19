--!strict
-- Melee attacks: the rules both sides share. Pure module (plain numbers, no
-- Roblox types), so Lune tests cover all of it.
--
-- The melee slot's item (category "Melee", stats in Types.MeleeDef) is drawn
-- with its own key. A swing lasts the def's `swingTime`; the client sends one
-- MeleeSwing (eye position and look direction) as the blade lands, at IMPACT
-- of the swing. The server checks the swing timing (`ready`), that the eye is
-- where the player's head is, then traces a small fan of short rays (FAN) out
-- to `maxDistance` and hits the nearest body part in reach. The hit goes
-- through the same armor and per-limb health path as a bullet: `strike`
-- turns the weapon into an AmmoStats-shaped round for Ballistics.resolve, so
-- armor coverage (HitZones) blocks a blade the same way it stops a round.
--
-- First person: `swingPose` is the right hand's camera-space target through
-- one swing (no prop: the arm alone moves).

local Types = require("./Types")

type ItemDef = Types.ItemDef
type MeleeDef = Types.MeleeDef

-- Camera-space hand target (studs: +x right, +y up, -z forward) plus roll
-- about the forearm and tilt up/down (radians), like UseAnim.Hand.
export type Hand = { x: number, y: number, z: number, roll: number, tilt: number }

-- Ballistics input: the same fields as Ammo.AmmoStats.
export type Strike = {
	id: string,
	caliber: string,
	damage: number,
	penetration: number,
	armorDamage: number,
	bleed: number,
	fracture: number,
	velocity: number,
	tracer: boolean,
	pellets: number?,
	drag: number?,
}

-- One ray of the hit fan: degrees off the look direction.
export type FanRay = { yaw: number, pitch: number }

-- A ray's first body hit: which ray (index into FAN) and how far along it.
export type Candidate = { ray: number, distance: number }

local Melee = {}

-- Swings may arrive a little faster than swingTime (network jitter).
Melee.RATE_TOLERANCE = 0.85
-- Studs past the weapon's reach still counted (the target's hitbox moved
-- since the attacker saw it; arm length past the camera).
Melee.REACH_SLACK = 0.75
-- Studs between the claimed eye position and the server's head.
Melee.MAX_ORIGIN_OFFSET = 4
-- Fraction of the swing at which the blade lands (the client sends then).
Melee.IMPACT = 0.42
-- Seconds to bring the arm up after drawing (no swing before it is up).
Melee.DRAW_TIME = 0.3

-- Centre first: a centre hit wins over the side rays.
Melee.FAN = table.freeze({
	{ yaw = 0, pitch = 0 },
	{ yaw = -8, pitch = 0 },
	{ yaw = 8, pitch = 0 },
	{ yaw = 0, pitch = -7 },
	{ yaw = 0, pitch = 7 },
} :: { FanRay })

-- Blades and axes against armor: penetration and armor wear per point of
-- damage (an axe still loses to a plate), and how readily a hit bleeds or
-- breaks a limb compared with a rifle round (1 = the same).
local PENETRATION_PER_DAMAGE = 0.22
local ARMOR_DAMAGE_PER_DAMAGE = 0.06
local BLEED = 1.4
local FRACTURE = 0.9

-- The melee stats of a def, nil when it is not a melee weapon.
function Melee.statsOf(def: ItemDef?): MeleeDef?
	if def == nil or def.category ~= "Melee" then
		return nil
	end
	return def.melee
end

-- True when a swing at `now` comes at least one swing after `lastSwing`.
function Melee.ready(lastSwing: number, now: number, swingTime: number): boolean
	return now - lastSwing >= swingTime * Melee.RATE_TOLERANCE
end

-- How far the server traces a swing (studs from the eye).
function Melee.maxDistance(stats: MeleeDef): number
	return stats.reach + Melee.REACH_SLACK
end

-- The swing as a round for Ballistics.resolve.
function Melee.strike(id: string, stats: MeleeDef): Strike
	return {
		id = id,
		caliber = "melee",
		damage = stats.damage,
		penetration = stats.damage * PENETRATION_PER_DAMAGE,
		armorDamage = stats.damage * ARMOR_DAMAGE_PER_DAMAGE,
		bleed = BLEED,
		fracture = FRACTURE,
		velocity = 0,
		tracer = false,
	}
end

-- The candidate to hit: the nearest, and on a tie the earlier ray (centre
-- first). nil when nothing is in reach.
function Melee.best(candidates: { Candidate }, maxDistance: number): Candidate?
	local best: Candidate? = nil
	for _, c in candidates do
		if c.distance > maxDistance then
			continue
		end
		if
			best == nil
			or c.distance < best.distance
			or (c.distance == best.distance and c.ray < best.ray)
		then
			best = c
		end
	end
	return best
end

-- Poses ---------------------------------------------------------------------------

local function hand(x: number, y: number, z: number, roll: number, tilt: number): Hand
	return { x = x, y = y, z = z, roll = roll, tilt = tilt }
end

local function lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

local function mix(a: Hand, b: Hand, t: number): Hand
	return {
		x = lerp(a.x, b.x, t),
		y = lerp(a.y, b.y, t),
		z = lerp(a.z, b.z, t),
		roll = lerp(a.roll, b.roll, t),
		tilt = lerp(a.tilt, b.tilt, t),
	}
end

local function clamp01(x: number): number
	return math.clamp(x, 0, 1)
end

-- Smoothstep.
local function ease(t: number): number
	local x = clamp01(t)
	return x * x * (3 - 2 * x)
end

-- Below the view: where the arm comes up from and the empty left hand stays.
Melee.HIDDEN_RIGHT = hand(0.45, -1.55, -0.6, 0, 0)
Melee.HIDDEN_LEFT = hand(-0.45, -1.55, -0.6, 0, 0)
-- Ready: fist low on the right, forward of the shoulder.
Melee.REST = hand(0.42, -0.72, -1.05, -0.3, 0.2)
-- Wind-up: pulled back and up over the right shoulder.
local WINDUP = hand(0.72, -0.3, -0.75, -0.9, 0.9)
-- Follow-through: across the body, low left and forward.
local FOLLOW = hand(-0.32, -0.8, -1.35, 0.8, -0.7)

-- Swing phases as fractions of the swing: wind up, strike through, recover.
local WINDUP_END = 0.3
local STRIKE_END = 0.55

-- Right hand at fraction `t` (0-1) of a swing. Starts and ends at REST; at
-- IMPACT it is mid-strike.
function Melee.swingPose(t: number): Hand
	local x = clamp01(t)
	if x < WINDUP_END then
		return mix(Melee.REST, WINDUP, ease(x / WINDUP_END))
	elseif x < STRIKE_END then
		-- Fast through the target: a little faster than a smoothstep in the middle.
		local s = (x - WINDUP_END) / (STRIKE_END - WINDUP_END)
		return mix(WINDUP, FOLLOW, ease(ease(s)))
	end
	return mix(FOLLOW, Melee.REST, ease((x - STRIKE_END) / (1 - STRIKE_END)))
end

-- Right hand `elapsed` seconds after the draw started (rising from below).
function Melee.drawPose(elapsed: number): Hand
	return mix(Melee.HIDDEN_RIGHT, Melee.REST, ease(elapsed / Melee.DRAW_TIME))
end

return table.freeze(Melee)
