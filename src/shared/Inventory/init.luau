--!strict
-- Every inventory rule: where things fit, and what happens when they move.
-- Pure: no Roblox services. The server runs it for real and the client runs it
-- to show what is possible before asking.
--
-- Each action checks everything first and changes things only when it can finish.
-- It returns nil when it worked, or the reason it didn't.
local Gunsmith = require("./Gunsmith")
local Grown = require("@self/Grown")
local Items = require("./Items")
local Roots = require("@self/Roots")
local Types = require("./Items/Types")
local WearRules = require("./Wear/Rules")

type Item = Types.Item
type Placed = Types.Placed

export type Problem =
	"gone" -- the item or bag isn't there any more
	| "space"
	| "grow" -- a gun would get bigger with it, and there is no room around it
	| "slot" -- can't be worn there
	| "inside" -- a bag can't go inside itself
	| "armor" -- an armored rig and body armor don't go together
	| "clash" -- two worn things are in each other's way
	| "kind" -- this case is for other things
	| "home" -- full cases stay in the stash
	| "count"
	| "caliber"
	| "full"
	| Gunsmith.Problem -- gun parts

export type Target =
	{ holder: string, slot: Types.Slot }
	| { holder: string, grid: number, x: number, y: number, turned: boolean }

-- Where an item is right now.
export type Place = {
	item: Item,
	holder: Item,
	slot: string?,
	grid: number?,
	index: number?, -- in the grid's list
}

export type NewUid = () -> string

local Inventory = {}

local function space(item: Item): Roots.Space
	local root = Roots[item.id]
	if root then
		return root
	end
	local def = Items.get(item.id)
	return { slots = def and def.partSlots or {}, grids = def and def.grids or {} }
end

function Inventory.new(id: string, uid: string): Item
	local item: Item = { uid = uid, id = id }
	local grids = space(item).grids
	if #grids > 0 then
		local inside: { { Placed } } = {}
		for i = 1, #grids do
			inside[i] = {}
		end
		item.grids = inside
	end
	local def = Items.get(id)
	if def then
		if def.stack > 1 then
			item.count = 1
		end
		if def.magazine or def.holds then
			item.rounds = {}
		end
		if def.armor then
			item.durability = def.armor.durability
		end
		if def.medical then
			item.uses = def.medical.heals or def.medical.uses
		elseif def.key then
			item.uses = def.key.uses
		end
	else
		assert(Roots[id], `no item {id}`)
	end
	return item
end

-- Calls visit for the item and everything inside it. Return true to stop.
function Inventory.walk(item: Item, visit: (item: Item) -> boolean?): boolean
	if visit(item) then
		return true
	end
	for _, part in item.parts or {} do
		if Inventory.walk(part, visit) then
			return true
		end
	end
	for _, grid in item.grids or {} do
		for _, placed in grid do
			if Inventory.walk(placed.item, visit) then
				return true
			end
		end
	end
	return false
end

function Inventory.contains(item: Item, uid: string): boolean
	return Inventory.walk(item, function(inner)
		return inner.uid == uid
	end)
end

function Inventory.find(root: Item, uid: string): Place?
	local found: Place? = nil
	Inventory.walk(root, function(holder)
		local parts: { [string]: Item } = holder.parts or {}
		for slot, part in parts do
			if part.uid == uid then
				found = { item = part, holder = holder, slot = slot } :: Place
				return true
			end
		end
		local grids: { { Placed } } = holder.grids or {}
		for g, grid in grids do
			for i, placed in grid do
				if placed.item.uid == uid then
					found = { item = placed.item, holder = holder, grid = g, index = i } :: Place
					return true
				end
			end
		end
		return false
	end)
	return found
end

-- The holder itself may be the root.
function Inventory.holder(root: Item, uid: string): Item?
	if root.uid == uid then
		return root
	end
	local place = Inventory.find(root, uid)
	return place and place.item
end

function Inventory.size(item: Item, turned: boolean): (number, number)
	local def = assert(Items.get(item.id), `no item {item.id}`)
	local longer, higher = Grown.by(item)
	local w, h = def.size.w + longer, def.size.h + higher
	if turned then
		return h, w
	end
	return w, h
end

function Inventory.count(item: Item): number
	return item.count or 1
end

-- What it costs new, with everything on and in it.
function Inventory.price(item: Item): number
	local total = 0
	Inventory.walk(item, function(inner)
		local def = Items.get(inner.id)
		total += if def then def.price * Inventory.count(inner) else 0
		return false
	end)
	return total
end

