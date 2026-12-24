--!strict
-- Ties a gun's state (how many rounds) to the real items (which rounds, in
-- which magazine). The item is the truth; the state is counted from it.
local GunState = require("../Guns/GunState")
local GunTypes = require("../Guns/Types")
local Inventory = require("../Inventory")
local Items = require("../Items")
local Types = require("../Items/Types")
local Wear = require("../Guns/Wear")

type Item = Types.Item

local GunLoad = {}

-- Magazines you can reach in a hurry: rig and pockets, not the backpack.
function GunLoad.spares(person: Item, gunItem: Item): { Item }
	local found: { Item } = {}
	for _, holder in { person.parts and person.parts.rig or person, person } do
		for _, grid in holder.grids or {} do
			for _, placed in grid do
				local def = Items.get(placed.item.id)
				local fits = def and def.magazine and table.find(def.magazine.fits, gunItem.id)
				if fits and #(placed.item.rounds or {}) > 0 and table.find(found, placed.item) == nil then
					table.insert(found, placed.item)
				end
			end
		end
	end
	return found
end

function GunLoad.magazine(gunItem: Item): Item?
	return gunItem.parts and gunItem.parts.magazine
end

-- Pulls the next round into an empty chamber.
local function chamber(gunItem: Item)
	local mag = GunLoad.magazine(gunItem)
	if gunItem.chamber == nil and mag and mag.rounds then
		gunItem.chamber = table.remove(mag.rounds)
	end
end

function GunLoad.state(
	gun: GunTypes.Gun,
	person: Item,
	gunItem: Item,
	before: GunState.State?
): GunState.State
	local state = GunState.new(gun, 0)
	if before then
		state.mode = before.mode
		state.nextShotAt = before.nextShotAt
		state.wear = before.wear
	end
	-- A magazine put in from the inventory screen: rack it as well.
	if before == nil or before.reload == nil then
		chamber(gunItem)
	end
	local mag = GunLoad.magazine(gunItem)
	state.mag = if mag then #(mag.rounds or {}) else 0
	state.chambered = gunItem.chamber ~= nil
	state.boltOpen = not state.chambered
	state.wear.condition = gunItem.durability or Wear.NEW
	if not state.chambered then
		state.wear.jammed = false -- someone took the stuck round out
	end
	for _, spare in GunLoad.spares(person, gunItem) do
		table.insert(state.spares, #(spare.rounds :: { string }))
	end
	-- Moving things in your bag doesn't stop a reload, unless it took the magazines.
	if before and before.reload and GunState.canReload(state) then
		state.reload = before.reload
	end
	return state
end

-- Takes the round in the chamber and brings up the next one.
function GunLoad.fire(gunItem: Item): Types.Def?
	local id = gunItem.chamber
	gunItem.chamber = nil
	chamber(gunItem)
	return if id then Items.get(id) else nil
end

-- Racks out a stuck round and brings up the next one. Gives back the stuck one.
function GunLoad.clear(gunItem: Item): string?
	local stuck = gunItem.chamber
	gunItem.chamber = nil
	chamber(gunItem)
	return stuck
end

-- Puts in the fullest spare. The old magazine goes where the new one was; if it
-- doesn't fit there or anywhere else it's handed back to be dropped.
function GunLoad.swap(person: Item, gunItem: Item): Item?
	local best: Item? = nil
	for _, spare in GunLoad.spares(person, gunItem) do
		if best == nil or #(spare.rounds :: { string }) > #(best.rounds :: { string }) then
			best = spare
		end
	end
	if best == nil then
		return nil
	end
	local place = Inventory.find(person, best.uid) :: Inventory.Place
	local placed = ((place.holder.grids :: any)[place.grid] :: { Types.Placed })[place.index :: number]
	Inventory.remove(person, best.uid)
	local old = GunLoad.magazine(gunItem)
	local parts: { [string]: Item } = gunItem.parts or {}
	parts.magazine = best
	gunItem.parts = parts
	chamber(gunItem)
	if old == nil then
		return nil
	end
	local back: Inventory.Target = {
		holder = place.holder.uid,
		grid = place.grid :: number,
		x = placed.x,
		y = placed.y,
		turned = placed.turned,
	}
	if Inventory.put(person, old, back) == nil then
		return nil
	end
	return Inventory.stow(person, old)
end

return GunLoad
