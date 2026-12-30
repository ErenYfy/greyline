--!strict
-- What there is to know about an item, one fact a line: what it is about, and
-- how much. With `item` it is about that one, with what is left of it; without,
-- about a new one in a shop.
local Grown = require("../Inventory/Grown")
local Guns = require("../Guns")
local HeadLight = require("../Wear/HeadLight")
local Items = require("../Items")
local Numbers = require("../Gunsmith/Numbers")
local Types = require("./Types")

export type Fact = {
	name: string,
	value: string,
	-- To hold two things next to each other: how much, and whether more is better.
	number: number?,
	good: number?, -- 1 or -1
}

local ZONES: { [string]: string } = {
	thorax = "chest",
	stomach = "belly",
	leftArm = "arms",
	leftLeg = "legs",
}
local ALL_ZONES = { "thorax", "stomach", "leftArm", "leftLeg" }

local TROUBLES: { [string]: string } = {
	lightBleed = "light bleeding",
	heavyBleed = "heavy bleeding",
	fracture = "broken bones",
	destroyed = "destroyed limbs",
	pain = "pain",
}
local KEEPS: { [string]: string } = {
	ammo = "ammunition",
	magazine = "magazines",
	grenade = "grenades",
	medical = "medicine",
	key = "keys",
	money = "money",
	valuable = "valuables",
	gun = "guns",
	any = "anything but other cases",
}

local ACTIONS = { bolt = "Bolt action", pump = "Pump action" } :: { [string]: string }

local function percent(share: number): string
	return `{math.floor(share * 100 + 0.5)}%`
end

local function list(words: { string }): string
	local last = table.remove(words)
	return if #words == 0 then last or "" else `{table.concat(words, ", ")} and {last}`
end

local function capital(text: string): string
	return string.upper(string.sub(text, 1, 1)) .. string.sub(text, 2)
end

-- "Chest and belly, front and back"
local function covers(armor: Types.Armor): string
	if armor.zones[1] == "head" then
		return capital(list(table.clone(armor.covers or { "head" }) :: { string }))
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
	return capital(`{list(parts)}, {sides}`)
end

local function signed(n: number): string
	return if n > 0 then `+{n}` else `{n}`
end

-- What is in a magazine, the first to be fired first: "12 FMJ, then 18 AP".
local function loaded(rounds: { string }): string
	local words: { string } = {}
	local i = #rounds
	while i > 0 and #words < 3 do
		local id, count = rounds[i], 0
		while rounds[i] == id do
			count += 1
			i -= 1
		end
		local def = Items.get(id)
		table.insert(words, `{count} {if def then def.short else id}`)
	end
	return table.concat(words, ", then ") .. (if i > 0 then " and more" else "")
end