-- kg, with everything inside.
function Inventory.weight(item: Item): number
	local total = 0
	Inventory.walk(item, function(inner)
		local def = Items.get(inner.id)
		if def then
			total += def.weight * Inventory.count(inner)
		end
		local rounds = inner.rounds or {}
		for _, id in rounds do
			local round = Items.get(id)
			total += if round then round.weight else 0
		end
		if inner.chamber then
			local round = Items.get(inner.chamber)
			total += if round then round.weight else 0
		end
		return false
	end)
	return total
end

-- What lies under a rectangle, leaving out one item (the one being moved).
local function under(grid: { Placed }, x: number, y: number, w: number, h: number, skip: string?): { Placed }
	local found = {}
	for _, placed in grid do
		if placed.item.uid ~= skip then
			local pw, ph = Inventory.size(placed.item, placed.turned)
			if x < placed.x + pw and placed.x < x + w and y < placed.y + ph and placed.y < y + h then
				table.insert(found, placed)
			end
		end
	end
	return found
end

-- Whether something may go into a case. Anything goes into other holders.
function Inventory.kept(holder: Item, item: Item): boolean
	local into, def = Items.get(holder.id), Items.get(item.id)
	local keeps = into and into.keeps
	if keeps == nil or def == nil then
		return true
	elseif def.keeps then
		return false
	end
	for _, kind in keeps do
		if kind == "any" or (def :: any)[kind] ~= nil or def.goods == kind then
			return true
		end
	end
	return false
end

-- Whether this is somebody's own stash in the lobby, of whatever level. What
-- lies hidden in a raid has a name like it, but isn't one.
function Inventory.home(root: Item): boolean
	return string.sub(root.id, 1, 6) == "@stash" and root.id ~= "@stash_ground"
end

-- Whether a case with something in it would leave the stash.
function Inventory.leavesHome(root: Item, holder: Item, item: Item): boolean
	-- A root that is a thing itself is only looked at from the inside.
	if Inventory.home(root) or string.sub(root.id, 1, 1) ~= "@" then
		return false
	end
	local function big(inner: Item): boolean
		local def = Items.get(inner.id)
		return def ~= nil and def.keeps ~= nil and not def.carry
	end
	return big(holder)
		or Inventory.walk(item, function(inner)
			local grids: { { Placed } } = inner.grids or {}
			return big(inner) and grids[1] ~= nil and #grids[1] > 0
		end)
end

local function whole(n: number): boolean
	return n % 1 == 0 -- not for NaN and infinity either
end

local function checkGrid(
	holder: Item,
	grid: number,
	item: Item,
	x: number,
	y: number,
	turned: boolean,
	skip: string?
): Problem?
	local shape = space(holder).grids[grid]
	local inside = holder.grids and holder.grids[grid]
	if shape == nil or inside == nil then
		return "gone"
	elseif not Inventory.kept(holder, item) then
		return "kind"
	end
	local w, h = Inventory.size(item, turned)
	-- Cells count from 0.
	if not whole(x) or not whole(y) or x < 0 or y < 0 or x + w > shape.w or y + h > shape.h then
		return "space"
	end
	return if #under(inside, x, y, w, h, skip) > 0 then "space" else nil
end

-- The gun that a part's place is on, somewhere inside root.
local function gunWith(root: Item, holder: string): Item?
	local found: Item? = nil
	Inventory.walk(root, function(item)
		if Gunsmith.moddable(item.id) and Inventory.contains(item, holder) then
			found = item
			return true
		end
		return false
	end)
	return found
end

-- Whether a gun as it is now has the cells it needs where it lies. `skip` is
-- something on its way out of there.
local function tooBig(root: Item, gun: Item, skip: string?): boolean
	local place = Inventory.find(root, gun.uid)
	if place == nil or place.grid == nil then
		return false -- on somebody, or on the rack
	end
	local grid = (place.holder.grids :: { { Placed } })[place.grid]
	local at = grid[place.index :: number]
	local shape = space(place.holder).grids[place.grid]
	local w, h = Inventory.size(gun, at.turned)
	if at.x + w > shape.w or at.y + h > shape.h then
		return true
	end
	for _, other in under(grid, at.x, at.y, w, h, gun.uid) do
		if other.item.uid ~= skip then
			return true
		end
	end
	return false
end

Inventory.tooBig = tooBig

