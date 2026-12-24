--!strict
-- What an enemy carries: its gun and magazines, and gear and belongings picked
-- from every item in the game by price. New items show up on enemies by
-- themselves, better ones in more dangerous places.
local Grenades = require("../Grenades")
local GunLoad = require("../Inventory/GunLoad")
local Gunsmith = require("../Gunsmith")
local Inventory = require("../Inventory")
local Items = require("../Items")
local Kinds = require("./Kinds")
local LootRoll = require("../Inventory/LootRoll")
local Rules = require("../Wear/Rules")
local Worn = require("../Wear/Worn")

local Kit = {}

-- How often each thing is worn, for a drifter at the quiet edge and in the middle.
local WORN: { { slot: Items.Slot, low: number, high: number } } = {
	{ slot = "rig", low = 0.75, high = 1 },
	{ slot = "backpack", low = 0.35, high = 0.7 },
	{ slot = "armor", low = 0.2, high = 0.9 },
	{ slot = "helmet", low = 0.25, high = 0.9 },
	{ slot = "headset", low = 0.05, high = 0.4 },
	{ slot = "eyes", low = 0.15, high = 0.4 },
	{ slot = "face", low = 0.3, high = 0.5 },
}
local BELONGINGS = 3
local WORST_GUN = 55 -- condition

-- Something around this price. Cheaper is common, dearer is rare.
local function byPrice(choices: { Items.Def }, price: number, random: () -> number): Items.Def?
	local total, weights = 0, {}
	for i, def in choices do
		local ratio = math.max(def.price, 1) / price
		weights[i] = if ratio > 1 then ratio ^ -3 else 0.3 + 0.7 * ratio
		total += weights[i]
	end
	local roll = random() * total
	for i, def in choices do
		roll -= weights[i]
		if roll <= 0 then
			return def
		end
	end
	return choices[#choices]
end

local function roundFor(caliber: string): Items.Def?
	for _, ammo in Items.list do
		if ammo.ammo and ammo.ammo.caliber == caliber then
			return ammo
		end
	end
	return nil
end

local function magazineFor(gun: string): (Items.Def?, Items.Def?)
	local def = LootRoll.magazineFor(gun)
	local ammo = if def and def.magazine then roundFor(def.magazine.caliber) else nil
	if ammo then
		return def, ammo
	end
	return nil, nil
end

-- Returns the person and the gun item they hold.
function Kit.make(
	kind: Kinds.Kind,
	danger: number,
	random: () -> number,
	newUid: Inventory.NewUid
): (Items.Item, Items.Item)
	local price = kind.price[1] + (kind.price[2] - kind.price[1]) * danger
	local boss = if kind.id == "drifter" then danger else 1
	local person = Inventory.new("@person", newUid())
	local parts: { [string]: Items.Item } = {}
	person.parts = parts

	local gunId = kind.guns[math.floor(random() * #kind.guns) + 1]
	local gun = Inventory.new(gunId, newUid())
	local magDef, ammoDef = magazineFor(gunId)
	local size = if magDef and magDef.magazine then magDef.magazine.size else 0
	local ammo = if ammoDef then ammoDef.id else ""
	local function magazine(share: number): Items.Item?
		if magDef == nil or size == 0 or ammoDef == nil then
			return nil
		end
		local mag = Inventory.new(magDef.id, newUid())
		mag.rounds = table.create(math.ceil(size * share), ammo)
		return mag
	end
	local holds = Items.get(gunId) and (Items.get(gunId) :: Items.Def).holds
	local shell = if holds then roundFor(holds.caliber) else nil
	local share = 0.6 + 0.4 * random()
	local first = magazine(share)
	if shell then
		GunLoad.fill(gun, shell.id, share)
	elseif first then
		gun.parts = { magazine = first }
	end
	Gunsmith.factory(gun, newUid)
	gun.durability = WORST_GUN + math.floor((100 - WORST_GUN) * random())
	parts.primary = gun

	for _, worn in WORN do
		if random() < worn.low + (worn.high - worn.low) * boss then
			local choices: { Items.Def } = {}
			local on = Worn.list(person)
			for _, def in Items.list do
				if table.find(def.slots, worn.slot) and Rules.clash(on, def.id) == nil then
					table.insert(choices, def)
				end
			end
			local def = byPrice(choices, price, random)
			if def then
				-- Some things don't go together; then it goes without.
				Inventory.put(person, Inventory.new(def.id, newUid()), {
					holder = person.uid,
					slot = worn.slot,
				})
			end
		end
	end
	for _ = 1, 2 + math.floor(random() * 2) do
		local spare = if shell then Inventory.new(shell.id, newUid()) else magazine(1)
		if shell and spare then
			spare.count = math.ceil(shell.stack / 2)
		end
		if spare then
			Inventory.stow(person, spare)
		end
	end
	local small: { Items.Def }, thrown: { Items.Def } = {}, {}
	for _, def in Items.list do
		if def.grenade then
			table.insert(thrown, def)
		elseif #def.slots == 0 and def.magazine == nil and def.size.w * def.size.h <= 2 then
			table.insert(small, def)
		end
	end
	local many = kind.grenades[1] + (kind.grenades[2] - kind.grenades[1]) * danger
	for _ = 1, math.floor(many + random()) do
		local def = byPrice(thrown, math.max(price * 0.3, 10000), random)
		if def then
			Inventory.stow(person, Inventory.new(def.id, newUid()))
		end
	end
	for _ = 1, math.floor(random() * (BELONGINGS + 1)) do
		local def = byPrice(small, price * 0.15, random)
		if def then
			local item = Inventory.new(def.id, newUid())
			if def.stack > 1 then
				item.count = 1 + math.floor(random() * def.stack * 0.5)
			end
			Inventory.stow(person, item)
		end
	end
	Inventory.walk(person, function(item)
		item.found = true
		return false
	end)
	return person, gun
end

-- Fills the gun's own magazine again, for enemies with nowhere to keep spares.
function Kit.refill(gun: Items.Item)
	local def = Items.get(gun.id)
	local shell = if def and def.holds then roundFor(def.holds.caliber) else nil
	if shell then
		GunLoad.fill(gun, shell.id, 1)
		return
	end
	local magDef, ammoDef = magazineFor(gun.id)
	local mag = GunLoad.magazine(gun)
	if mag and magDef and magDef.magazine and ammoDef then
		mag.rounds = table.create(magDef.magazine.size, ammoDef.id)
	end
end

-- A grenade of this sort ("frag", "flash" or "smoke") in someone's pockets.
function Kit.grenade(person: Items.Item, sort: string): Items.Item?
	local found: Items.Item? = nil
	Inventory.walk(person, function(item)
		local def = Items.get(item.id)
		local grenade = def and def.grenade and Grenades.get(def.grenade)
		if grenade and grenade.kind == sort then
			found = item
		end
		return found ~= nil
	end)
	return found
end

return Kit
