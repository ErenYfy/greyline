--!strict
-- What there is to know about an item before taking it, in short lines.
local HeadLight = require("../Wear/HeadLight")
local Types = require("./Types")

local ZONES: { [string]: string } = {
	thorax = "chest",
	stomach = "belly",
	leftArm = "arms",
	leftLeg = "legs",
}
local ALL_ZONES = { "thorax", "stomach", "leftArm", "leftLeg" }

local function percent(share: number): string
	return `{math.floor(share * 100 + 0.5)}%`
end

local function list(words: { string }): string
	local last = table.remove(words)
	return if #words == 0 then last or "" else `{table.concat(words, ", ")} and {last}`
end

-- "Covers chest and belly, front and back"
local function covers(armor: Types.Armor): string
	if armor.zones[1] == "head" then
		return `Covers {list(table.clone(armor.covers or { "head" }) :: { string })}`
	end
	local parts = {}
	for _, zone in ALL_ZONES do
		if table.find(armor.zones, zone :: Types.Zone) then
			table.insert(parts, ZONES[zone])
		end
	end
	local sides = if armor.covers == nil
		then "all around"
		elseif #armor.covers == 1 then `{armor.covers[1]} only`
		else list(table.clone(armor.covers) :: { string })
	return `Covers {list(parts)}, {sides}`
end

local function signed(n: number): string
	return if n > 0 then `+{n}` else `{n}`
end

return function(def: Types.Def): { string }
	local facts = {}
	local function add(text: string)
		table.insert(facts, text)
	end
	if def.ammo then
		add(`Damage {def.ammo.damage}  ·  Penetration {def.ammo.penetration}`)
	end
	if def.gun then
		add("Comes without a magazine")
	end
	if def.magazine then
		add(`Holds {def.magazine.size} rounds`)
	end
	if def.armor then
		add(`Armor class {def.armor.class}  ·  Durability {def.armor.durability}`)
		add(covers(def.armor))
	end
	if def.grids then
		local cells = 0
		for _, grid in def.grids do
			cells += grid.w * grid.h
		end
		add(if #def.grids == 1 then `Space {cells}` else `Space {cells} in {#def.grids} pouches`)
	end
	if def.hearing then
		add(`Hears {percent(def.hearing - 1)} further  ·  Bangs {percent(1 - (def.bangs or 1))} softer`)
	end
	if def.shade then
		add(`Flashes blind {percent(def.shade)} shorter`)
	end
	local light = HeadLight.kinds[def.id]
	if light then
		add(
			if light.angle > 85
				then "Soft, wide light"
				elseif light.angle > 60 then "Bright light"
				else "Long, narrow beam"
		)
	end
	if def.medical then
		local medical = def.medical
		if medical.heals then
			add(`Heals {medical.heals} in all, {medical.time} s to use`)
		else
			add(`{medical.uses} {if medical.uses == 1 then "use" else "uses"}, {medical.time} s each`)
		end
		if medical.relief then
			add(`No pain for {medical.relief / 60} min`)
		end
	end
	if def.food then
		add(`Energy {signed(def.food.energy)}  ·  Water {signed(def.food.water)}`)
	end
	if def.key then
		add(`Opens its door {def.key.uses} times`)
	end
	if not def.money then
		add(string.format("%.2f kg", def.weight))
	end
	return facts
end