-- The same for a gun that gets this part.
local function outgrows(root: Item, gun: Item, holder: string, slot: string, item: Item): boolean
	if not (Grown.long(item.id) or item.parts or slot == "magazine") then
		return false
	end
	local place = Inventory.find(root, gun.uid)
	if place == nil or place.grid == nil then
		return false
	end
	-- Tried on a copy: only what is on the gun matters.
	local grid = (place.holder.grids :: { { Placed } })[place.grid]
	local at = grid[place.index :: number]
	local trial = Inventory.copy(gun)
	Gunsmith.swap(trial, holder, slot, Inventory.copy(item))
	at.item = trial
	local result = tooBig(root, trial, item.uid)
	at.item = gun
	return result
end

-- Ids of everything worn on the body and fitted to it, leaving out one item.
local function wornIds(worn: { [string]: Item }, skip: string, into: { string })
	for _, item in worn do
		if item.uid ~= skip then
			table.insert(into, item.id)
			wornIds(item.parts or {}, skip, into)
		end
	end
end

local function clashes(person: Item, item: Item): boolean
	local worn, new = {}, { item.id }
	wornIds(person.parts or {}, item.uid, worn)
	wornIds(item.parts or {}, item.uid, new)
	for _, id in new do
		if WearRules.clash(worn, id) then
			return true
		end
	end
	return false
end

-- Small places on the soldier for things that should come home whatever happens:
-- quest tools and surgery kits. What may go in says `special` in its Def.
local SPECIAL: { Types.Slot } = { "special1", "special2", "special3" }
Inventory.SPECIAL = SPECIAL
-- Never lost, and never on a body for others to take.
local KEPT: { Types.Slot } = { "secure", "melee", "armband", table.unpack(SPECIAL) }
Inventory.KEPT = KEPT

-- `root` is the whole inventory the holder is in.
local function checkSlot(root: Item, holder: Item, slot: Types.Slot, item: Item, skip: string?): Problem?
	local def = Items.get(item.id)
	if def == nil then
		return "slot"
	end
	local gun = if def.part then gunWith(root, holder.uid) else nil
	if gun then
		local problem = Gunsmith.check(gun, holder.uid, slot, item)
		if problem then
			return problem
		elseif outgrows(root, gun, holder.uid, slot, item) then
			return "grow"
		end
	elseif slot == "magazine" then
		if def.magazine == nil or table.find(def.magazine.fits, holder.id) == nil then
			return "slot"
		end
	elseif table.find(space(holder).slots, slot) == nil then
		return "slot"
	elseif not (def.special and table.find(SPECIAL, slot)) and table.find(def.slots, slot) == nil then
		return "slot"
	elseif def.fits and table.find(def.fits, holder.id) == nil then
		return "slot"
	elseif slot == "tag" and (holder.parts == nil or holder.parts.tag ~= item) then
		return "slot" -- nobody wears somebody else's
	end
	local worn: { [string]: Item } = holder.parts or {}
	if worn[slot] and worn[slot].uid ~= skip then
		return "space"
	end
	-- A plate carrier is a rig with armor in it.
	if def.armor and (slot == "rig" or slot == "armor") then
		local other = worn[if slot == "rig" then "armor" else "rig"]
		local otherDef = other and other.uid ~= skip and Items.get(other.id)
		if otherDef and otherDef.armor then
			return "armor"
		end
	end
	return if root.id == "@person" and clashes(root, item) then "clash" else nil
end

-- Whether this can come out of where it is. Things on a gun may hold up others.
local function stuck(root: Item, place: Place): Problem?
	local def = Items.get(place.item.id)
	local gun = if place.slot and def and def.part then gunWith(root, place.holder.uid) else nil
	return if gun then Gunsmith.check(gun, place.holder.uid, place.slot :: string, nil) else nil
end

local function take(root: Item, place: Place)
	local def = Items.get(place.item.id)
	local gun = if place.slot and def and def.part then gunWith(root, place.holder.uid) else nil
	if gun then
		Gunsmith.swap(gun, place.holder.uid, place.slot :: string, nil)
	elseif place.slot then
		(place.holder.parts :: any)[place.slot] = nil
	else
		table.remove((place.holder.grids :: any)[place.grid], place.index)
	end
end

-- Puts a loose item somewhere. Not for items that are already in an inventory.
function Inventory.put(root: Item, item: Item, target: Target): Problem?
	local holder = Inventory.holder(root, target.holder)
	if holder == nil then
		return "gone"
	elseif Inventory.leavesHome(root, holder, item) then
		return "home"
	end
	if (target :: any).slot then
		local slot = (target :: any).slot :: Types.Slot
		local problem = checkSlot(root, holder, slot, item, nil)
		if problem then
			return problem
		end
		local gun = gunWith(root, holder.uid)
		if gun and gun ~= item then
			local _, why = Gunsmith.swap(gun, holder.uid, slot, item)
			return why
		end
		local parts: { [string]: Item } = holder.parts or {}
		parts[slot] = item
		holder.parts = parts
		return nil
	end
	local at = target :: { grid: number, x: number, y: number, turned: boolean }
	local problem = checkGrid(holder, at.grid, item, at.x, at.y, at.turned, nil)
	if problem then
		return problem
	end
	table.insert(
		(holder.grids :: { { Placed } })[at.grid],
		{ x = at.x, y = at.y, turned = at.turned, item = item }
	)
	return nil
