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

-- Where the next round comes from: the magazine, or the gun itself.
local function source(gunItem: Item): { string }?
	local mag = GunLoad.magazine(gunItem)
	return if mag then mag.rounds else gunItem.rounds
end

-- Pulls the next round into an empty chamber.
local function chamber(gunItem: Item)
	local rounds = source(gunItem)
	if gunItem.chamber == nil and rounds then
		gunItem.chamber = table.remove(rounds)
	end
end

-- Loose rounds you can reach in a hurry, for a gun loaded round by round.
local function loose(person: Item, gunItem: Item): { Item }
	local def = Items.get(gunItem.id)
	local holds = def and def.holds
	local found: { Item } = {}
	for _, holder in { person.parts and person.parts.rig or person, person } do
		for _, grid in holder.grids or {} do
			for _, placed in grid do
				local ammo = Items.get(placed.item.id)
				local fits = holds and ammo and ammo.ammo and ammo.ammo.caliber == holds.caliber
				if fits and table.find(found, placed.item) == nil then
					table.insert(found, placed.item)
				end
			end
		end
	end
	return found
end

-- Loads a gun the way it's found: `share` of what goes in it.
function GunLoad.fill(gunItem: Item, ammoId: string, share: number)
	local def = Items.get(gunItem.id)
	local holds = def and def.holds
	if holds then
		gunItem.rounds = table.create(math.ceil((holds.size + 1) * share), ammoId) -- one is for the chamber
		gunItem.chamber = nil
		chamber(gunItem)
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
	state.mag = #(source(gunItem) or {})
	state.chambered = gunItem.chamber ~= nil
	state.boltOpen = not state.chambered
	state.wear.condition = gunItem.durability or Wear.NEW
	if not state.chambered then
		state.wear.jammed = false -- someone took the stuck round out
	end
	for _, spare in GunLoad.spares(person, gunItem) do
		table.insert(state.spares, #(spare.rounds :: { string }))
	end
	for _, stack in loose(person, gunItem) do
		state.loose += Inventory.count(stack)
	end
	-- Moving things in your bag doesn't stop a reload, unless it took the magazines.
	if before and before.reload and (gun.inside or GunState.canReload(gun, state)) then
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
local function swap(person: Item, gunItem: Item): Item?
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

-- A loose round of the kind that is in there already, if there is one.
local function nextRound(person: Item, gunItem: Item): Item?
	local rounds: { string } = gunItem.rounds or {}
	local same = rounds[#rounds] or gunItem.chamber
	local pick: Item? = nil
	for _, stack in loose(person, gunItem) do
		if pick == nil or (stack.id == same and pick.id ~= same) then
			pick = stack
		end
	end
	return pick
end

local function insert(person: Item, gunItem: Item)
	local rounds: { string } = gunItem.rounds or {}
	local pick = nextRound(person, gunItem)
	if pick == nil then
		return
	end
	local left = Inventory.count(pick) - 1
	if left > 0 then
		pick.count = left
	else
		Inventory.remove(person, pick.uid)
	end
	table.insert(rounds, pick.id)
	gunItem.rounds = rounds
	chamber(gunItem)
end

-- The fullest clip that goes in.
local function nextClip(person: Item, gunItem: Item): Item?
	local def = Items.get(gunItem.id)
	local size = if def and def.holds then def.holds.size else 0
	local room = size - #(gunItem.rounds or {}) + (if gunItem.chamber then 0 else 1)
	local best: Item? = nil
	for _, clip in GunLoad.spares(person, gunItem) do
		local many = #(clip.rounds :: { string })
		if many <= room and (best == nil or many > #(best.rounds :: { string })) then
			best = clip
		end
	end
	return best
end

-- Pushes everything from a clip in. The empty clip stays where it was.
local function pushClip(person: Item, gunItem: Item)
	local rounds: { string } = gunItem.rounds or {}
	local best = nextClip(person, gunItem)
	if best then
		for _, id in best.rounds :: { string } do
			table.insert(rounds, id)
		end
		best.rounds = {}
		gunItem.rounds = rounds
		chamber(gunItem)
	end
end

-- What the hand has in it while it loads: a loose round or a clip.
function GunLoad.inHand(kind: GunTypes.ReloadKind, person: Item, gunItem: Item): Item?
	if kind == "clip" then
		return nextClip(person, gunItem)
	elseif kind == "open" then
		return nextClip(person, gunItem) or nextRound(person, gunItem)
	end
	return nextRound(person, gunItem)
end

-- Whether there is something to finish this step with.
function GunLoad.ready(kind: GunTypes.ReloadKind, person: Item, gunItem: Item): boolean
	if kind == "open" or kind == "openEmpty" or kind == "close" then
		return true
	end
	return if kind == "round" or kind == "first"
		then #loose(person, gunItem) > 0
		else #GunLoad.spares(person, gunItem) > 0
end

-- Does with the real items what a finished step of a reload did. Gives back a
-- magazine that had no place to go to.
function GunLoad.finish(kind: GunTypes.ReloadKind, person: Item, gunItem: Item): Item?
	if kind == "round" or kind == "first" then
		insert(person, gunItem)
	elseif kind == "clip" then
		pushClip(person, gunItem)
	elseif kind == "loaded" or kind == "empty" then
		return swap(person, gunItem)
	end
	return nil
end

return GunLoad
