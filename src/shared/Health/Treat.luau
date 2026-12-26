--!strict
-- What a medical item would do to a body. One use does one thing: close a
-- bleed, set a bone, rebuild a limb, dull the pain, or heal one zone.
local Body = require("./Body")
local Types = require("../Items/Types")
local Zones = require("./Zones")

type Zone = Zones.Zone

export type Plan = {
	action: Types.Trouble | "heal",
	zone: Zone?, -- nil for pain, which isn't in one place
	cost: number, -- taken off what's left of the item
}

local Treat = {}

-- What closing a bleed costs a kit that is counted in health points.
local POINTS: { [Types.Trouble]: number } =
	{ lightBleed = 15, heavyBleed = 50, fracture = 50, destroyed = 100, pain = 10 }

-- The most urgent first.
local ORDER: { Types.Trouble } = { "heavyBleed", "lightBleed", "destroyed", "fracture" }
local URGENCY: { [string]: number } =
	{ heavyBleed = 1, lightBleed = 2, destroyed = 3, fracture = 4, heal = 5, pain = 6 }

-- Uses or health points left in an item.
function Treat.left(medical: Types.Medical, item: Types.Item): number
	return item.uses or medical.heals or medical.uses
end

local function has(body: Body.Body, zone: Zone, trouble: Types.Trouble): boolean
	local part = body.parts[zone]
	if trouble == "lightBleed" then
		return part.light
	elseif trouble == "heavyBleed" then
		return part.heavy
	elseif trouble == "fracture" then
		return part.broken
	elseif trouble == "destroyed" then
		return part.hp <= 0 and not Zones.vital[zone]
	end
	return false
end

local function find(body: Body.Body, trouble: Types.Trouble, zone: Zone?): Zone?
	for _, other in Zones.list do
		if (zone == nil or other == zone) and has(body, other, trouble) then
			return other
		end
	end
	return nil
end

-- Where healing helps most. The head and chest count double: losing them is death.
local function worst(body: Body.Body, zone: Zone?): Zone?
	local found: Zone?, most = nil, 0
	for _, other in Zones.list do
		local part = body.parts[other]
		if part.hp > 0 and (zone == nil or other == zone) then
			local missing = (1 - part.hp / part.max) * (if Zones.vital[other] then 2 else 1)
			if missing > most then
				found, most = other, missing
			end
		end
	end
	return found
end

-- The best thing this item can do now, or nil when it would be wasted. With a
-- zone, only that zone is treated.
function Treat.plan(body: Body.Body, medical: Types.Medical, left: number, zone: Zone?): Plan?
	if body.dead or left <= 0 then
		return nil
	end
	for _, trouble in ORDER do
		local cost = if medical.heals then POINTS[trouble] else 1
		local at = if table.find(medical.fixes, trouble) and cost <= left
			then find(body, trouble, zone)
			else nil
		if at then
			return { action = trouble, zone = at, cost = cost }
		end
	end
	if medical.heals then
		local at = worst(body, zone)
		if at then
			local part = body.parts[at]
			return { action = "heal", zone = at, cost = math.min(left, math.ceil(part.max - part.hp)) }
		end
	end
	local relief = medical.relief
	if relief and table.find(medical.fixes :: { any }, "pain") and body.relief < relief / 2 then
		return { action = "pain", zone = nil, cost = if medical.heals then POINTS.pain else 1 }
	end
	return nil
end

function Treat.apply(body: Body.Body, medical: Types.Medical, plan: Plan)
	local zone = plan.zone
	if plan.action == "pain" then
		body.relief = math.max(body.relief, medical.relief or 0)
	elseif zone == nil then
		return
	elseif plan.action == "heal" then
		Body.heal(body, zone, plan.cost)
	elseif plan.action == "destroyed" then
		Body.restore(body, zone)
	elseif plan.action == "lightBleed" then
		body.parts[zone].light = false
	elseif plan.action == "heavyBleed" then
		Body.close(body, zone)
	elseif plan.action == "fracture" then
		body.parts[zone].broken = false
	end
end

export type Choice = { medical: Types.Medical, item: Types.Item }

-- Picks what to use next out of everything carried: the most urgent trouble
-- first, treated with the simplest item that can. With a zone, only for that one.
function Treat.pick(body: Body.Body, choices: { Choice }, zone: Zone?): Choice?
	local best: Choice?, bestScore = nil, math.huge
	for _, choice in choices do
		local plan = Treat.plan(body, choice.medical, Treat.left(choice.medical, choice.item), zone)
		if plan and (plan.action ~= "pain" or Body.inPain(body)) then
			-- Within one urgency: keep kits for healing, then finish what's nearly empty.
			local score = URGENCY[plan.action] * 1e6
				+ (if choice.medical.heals and plan.action ~= "heal" then 1e5 else 0)
				+ Treat.left(choice.medical, choice.item)
			if score < bestScore then
				best, bestScore = choice, score
			end
		end
	end
	return best
end

return Treat