end

-- Moves an item, or part of a stack. `from` and `to` may be the same root.
function Inventory.move(
	from: Item,
	uid: string,
	to: Item,
	target: Target,
	count: number?,
	newUid: NewUid
): Problem?
	local place = Inventory.find(from, uid)
	local holder = Inventory.holder(to, target.holder)
	if place == nil or holder == nil then
		return "gone"
	end
	local item = place.item
	if Inventory.contains(item, target.holder) then
		return "inside"
	end
	local all = Inventory.count(item)
	local amount = count or all
	if not whole(amount) or amount < 1 or amount > all then
		return "count"
	end
	local split = amount < all
	-- A split leaves the old stack where it is, so its cells stay taken.
	local skip = if split then nil else uid
	local problem = stuck(from, place)
	if problem then
		return problem
	elseif Inventory.leavesHome(to, holder, item) then
		return "home"
	elseif (target :: any).slot then
		problem = checkSlot(to, holder, (target :: any).slot, item, skip)
	else
		local at = target :: { grid: number, x: number, y: number, turned: boolean }
		problem = checkGrid(holder, at.grid, item, at.x, at.y, at.turned, skip)
	end
	if problem then
		return problem
	end
	local moving = item
	if split then
		moving = table.clone(item)
		moving.uid = newUid()
		moving.count = amount
		item.count = all - amount
	else
		take(from, place)
	end
	assert(Inventory.put(to, moving, target) == nil, "a checked move failed")
	return nil
end

local function mergeable(a: Item, b: Item): boolean
	local def = Items.get(a.id)
	return def ~= nil and def.stack > 1 and a.id == b.id and a.uid ~= b.uid and a.issued == b.issued
end

-- Tops up one stack from another, as far as it goes.
function Inventory.merge(from: Item, uid: string, to: Item, ontoUid: string, count: number?): Problem?
	local place, onto = Inventory.find(from, uid), Inventory.find(to, ontoUid)
	if place == nil or onto == nil then
		return "gone"
	end
	if not mergeable(place.item, onto.item) then
		return "space"
	end
	local all = Inventory.count(place.item)
	local wanted = count or all
	if not whole(wanted) or wanted < 1 or wanted > all then
		return "count"
	end
	local def = Items.get(place.item.id) :: Types.Def
	local amount = math.min(wanted, def.stack - Inventory.count(onto.item))
	if amount <= 0 then
		return "full"
	end
	onto.item.count = Inventory.count(onto.item) + amount
	-- A mixed stack only counts as found in the raid when all of it was.
	onto.item.found = if onto.item.found and place.item.found then true else nil
	if amount == all then
		take(from, place)
	else
		place.item.count = all - amount
	end
	return nil
end

-- The first free place inside a holder, or nil when it's full.
function Inventory.spot(holder: Item, item: Item, skip: string?): Target?
	for g, shape in space(holder).grids do
		for _, turned in { false, true } do
			local w, h = Inventory.size(item, turned)
			if not (turned and w == h) then
				for y = 0, shape.h - h do
					for x = 0, shape.w - w do
						if checkGrid(holder, g, item, x, y, turned, skip) == nil then
							return { holder = holder.uid, grid = g, x = x, y = y, turned = turned }
						end
					end
				end
			end
		end
	end
	return nil
end

-- Where a person would put something without thinking: worn if that slot is
-- free, on the helmet if it is a part for it, then rig, pockets, backpack.
function Inventory.quickSpot(person: Item, item: Item): Target?
	local def = Items.get(item.id)
	for _, slot in if def == nil then {} elseif def.special then SPECIAL else def.slots do
		if checkSlot(person, person, slot, item, item.uid) == nil then
			return { holder = person.uid, slot = slot } :: Target
		end
	end
	local worn: { [string]: Item } = person.parts or {}
	local helmet: Item? = worn.helmet
	if def and def.fits and helmet then
		local spot: Target? = nil
		Inventory.walk(helmet, function(host)
			for _, slot in def.slots do
				if checkSlot(person, host, slot, item, item.uid) == nil then
					spot = { holder = host.uid, slot = slot } :: Target
				end
			end
			return spot ~= nil
		end)
		if spot then
			return spot
		end
	end
	for _, holder in { worn.rig or person, person, worn.backpack or person } do
		if not Inventory.contains(item, holder.uid) then
			local found = Inventory.spot(holder, item, item.uid)
			if found then
				return found
			end
		end
	end
	return nil
