--!strict
-- What a bullet does to armor, and what's left of it for the body behind.
local Body = require("./Body")
local Types = require("../Items/Types")
local Zones = require("./Zones")

type Zone = Zones.Zone

export type Round = {
	damage: number,
	penetration: number, -- 0 to 100, against class * 10
	armorDamage: number, -- 0 to 1
}

-- One worn piece. `item.durability` is worn down in place.
export type Piece = { armor: Types.Armor, item: Types.Item }

export type Result = {
	wound: Body.Wound,
	struck: { Piece }, -- pieces that lost durability
	stopped: boolean,
}

local Armor = {}

local WORN_OUT = 0.35 -- share of its class that armor keeps when it's nearly gone
local SOFTNESS = 24 -- how gradually penetration beats protection
local WEAR = 0.35
local BLUNT = 0.2 -- most of the damage that's still felt behind armor that held

function Armor.durability(piece: Piece): number
	return piece.item.durability or piece.armor.durability
end

function Armor.covers(armor: Types.Armor, zone: Zone, area: Types.Area?): boolean
	if table.find(armor.zones, zone) == nil then
		return false
	end
	return armor.covers == nil or area == nil or table.find(armor.covers, area) ~= nil
end

-- What this piece stops right now, on the same scale as penetration.
function Armor.protection(piece: Piece): number
	local share = math.clamp(Armor.durability(piece) / piece.armor.durability, 0, 1)
	return piece.armor.class * 10 * (WORN_OUT + (1 - WORN_OUT) * share)
end

-- Chance from 0 to 1 that a round goes through.
function Armor.chance(penetration: number, protection: number): number
	return math.clamp(0.5 + (penetration - protection) / SOFTNESS, 0, 1)
end

local function wear(piece: Piece, round: Round, share: number)
	local loss = round.damage * round.armorDamage * WEAR * share
	loss *= math.clamp(round.penetration / (piece.armor.class * 10), 0.5, 1.5)
	piece.item.durability = math.max(0, Armor.durability(piece) - loss)
end

local function wound(damage: number, limb: boolean): Body.Wound
	return {
		damage = damage,
		light = math.clamp(damage / 90, 0, 0.6),
		heavy = math.clamp(damage / 250, 0, 0.3),
		broken = if limb then math.clamp(damage / 180, 0, 0.35) else 0,
	}
end

-- Sends a round through everything worn over the spot, strongest piece first.
-- `roll` returns 0 to 1.
function Armor.resolve(
	round: Round,
	zone: Zone,
	area: Types.Area?,
	worn: { Piece },
	roll: () -> number
): Result
	local layers: { Piece } = {}
	for _, piece in worn do
		if Armor.covers(piece.armor, zone, area) and Armor.durability(piece) > 0 then
			table.insert(layers, piece)
		end
	end
	table.sort(layers, function(a, b)
		return Armor.protection(a) > Armor.protection(b)
	end)
	local limb = Zones.limb[zone] == true
	local left = table.clone(round)
	for i, piece in layers do
		local protection = Armor.protection(piece)
		local glance = (piece.armor.ricochet or 0) * math.clamp(1 - left.penetration / 80, 0, 1)
		if glance > 0 and roll() < glance then
			wear(piece, left, 0.5)
			return {
				wound = { damage = 0, light = 0, heavy = 0, broken = 0 },
				struck = table.move(layers, 1, i, 1, {}),
				stopped = true,
			}
		end
		if roll() >= Armor.chance(left.penetration, protection) then
			local felt = math.clamp(left.penetration / math.max(protection, 1), 0.3, 1) * BLUNT
			wear(piece, left, 1)
			return {
				wound = { damage = left.damage * felt, light = 0, heavy = 0, broken = 0 },
				struck = table.move(layers, 1, i, 1, {}),
				stopped = true,
			}
		end
		wear(piece, left, 0.8)
		-- Getting through costs the round some of its force.
		local cost = math.clamp(protection / 60, 0, 1)
		left.damage *= 1 - 0.3 * cost
		left.penetration *= 1 - 0.5 * cost
	end
	return { wound = wound(left.damage, limb), struck = layers, stopped = false }
end

return Armor