return function(def: Types.Def, item: Types.Item?): { Fact }
	local facts: { Fact } = {}
	local function add(name: string, value: string, number: number?, good: number?)
		table.insert(facts, { name = name, value = value, number = number, good = good })
	end
	if def.ammo then
		local ammo = def.ammo
		local pellets = ammo.pellets
		add("Caliber", Items.caliber(ammo.caliber))
		add(
			"Damage",
			if pellets then `{pellets} x {ammo.damage}` else tostring(ammo.damage),
			ammo.damage * (pellets or 1),
			1
		)
		add("Penetration", tostring(ammo.penetration), ammo.penetration, 1)
		-- It is measured against ten times the class.
		local class = math.clamp(ammo.penetration // 10, 0, 6)
		add("Goes through", if class > 0 then `Armor up to class {class}` else "No armor")
		add("Wears armor down", percent(ammo.armorDamage), ammo.armorDamage, 1)
		if ammo.speed ~= 1 then
			add(
				"Flies",
				`{percent(math.abs(ammo.speed - 1))} {if ammo.speed > 1 then "faster" else "slower"} than usual`,
				ammo.speed,
				1
			)
		end
	end
	if def.pack then
		local inside = Items.get(def.pack.id)
		add("Inside", `{def.pack.count} x {if inside then inside.name else def.pack.id}`)
	end
	local gun = if def.gun then Guns.get(def.gun) else nil
	if gun then
		add("Caliber", Items.caliber(gun.caliber))
		local action = ACTIONS[gun.action]
		add(
			"Fires",
			action or `{gun.rpm} rounds a minute`,
			if action then nil else gun.rpm,
			if action then nil else 1
		)
		if item == nil and def.holds == nil then
			add("Magazine", "Not with it")
		end
	end
	local magazine: { caliber: string, size: number }? = def.magazine or def.holds
	if magazine then
		if gun == nil then
			add("Caliber", Items.caliber(magazine.caliber))
		end
		add("Holds", `{magazine.size} rounds`, magazine.size, 1)
		if item then
			local rounds: { string } = item.rounds or {}
			add("Loaded", if #rounds > 0 then loaded(rounds) else "Nothing")
		end
	end
	local part = if def.part then Numbers[def.part] else nil
	if part then
		if part.zoom then
			add("Magnifies", if part.zoom > 1 then `{part.zoom} times` else "Not at all", part.zoom, 1)
		end
		local function share(name: string, by: number?, good: number)
			if by and math.abs(by) >= 0.005 then
				add(name, `{if by > 0 then "+" else "-"}{percent(math.abs(by))}`, by, good)
			end
		end
		share("Recoil", part.recoil, -1)
		-- More handling is less time to aim, the way the gunsmith counts it.
		share("Time to aim", (part.aim or 0) - (part.handling or 0) / 150, -1)
		share("Spread", part.spread, -1)
		share("Bullet speed", part.speed, 1)
		share("Noise", part.loud, -1)
		share("Reload", part.reload, -1)
		if Grown.long(def.id) then
			add("On a gun", "It takes 1 more cell in length")
		end
	end
	if def.armor then
		local armor = def.armor
		add("Armor class", tostring(armor.class), armor.class, 1)
		local left = math.ceil((item and item.durability) or armor.durability)
		add("Durability", if item then `{left} of {armor.durability}` else tostring(left), left, 1)
		add("Covers", covers(armor))
	end
	if def.grids then
		local cells = 0
		for _, grid in def.grids do
			cells += grid.w * grid.h
		end
		add("Space", if #def.grids == 1 then `{cells}` else `{cells} in {#def.grids} pouches`, cells, 1)
	end
	if def.hearing then
		add("You hear", `{percent(def.hearing - 1)} further`, def.hearing, 1)
		add("Bangs", `{percent(1 - (def.bangs or 1))} softer`, 1 - (def.bangs or 1), 1)
	end
	if def.shade then
		add("Flashes blind", `{percent(def.shade)} shorter`, def.shade, 1)
	end
	local light = HeadLight.kinds[def.id]
	if light then
		add(
			"Light",
			if light.angle > 85
				then "Soft and wide"
				elseif light.angle > 60 then "Bright"
				else "Long, narrow beam"
		)
	end
	if def.medical then
		local medical = def.medical
		if #medical.fixes > 0 then
			local fixes = {}
			for _, trouble in medical.fixes do
				table.insert(fixes, TROUBLES[trouble])
			end
			add("Treats", capital(list(fixes)))
		end
		local most = medical.heals or medical.uses
		local left = math.floor((item and item.uses) or most)
		add(
			if medical.heals then "Heals" else "Uses",
			if left < most then `{left} of {most}` else tostring(most),
			left,
			1
		)
		add("Takes", `{medical.time} s`, medical.time, -1)
		if medical.relief then
			add("No pain for", `{medical.relief / 60} min`, medical.relief, 1)
		end
	end
	if def.food then
		add("Energy", signed(def.food.energy), def.food.energy, 1)
		add("Water", signed(def.food.water), def.food.water, 1)
	end
	if def.key then
		local left = (item and item.uses) or def.key.uses
		add("Opens its door", if left == 1 then "Once more" else `{left} times`, left, 1)
	end
	if def.keeps then
		local keeps = {}
		for _, kind in def.keeps do
			if KEEPS[kind] then
				table.insert(keeps, KEEPS[kind])
			end
		end
		add("For", capital(list(keeps)))
		add("In a raid", if def.carry then "Can be filled there too" else "Stays in the stash when full")
	end
	if def.special then
		add("Special slot", "Kept when you die")
	end
	return facts
end