end

-- A quick move, without saying where: into stacks of the same kind first, then
-- where a person would put it or to the first free place. When only a part of a
-- stack fits, the rest stays where it is.
function Inventory.send(from: Item, uid: string, to: Item): Problem?
	local place = Inventory.find(from, uid)
	if place == nil then
		return "gone"
	end
	local item, some = place.item, false
	local def = Items.get(item.id)
	if def and def.stack > 1 then
		local worn: { [string]: Item } = to.parts or {}
		for _, holder in if to.id == "@person" then { worn.rig or to, to, worn.backpack or to } else { to } do
			for _, grid in holder.grids or {} do
				for _, placed in table.clone(grid) do
					local there = placed.item
					-- What was found in a raid stays apart: only that can go on the market.
					if
						there.id == item.id
						and there.found == item.found
						and Inventory.count(there) < def.stack
					then
						if Inventory.merge(from, uid, to, there.uid) == nil then
							some = true
							if Inventory.find(from, uid) == nil then
								return nil
							end
						end
					end
				end
			end
		end
	end
	local spot = if to.id == "@person" then Inventory.quickSpot(to, item) else Inventory.spot(to, item)
	local problem: Problem? = if spot == nil
		then "space"
		else Inventory.move(from, uid, to, spot, nil, function()
			return uid
		end)
	return if some then nil else problem
end

-- Whether nothing lies in it.
function Inventory.bare(bag: Item): boolean
	for _, grid in bag.grids or {} do
		if #grid > 0 then
			return false
		end
	end
	return true
end

-- Everything in a bag to wherever it fits, the biggest first. How many things stayed.
function Inventory.empty(from: Item, uid: string, to: Item): number
	local bag = Inventory.holder(from, uid)
	local all: { Item } = {}
	for _, grid in if bag then bag.grids or {} else {} do
		for _, placed in grid do
			table.insert(all, placed.item)
		end
	end
	local function cells(item: Item): number
		local w, h = Inventory.size(item, false)
		return w * h
	end
	table.sort(all, function(a: Item, b: Item): boolean
		local first, second = cells(a), cells(b)
		return if first == second then a.uid < b.uid else first > second
	end)
	local stayed = 0
	for _, item in all do
		stayed += if Inventory.send(from, item.uid, to) then 1 else 0
	end
	return stayed
end

-- Puts something on in the place of what is worn there. The old thing goes where
-- the new one was, or else to the next free place there.
function Inventory.swap(from: Item, uid: string, to: Item, holder: string, slot: Types.Slot): Problem?
	local function go(source: Item, target: Item): Problem?
		local place, on = Inventory.find(source, uid), Inventory.holder(target, holder)
		local old = on and on.parts and on.parts[slot]
		if place == nil or on == nil or old == nil or old.uid == uid then
			return "gone"
		elseif Inventory.contains(place.item, holder) then
			return "inside"
		end
		local problem: Problem? = stuck(source, place)
		if problem == nil then
			problem = stuck(target, { item = old, holder = on, slot = slot })
		end
		if problem then
			return problem
		end
		local back: Target = if place.slot
			then { holder = place.holder.uid, slot = place.slot :: Types.Slot }
			else { holder = place.holder.uid, grid = place.grid :: number, x = 0, y = 0, turned = false }
		if place.grid then
			local lay = ((place.holder.grids :: { { Placed } })[place.grid])[place.index :: number]
			local at = back :: { x: number, y: number, turned: boolean }
			at.x, at.y, at.turned = lay.x, lay.y, lay.turned
		end
		take(source, place)
		take(target, { item = old, holder = on, slot = slot })
		problem = Inventory.put(target, place.item, { holder = holder, slot = slot })
		if problem then
			return problem
		elseif Inventory.put(source, old, back) == nil then
			return nil
		elseif place.grid then
			local at = back :: { turned: boolean }
			at.turned = not at.turned
			if Inventory.put(source, old, back) == nil then
				return nil
			end
		end
		local left = if source.id == "@person"
			then Inventory.stow(source, old)
			else Inventory.add(source, old)
		return if left then "space" else nil
	end
	-- Tried on a copy first, so nothing is half done.
	local trial = Inventory.copy(from)
	return go(trial, if from == to then trial else Inventory.copy(to)) or go(from, to)
