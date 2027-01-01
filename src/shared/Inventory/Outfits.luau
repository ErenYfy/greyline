--!strict
-- Gear sets: everything somebody had on, to put all of it on again with one click.
-- A set only remembers kinds of things and where they were. They still have to be
-- in the stash, on the soldier already, or bought. What is never lost (secure box,
-- blade, armband, special slots) isn't part of it and stays as it is.
--
-- `wear` does it for real, on the things themselves. Try it on copies first: when
-- it says there is a problem, things are half changed.
local Builds = require("../Gunsmith/Builds")
local Fit = require("../Gunsmith/Fit")
local Inventory = require("../Inventory")
local Items = require("../Items")
local Types = require("../Items/Types")

type Item = Types.Item

-- One thing of a set. `rounds` are runs of one kind, from the bottom of a magazine.
export type Thing = {
	id: string,
	count: number?,
	rounds: { { id: string, count: number } }?,
	parts: { [string]: Thing }?,
	inside: { { { x: number, y: number, turned: boolean, item: Thing } } }?,
}

export type Lack = { id: string, count: number }
export type Result = {
	lacking: { Lack }, -- what is nowhere, in the order of the set
	marks: { [string]: number }, -- the same by the uids of `make`: how many are missing
	problem: Inventory.Problem?,
}

-- Gets things from somewhere else. What it can't, it leaves out.
export type Supply = (id: string, count: number) -> { Item }

local Outfits = {}

Outfits.MOST = 8
local MAGAZINE = "magazine"
-- Guns first: their magazines are the ones that matter. Bags last, with what is in them.
local ORDER: { Types.Slot } = {
	"primary",
	"secondary",
	"holster",
	"helmet",
	"headset",
	"eyes",
	"face",
	"armor",
	"rig",
	"backpack",
}
Outfits.ORDER = ORDER

