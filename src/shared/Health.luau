--!strict
-- Body part damage, survival and treatment. Times are supplied by the caller.

local Types = require("./Types")

type BodyPart = Types.BodyPart

export type PartState = {
	hp: number,
	max: number,
	lightBleed: boolean,
	heavyBleed: boolean,
	fracture: boolean,
}

export type HealthState = {
	parts: { [BodyPart]: PartState },
	energy: number,
	hydration: number,
	painUntil: number,
	painkillerUntil: number,
	dead: boolean,
}

export type HitInfo = {
	damage: number,
	lightBleedChance: number,
	heavyBleedChance: number,
	fractureChance: number,
}

export type HitResult = { died: boolean, newEffects: { string } }

local Health = {}

local parts: { BodyPart } = { "head", "thorax", "stomach", "leftArm", "rightArm", "leftLeg", "rightLeg" }
Health.PARTS = table.freeze(parts)

local maxHp: { [BodyPart]: number } = {
	head = 35,
	thorax = 85,
	stomach = 70,
	leftArm = 60,
	rightArm = 60,
	leftLeg = 65,
	rightLeg = 65,
}

local hitboxes: { [string]: BodyPart } = {
	Head = "head",
	UpperTorso = "thorax",
	Torso = "thorax",
	HumanoidRootPart = "thorax",
	LowerTorso = "stomach",
	LeftUpperArm = "leftArm",
	LeftLowerArm = "leftArm",
	LeftHand = "leftArm",
	["Left Arm"] = "leftArm",
	RightUpperArm = "rightArm",
	RightLowerArm = "rightArm",
	RightHand = "rightArm",
	["Right Arm"] = "rightArm",
	LeftUpperLeg = "leftLeg",
	LeftLowerLeg = "leftLeg",
	LeftFoot = "leftLeg",
	["Left Leg"] = "leftLeg",
	RightUpperLeg = "rightLeg",
	RightLowerLeg = "rightLeg",
	RightFoot = "rightLeg",
	["Right Leg"] = "rightLeg",
}

function Health.new(): HealthState
	local states: { [BodyPart]: PartState } = {}
	for _, part: BodyPart in Health.PARTS do
		states[part] = {
			hp = maxHp[part],
			max = maxHp[part],
			lightBleed = false,
			heavyBleed = false,
			fracture = false,
		}
	end
	return {
		parts = states,
		energy = 100,
		hydration = 100,
		painUntil = 0,
		painkillerUntil = 0,
		dead = false,
	}
end

function Health.partFromHitbox(name: string): BodyPart?
	return hitboxes[name]
end

local function isVital(part: BodyPart): boolean
	return part == "head" or part == "thorax"
end

local function subtractHp(state: HealthState, part: BodyPart, amount: number)
	local target = state.parts[part]
	target.hp = math.max(0, target.hp - amount)
	if target.hp == 0 and isVital(part) then
		state.dead = true
	end
end

-- Count recipients once. A share that destroys another part never spills again.
local function splitDamage(state: HealthState, amount: number)
	local count = 0
	for _, part: BodyPart in Health.PARTS do
		if state.parts[part].hp > 0 then
			count += 1
		end
	end
	if count == 0 then
		return
	end
	local share = amount / count
	for _, part: BodyPart in Health.PARTS do
		if state.parts[part].hp > 0 then
			subtractHp(state, part, share)
		end
	end
end

local function damageInternal(state: HealthState, part: BodyPart, amount: number)
	local overflow = amount - state.parts[part].hp
	subtractHp(state, part, amount)
	if overflow > 0 and not isVital(part) then
		splitDamage(state, overflow * 0.7)
	end
end

function Health.applyHit(
	state: HealthState,
	part: BodyPart,
	hit: HitInfo,
	now: number,
	rng: () -> number
): HitResult
	local effects: { string } = {}
	if state.dead or hit.damage <= 0 then
		return { died = false, newEffects = effects }
	end

	local target = state.parts[part]
	local wasIntact = target.hp > 0
	damageInternal(state, part, hit.damage)
	state.painUntil = math.max(state.painUntil, now + 15)

	if wasIntact then
		if rng() < hit.heavyBleedChance and not target.heavyBleed then
			target.heavyBleed = true
			table.insert(effects, "heavyBleed")
		elseif rng() < hit.lightBleedChance and not target.lightBleed then
			target.lightBleed = true
			table.insert(effects, "lightBleed")
		end
		if not isVital(part) and part ~= "stomach" and rng() < hit.fractureChance and not target.fracture then
			target.fracture = true
			table.insert(effects, "fracture")
		end
		if target.hp == 0 then
			table.insert(effects, "destroyed")
		end
	end
	return { died = state.dead, newEffects = effects }
end

function Health.tick(state: HealthState, dt: number, _now: number): boolean
	if state.dead then
		return false
	end
	for _, part: BodyPart in Health.PARTS do
		local target = state.parts[part]
		local rate = (if target.lightBleed then 0.4 else 0) + (if target.heavyBleed then 1.2 else 0)
		if rate > 0 then
			damageInternal(state, part, rate * dt)
		end
	end

	state.energy = math.max(0, state.energy - 0.05 * dt)
	state.hydration = math.max(0, state.hydration - 0.07 * dt)
	local drain = (if state.energy == 0 then 0.15 else 0) + (if state.hydration == 0 then 0.3 else 0)
	if drain > 0 then
		splitDamage(state, drain * dt)
	end
	return state.dead
