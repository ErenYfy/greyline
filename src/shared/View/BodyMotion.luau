--!strict
-- Carries a soldier's body from one moment to the next: steps that follow the
-- distance walked, going down and getting up, a gun taken up and put away. Give
-- it what somebody is doing right now, and it answers with BodyPose's pose.
local ActPose = require("./ActPose")
local BodyPose = require("./BodyPose")
local ClimbPose = require("./ClimbPose")
local Cycles = require("./Cycles")
local Ease = require("../Core/Ease")
local GunTypes = require("../Guns/Types")
local WorldSounds = require("../WorldSounds")

export type Wants = {
	velocity: Vector3, -- studs a second, seen from the body
	turned: number, -- radians to the left since the last time
	crouch: number,
	prone: boolean,
	lean: number,
	aside: number,
	pitch: number, -- radians
	gun: GunTypes.Gun?,
	low: boolean, -- carried, not aimed
	reload: GunTypes.ReloadKind?,
	reloadTime: number?, -- seconds, when it isn't the gun's usual
	act: ActPose.Pose?,
	stow: boolean, -- both hands are needed for the act
	limp: number?, -- 0 to 1
	climb: ClimbPose.Climbing?, -- getting over a wall
	boot: number?, -- seconds since they began to kick a door
	mood: string?, -- of an enemy (Ai/Mood): where the head looks
}

export type Motion = {
	now: number,
	phase: number,
	steps: number, -- footfalls so far
	rightFoot: boolean, -- the last one was the right foot's
	velocity: Vector3,
	moving: number,
	crouch: number,
	bend: number, -- 1 on the way down, -1 on the way up
	prone: number,
	lean: number,
	aside: number,
	pitch: number,
	air: number,
	low: number,
	armed: number,
	away: number,
	drawn: boolean, -- it comes from the back
	doing: number,
	gun: GunTypes.Gun?,
	act: ActPose.Pose?,
	reload: GunTypes.ReloadKind?,
	reloadAt: number,
	shotAt: number,
	planted: { [string]: BodyPose.Foot },
	left: Vector3, -- the hands a moment ago
	right: Vector3,
	shift: { left: Vector3, right: Vector3 }?, -- what they still have to go to a new gun
	push: Vector3, -- speed gained each second
	lead: number, -- radians the head is ahead of a turning body
	glance: number, -- and looks around by itself
	nod: number, -- radians further down
	seed: number, -- so not everybody looks around at once
	hurt: Vector3,
	shuffle: number?, -- 0 to 1 while the feet step around to where the body looks
}

local BodyMotion = {}

