--!strict
-- What a player with no gun at all gets, so nobody is ever stuck with nothing.
local Gunsmith = require("../Gunsmith")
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

function Kit.needed(person: Item, stash: Item): boolean
	local function gun(item: Item): boolean
		local def = Items.get(item.id)
		return def ~= nil and def.gun ~= nil
	end
	return not Inventory.walk(person, gun) and not Inventory.walk(stash, gun)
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
