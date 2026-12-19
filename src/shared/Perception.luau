--!strict
-- Sight and hearing after the caller checks line of sight and counts occluders.

export type Vec3 = { x: number, y: number, z: number }
export type Senses = {
	viewDistance: number,
	fovDegrees: number,
	peripheralDistance: number,
	hearingMultiplier: number,
}
export type Awareness = { level: number, lastSeen: Vec3?, lastHeard: Vec3? }

local Perception = {}

local defaults: Senses = {
	viewDistance = 320,
	fovDegrees = 120,
	peripheralDistance = 18,
	hearingMultiplier = 1,
}
Perception.DEFAULT = table.freeze(defaults)
Perception.SUSPICIOUS = 0.35
Perception.ALERT = 1

local loudness: { [string]: number } = {
	gunshot = 420,
	suppressed = 110,
	sprint = 38,
	walk = 18,
	crouchWalk = 7,
	land = 30,
	reload = 14,
	melee = 24, -- a melee swing (whoosh, impact)
	door = 40,
	voice = 60,
	explosion = 600,
	crawl = 3,
}
Perception.LOUDNESS = table.freeze(loudness)

function Perception.inViewCone(eye: Vec3, look: Vec3, target: Vec3, senses: Senses): boolean
	local x, y, z = target.x - eye.x, target.y - eye.y, target.z - eye.z
	local distance = math.sqrt(x * x + y * y + z * z)
	if distance <= senses.peripheralDistance then
		return true
	elseif distance > senses.viewDistance then
		return false
	end
	-- Allow for roundoff at the inclusive edge of the cone.
	local cosine = (x * look.x + y * look.y + z * look.z) / distance
	return cosine >= math.cos(math.rad(senses.fovDegrees / 2)) - 1e-12
end

function Perception.visibility(
	distance: number,
	senses: Senses,
	light: number,
	targetStance: "stand" | "crouch" | "prone",
	targetMoving: boolean
): number
	local base = math.clamp(1 - (distance / senses.viewDistance) ^ 1.5, 0, 1)
	local stance = if targetStance == "prone" then 0.45 elseif targetStance == "crouch" then 0.7 else 1
	local moving = if targetMoving then 1.25 else 1
	return math.clamp(base * (0.35 + 0.65 * light) * stance * moving, 0, 1)
end

function Perception.noticeRate(visibility: number): number
	return visibility * 2.2
end

function Perception.newAwareness(): Awareness
	return { level = 0, lastSeen = nil, lastHeard = nil }
end

function Perception.updateAwareness(a: Awareness, dt: number, seenRate: number?, seenPos: Vec3?)
	if seenRate ~= nil and seenPos then
		a.lastSeen = seenPos
	end
	a.level = math.clamp(a.level + (seenRate or -0.15) * dt, 0, 1)
end

function Perception.heardStrength(kind: string, distance: number, occluders: number, senses: Senses): number
	local base = Perception.LOUDNESS[kind]
	assert(base, `unknown sound kind {kind}`)
	local loud = base * senses.hearingMultiplier * 0.55 ^ occluders
	return if distance >= loud then 0 else 1 - distance / loud
end

function Perception.heardPositionError(strength: number): number
	return (1 - strength) * 25 + 2
end

return table.freeze(Perception)
