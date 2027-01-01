--!strict
-- What a player with no gun at all gets, so nobody is ever stuck with nothing.
local Gunsmith = require("../Gunsmith")
local Guns = require("../Guns")
local Inventory = require("../Inventory")
local Items = require("../Items")
local Types = require("../Items/Types")

type Item = Types.Item

local Kit = {}

Kit.GUN = "ar556_sentry"
local MAGAZINE = "mag_ar556_30"
local AMMO = "ammo_556_fmj"
local SIGHT = "optic_holo_mini" -- high enough to see over the front sight
local SPARE_MAGAZINES = 4
local AMMO_STACKS = 2
local WORN = { "rig_grimwald_t56", "vest_soft", "daypack", "helmet_miner" } -- the hat has a lamp, for the night
local MEDICAL = { "bandage", "tourniquet", "medkit_pocket" }

local function magazine(newUid: Inventory.NewUid): Item
	local mag = Inventory.new(MAGAZINE, newUid())
	mag.rounds = table.create(30, AMMO)
	mag.freeRounds = 30
	return mag
end

-- Everything somebody owns that can shoot: a gun, rounds for it and, if it takes one, a
-- magazine. An enemy's empty rifle in the stash is no reason to go in with bare hands.
function Kit.needed(person: Item, stash: Item): boolean
	local guns: { [string]: Types.Def } = {}
	local rounds: { [string]: boolean } = {} -- by caliber
	local magazines: { Types.Def } = {}
	local function round(id: string?)
		local def = id and Items.get(id)
		if def and def.ammo then
			rounds[def.ammo.caliber] = true
		end
	end
	for _, owned in { person, stash } do
		Inventory.walk(owned, function(item)
			local def = Items.get(item.id)
			if def and def.gun then
				guns[item.id] = def
			elseif def and def.magazine then
				table.insert(magazines, def)
			end
			round(item.id)
			round(item.chamber)
			for _, id in item.rounds or {} do
				round(id)
			end
			return false
		end)
	end
	for _, def in guns do
		local gun = Guns.get(def.gun :: string)
		if gun and rounds[gun.caliber] then
			if def.holds then
				return false
			end
			for _, magazine in magazines do
				local fits = magazine.magazine
				if fits and table.find(fits.fits, def.gun :: string) then
					return false
				end
			end
		end
	end
	return true
end

-- For somebody new or unlucky who still has a gun: what of the plain things to wear they
-- own none of, free as well. Returns how many.
function Kit.dress(person: Item, stash: Item, newUid: Inventory.NewUid): number
	local given = 0
	for _, id in WORN do
		local slots = (Items.get(id) :: Types.Def).slots
		local function same(item: Item): boolean
			local def = Items.get(item.id)
			return def ~= nil and table.find(def.slots, slots[1]) ~= nil
		end
		if Inventory.walk(person, same) or Inventory.walk(stash, same) then
			continue
		end
		local item = Inventory.new(id, newUid())
		item.issued = true
		if Inventory.put(person, item, { holder = person.uid, slot = slots[1] }) == nil then
			given += 1
		end
	end
	return given
end

-- Dresses the person; whatever has no place on them goes to the stash. Returns
-- what fits in neither.
function Kit.give(person: Item, stash: Item, newUid: Inventory.NewUid): { Item }
	local rifle = Inventory.new(Kit.GUN, newUid())
	rifle.parts = { magazine = magazine(newUid) }
	Gunsmith.factory(rifle, newUid)
	Gunsmith.swap(rifle, rifle.uid, "optic", Inventory.new(SIGHT, newUid()))
	local items: { Item } = { rifle }
	for _, id in WORN do
		table.insert(items, Inventory.new(id, newUid()))
	end
	for _ = 1, SPARE_MAGAZINES do
		table.insert(items, magazine(newUid))
	end
	for _ = 1, AMMO_STACKS do
		local stack = Inventory.new(AMMO, newUid())
		stack.count = 60
		table.insert(items, stack)
	end
	for _, id in MEDICAL do
		table.insert(items, Inventory.new(id, newUid()))
	end
	local left: { Item } = {}
	for _, item in items do
		Inventory.walk(item, function(inner)
			inner.issued = true
			return false
		end)
		local spot = Inventory.quickSpot(person, item)
		if spot == nil or Inventory.put(person, item, spot) ~= nil then
			local over = Inventory.add(stash, item)
			if over then
				table.insert(left, over)
			end
		end
	end
	return left
end

return Kit
