--!strict
-- One body: seven zones that are hurt, bleed, break and heal on their own, plus
-- hunger, thirst and pain. Plain data, so it can be sent and saved. The server
-- owns the real one; the client reads its copy with the same functions.
local Zones = require("./Zones")

type Zone = Zones.Zone

export type Part = {
	hp: number,
	max: number, -- lower after surgery
	light: boolean, -- light bleeding
	heavy: boolean, -- heavy bleeding
	broken: boolean, -- limbs only
	fresh: number?, -- seconds left in which a closed heavy wound can open again
}

export type Body = {
	parts: { [Zone]: Part },
	energy: number, -- 0 to 100
	water: number, -- 0 to 100
	pain: number, -- seconds left from the last hit
	relief: number, -- seconds left of a painkiller
	dead: boolean,
}

-- What a hit does once armor has had its say. Chances are 0 to 1.
export type Wound = { damage: number, light: number, heavy: number, broken: number }

local Body = {}

Body.MAX = {
	head = 35,
	thorax = 90,
	stomach = 75,
	leftArm = 55,
	rightArm = 55,
	leftLeg = 70,
	rightLeg = 70,
} :: { [Zone]: number }

Body.LIGHT_BLEED = 0.4 -- health points per second
Body.HEAVY_BLEED = 1.2
Body.ENERGY_USE = 0.04 -- per second; a full raid takes most of it
Body.WATER_USE = 0.047 -- just lasts for a full raid, for somebody who starts with all of it
local EMPTY = 5 -- times as fast with a lost stomach
local STARVING = 0.12 -- health points per second, over the whole body
local PARCHED = 0.25
local SPILL = 0.7 -- share of the damage to a lost limb that reaches the rest
local FRESH = 180 -- seconds a heavy wound needs to close for good
local OPENS = 0.012 -- chance for each second of running that it opens before that
local RUINS = 0.5 -- health points a second a bone that broke takes from a leg that runs on it
local PAIN_AFTER_HIT = 10 -- seconds
local SURGERY_LOSS = 0.65 -- share of the limb's health that's left for good

-- `tough` is how much more than a soldier someone takes.
function Body.new(tough: number?): Body
	local parts: { [Zone]: Part } = {}
	for _, zone in Zones.list do
		local max = Body.MAX[zone] * (tough or 1)
		parts[zone] = { hp = max, max = max, light = false, heavy = false, broken = false }
	end
	return { parts = parts, energy = 100, water = 100, pain = 0, relief = 0, dead = false }
end

local function reduce(body: Body, zone: Zone, amount: number): number
	local part = body.parts[zone]
	local taken = math.min(part.hp, amount)
	part.hp -= taken
	if part.hp <= 0 and Zones.vital[zone] then
		body.dead = true
	end
	return amount - taken
end