local function thing(item: Item): Thing
	local made: Thing = { id = item.id }
	local def = Items.get(item.id)
	if def and def.stack > 1 then
		made.count = Inventory.count(item)
	end
	local runs: { { id: string, count: number } } = {}
	for _, id in item.rounds or {} do
		local last = runs[#runs]
		if last and last.id == id then
			last.count += 1
		else
			table.insert(runs, { id = id, count = 1 })
		end
	end
	made.rounds = if #runs > 0 then runs else nil
	if item.parts and next(item.parts) then
		local parts: { [string]: Thing } = {}
		for slot, part in item.parts do
			parts[slot] = thing(part)
		end
		made.parts = parts
	end
	if item.grids then
		local inside = {}
		for g, grid in item.grids do
			inside[g] = {}
			for i, placed in grid do
				inside[g][i] =
					{ x = placed.x, y = placed.y, turned = placed.turned, item = thing(placed.item) }
			end
		end
		made.inside = inside
	end
	return made
end

-- What they have on now, or nil with nothing on.
function Outfits.of(person: Item): Thing?
	local worn: { [string]: Item } = {}
	for _, slot in ORDER do
		worn[slot] = person.parts and person.parts[slot] :: any
	end
	local some = next(worn) ~= nil
	for _, grid in person.grids or {} do
		some = some or #grid > 0
	end
	return if some then thing({ uid = "", id = person.id, parts = worn, grids = person.grids }) else nil
end

-- Whether there is a gun in somebody's hands or on their belt.
function Outfits.armed(person: Item): boolean
	local worn: { [string]: Item } = person.parts or {}
	return worn.primary ~= nil or worn.secondary ~= nil or worn.holster ~= nil
end

-- A person who has it all on, to show it. The uids are only good for `marks`.
function Outfits.make(set: Thing): Item
	local made = 0
	local function item(from: Thing): Item
		made += 1
		local one = Inventory.new(from.id, `set_{made}`)
		one.count = from.count
		if from.rounds then
			local rounds: { string } = {}
			for _, run in from.rounds do
				for _ = 1, run.count do
					table.insert(rounds, run.id)
				end
			end
			one.rounds = rounds
		end
		if from.parts then
			local parts: { [string]: Item } = {}
			for slot, part in from.parts do
				parts[slot] = item(part)
			end
			one.parts = parts
		end
		for g, grid in from.inside or {} do
			local grids: { { Types.Placed } } = one.grids or {}
			grids[g] = {}
			for i, placed in grid do
				grids[g][i] = { x = placed.x, y = placed.y, turned = placed.turned, item = item(placed.item) }
			end
			one.grids = grids
		end
		return one
	end
	return item(set)
end

-- Short names of what one tells it apart by: the gun, then the armor or rig.
function Outfits.name(set: Thing): string
	local words: { string } = {}
	local parts: { [string]: Thing } = set.parts or {}
	for _, slots in { { "primary", "secondary", "holster" }, { "armor", "rig", "backpack" } } do
		for _, slot in slots do
			local def = parts[slot] and Items.get(parts[slot].id)
			if def then
				table.insert(words, def.short)
				break
			end
		end
	end
	return if #words > 0 then table.concat(words, ", ") else "Pockets only"
end

-- How many things it is, a stack or a magazine as one.
function Outfits.size(set: Thing): number
	local count = -1 -- the person
	local function visit(from: Thing)
		count += 1
		for _, part in if from.id == "@person" then from.parts or {} else {} do
			visit(part)
		end
		for _, grid in from.inside or {} do
			for _, placed in grid do
				visit(placed.item)
			end
		end
	end
	visit(set)
	return count
end

-- Whether they have exactly that on. A fuller magazine or stack is as good.
function Outfits.worn(set: Thing, person: Item): boolean
	local function same(a: Thing, b: Thing): boolean
		if a.id ~= b.id or (b.count or 1) < (a.count or 1) then
			return false
		end
		local function rounds(of: Thing): number
			local total = 0
			for _, run in of.rounds or {} do
				total += run.count
			end
			return total
		end
		if rounds(b) < rounds(a) then
			return false
		end
		local mine: { [string]: Thing }, other: { [string]: Thing } = a.parts or {}, b.parts or {}
		for slot, part in mine do
			if other[slot] == nil or not same(part, other[slot]) then
				return false
			end
		end
		for slot in other do
			if mine[slot] == nil then
				return false
			end
		end
		for g, grid in a.inside or {} do
			local there = b.inside and b.inside[g] or {}
			if #there ~= #grid then
				return false
			end
			for _, placed in grid do
				local found = false
				for _, one in there do
					found = found or one.x == placed.x and one.y == placed.y and same(placed.item, one.item)
				end
				if not found then
					return false
				end
			end
		end
		return true
	end
	local now = Outfits.of(person)
	return now ~= nil and same(set, now)
end

-- `like` comes from `make`. What they had on and isn't needed goes into the stash.
function Outfits.wear(
	person: Item,
	stash: Item,
	like: Item,
	newUid: Inventory.NewUid,
	supply: Supply?
): Result
	local result: Result = { lacking = {}, marks = {} }
	local off: { Item } = {} -- in nobody's hands for now
	local homeless: { Item } = {} -- their bag is missing

	-- Everything lying loose in there, not what is on something else.
	local function each(root: Item, visit: (item: Item) -> ())
		for _, grid in root.grids or {} do
			for _, placed in grid do
				visit(placed.item)
				each(placed.item, visit)
			end
		end
	end

	local function empty(bag: Item)
		for _, grid in bag.grids or {} do
			for _, placed in grid do
				table.insert(off, placed.item)
			end
			table.clear(grid)
		end
	end

	-- Takes out the one with the most points. Without points it won't do.
	local function grab(id: string, points: (item: Item, own: boolean) -> number?): Item?
		local best: Item?, most, from: Item? = nil, -math.huge, nil
		local function judge(item: Item, own: boolean, root: Item?)
			local found = if item.id == id then points(item, own) else nil
			if found and found > most then
				best, most, from = item, found, root
			end
		end
		for _, item in off do
			judge(item, true, nil)
			each(item, function(inner)
				judge(inner, true, item)
			end)
		end
		each(stash, function(item)
			judge(item, false, stash)
		end)
		if best and from then
			Inventory.remove(from, best.uid)
		elseif best then
			table.remove(off, table.find(off, best) :: number)
		end
		if best then
			empty(best)
		end
		return best
	end

	local function lack(item: Item, id: string, count: number)
		result.marks[item.uid] = (result.marks[item.uid] or 0) + count
		for _, one in result.lacking do
			if one.id == id then
				one.count += count
				return
			end
		end
		table.insert(result.lacking, { id = id, count = count })
	end

	-- The same, asking somebody else when there is none.
	local function get(id: string, points: (item: Item, own: boolean) -> number?, count: number?): Item?
		local found = grab(id, points)
		if found or supply == nil then
			return found
		end
		for _, item in (supply :: Supply)(id, count or 1) do
			table.insert(off, item)
		end
		return grab(id, points)
	end

	local function strip(item: Item)
		for slot, part in item.parts or {} do
			(item.parts :: { [string]: Item })[slot] = nil
			table.insert(off, part)
		end
	end

	-- Loose rounds, up to so many. Says how many of them came for free.
	local function rounds(id: string, count: number): (number, number)
		local left, free = count, 0
		local function pull()
			while left > 0 do
				local stack = grab(id, function(_, own)
					return if own then 1 else 0
				end)
				if stack == nil then
					return
				end
				local used = math.min(left, Inventory.count(stack))
				left -= used
				free += if stack.issued then used else 0
				if used < Inventory.count(stack) then
					stack.count = Inventory.count(stack) - used
					table.insert(off, stack)
				end
			end
		end
		pull()
		if left > 0 and supply then
			for _, item in supply(id, left) do
				table.insert(off, item)
			end
			pull()
		end
		return count - left, free
	end

	-- Tops up a magazine, or a gun loaded round by round.
	local function load(item: Item, wanted: Item)
		local list: { string } = wanted.rounds or {}
		local inside: { string } = item.rounds or {}
		local at = #inside + 1
		while at <= #list do
			local id, last = list[at], at
			while list[last + 1] == id do
				last += 1
			end
			local count = last - at + 1
			local got, free = rounds(id, count)
			for _ = 1, got do
				table.insert(inside, id)
			end
			if free > 0 then
				item.freeRounds = (item.freeRounds or 0) + free
			end
			if got < count then
				lack(wanted, id, count - got)
			end
			at = last + 1
		end
		item.rounds = inside
	end

	local function bare(item: Item): number?
		return if next(item.parts or {}) == nil then 0 else nil
	end

	local dress: (wanted: Item) -> Item?

	-- Parts as they were on it. With one of them missing the gun stays as it is:
	-- half a gun is worth nothing.
	local function rebuild(gun: Item, wanted: Item)
		local magazine = gun.parts and gun.parts[MAGAZINE]
		if Builds.same(Builds.of(gun), Builds.of(wanted)) then
			return
		end
		local before = Inventory.copy(gun)
		local function names(item: Item, top: boolean, visit: (item: Item) -> ())
			for slot, part in item.parts or {} do
				if not (top and slot == MAGAZINE) then
					visit(part)
					names(part, false, visit)
				end
			end
		end
		local have: { [string]: number } = {}
		local function count(item: Item)
			have[item.id] = (have[item.id] or 0) + 1
		end
		names(gun, true, count)
		local function loose(item: Item)
			local def = Items.get(item.id)
			if def and def.part and bare(item) then
				count(item)
			end
		end
		for _, item in off do
			loose(item)
			each(item, loose)
		end
		each(stash, loose)
		local whole = true
		names(wanted, true, function(part)
			local left = have[part.id] or 0
			if left == 0 and supply then
				for _, item in supply(part.id, 1) do
					table.insert(off, item)
					left += 1
				end
			end
			have[part.id] = left - 1
			if left < 1 then
				whole = false
				lack(part, part.id, 1)
			end
		end)
		if not whole then
			return
		end
		local function apart(item: Item)
			for slot, part in item.parts or {} do
				if part ~= magazine then
					(item.parts :: { [string]: Item })[slot] = nil
					apart(part)
					table.insert(off, part)
				end
			end
		end
		apart(gun)
		local function fill(item: Item, from: Item, top: boolean)
			for slot, part in from.parts or {} do
				if not (top and slot == MAGAZINE) then
					local found = grab(part.id, function(one, own)
						return if bare(one) then (if own then 1 else 0) else nil
					end)
					if found == nil then
						result.problem = "gone"
						return
					end
					local parts: { [string]: Item } = item.parts or {}
					parts[slot] = found
					item.parts = parts
					fill(found, part, false)
				end
			end
		end
		fill(gun, wanted, true)
		if Fit.fault(gun) and not Fit.fault(before) then
			result.problem = result.problem or "gone"
		end
	end

	-- Things into a bag or the pockets, each to its old place or the next free one.
	local function pack(bag: Item, wanted: Item)
		for g, grid in wanted.grids or {} do
			for _, placed in grid do
				local item = dress(placed.item)
				if item == nil then
					continue
				end
				local place: any =
					{ holder = bag.uid, grid = g, x = placed.x, y = placed.y, turned = placed.turned }
				if Inventory.put(bag, item, place) then
					local spot = Inventory.spot(bag, item)
					if spot == nil or Inventory.put(bag, item, spot) then
						table.insert(off, item)
					end
				end
			end
		end
	end

	function dress(wanted: Item): Item?
		local def = Items.get(wanted.id)
		if def == nil then
			return nil
		end
		if def.stack > 1 then
			-- Free things never go on one stack with others, and one of things found
			-- in a raid stays one if it can.
			local count = Inventory.count(wanted)
			local stack: Item? = nil
			while stack == nil or Inventory.count(stack) < count do
				local now = stack
				local more = get(wanted.id, function(item, own)
					if now and item.issued ~= now.issued then
						return nil
					end
					return (if own then 1 else 0)
						+ (if now and item.found == now.found then 10 else 0)
						+ (if now == nil then math.min(Inventory.count(item), count) / count * 5 else 0)
				end, count - (if now then Inventory.count(now) else 0))
				if more == nil then
					break
				elseif now then
					now.count = Inventory.count(now) + Inventory.count(more)
					now.found = if now.found and more.found then true else nil
				else
					stack = more
				end
			end
			local got = if stack then Inventory.count(stack) else 0
			if stack and got > count then
				local rest = table.clone(stack)
				rest.uid, rest.count = newUid(), got - count
				table.insert(off, rest)
				stack.count = count
			elseif got < count then
				lack(wanted, wanted.id, count - got)
			end
			return stack
		end
		local like = Builds.of(wanted)
		local list: { string } = wanted.rounds or {}
		local item = get(wanted.id, function(item, own)
			local points = if own then 1 else 0
			if def.gun or def.part then
				points += if Builds.same(Builds.of(item), like) then 100 else 0
			elseif def.magazine then
				local inside: { string } = item.rounds or {}
				local right = 0
				for i, id in inside do
					right += if list[i] == nil or list[i] == id then 1 else -100
				end
				-- The one that needs the least, and of too full ones the least full.
				points += if right > #list then 2 * #list - right else right
			end
			local full = if def.armor
				then def.armor.durability
				elseif def.gun then 100
				elseif def.medical then def.medical.heals or def.medical.uses
				elseif def.key then def.key.uses
				else 1
			return points + (item.durability or item.uses or full) / math.max(1, full) * 10
		end)
		if item == nil then
			lack(wanted, wanted.id, 1)
			-- What was in it comes along, wherever there is room.
			for _, grid in wanted.grids or {} do
				for _, placed in grid do
					table.insert(homeless, dress(placed.item) :: any)
				end
			end
			local clip = wanted.parts and wanted.parts[MAGAZINE]
			if clip then
				table.insert(off, dress(clip) :: any)
			end
			return nil
		end
		if def.gun then
			rebuild(item, wanted)
			local parts: { [string]: Item } = item.parts or {}
			local clip = wanted.parts and wanted.parts[MAGAZINE]
			if parts[MAGAZINE] then
				table.insert(off, parts[MAGAZINE])
				parts[MAGAZINE] = nil :: any
			end
			parts[MAGAZINE] = if clip then dress(clip) :: any else nil
			item.parts = parts
		elseif not Builds.same(Builds.of(item), like) then
			strip(item)
			for slot, part in wanted.parts or {} do
				local parts: { [string]: Item } = item.parts or {}
				parts[slot] = dress(part) :: any
				item.parts = parts
			end
		end
		if def.magazine or def.holds then
			load(item, wanted)
		end
		pack(item, wanted)
		return item
	end

	local worn: { [string]: Item } = person.parts or {}
	person.parts = worn
	for _, slot in ORDER do
		if worn[slot] then
			table.insert(off, worn[slot])
			worn[slot] = nil :: any
		end
	end
	empty(person)
	for _, slot in ORDER do
		local wanted = like.parts and like.parts[slot]
		if wanted then
			worn[slot] = dress(wanted) :: any
		end
	end
	pack(person, like)
	for _, item in homeless do
		table.insert(off, Inventory.stow(person, item) :: any)
	end

	-- The rest goes into the stash, big things first: small ones find a hole.
	local function area(item: Item): number
		local w, h = Inventory.size(item, false)
		return w * h
	end
	table.sort(off, function(a: Item, b: Item): boolean
		local first, second = area(a), area(b)
		return if first == second then a.uid < b.uid else first > second
	end)
	for _, item in off do
		if Inventory.add(stash, item) then
			result.problem = result.problem or "space"
		end
	end
	return result
end

return Outfits
