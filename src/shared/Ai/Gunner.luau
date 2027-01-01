--!strict
-- How an enemy points its gun and pulls the trigger. The gun really turns and
-- really wobbles; bullets go where the barrel points, so a miss is a miss you
-- can see. Bringing the gun up is wild and it settles while it keeps on you.
local Kinds = require("./Kinds")

export type Gunner = {
	direction: Vector3,
	who: any?,
	since: number, -- below 0: seconds without it
	on: number, -- seconds on this target
	wait: number, -- seconds until it may fire
	error: number, -- degrees it's off at the moment
	clock: number,
	seed: number,
	burst: number, -- rounds left in this burst
	aimHead: boolean,
	peeking: boolean, -- nothing but the head shows
	side: number, -- where the first round goes past: -1 left, 1 right, 0 it's fired
	unaware: boolean, -- and it does that whoever has the gun
}

export type Target = {
	who: any,
	point: Vector3, -- chest
	head: Vector3?,
	velocity: Vector3,
	visible: boolean,
}

export type Input = {
	eye: Vector3,
	look: Vector3, -- where to point without a target
	target: Target?,
	speed: number, -- how fast it's moving itself
	shake: number, -- 0 fine, 1 badly hurt
	bulletSpeed: number,
	slow: number?, -- degrees a second it turns at most, without a target
	fight: boolean?, -- they are shooting at each other already
	unaware: boolean?, -- this one doesn't know about any of it
}

local Gunner = {}

local TOLERANCE = 2.5 -- degrees the barrel may still trail behind
local NEAR = 60 -- shared by the studs to them: up close a good deal more
local FLOOR = 7 -- studs above or below the line of fire where nobody is hit
local GRAVITY = 35
local FAR = 160 -- studs, from here on it takes single shots
local LOW = Vector3.new(0, 0.3, 0) -- below the chest, where they aim
local HIGH = 0.12 -- how much of the wobble goes up, so that hardly any stray round hits a head
local PATIENT = 3 -- seconds on somebody before it tries for the head
local SMALL = 2.5 -- how much worse they shoot at a head behind cover
local WIDE = 2.6 -- studs the first round of someone who taps goes past
local READY = 0.6 -- of the time it takes, once rounds are flying
local SHOCK = { 0.9, 1.3 } -- seconds for somebody who knew of nothing to get out of there
local STALE = 2 -- seconds without the target before it starts over

function Gunner.new(look: Vector3, seed: number): Gunner
	return {
		direction = look,
		who = nil,
		since = 0,
		on = 0,
		wait = 0,
		error = 0,
		clock = 0,
		seed = seed,
		burst = 0,
		aimHead = false,
		peeking = false,
		side = 0,
		unaware = false,
	}
end

local function between(a: Vector3, b: Vector3): number
	return math.deg(math.acos(math.clamp(a:Dot(b), -1, 1)))
end

local function toward(from: Vector3, to: Vector3, degrees: number): Vector3
	local angle = between(from, to)
	if angle <= degrees or angle < 0.01 then
		return to
	end
	local axis = from:Cross(to)
	if axis.Magnitude < 1e-4 then
		axis = Vector3.yAxis
	end
	return CFrame.fromAxisAngle(axis.Unit, math.rad(degrees)) * from
end

