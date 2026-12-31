--!strict
-- What a built gun measures, in the numbers the gunsmith's page shows. Quests
-- that ask for a gun compare with the same ones.
local Ballistics = require("../Guns/Ballistics")
local Guns = require("../Guns")
local Gunsmith = require("../Gunsmith")
local Inventory = require("../Inventory")
local ItemTypes = require("../Items/Types")
local Items = require("../Items")
local Lamps = require("../Guns/Lamps")

export type Numbers = {
	recoil: number, -- upwards, as on the page
	aim: number, -- milliseconds to bring the sights up
	spread: number, -- centimetres at 100 metres
	speed: number, -- metres per second
	noise: number, -- percent of a bare muzzle
	weight: number, -- kilograms, with what is loaded
	rounds: number, -- in the magazine
}

export type Kind = "sight" | "scope" | "suppressor" | "light" | "laser" | "foregrip"

local SCOPE = 2 -- times, from which on a sight is one

local Measure = {}

function Measure.of(item: ItemTypes.Item): Numbers?
	local gun = Gunsmith.gun(item) or Guns.get(item.id)
	if gun == nil then
		return nil
	end
	local magazine = item.parts and item.parts.magazine
	local def = magazine and Items.get(magazine.id)
	return {
		recoil = gun.recoil.climb * 100,
		aim = gun.aimTime * 1000,
		spread = math.tan(math.rad(gun.spread)) * 100 * 100,
		speed = gun.muzzleSpeed / Ballistics.STUDS,
		noise = (gun.loud or 1) * 100,
		weight = Inventory.weight(item),
		rounds = if gun.inside then gun.magSize elseif def and def.magazine then def.magazine.size else 0,
	}
end

-- What sorts of things are on it.
function Measure.kinds(item: ItemTypes.Item): { [Kind]: boolean }
	local has: { [Kind]: boolean } = {}
	local gun = Guns.get(item.id)
	if gun == nil then
		return has
	end
	for _, spot in Gunsmith.spots(item) do
		local part = spot.part
		if part == nil or spot.closed then
			continue
		elseif part.kind == "optic" then
			has.sight = true
			has.scope = has.scope or Gunsmith.zoom(part.id) >= SCOPE
		elseif part.kind == "foregrip" then
			has.foregrip = true
		elseif Gunsmith.means("@suppressor", part) then
			has.suppressor = true
		end
	end
	for _, lamp in Lamps.of(item, gun) do
		if lamp.kind ~= "infrared" then -- comes with the laser
			has[lamp.kind] = true
		end
	end
	return has
end

return Measure
