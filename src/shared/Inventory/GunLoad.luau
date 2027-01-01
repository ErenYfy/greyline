--!strict
-- Ties a gun's state (how many rounds) to the real items (which rounds, in
-- which magazine). The item is the truth; the state is counted from it.
local GunState = require("../Guns/GunState")
local GunTypes = require("../Guns/Types")
local Inventory = require("../Inventory")
local Items = require("../Items")
local Loading = require("../Guns/Loading")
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

local heaviest: { [string]: number } = {} -- kg of a round, by caliber

local function round(caliber: string): number
	if heaviest[caliber] == nil then
		heaviest[caliber] = 0
		for _, def in Items.list do
			if def.ammo and def.ammo.caliber == caliber then
				heaviest[caliber] = math.max(heaviest[caliber], def.weight)
			end
		end
	end
	return heaviest[caliber]
end

-- How much longer this magazine takes to put in than the gun's usual one. Full
-- ones are counted, so it doesn't change while the gun is fired.
function GunLoad.heft(gun: GunTypes.Gun, magazine: Item?): number
	local def = if magazine then Items.get(magazine.id) else nil
	if def == nil or def.magazine == nil or gun.usualLoad == nil then
		return 1
	end
	local kg = def.weight + def.magazine.size * round(def.magazine.caliber)
	return Loading.heft(kg, def.size.w, gun.usualLoad)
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

-- Why the reload key does nothing, as far as that helps. Nil when the gun is as full
-- as it gets, or can be loaded.
function GunLoad.lacks(person: Item, gunItem: Item): string?
	local def = Items.get(gunItem.id)
	if def == nil or def.gun == nil then
		return nil
	elseif def.holds then
		local full = #(gunItem.rounds or {}) >= def.holds.size
		return if not full
				and #loose(person, gunItem) == 0
				and #GunLoad.spares(person, gunItem) == 0
			then "No rounds in reach for this gun"
			else nil
	end
	local mag = GunLoad.magazine(gunItem)
	local inside = if mag then #(mag.rounds or {}) else 0
	local most, far, rounds = 0, false, false
	for _, spare in GunLoad.spares(person, gunItem) do
		most = math.max(most, #(spare.rounds or {}))
	end
	if most > 0 then
		return if most <= inside then "Your other magazines aren't fuller" else nil
	end
	local taken: { [string]: boolean } = {}
	for _, one in Items.list do
		if one.magazine and table.find(one.magazine.fits, gunItem.id) then
			taken[one.magazine.caliber] = true
		end
	end
	Inventory.walk(person, function(item)
		local other = Items.get(item.id)
		local magazine = other and other.magazine
		if magazine and item ~= mag and table.find(magazine.fits, gunItem.id) then
			far = far or #(item.rounds or {}) > 0
		elseif other and other.ammo then
			rounds = rounds or taken[other.ammo.caliber] == true
		end
		return false
	end)
	if mag and mag.rounds and Items.get(mag.id) and inside >= (Items.get(mag.id) :: any).magazine.size then
		return nil
	end
	return if far
		then "The full magazines are in your backpack"
		elseif rounds then "No loaded magazine left. You have loose rounds"
		else "No loaded magazine left"
end

-- Whether all there is to load it with lies in the backpack, where no reload gets it from.
function GunLoad.packed(person: Item, gunItem: Item): boolean
	local pack = person.parts and person.parts.backpack
	local def = Items.get(gunItem.id)
	local holds = def and def.holds
	if pack == nil or #GunLoad.spares(person, gunItem) > 0 or #loose(person, gunItem) > 0 then
		return false
	end
	return Inventory.walk(pack, function(item)
		local other = Items.get(item.id)
		if other == nil then
			return false
		elseif other.magazine then
			return #(item.rounds or {}) > 0 and table.find(other.magazine.fits, gunItem.id) ~= nil
		end
		return holds ~= nil and other.ammo ~= nil and other.ammo.caliber == holds.caliber
	end)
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
		state.skill = before.skill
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
		state.wear.jammed = nil -- someone took the stuck round out
	end
	for _, spare in GunLoad.spares(person, gunItem) do
		table.insert(state.spares, #(spare.rounds :: { string }))
		table.insert(state.hefts, GunLoad.heft(gun, spare))
	end
	state.heft = GunLoad.heft(gun, GunLoad.magazine(gunItem))
	for _, stack in loose(person, gunItem) do
		state.loose += Inventory.count(stack)
	end
	-- Moving things in your bag doesn't stop a reload, unless it took the magazines
	-- or put in a heavier one than the hand set out for.
	local going = before and before.reload
	if going and (gun.inside or GunState.canReload(gun, state)) then
		local changes = going.kind == "loaded" or going.kind == "empty" or going.kind == "fast"
		if gun.inside or not changes or going.heft == nil or going.heft == GunState.nextHeft(state) then
			state.reload = going
		end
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

-- Clears a jam and brings up the next round. Gives back those that fell out.
function GunLoad.clear(gunItem: Item, kind: string): { string }
	local out: { string } = {}
	for _ = 1, Wear.lost(kind) or 0 do
		if gunItem.chamber then
			table.insert(out, gunItem.chamber)
		end
		gunItem.chamber = nil
		chamber(gunItem)
	end
	return out
end

-- Puts in the fullest spare. The old magazine goes where the new one was; if it
-- doesn't fit there or anywhere else, or was let go, it's handed back to be dropped.
local function swap(person: Item, gunItem: Item, letGo: boolean): Item?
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
	if old == nil or letGo then
		return old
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
	elseif kind == "loaded" or kind == "empty" or kind == "fast" then
		return swap(person, gunItem, kind == "fast")
	end
	return nil
end

return GunLoad
