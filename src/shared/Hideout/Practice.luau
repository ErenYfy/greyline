--!strict
-- The shooting range: which of your guns you can try, and rounds that never run
-- out. What you shoot with is a copy, so nothing you own is used up or worn.
local GunLoad = require("../Inventory/GunLoad")
local GunState = require("../Guns/GunState")
local GunTypes = require("../Guns/Types")
local Gunsmith = require("../Gunsmith")
local Inventory = require("../Inventory")
local Items = require("../Items")
local LootRoll = require("../Inventory/LootRoll")
local Place = require("./Place")

type Item = Items.Item

local Practice = {}

local SPARES = 2 -- there is always another magazine
local LOOSE = 50

-- Every gun you own that has all it needs to fire: what you wear comes first.
function Practice.guns(person: Item?, stash: Item?): { Item }
	local found: { Item } = {}
	for _, root in { person or false, stash or false } :: { any } do
		if root then
			Inventory.walk(root, function(item)
				local def = Items.get(item.id)
				if def and def.gun and Gunsmith.gun(item) then
					table.insert(found, item)
				end
				return false
			end)
		end
	end
	return found
end

-- The same gun, full, clean and as good as new.
function Practice.copy(item: Item, newUid: Inventory.NewUid): Item
	local copy = Inventory.copy(item)
	copy.durability = nil
	local def = Items.get(item.id)
	local round = if def and def.holds then LootRoll.roundFor(def.holds.caliber) else nil
	if round then
		GunLoad.fill(copy, round.id, 1)
	elseif GunLoad.magazine(copy) == nil then
		local mag = LootRoll.magazineFor(item.id)
		if mag then
			copy.parts = copy.parts or {}
			(copy.parts :: { [string]: Item }).magazine = Inventory.new(mag.id, newUid())
		end
	end
	return copy
end

-- Keeps the pouches full.
function Practice.refill(gun: GunTypes.Gun, state: GunState.State)
	while #state.spares < SPARES do
		table.insert(state.spares, gun.magSize)
	end
	for i in state.spares do
		state.spares[i] = gun.magSize
	end
	state.loose = LOOSE
	state.wear.condition = 100
end

-- Whether this is behind the benches of the range.
function Practice.at(x: number, z: number): boolean
	return x > Place.RANGE.from and x < Place.RANGE.from + 10 and math.abs(z) < Place.RANGE.z
end

return Practice