end

-- Takes the top round out of a magazine and puts it with the others here.
function Inventory.pressOut(root: Item, magazine: string, newUid: NewUid): Problem?
	local place = Inventory.find(root, magazine)
	if place == nil or place.item.rounds == nil then
		return "gone"
	end
	local round, problem = Inventory.unloadMagazine(root, magazine, newUid, 1)
	if round == nil then
		return problem
	end
	if Inventory.stow(root, round) then
		-- No room: it goes back in.
		table.insert(place.item.rounds, round.id)
		if round.issued then
			place.item.freeRounds = Inventory.freeRounds(place.item) + 1
		end
		return "space"
	end
	return nil
end

-- Puts a new item into a holder, filling stacks first. What doesn't fit comes
-- back, so the caller has to decide about it. Nothing disappears.
function Inventory.add(holder: Item, item: Item): Item?
	local def = Items.get(item.id)
	if def and def.stack > 1 then
		for _, grid in holder.grids or {} do
			for _, placed in grid do
				local there = placed.item
				local same = there.id == item.id and there.found == item.found and there.issued == item.issued
				local amount = math.min(Inventory.count(item), def.stack - Inventory.count(there))
				if same and amount > 0 then
					there.count = Inventory.count(there) + amount
					item.count = Inventory.count(item) - amount
					if item.count == 0 then
						return nil
					end
				end
			end
		end
	end
	local spot = Inventory.spot(holder, item)
	if spot == nil or Inventory.put(holder, item, spot) ~= nil then
		return item
	end
	return nil
end

-- Puts a new item on a person: rig, pockets, then backpack.
function Inventory.stow(person: Item, item: Item): Item?
	local worn: { [string]: Item } = person.parts or {}
	local left: Item? = item
	for _, holder in { worn.rig or person, person, worn.backpack or person } do
		if left then
			left = Inventory.add(holder, left)
		end
	end
	return left
end

-- Takes an item out for good and hands it over (drop, sell, use up).
function Inventory.remove(root: Item, uid: string): Item?
	local place = Inventory.find(root, uid)
	if place == nil or stuck(root, place) then
		return nil
	end
	take(root, place)
	return place.item
end