end

function Health.isDead(state: HealthState): boolean
	return state.dead
end

function Health.inPain(state: HealthState, now: number): boolean
	if now < state.painkillerUntil then
		return false
	end
	if now < state.painUntil then
		return true
	end
	for _, target in state.parts do
		if target.fracture or target.hp <= 0 then
			return true
		end
	end
	return false
end

local function getPart(state: HealthState, part: BodyPart): PartState
	return state.parts[part]
end

local function limbMultiplier(limb: PartState, fractured: number, destroyed: number): number
	return if limb.hp <= 0 then destroyed elseif limb.fracture then fractured else 1
end

function Health.moveSpeedMultiplier(state: HealthState, _now: number): number
	local speed = limbMultiplier(getPart(state, "leftLeg"), 0.8, 0.7)
		* limbMultiplier(getPart(state, "rightLeg"), 0.8, 0.7)
	if state.hydration == 0 then
		speed *= 0.9
	end
	return math.max(0.4, speed)
end

function Health.canSprint(state: HealthState): boolean
	local left, right = getPart(state, "leftLeg"), getPart(state, "rightLeg")
	return state.energy > 0
		and state.hydration > 0
		and left.hp > 0
		and right.hp > 0
		and not left.fracture
		and not right.fracture
end

function Health.swayMultiplier(state: HealthState, now: number): number
	local sway = limbMultiplier(getPart(state, "leftArm"), 1.35, 1.6)
		* limbMultiplier(getPart(state, "rightArm"), 1.35, 1.6)
	return if Health.inPain(state, now) then sway * 1.25 else sway
end

function Health.total(state: HealthState): (number, number)
	local hp, maximum = 0, 0
	for _, part: BodyPart in Health.PARTS do
		local target = state.parts[part]
		hp += target.hp
		maximum += target.max
	end
	return hp, maximum
end

local function clearEffect(
	state: HealthState,
	part: BodyPart?,
	effect: "lightBleed" | "heavyBleed" | "fracture"
): number
	for _, name: BodyPart in Health.PARTS do
		local target = state.parts[name]
		if part ~= nil and part ~= name then
			continue
		end
		if effect == "lightBleed" and target.lightBleed then
			target.lightBleed = false
			return 1
		elseif effect == "heavyBleed" and target.heavyBleed then
			target.heavyBleed = false
			return 1
		elseif effect == "fracture" and target.fracture then
			target.fracture = false
			return 1
		end
	end
	return 0
end

function Health.bandage(state: HealthState, part: BodyPart?): number
	return clearEffect(state, part, "lightBleed")
end

function Health.tourniquet(state: HealthState, part: BodyPart?): number
	return clearEffect(state, part, "heavyBleed")
end

function Health.splint(state: HealthState, part: BodyPart?): number
	return clearEffect(state, part, "fracture")
end

function Health.painkiller(state: HealthState, now: number, duration: number): number
	state.painkillerUntil = now + duration
	return 1
end

local function heal(target: PartState, budget: number): number
	if target.hp <= 0 or target.hp >= target.max or budget <= 0 then
		return 0
	end
	local used = math.min(budget, target.max - target.hp)
	target.hp += used
	if target.lightBleed and budget - used >= 15 then
		target.lightBleed = false
		used += 15
	end
	return used
end

function Health.medkit(state: HealthState, budget: number, part: BodyPart?): number
	local used = if part then heal(state.parts[part], budget) else 0
	for _, name: BodyPart in Health.PARTS do
		if used >= budget then
			break
		end
		if name ~= part then
			used += heal(state.parts[name], budget - used)
		end
	end
	return used
end

function Health.surgery(state: HealthState, part: BodyPart?): number
	for _, name: BodyPart in Health.PARTS do
		local target = state.parts[name]
		if (part == nil or part == name) and not isVital(name) and target.hp <= 0 then
			target.hp = 1
			target.max = math.max(1, math.floor(target.max * 0.7))
			target.lightBleed = false
			target.heavyBleed = false
			target.fracture = false
			return 1
		end
	end
	return 0
end

function Health.useMed(
	state: HealthState,
	med: Types.MedDef,
	resourceLeft: number,
	now: number,
	part: BodyPart?
): number
	if resourceLeft <= 0 then
		return 0
	end
	if med.kind == "medkit" then
		return Health.medkit(state, resourceLeft, part)
	elseif med.kind == "painkiller" then
		return Health.painkiller(state, now, med.duration or 240)
	elseif med.kind == "bandage" then
		return Health.bandage(state, part)
	elseif med.kind == "tourniquet" then
		return Health.tourniquet(state, part)
	elseif med.kind == "splint" then
		return Health.splint(state, part)
	else
		return Health.surgery(state, part)
	end
end

function Health.eat(state: HealthState, energy: number, hydration: number)
	state.energy = math.clamp(state.energy + energy, 0, 100)
	state.hydration = math.clamp(state.hydration + hydration, 0, 100)
end

function Health.snapshot(state: HealthState, now: number)
	local copy: { [BodyPart]: PartState } = {}
	for _, part: BodyPart in Health.PARTS do
		local target = table.clone(state.parts[part])
		target.hp = math.round(target.hp * 10) / 10
		copy[part] = target
	end
	return {
		parts = copy,
		energy = state.energy,
		hydration = state.hydration,
		pain = Health.inPain(state, now),
		painkiller = now < state.painkillerUntil,
		dead = state.dead,
	}
end

return table.freeze(Health)
