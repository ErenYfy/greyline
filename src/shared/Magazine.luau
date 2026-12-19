--!strict
-- Magazine rules. Pure module. A magazine instance keeps its rounds as ammo
-- item ids from bottom to top: `rounds[#rounds]` is the next one fed.

local Items = require("./Items")
local Types = require("./Types")
local Weapons = require("./Weapons")

type ItemInstance = Types.ItemInstance

export type Approx = "full" | "most" | "half" | "few" | "empty"

local Magazine = {}

function Magazine.capacity(mag: ItemInstance): number
	local def = Items.get(mag.defId)
	return if def ~= nil and def.capacity ~= nil then def.capacity else 0
end

function Magazine.count(mag: ItemInstance): number
	local rounds = mag.rounds
	return if rounds ~= nil then #rounds else 0
end

-- The round that feeds next, without removing it.
function Magazine.top(mag: ItemInstance): string?
	local rounds = mag.rounds
	if rounds == nil or #rounds == 0 then
		return nil
	end
	return rounds[#rounds]
end

-- Removes and returns the top round.
function Magazine.pop(mag: ItemInstance): string?
	local rounds = mag.rounds
	if rounds == nil or #rounds == 0 then
		return nil
	end
	return table.remove(rounds)
end

-- True if one more round of `ammoId` fits: matching caliber and free space.
function Magazine.canLoad(mag: ItemInstance, ammoId: string): boolean
	local magDef = Items.get(mag.defId)
	local ammoDef = Items.get(ammoId)
	if magDef == nil or ammoDef == nil or magDef.category ~= "Magazine" or ammoDef.category ~= "Ammo" then
		return false
	end
	if magDef.caliber == nil or magDef.caliber ~= ammoDef.caliber then
		return false
	end
	return Magazine.count(mag) < (magDef.capacity or 0)
end

-- Pushes up to `n` rounds on top. Returns how many went in.
function Magazine.push(mag: ItemInstance, ammoId: string, n: number): number
	local pushed = 0
	while pushed < n and Magazine.canLoad(mag, ammoId) do
		local rounds = mag.rounds
		if rounds == nil then
			rounds = {}
			mag.rounds = rounds
		end
		table.insert(rounds :: { string }, ammoId)
		pushed += 1
	end
	return pushed
end

-- Rough fill level, as a player would judge it by weight and feel.
function Magazine.approxOf(count: number, capacity: number): Approx
	if count <= 0 or capacity <= 0 then
		return "empty"
	elseif count >= capacity then
		return "full"
	end
	local f = count / capacity
	if f >= 2 / 3 then
		return "most"
	elseif f >= 1 / 3 then
		return "half"
	end
	return "few"
end

function Magazine.approx(mag: ItemInstance): Approx
	return Magazine.approxOf(Magazine.count(mag), Magazine.capacity(mag))
end

-- Whether a magazine kind fits a weapon kind: same caliber, and the weapon
-- takes the magazine's well (Weapons.luau `magWells`).
function Magazine.compatible(weaponDefId: string, magDefId: string): boolean
	local weapon = Items.get(weaponDefId)
	local mag = Items.get(magDefId)
	local stats = Weapons.get(weaponDefId)
	if weapon == nil or mag == nil or weapon.category ~= "Weapon" or mag.category ~= "Magazine" then
		return false
	end
	if weapon.caliber == nil or weapon.caliber ~= mag.caliber or stats == nil or mag.magWell == nil then
		return false
	end
	return table.find(stats.magWells, mag.magWell) ~= nil
end

return table.freeze(Magazine)
