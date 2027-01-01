--!strict
-- What somebody has on them, in short, and what is missing before a raid.
local GunLoad = require("../Inventory/GunLoad")
local Inventory = require("../Inventory")
local Items = require("../Items")
local Shown = require("../Inventory/Shown")

type Item = Items.Item

-- The item is for its picture, and `look` for the parts of a gun on it (Inventory/Shown).
export type Row = { name: string, value: string, item: string?, look: string? }
-- bad: nobody should go like this. fix: what Traders/Refill can do about it.
export type Fix = "care" | "spare"
export type Lack = { text: string, bad: boolean, fix: Fix? }

local Packed = {}

local GUNS = { "primary", "secondary", "holster" }

-- Rounds in the gun, and in what can be reached to load it again.
local function rounds(person: Item, gun: Item): (number, number)
	local magazine = GunLoad.magazine(gun)
	local inside = if magazine then #(magazine.rounds or {}) else #(gun.rounds or {})
	inside += if gun.chamber then 1 else 0
	local spare = 0
	for _, each in GunLoad.spares(person, gun) do
		spare += #(each.rounds or {})
	end
	local def = Items.get(gun.id)
	if def and def.holds then
		-- Loaded one by one: loose rounds count too.
		Inventory.walk(person, function(item)
			local ammo = Items.get(item.id)
			if ammo and ammo.ammo and ammo.ammo.caliber == def.holds.caliber then
				spare += Inventory.count(item)
			end
			return false
		end)
	end
	return inside, spare
end

-- Marks for all of it, but not for what is kept after dying.
function Packed.worth(person: Item): number
	local kept: { [string]: boolean } = {}
	local worn: { [string]: Item } = person.parts or {}
	for _, slot in Inventory.KEPT do
		if worn[slot] then
			Inventory.walk(worn[slot], function(item)
				kept[item.uid] = true
				return false
			end)
		end
	end
	local worth = 0
	Inventory.walk(person, function(item)
		local def = Items.get(item.id)
		if def and not kept[item.uid] and not item.issued then
			worth += def.price * Inventory.count(item)
		end
		return false
	end)
	return math.floor(worth)
end

function Packed.of(person: Item): { rows: { Row }, lacks: { Lack } }
	local rows: { Row } = {}
	local lacks: { Lack } = {}
	local worn: { [string]: Item } = person.parts or {}

	local armed, loaded, more = false, false, false
	for _, slot in GUNS do
		local gun = worn[slot]
		if gun then
			armed = true
			local inside, spare = rounds(person, gun)
			loaded, more = loaded or inside > 0, more or spare > 0
			local magazine = GunLoad.magazine(gun)
			local def = Items.get(gun.id)
			local value = if magazine == nil
					and not (def and def.holds)
					and inside <= 1
				then "No magazine"
				else `{inside} rounds, {spare} spare`
			table.insert(
				rows,
				{ name = Items.name(gun.id), value = value, item = gun.id, look = Shown.of(gun) }
			)
		end
	end
	if not armed then
		table.insert(lacks, { text = if worn.melee then "No gun, only a blade" else "No gun", bad = true })
	elseif not loaded then
		table.insert(lacks, { text = "No rounds in your gun", bad = true })
	elseif not more then
		table.insert(
			lacks,
			{ text = "No spare rounds in your rig or pockets", bad = false, fix = "spare" :: Fix }
		)
	end

	local armor: Item? = worn.armor
	local def = armor and Items.get(armor.id)
	if not (def and def.armor) then
		-- Some rigs have plates of their own.
		armor = worn.rig
		def = armor and Items.get(armor.id)
	end
	if armor and def and def.armor then
		local left = math.floor((armor.durability or def.armor.durability) + 0.5)
		table.insert(rows, {
			name = def.name,
			value = `Class {def.armor.class}, {left} of {def.armor.durability}`,
			item = armor.id,
		})
	else
		table.insert(lacks, { text = "No armor", bad = false })
	end
	local helmet = worn.helmet
	local on = helmet and Items.get(helmet.id)
	if helmet and on and on.armor then
		table.insert(rows, { name = on.name, value = `Class {on.armor.class}`, item = helmet.id })
	end

	local medical, picture = 0, nil :: string?
	local best = -1
	Inventory.walk(person, function(item)
		local each = Items.get(item.id)
		if each and each.medical then
			medical += 1
			if each.price > best then
				best, picture = each.price, item.id
			end
		end
		return false
	end)
	if medical > 0 then
		table.insert(rows, {
			name = "Medicine",
			value = if medical == 1 then "1 thing" else `{medical} things`,
			item = picture,
		})
	else
		table.insert(lacks, { text = "Nothing to treat a wound", bad = false, fix = "care" :: Fix })
	end
	return { rows = rows, lacks = lacks }
end

return Packed