local TELEPORT = 60 -- studs a second; nobody is that fast
local FALLING = 9 -- studs a second up or down that no stairs give
local CATCH = 10 -- how quickly the legs notice a change of pace
local TIMES = {
	moving = 0.2,
	crouch = 0.25,
	prone = 0.6,
	lean = 0.22,
	aside = 0.22,
	air = 0.12,
	low = 0.25,
	act = 0.15,
}
local STOW, DRAW = 0.3, 0.4 -- seconds
local TWIST = math.rad(35) -- how far the body turns before the feet follow
local SHUFFLE = 0.4 -- seconds for both of them
local LEAD, MOST_LEAD = 0.24, math.rad(50) -- seconds the eyes are ahead of a turning body
local NECK = math.rad(62) -- further than this no head turns
local GLANCE, SPELL = math.rad(48), 2.7 -- how far they look around, and for how long at a time
-- Somebody at ease looks at the road ahead, no further down than the collar lets
-- the chin (client/Lamps tilts a miner's beam the rest of the way); somebody who heard a noise sweeps.
local DOWN, SWEEP, SWEEPS = math.rad(8), math.rad(38), 1.9
local HURT = 9 -- how quickly a hit wears off
local KICK = 0.12 -- seconds until the gun is back after a shot

function BodyMotion.new(): Motion
	return {
		now = 0,
		phase = 0,
		steps = 0,
		rightFoot = false,
		velocity = Vector3.zero,
		moving = 0,
		crouch = 0,
		bend = 0,
		prone = 0,
		lean = 0,
		aside = 0,
		pitch = 0,
		air = 0,
		low = 0,
		armed = 0,
		away = 0,
		drawn = false,
		doing = 0,
		gun = nil,
		act = nil,
		reload = nil,
		reloadAt = 0,
		shotAt = -100,
		planted = { Left = { turn = 0, up = 0 }, Right = { turn = 0, up = 0 } },
		left = Vector3.zero,
		right = Vector3.zero,
		shift = nil,
		push = Vector3.zero,
		lead = 0,
		glance = 0,
		nod = 0,
		seed = 0,
		hurt = Vector3.zero,
		shuffle = nil,
	}
end

function BodyMotion.shot(m: Motion)
	m.shotAt = m.now
end

-- `way` is where the hit pushes, seen from the body, about 1 long for a bad one.
function BodyMotion.hit(m: Motion, way: Vector3)
	local hurt = m.hurt + way
	m.hurt = if hurt.Magnitude > 1 then hurt.Unit else hurt
end

-- Where somebody looks who watches out for others: a new way every few seconds.
local function around(m: Motion): number
	local spell = math.floor(m.now / SPELL + m.seed)
	local way = math.sin(spell * 12.9898 + m.seed * 78.233) * 43758.5453
	way = (way - math.floor(way)) * 2 - 1
	return if math.abs(way) < 0.3 then 0 else way * GLANCE
end

-- The feet stay where they are until the body has turned too far; then one goes
-- after the other.
local function plant(m: Motion, turned: number, dt: number)
	local still = m.velocity.Magnitude < 1 and m.prone == 0
	local furthest = 0
	for _, foot in m.planted do
		foot.turn = if still then foot.turn - turned else Ease.approach(foot.turn, 0, dt * 6)
		foot.up = 0
		furthest = math.max(furthest, math.abs(foot.turn))
	end
	if m.shuffle == nil and still and furthest > TWIST then
		m.shuffle = 0
	end
	local before = m.shuffle
	if before == nil then
		return
	end
	local now = math.min(1, before + dt / SHUFFLE)
	m.shuffle = if now < 1 and still then now else nil
	for name, foot in m.planted do
		local from = if name == "Left" then 0 else 0.5
		local a, b = Ease.clamp01((before - from) * 2), Ease.clamp01((now - from) * 2)
		if b > a then
			-- What is left of the way gets shorter until it's there.
			local left = 1 - Ease.smooth(a)
			foot.turn *= if b < 1 and left > 0 then (1 - Ease.smooth(b)) / left else 0
			foot.up = 0.22 * math.sin(math.pi * b)
		end
	end
end

function BodyMotion.step(m: Motion, wants: Wants, dt: number): BodyPose.Output
	m.now += dt
	local flat = Vector3.new(wants.velocity.X, 0, wants.velocity.Z)
	if flat.Magnitude > TELEPORT then
		flat = Vector3.zero -- put somewhere else, not walked there
	end
	local was = m.velocity
	m.velocity = m.velocity:Lerp(flat, 1 - math.exp(-dt * CATCH))
	m.push = m.push:Lerp((m.velocity - was) / math.max(dt, 1e-3), 1 - math.exp(-dt * CATCH))
	m.hurt *= math.exp(-dt * HURT)
	m.lead += (math.clamp(wants.turned / math.max(dt, 1e-3) * LEAD, -MOST_LEAD, MOST_LEAD) - m.lead) * (1 - math.exp(
		-dt * 13
	))
	local free = wants.low and wants.act == nil and wants.reload == nil and not wants.prone
	local looks = if free then around(m) * (if m.velocity.Magnitude > 13 then 0.25 else 1) else 0
	local down = 0
	if wants.act == nil and wants.reload == nil and not wants.prone then
		if wants.mood == "calm" then
			looks, down = looks * 0.5, DOWN
		elseif wants.mood == "wary" then
			looks = math.sin(m.now * SWEEPS + m.seed) * SWEEP
		elseif wants.mood == "on" then
			looks = 0
		end
	end
	m.glance += (looks - m.glance) * (1 - math.exp(-dt * (if free then 5 else 12)))
	m.nod += (down - m.nod) * (1 - math.exp(-dt * 7))
	local before = m.phase
	m.phase += flat.Magnitude * dt / (2 * WorldSounds.stride(m.velocity.Magnitude))
	if math.floor(before * 2) ~= math.floor(m.phase * 2) then
		m.steps += 1
		m.rightFoot = math.floor(m.phase * 2) % 2 == 1
	end

	plant(m, wants.turned, dt)

	local function toward(value: number, goal: number, time: number): number
		return Ease.approach(value, goal, dt / time)
	end
	m.moving = toward(m.moving, if m.velocity.Magnitude > 1 then 1 else 0, TIMES.moving)
	local down = m.crouch
	m.crouch = toward(m.crouch, if wants.prone then 1 else wants.crouch, TIMES.crouch)
	local bends = (m.crouch - down) / math.max(dt, 1e-3) * TIMES.crouch
	m.bend += (bends - m.bend) * (1 - math.exp(-dt * 14))
	m.prone = toward(m.prone, if wants.prone then 1 else 0, TIMES.prone)
	m.lean = toward(m.lean, wants.lean, TIMES.lean)
	m.aside = toward(m.aside, wants.aside, TIMES.aside)
	m.air =
		toward(m.air, if math.abs(wants.velocity.Y) > FALLING and wants.climb == nil then 1 else 0, TIMES.air)
	m.pitch += (wants.pitch - m.pitch) * (1 - math.exp(-dt * CATCH))
	m.low = toward(m.low, if wants.low then 1 else 0, TIMES.low)
	m.doing = toward(m.doing, if wants.act then 1 else 0, TIMES.act)
	m.act = wants.act or m.act

	local swapped = false
	if wants.gun and m.gun == nil or wants.gun and m.gun and wants.gun.id ~= m.gun.id then
		m.away, m.drawn = 1, true -- a new one is taken up
		swapped = m.gun ~= nil
	end
	m.gun = wants.gun
	m.away = toward(m.away, if wants.stow then 1 else 0, if wants.stow then STOW else DRAW)
	m.drawn = m.drawn and m.away > 0 and not wants.stow

	m.armed =
		toward(m.armed, if wants.gun and not wants.stow then 1 else 0, if wants.stow then STOW else DRAW)

	local gun = m.gun
	if wants.reload ~= m.reload then
		-- Made a fast one while it runs, it goes on from where it is.
		if not (wants.reload == "fast" and m.reload == "loaded") then
			m.reloadAt = m.now
		end
		m.reload = wants.reload
	end
	local reload: { kind: GunTypes.ReloadKind, progress: number }? = nil
	local cycle: number? = nil
	if gun then
		local kind = m.reload
		local length = if kind and gun.reloadTime[kind] then wants.reloadTime or gun.reloadTime[kind] else nil
		if kind and length then
			-- Rounds put in one after the other are the same move again.
			if kind == "round" and m.now - m.reloadAt >= length then
				m.reloadAt += length
			end
			reload = { kind = kind, progress = math.min(1, (m.now - m.reloadAt) / length) }
		elseif Cycles.get(gun.action) then
			cycle = Cycles.at(gun.rpm, m.now - m.shotAt)
		end
	end
	if m.shift then
		local rest = math.exp(-dt * 12)
		m.shift = { left = m.shift.left * rest, right = m.shift.right * rest }
	end
	local input: BodyPose.Input = {
		velocity = m.velocity,
		moving = m.moving,
		phase = m.phase % 1,
		crouch = Ease.smooth(m.crouch),
		bend = m.bend,
		prone = m.prone,
		lean = Ease.smooth(math.abs(m.lean)) * math.sign(m.lean),
		aside = Ease.smooth(math.abs(m.aside)) * math.sign(m.aside),
		air = m.air,
		pitch = m.pitch,
		gun = gun,
		low = m.low,
		armed = m.armed,
		away = m.away,
		drawn = m.drawn,
		reload = reload,
		cycle = cycle,
		kick = math.max(0, 1 - (m.now - m.shotAt) / KICK),
		act = m.act,
		doing = m.doing,
		breath = m.now,
		planted = m.planted,
		push = m.push,
		glance = math.clamp(m.glance + m.lead, -NECK, NECK),
		nod = m.nod,
		hurt = m.hurt,
		limp = wants.limp,
		shift = m.shift,
		climb = wants.climb,
		boot = wants.boot,
	}
	local pose = BodyPose.solve(input)
	if swapped then
		m.shift = { left = m.left - pose.left, right = m.right - pose.right }
		input.shift = m.shift
		pose = BodyPose.solve(input)
	end
	m.left, m.right = pose.left, pose.right
	return pose
end

return BodyMotion