-- Splits damage evenly over every zone that still has health.
local function spread(body: Body, amount: number)
	local alive = {}
	for _, zone in Zones.list do
		if body.parts[zone].hp > 0 then
			table.insert(alive, zone)
		end
	end
	for _, zone in alive do
		reduce(body, zone, amount / #alive)
	end
end

-- Damage a lost limb can't take goes to the rest of the body.
local function harm(body: Body, zone: Zone, amount: number)
	local over = reduce(body, zone, amount)
	if over > 0 and not body.dead then
		spread(body, over * SPILL)
	end
end

-- `roll` returns 0 to 1.
function Body.hurt(body: Body, zone: Zone, wound: Wound, roll: () -> number)
	if body.dead or wound.damage <= 0 then
		return
	end
	local part = body.parts[zone]
	harm(body, zone, wound.damage)
	body.pain = math.max(body.pain, PAIN_AFTER_HIT)
	if roll() < wound.heavy then
		part.heavy = true
	elseif roll() < wound.light then
		part.light = true
	end
	if Zones.limb[zone] and roll() < wound.broken then
		part.broken = true
	end
end

-- What killed someone when no hit did.
export type Cause = "bleeding" | "hunger" | "thirst"

-- How fast someone gets hungry and thirsty, 1 is normal.
export type Needs = { hunger: number, thirst: number }

-- Time passes. Bodies without `needs` never eat or drink. Returns the cause if
-- this killed them.
function Body.tick(body: Body, dt: number, needs: Needs?): Cause?
	if body.dead then
		return nil
	end
	body.pain = math.max(0, body.pain - dt)
	body.relief = math.max(0, body.relief - dt)
	for _, zone in Zones.list do
		local part = body.parts[zone]
		if part.fresh then
			part.fresh = if part.fresh > dt then part.fresh - dt else nil
		end
		local rate = (if part.light then Body.LIGHT_BLEED else 0)
			+ (if part.heavy then Body.HEAVY_BLEED else 0)
		if rate > 0 then
			harm(body, zone, rate * dt)
			if body.dead then
				return "bleeding"
			end
		end
	end
	if needs then
		local fast = if body.parts.stomach.hp <= 0 then EMPTY else 1
		body.energy = math.max(0, body.energy - Body.ENERGY_USE * fast * needs.hunger * dt)
		body.water = math.max(0, body.water - Body.WATER_USE * fast * needs.thirst * dt)
		if body.water <= 0 then
			spread(body, PARCHED * dt)
			if body.dead then
				return "thirst"
			end
		end
		if body.energy <= 0 then
			spread(body, STARVING * dt)
			if body.dead then
				return "hunger"
			end
		end
	end
	return nil
end

-- A tourniquet or a dressing on a heavy wound. It has to be left in peace a while.
function Body.close(body: Body, zone: Zone)
	local part = body.parts[zone]
	part.heavy, part.fresh = false, FRESH
end

-- Running on a broken leg, which only a painkiller lets them do. True when that
-- made it worse.
function Body.limps(body: Body, seconds: number): boolean
	local worse = false
	for _, zone in { "leftLeg", "rightLeg" } :: { Zone } do
		local part = body.parts[zone]
		if part.broken and part.hp > 0 then
			reduce(body, zone, RUINS * seconds)
			worse = true
		end
	end
	return worse
end

-- Running with a fresh wound. Returns where it opened, if it did.
function Body.strain(body: Body, seconds: number, roll: () -> number): Zone?
	for _, zone in Zones.list do
		local part = body.parts[zone]
		if part.fresh and roll() < OPENS * seconds then
			part.fresh, part.light = nil, true
			return zone
		end
	end
	return nil
end

function Body.eat(body: Body, energy: number, water: number)
	body.energy = math.clamp(body.energy + energy, 0, 100)
	body.water = math.clamp(body.water + water, 0, 100)
end

-- A lost limb only comes back through surgery. Returns how much was healed.
function Body.heal(body: Body, zone: Zone, amount: number): number
	local part = body.parts[zone]
	if part.hp <= 0 then
		return 0
	end
	local healed = math.clamp(amount, 0, math.max(0, part.max - part.hp))
	part.hp += healed
	return healed
end

function Body.restore(body: Body, zone: Zone)
	local part = body.parts[zone]
	part.max = math.max(1, math.floor(part.max * SURGERY_LOSS))
	part.hp = 1
	part.light, part.heavy, part.broken, part.fresh = false, false, false, nil
end

-- Stops all bleeding and heals up to a share of the whole body, vital zones first.
function Body.patch(body: Body, share: number)
	local _, max = Body.total(body)
	local left = max * share
	for _, zone in Zones.list do
		local part = body.parts[zone]
		part.light, part.heavy = false, false
		left -= Body.heal(body, zone, left)
	end
end

function Body.lost(body: Body, zone: Zone): boolean
	return body.parts[zone].hp <= 0
end

function Body.bleeding(body: Body): boolean
	for _, part in body.parts do
		if part.light or part.heavy then
			return true
		end
	end
	return false
end

function Body.inPain(body: Body): boolean
	if body.relief > 0 then
		return false
	end
	if body.pain > 0 then
		return true
	end
	for _, part in body.parts do
		if part.broken or part.hp <= 0 then
			return true
		end
	end
	return false
end

function Body.total(body: Body): (number, number)
	local hp, max = 0, 0
	for zone, part in body.parts do
		hp += part.hp
		max += Body.MAX[zone]
	end
	return hp, max
end

export type Effects = {
	speed: number, -- multiplier on every movement speed
	sprint: boolean, -- whether they can still run
	shake: number, -- multiplier on how much the gun moves about
}

function Body.effects(body: Body): Effects
	local speed, shake, legs = 1, 1, true
	for _, zone in { "leftLeg", "rightLeg" } :: { Zone } do
		if Body.lost(body, zone) then
			speed *= 0.72
			legs = false
		elseif body.parts[zone].broken then
			speed *= 0.82
			legs = false
		end
	end
	for _, zone in { "leftArm", "rightArm" } :: { Zone } do
		if Body.lost(body, zone) then
			shake += 0.8
		elseif body.parts[zone].broken then
			shake += 0.5
		end
	end
	if Body.inPain(body) then
		shake += 0.4
	end
	if body.energy <= 0 or body.water <= 0 then
		speed *= 0.9
		shake += 0.3
	end
	-- Painkillers let someone run on a bad leg.
	local sprint = (legs or body.relief > 0) and body.energy > 0 and body.water > 0
	return { speed = speed, sprint = sprint, shake = shake }
end

return Body