-- Moves the barrel. Returns true when it pulls the trigger; tell it with
-- `fired` whether a round really left.
function Gunner.step(g: Gunner, skill: Kinds.Skill, input: Input, dt: number, random: () -> number): boolean
	g.clock += dt
	g.wait -= dt
	local target = input.target
	if target == nil then
		g.since -= dt
		if g.since < -STALE then
			g.who = nil
		end
		g.direction = toward(g.direction, input.look.Unit, (input.slow or skill.turn * 0.7) * dt)
		return false
	end
	if g.who ~= target.who then
		g.who = target.who
		local fight = input.fight and not input.unaware
		g.unaware = input.unaware == true
		g.wait = skill.reaction * (0.8 + random() * 0.5) * (if fight then READY else 1)
		g.error = skill.wild
		g.burst = 0
		g.on = 0
		-- Never the head at once: a first burst can be survived with good armor.
		g.aimHead, g.peeking = false, false
		g.side = if fight then 0 elseif random() < 0.5 then -1 else 1
	end
	g.since = 0
	g.on += dt

	local point = if g.aimHead and target.head then target.head else target.point
	if not g.aimHead then
		point -= LOW -- so that one that goes high is no head shot
	end
	local offset = point - input.eye
	local distance = offset.Magnitude
	local flight = distance / input.bulletSpeed
	-- Leads the target and holds over for the drop, like a trained shooter.
	offset += target.velocity * flight + Vector3.new(0, 0.5 * GRAVITY * flight * flight, 0)
	local want = offset.Unit

	-- Someone crossing its view is harder to stay on than someone running at it.
	local crossing = (target.velocity - want * target.velocity:Dot(want)).Magnitude
	local pace = math.deg(crossing / math.max(distance, 10)) / 10
	local steady = skill.steady
		* (1 + input.speed / 14)
		* (1 + math.min(pace, 1.5))
		* (1 + input.shake)
		* (if target.visible then 1 else 1.8)
		* (if g.peeking then SMALL else 1)
	-- Someone who taps only brings the gun up until the first round has left.
	local warning = (skill.tap ~= nil or g.unaware) and g.side ~= 0
	if not warning then
		g.error = steady + (g.error - steady) * math.exp(-dt / skill.settle)
	end

	local side = want:Cross(Vector3.yAxis)
	side = if side.Magnitude > 1e-3 then side.Unit else Vector3.xAxis
	local up = side:Cross(want)
	local wobble = math.rad(g.error) * 2.8
	local x = math.noise(g.clock * 1.7, g.seed) * wobble
	local y = math.noise(g.clock * 1.7, g.seed + 37.3) * wobble * 0.8
	if skill.tap or not g.aimHead or g.peeking then
		y = math.min(y, wobble * HIGH)
	end
	if warning then
		-- Past them, close enough to hear and see it land.
		x = g.side * (WIDE / math.max(distance, 5) + math.abs(x) * 0.5)
	end
	local aim = (want + side * x + up * y).Unit
	g.direction = toward(g.direction, aim, skill.turn * dt)

	if g.wait > 0 or between(g.direction, aim) > math.max(TOLERANCE, math.min(NEAR / distance, 14)) then
		return false
	end
	if g.burst <= 0 then
		g.burst = if distance > FAR then 1 else 1 + math.floor(random() * skill.burst)
	end
	return true
end

-- Whether the next round of the burst may go. Fast guns fire twice in a frame.
function Gunner.ready(g: Gunner): boolean
	return g.burst > 0 and g.wait <= 0
end

-- A round left the barrel.
function Gunner.fired(g: Gunner, skill: Kinds.Skill, distance: number, random: () -> number)
	local first = g.side ~= 0
	g.side = 0
	g.error += skill.kick
	g.burst -= 1
	if g.burst <= 0 then
		local far = math.clamp(distance / FAR, 0.4, 1.3)
		g.wait = skill.pause * far * (0.7 + random() * 0.6)
		g.aimHead, g.peeking = random() < skill.head and g.on > PATIENT, false
	elseif skill.tap then
		g.wait = skill.tap * (0.8 + random() * 0.5)
	end
	-- Sees where it went and corrects. That's the moment to move.
	if first and g.unaware then
		g.wait = math.max(g.wait, SHOCK[1] + random() * (SHOCK[2] - SHOCK[1]))
		g.burst = 0
	elseif first and skill.tap then
		g.wait = math.max(g.wait, 0.65 + random() * 0.3)
	end
end

-- Studs from which on nobody shoots with it: shot flies wide.
local SHOT, SLUGS = 105, "12"

function Gunner.reach(caliber: string): number?
	return if caliber == SLUGS then SHOT else nil
end

-- True when one of these people (friends) stands in the line of fire.
function Gunner.inTheWay(people: { Vector3 }, origin: Vector3, direction: Vector3, reach: number): boolean
	local level = direction * Vector3.new(1, 0, 1)
	if level.Magnitude < 0.01 then
		return false
	end
	local slope = direction.Y / level.Magnitude
	level = level.Unit
	for _, position in people do
		local offset = (position - origin) * Vector3.new(1, 0, 1)
		local along = offset:Dot(level)
		if math.abs(origin.Y + slope * along - position.Y) > FLOOR then
			continue -- upstairs or down in the cellar
		end
		-- Wider further out, because the barrel wanders.
		if along > 0 and along < reach and (offset - level * along).Magnitude < 1.8 + along * 0.04 then
			return true
		end
	end
	return false
end

-- Being hit throws the aim off.
function Gunner.flinch(g: Gunner, skill: Kinds.Skill)
	g.error = math.max(g.error, skill.wild * 0.8)
	g.wait = math.max(g.wait, 0.25)
	g.burst = 0
end

return Gunner