-- Rounds of the free start kit in a magazine. Fired rounds aren't told apart, so
-- the free ones count as the last to go.
function Inventory.freeRounds(mag: Item): number
	return math.min(mag.freeRounds or 0, #(mag.rounds or {}))
end

local function setFree(mag: Item, count: number)
	mag.freeRounds = if count > 0 then count else nil
end

-- Presses rounds from a stack into a magazine. The stack may lie somewhere else.
function Inventory.loadMagazine(
	root: Item,
	magazine: string,
	ammo: string,
	count: number,
	from: Item?
): Problem?
	local other = from or root
	local mag, stack = Inventory.find(root, magazine), Inventory.find(other, ammo)
	if mag == nil or stack == nil then
		return "gone"
	end
	local magDef, ammoDef = Items.get(mag.item.id), Items.get(stack.item.id)
	local takes = magDef and (magDef.magazine or magDef.holds)
	if takes == nil or ammoDef == nil or ammoDef.ammo == nil then
		return "caliber"
	end
	if takes.caliber ~= ammoDef.ammo.caliber then
		return "caliber"
	end
	local have = Inventory.count(stack.item)
	if not whole(count) or count < 1 or count > have then
		return "count"
	end
	local rounds: { string } = mag.item.rounds or {}
	if #rounds + count > takes.size then
		return "full"
	end
	setFree(mag.item, Inventory.freeRounds(mag.item) + (if stack.item.issued then count else 0))
	for _ = 1, count do
		table.insert(rounds, stack.item.id)
	end
	mag.item.rounds = rounds
	if count == have then
		take(other, stack)
	else
		stack.item.count = have - count
	end
	return nil
end

-- Takes the top rounds of one kind out of a magazine and gives them back as a
-- loose stack that still has to be put somewhere. Free rounds come out first, in
-- a stack of their own.
function Inventory.unloadMagazine(
	root: Item,
	magazine: string,
	newUid: NewUid,
	most: number?
): (Item?, Problem?)
	local mag = Inventory.find(root, magazine)
	local rounds = mag and mag.item.rounds
	if rounds == nil or #rounds == 0 then
		return nil, "gone"
	end
	local id = rounds[#rounds]
	local def = Items.get(id)
	if def == nil then
		return nil, "gone"
	end
	local item = (mag :: Place).item
	local free = Inventory.freeRounds(item)
	most = math.min(def.stack, most or math.huge, if free > 0 then free else math.huge)
	local amount = 0
	while rounds[#rounds] == id and amount < most :: number do
		table.remove(rounds)
		amount += 1
	end
	local stack = Inventory.new(id, newUid())
	stack.count = amount
	if free > 0 then
		stack.issued = true
	end
	setFree(item, free - (if free > 0 then amount else 0))
	return stack, nil
end

-- Puts a part on a gun and the old one where the new one was, or takes a part
-- off with no uid. `from` is where parts come from and go to: a stash or a person.
function Inventory.fit(from: Item, uid: string?, to: Item, holder: string, slot: string): Problem?
	local function go(source: Item, target: Item): Problem?
		local gun = gunWith(target, holder)
		if gun == nil then
			return "gone"
		end
		local place = if uid then Inventory.find(source, uid) else nil
		local home: Types.Placed? = nil
		if uid then
			local def = place and Items.get(place.item.id)
			if place == nil or Inventory.contains(place.item, holder) then
				return "gone"
			elseif def == nil or def.part == nil then
				return "slot"
			end
			local problem: Problem? = stuck(source, place)
			if problem == nil then
				problem = Gunsmith.check(gun, holder, slot, place.item)
			end
			if problem then
				return problem
			end
			if place.grid then
				home = ((place.holder.grids :: { { Placed } })[place.grid])[place.index :: number]
			end
			take(source, place)
		end
		local old, problem = Gunsmith.swap(gun, holder, slot, place and place.item)
		if problem then
			return problem
		elseif tooBig(target, gun) then
			return "grow"
		elseif old == nil then
			return if uid then nil else "gone"
		end
		if place and home and place.grid then
			local back: Target = {
				holder = place.holder.uid,
				grid = place.grid,
				x = home.x,
				y = home.y,
				turned = home.turned,
			}
			if Inventory.put(source, old, back) == nil then
				return nil
			end
		end
		local left = if source.id == "@person"
			then Inventory.stow(source, old)
			else Inventory.add(source, old)
		return if left then "space" else nil
	end
	-- Tried on a copy first, so nothing is half done.
	local trial = Inventory.copy(from)
	local problem = go(trial, if from == to then trial else Inventory.copy(to))
	if problem then
		return problem
	end
	return go(from, to)
end

-- Opens a closed box: what was in it lies in its place and next to it.
function Inventory.unpack(root: Item, uid: string, newUid: NewUid): Problem?
	local function go(from: Item): Problem?
		local place = Inventory.find(from, uid)
		local def = place and Items.get(place.item.id)
		if place == nil or def == nil or def.pack == nil or place.grid == nil then
			return "gone"
		end
		take(from, place)
		local most = (Items.get(def.pack.id) :: Types.Def).stack
		local left = def.pack.count
		while left > 0 do
			local stack = Inventory.new(def.pack.id, newUid())
			stack.count = math.min(left, most)
			stack.found, stack.issued = place.item.found, place.item.issued
			left -= stack.count :: number
			if Inventory.add(place.holder, stack) then
				return "space"
			end
		end
		return nil
	end
	-- Tried on a copy first, so nothing is half done.
	return go(Inventory.copy(root)) or go(root)
end

-- What a dead player keeps, and what lies on the body. Only the secure
-- container, the blade, the armband and the special slots go home.
function Inventory.death(person: Item, newUid: NewUid): (Item, Item)
	local kept = Inventory.new("@person", newUid())
	local worn: { [string]: Item } = person.parts or {}
	local safe: { [string]: Item } = {}
	local band: Item? = worn.armband
	person.stays = if band then { band.id } else nil
	for _, slot in KEPT do
		safe[slot], worn[slot] = worn[slot], nil :: any
	end
	kept.parts = if next(safe) then safe else nil
	return kept, person
end

-- Things carried into a raid don't count as found there.
-- One item of this kind, wherever it is.
function Inventory.first(root: Item, id: string): Item?
	local found: Item? = nil
	Inventory.walk(root, function(item)
		found = if item.id == id then item else nil
		return found ~= nil
	end)
	return found
end

-- Uses it once; something used up is gone.
function Inventory.useUp(root: Item, item: Item)
	local left = (item.uses or 1) - 1
	if left > 0 then
		item.uses = left
	else
		Inventory.remove(root, item.uid)
	end
end

function Inventory.unfind(root: Item)
	Inventory.walk(root, function(item)
		item.found = nil
		return false
	end)
end

function Inventory.copy(item: Item): Item
	local copy: Item = table.clone(item)
	copy.rounds = if item.rounds then table.clone(item.rounds) else nil
	if item.parts then
		local parts: { [string]: Item } = {}
		for slot, part in item.parts do
			parts[slot] = Inventory.copy(part)
		end
		copy.parts = parts
	end
	if item.grids then
		local grids: { { Placed } } = {}
		for g, grid in item.grids do
			grids[g] = {}
			for i, placed in grid do
				grids[g][i] =
					{ x = placed.x, y = placed.y, turned = placed.turned, item = Inventory.copy(placed.item) }
			end
		end
		copy.grids = grids
	end
	return copy
end

local PILES = 100 -- at most made of one stack that is too big

-- What is directly in or on it.
function Inventory.within(item: Item): { Item }
	local list: { Item } = {}
	for _, part in item.parts or {} do
		table.insert(list, part)
	end
	for _, grid in item.grids or {} do
		for _, placed in grid do
			table.insert(list, placed.item)
		end
	end
	return list
end

-- Reads a saved inventory. Anything broken is taken out and handed back, never
-- silently deleted: two items with one uid, unknown ids, or items on top of
-- each other. `newUid` makes several stacks of one that is too big, and `known`
-- holds the uids of another inventory of theirs.
function Inventory.repair(root: Item, newUid: (() -> string)?, known: { [string]: boolean }?): { Item }
	local loose: { Item } = {}
	local seen = known or {}

	-- Read before a parent is judged, so good items inside a bad one survive.
	local function clean(holder: Item)
		seen[holder.uid] = true
		local shape = space(holder)
		local parts, grids = holder.parts, holder.grids
		if parts then
			for slot, part in table.clone(parts) do
				local known = Items.get(part.id) ~= nil and not seen[part.uid]
				if known then
					clean(part)
				end
				local def = Items.get(holder.id)
				-- Guns and what is on them are seen to below.
				local checked = def == nil or (def.gun == nil and def.part == nil)
				local fits = not checked or checkSlot(root, holder, slot :: any, part, part.uid) == nil
				if not known or not fits then
					parts[slot] = nil
					table.insert(loose, part)
				end
			end
		end
		for _, part in Gunsmith.mend(holder) do
			table.insert(loose, part)
		end
		local kept: { { Placed } } = {}
		for g = 1, #shape.grids do
			kept[g] = {}
		end
		local probe: Item = { uid = holder.uid, id = holder.id, grids = kept }
		local grown: { Placed }, from: { [Placed]: number } = {}, {}
		for g, grid in grids or {} do
			for _, placed in grid do
				local item = placed.item
				local known = Items.get(item.id) ~= nil and not seen[item.uid]
				if known then
					clean(item)
				end
				local longer, higher = Grown.by(item)
				if known and longer + higher > 0 then
					-- Guns didn't always take more cells with parts on them. The
					-- others keep their place, and these look for one below.
					table.insert(grown, placed)
					from[placed] = g
				elseif known and checkGrid(probe, g, item, placed.x, placed.y, placed.turned, nil) == nil then
					table.insert(kept[g], placed)
				else
					table.insert(loose, item)
				end
			end
		end
		for _, placed in grown do
			local g, item = from[placed], placed.item
			if checkGrid(probe, g, item, placed.x, placed.y, placed.turned, nil) == nil then
				table.insert(kept[g], placed)
				continue
			end
			local spot: any = Inventory.spot(probe, item)
			if spot then
				placed.x, placed.y, placed.turned = spot.x, spot.y, spot.turned
				table.insert(kept[spot.grid], placed)
			else
				table.insert(loose, item)
			end
		end
		holder.grids = if #shape.grids > 0 then kept else nil
		if holder.count then
			local def = Items.get(holder.id)
			local most = if def then def.stack else 1
			-- Stacks may have been bigger once. The rest is theirs all the same.
			local over, piles = holder.count - most, 0
			local plain = holder.parts == nil and holder.grids == nil and holder.rounds == nil
			while newUid and def and plain and over >= 1 and piles < PILES do
				local rest = table.clone(holder)
				rest.uid, rest.count = (newUid :: () -> string)(), math.min(over, most)
				table.insert(loose, rest)
				over -= most
				piles += 1
			end
			holder.count = math.clamp(math.floor(holder.count), 1, most)
		end
		-- A kind of round that is gone can't be fired.
		if holder.chamber and Items.get(holder.chamber) == nil then
			holder.chamber = nil
		end
		local rounds = holder.rounds
		for i = #(rounds or {}), 1, -1 do
			if Items.get((rounds :: { string })[i]) == nil then
				table.remove(rounds :: { string }, i)
			end
		end
	end

	clean(root)
	return loose
end

return Inventory
