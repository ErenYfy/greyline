--!strict
-- NPC shot selection and spread. The caller tracks acquisition time and burst progress.

local Perception = require("./Perception")

type Vec3 = Perception.Vec3

export type Skill = {
	reaction: number,
	baseSpread: number,
	spreadPerStud: number,
	recoilControl: number,
	burst: number,
	burstPause: number,
}

local AimModel = {}

local tiers: { [string]: Skill } = {
	rookie = {
		reaction = 0.9,
		baseSpread = 2.6,
		spreadPerStud = 0.012,
		recoilControl = 0.35,
		burst = 3,
		burstPause = 0.9,
	},
	regular = {
		reaction = 0.6,
		baseSpread = 1.8,
		spreadPerStud = 0.008,
		recoilControl = 0.55,
		burst = 4,
		burstPause = 0.7,
	},
	veteran = {
		reaction = 0.42,
		baseSpread = 1.1,
		spreadPerStud = 0.005,
		recoilControl = 0.75,
		burst = 5,
		burstPause = 0.55,
	},
	boss = {
		reaction = 0.32,
		baseSpread = 0.9,
		spreadPerStud = 0.004,
		recoilControl = 0.85,
		burst = 6,
		burstPause = 0.45,
	},
}
for _, skill in tiers do
	table.freeze(skill)
end
AimModel.TIERS = table.freeze(tiers)

function AimModel.spread(
	skill: Skill,
	distance: number,
	shotsInBurst: number,
	targetMoving: boolean,
	suppressed: boolean,
	painOrInjury: number
): number
	local base = skill.baseSpread + skill.spreadPerStud * distance
	local recoil = 1 + (shotsInBurst - 1) * 0.18 * (1 - skill.recoilControl)
	local moving = if targetMoving then 1.35 else 1
	local suppression = if suppressed then 1.6 else 1
	return base * recoil * moving * suppression * (1 + painOrInjury * 0.8)
end

function AimModel.firstShotPenalty(): number
	return 1.5
end

function AimModel.sampleDirection(aim: Vec3, spreadDeg: number, rng: () -> number): Vec3
	-- Cross with Y, switching to X near either pole. The second tangent is aim cross u.
	local ux, uy, uz = aim.z, 0, -aim.x
	if math.abs(aim.y) > 0.9 then
		ux, uy, uz = 0, -aim.z, aim.y
	end
	local length = math.sqrt(ux * ux + uy * uy + uz * uz)
	ux, uy, uz = ux / length, uy / length, uz / length
	local vx = aim.y * uz - aim.z * uy
	local vy = aim.z * ux - aim.x * uz
	local vz = aim.x * uy - aim.y * ux

	-- Sample a uniform disk of angular offsets, then rotate away from aim.
	local angle = math.rad(spreadDeg) * math.sqrt(rng())
	local azimuth = 2 * math.pi * rng()
	local forward = math.cos(angle)
	local radius = math.sin(angle)
	local u, v = radius * math.cos(azimuth), radius * math.sin(azimuth)
	return {
		x = aim.x * forward + ux * u + vx * v,
		y = aim.y * forward + uy * u + vy * v,
		z = aim.z * forward + uz * u + vz * v,
	}
end

function AimModel.burstLength(skill: Skill, distance: number, rng: () -> number): number
	local cap = if distance > 150 then math.min(2, skill.burst) else skill.burst
	return math.min(cap, 1 + math.floor(rng() * cap))
end

function AimModel.aimPoint(targetCenter: Vec3, targetHead: Vec3, skill: Skill, rng: () -> number): Vec3
	local chance = 0.05
	if skill == tiers.boss then
		chance = 0.45
	elseif skill == tiers.veteran then
		chance = 0.3
	elseif skill == tiers.regular then
		chance = 0.12
	end
	return if rng() < chance then targetHead else targetCenter
end

return table.freeze(AimModel)
