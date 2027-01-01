--!strict
-- Which part goes where. A gun is a tree: parts sit in slots of the gun, and
-- bring slots of their own. Works on real items (`item.parts`), so the saved gun
-- is the only truth.
local GunData = require("./Data/Guns")
local GunTypes = require("../Guns/Types")
local ItemTypes = require("../Items/Types")
local Numbers = require("./Numbers")
local Parts = require("./Parts")
local Types = require("./Types")

type Item = ItemTypes.Item
type Part = Types.Part
type Slot = Types.Slot

export type Problem =
	"slot" -- doesn't go there
	| "class" -- too big a sight for this gun
	| "covered" -- another part covers this place
	| "blocked" -- doesn't go together with another part
	| "needs" -- needs another part first
	| "caliber"
	| "room" -- the rail is too short for all the sights on it

-- One place on the gun as it is now, with or without a part in it.
export type Spot = {
	path: string, -- "handguard/left"
	slot: Slot,
	holder: Item,
	item: Item?,
	part: Part?,
	closed: boolean, -- covered by another part
	crowded: boolean, -- no room for it on the rail
	stretch: number, -- how much further forward the front one of two sights sits
	frame: CFrame, -- in the gun's space
}

local Fit = {}

-- A barrel or handguard brings its own of these. Then the gun's own is gone, and
-- what was in it moves along.
local REPLACED = { muzzle = true, gasblock = true, bottom = true, side = true, pistolgrip = true }
-- These hang straight down, however the rail they're on is turned.
local UPRIGHT = { foregrip = true, bipod = true }

function Fit.data(gunId: string): Types.GunSlots?
	return GunData[gunId]
end

local function has(list: { string }?, value: string): boolean
	return list ~= nil and table.find(list, value) ~= nil
end

function Fit.zoom(id: string): number
	local numbers = Numbers[id]
	return numbers and numbers.zoom or 1
end

-- How far a sight can be turned, nil when it always magnifies the same.
function Fit.magnifies(id: string): GunTypes.Magnifies?
	local numbers = Numbers[id]
	local least = numbers and numbers.least
	return if least then { least = least, most = numbers.zoom or 1, lever = numbers.lever == true } else nil
end

-- Whether a part's own kind and connections suit a slot, whatever else is on.
function Fit.suits(data: Types.GunSlots, slot: Slot, part: Part): Problem?
	if not has(slot.kinds, part.kind) then
		return "slot"
	elseif not part.made and data.art[part.id] == nil then
		return "slot" -- nothing to show for it on this gun
	end
	for _, own in part.slots or {} do
		if own.codes == slot.codes then
			return "slot" -- a place names the part it's on, which doesn't mean a second one goes in it
		end
	end
	local connects = has(slot.codes, part.id)
	for _, code in part.codes do
		if has(slot.codes, code) or (has(slot.codes, "$family") and has(data.family, code)) then
			connects = true
			break
		end
	end
	if not connects then
		return "slot"
	end
	if (part.class and data.class == "pistol") or (part.class == "marksman" and data.class ~= "marksman") then
		return "class"
	end
	return nil
end

-- Whether this part goes in a place like this at all, without looking at the rest
-- of the gun. Quick.
function Fit.fits(gunId: string, slot: Slot, id: string): boolean
	local data, part = GunData[gunId], Parts.get(id)
	return data ~= nil and part ~= nil and Fit.suits(data, slot, part) == nil
end

local function roll(slot: Slot): CFrame
	return CFrame.Angles(0, 0, math.rad(slot.roll or 0))
end

-- Back to front, how sights line up on one rail.
local ROW = { "magnifier", "optic", "offset", "clipon", "frontsight" }
local OVERHANG = 0.04 -- studs a foot can stick out over the end of a rail
local CLEAR = 0.07 -- between a scope's glass and what stands in front of it
local PAIR_FOOT = 0.05 -- half of what one folding sight takes up

type Row = { [string]: { shift: number, crowded: boolean, stretch: number } }

-- How far a scope's tube goes out past the front of its foot.
local function overhang(optic: Item?): number
	local part = optic and Parts.get(optic.id)
	if optic == nil or part == nil or part.foot == nil then
		return 0
	end
	local reach = part.reach
	local held = optic.parts and optic.parts.optic -- in rings, on a riser
	local one = held and Parts.get(held.id)
	for _, slot in part.slots or {} do
		if slot.name == "optic" and one and one.reach then
			reach = { one.reach[1] + slot.at.Z, one.reach[2] + slot.at.Z }
		end
	end
	return if reach then math.max(0, part.foot[2] - reach[2]) else 0
end

-- Slides the sights on a rail along until none stands in another. The first
-- choice is where each slot is.
local function lineUp(slots: { Slot }, fitted: { [string]: Item }): Row
	local row: Row = {}
	local at: { [string]: Slot } = {}
	for _, slot in slots do
		at[slot.name] = slot
	end
	local rail = at.optic and at.optic.rail
	if rail == nil then
		return row
	end
	local back, front = rail[1] + OVERHANG, rail[2] - OVERHANG
	local irons = fitted.irons and Parts.get(fitted.irons.id)
	if at.irons and irons and irons.apart then
		row.irons = { shift = 0, crowded = false, stretch = rail[1] - rail[2] - 2 * PAIR_FOOT - irons.apart }
		back = rail[1] - 2 * PAIR_FOOT
		front = rail[2] + 2 * PAIR_FOOT
	end
	local on: { { name: string, z: number, foot: { number } } } = {}
	for _, name in ROW do
		local part = fitted[name] and Parts.get(fitted[name].id)
		if at[name] == nil or part == nil or part.foot == nil or part.apart then
			continue
		end
		local z, foot = at[name].at.Z, part.foot
		if name == "frontsight" and (z > rail[1] or z < rail[2]) then
			continue -- on a rail of its own
		end
		if name == "clipon" or name == "frontsight" then
			-- As tall as a scope's tube, so it can't stand under the front of one.
			foot = { (part.reach or foot)[1] + overhang(fitted.optic) + CLEAR, foot[2] }
		end
		table.insert(on, { name = name, z = z, foot = foot })
	end
	if #on == 0 or (#on == 1 and row.irons == nil) then
		return row
	end
	-- Forward is -Z. First everything out of the way of what's behind it, then
	-- back again as far as the end of the rail asks.
	local edge = back
	for _, sight in on do
		sight.z = math.min(sight.z, edge - sight.foot[1])
		edge = sight.z + sight.foot[2]
	end
	edge = front
	for i = #on, 1, -1 do
		local sight = on[i]
		sight.z = math.max(sight.z, edge - sight.foot[2])
		edge = sight.z + sight.foot[1]
	end
	for _, sight in on do
		row[sight.name] = { shift = sight.z - at[sight.name].at.Z, crowded = edge > back + 1e-3, stretch = 0 }
	end
	return row
end

-- Every place on the gun, parents before children.
function Fit.spots(gun: Item): { Spot }
	local data = GunData[gun.id]
	if data == nil then
		return {}
	end
	local spots: { Spot } = {}
	local covered: { [string]: boolean } = {}
	local function visit(holder: Item, slots: { Slot }, frame: CFrame, before: string)
		local fitted: { [string]: Item } = holder.parts or {}
		local row = lineUp(slots, fitted)
		for _, slot in slots do
			local moved = row[slot.name]
			local item = fitted[slot.name]
			local part = item and Parts.get(item.id)
			local path = before .. slot.name
			local at = frame * CFrame.new(slot.at) * roll(slot)
			if moved then
				at = frame * CFrame.new(slot.at + Vector3.new(0, 0, moved.shift)) * roll(slot)
			end
			local eye = part and part.points and part.points.EyeRear
			if
				part
				and part.place
				and (before == "" or part.kind == "gasblock" and data.art[holder.id] ~= nil)
				and (part.placeOn == nil or has(part.placeOn, gun.id))
			then
				at = CFrame.new(part.place)
			elseif slot.ring and eye then
				at *= CFrame.new(0, -eye.Y, 0)
			elseif part and part.kind == "foregrip" and slot.near then
				at = CFrame.new((frame * CFrame.new(slot.near)).Position)
			elseif part and UPRIGHT[part.kind] then
				at = CFrame.new(at.Position)
			elseif part and part.hangs then
				at *= CFrame.Angles(0, 0, math.pi)
			end
			local shifts = data.shift
			local shift = shifts and shifts[path]
			if shift and data.art[holder.id] then
				at += shift
			end
			table.insert(spots, {
				path = path,
				slot = slot,
				holder = holder,
				item = item,
				part = part,
				closed = false,
				crowded = moved ~= nil and moved.crowded,
				stretch = if moved then moved.stretch else 0,
				frame = at,
			})
			if item and part then
				for _, name in part.closes or {} do
					covered[name] = true
				end
				for _, own in part.slots or {} do
					if before == "" and REPLACED[own.name] and own.name ~= slot.name then
						covered[own.name] = true
					end
				end
				visit(item, part.slots or {}, at, path .. "/")
			end
		end
	end
	visit(gun, data.slots, CFrame.new(), "")
	for _, spot in spots do
		local root = string.match(spot.path, "^[^/]+") :: string
		spot.closed = covered[root] == true
	end
	return spots
end

-- Not a small sight beside or on top of the one that's looked through first. A dot on
-- a pistol's slide or its plate has nothing under it: that one is looked through.
function Fit.main(spot: Spot): boolean
	if string.find(spot.path, "offset", 1, true) then
		return false
	elseif spot.slot.name ~= "dot" then
		return string.find(spot.path, "/dot", 1, true) == nil
	end
	local under = Parts.get(spot.holder.id)
	local beside = spot.holder.parts and spot.holder.parts.optic
	return beside == nil and not (under and under.kind == "optic")
end

function Fit.spot(gun: Item, holder: string, slot: string): Spot?
	for _, spot in Fit.spots(gun) do
		if spot.holder.uid == holder and spot.slot.name == slot then
			return spot
		end
	end
	return nil
end

-- Whether a part is what a rule talks about.
function Fit.means(rule: string, part: Part): boolean
	if rule == "@suppressor" then
		return part.kind == "muzzle" and string.sub(part.id, 1, 5) == "supp_"
	elseif rule == "@dot" then
		return part.kind == "optic" and Fit.zoom(part.id) <= 1
	elseif rule == "@scope" then
		return part.kind == "optic" and Fit.zoom(part.id) > 1
	elseif string.sub(rule, 1, 1) == "#" then
		return has(part.codes, string.sub(rule, 2))
	end
	return rule == part.id
end

local LEVEL = 0.02 -- studs the two halves of iron sights can differ

-- Whether a rear sight bought by itself is as high as the gun's own front sight.
function Fit.lined(data: Types.GunSlots, spot: Spot): boolean
	local points = spot.part and spot.part.points
	local rear = points and points.RearAperture
	local own = spot.part ~= nil and data.art[spot.part.id] ~= nil
	if own or data.post == nil or rear == nil or (points and points.FrontPost) then
		return true
	end
	return math.abs((spot.frame * rear).Y - data.post) < LEVEL
end

local TUBE = 0.03 -- studs a magnifier's middle can be off the sight's

-- Whether a magnifier stands behind a sight and as high as it, otherwise one
-- looks at the sight's foot. The second is a sight that stands wrong.
function Fit.behind(spots: { Spot }, spot: Spot): (boolean, Part?)
	local own = spot.part and spot.part.points
	local eye = own and own.EyeRear
	local wrong: Part? = nil
	if eye == nil then
		return true, nil
	end
	local middle = spot.frame * eye
	for _, other in spots do
		local part = other.part
		local points = part and part.points
		local to = points and points.EyeRear
		if part == nil or part.kind ~= "optic" or to == nil or not Fit.main(other) then
			continue
		end
		local at = other.frame * to
		if at.Z < middle.Z and math.abs(at.Y - middle.Y) < TUBE then
			return true, nil
		end
		wrong = part
	end
	return false, wrong
end

-- The first thing that's wrong with the gun as it is put together, and the
-- part it's about. `other` is the part that is in the way.
function Fit.fault(gun: Item): (Problem?, Part?, Part?)
	local data = GunData[gun.id]
	if data == nil then
		return nil, nil, nil
	end
	local spots = Fit.spots(gun)
	local on: { Part } = {}
	local caliber = data.caliber
	for _, spot in spots do
		local part = spot.part
		if part then
			table.insert(on, part)
			if part.kind == "barrel" and part.caliber then
				caliber = part.caliber
			end
		end
	end
	for _, spot in spots do
		local part = spot.part
		if part == nil then
			if spot.item then
				return "slot", nil, nil
			end
			continue
		end
		local problem = Fit.suits(data, spot.slot, part)
		if problem then
			return problem, part, nil
		elseif spot.closed then
			return "covered", part, nil
		elseif spot.crowded then
			return "room", part, nil
		elseif part.kind == "magazine" and part.caliber ~= caliber then
			return "caliber", part, nil
		end
		for _, rule in part.blocks or {} do
			for _, other in on do
				if other ~= part and Fit.means(rule, other) then
					return "blocked", part, other
				end
			end
		end
		if part.kind == "irons" and data.post and not Fit.lined(data, spot) then
			local front = false
			for _, other in on do
				front = front or other.kind == "frontsight"
			end
			if not front then
				return "needs", part, Parts.get("irons_fix_front")
			end
		end
		if part.kind == "magnifier" then
			local even, wrong = Fit.behind(spots, spot)
			if not even then
				return if wrong then "blocked" else "needs", part, wrong or Parts.get("optic_dot_tube")
			end
		end
		if part.needs then
			local met = false
			for _, rule in part.needs do
				for _, other in on do
					met = met or Fit.means(rule, other)
				end
			end
			if not met then
				return "needs", part, Parts.get(part.needs[1])
			end
		end
	end
	return nil, nil, nil
end

-- A copy that can be changed without touching the real gun. The magazine's
-- rounds are not copied.
local function copy(item: Item, without: string?): Item
	local parts: { [string]: Item }? = nil
	if item.parts then
		parts = {}
		for slot, part in item.parts do
			if part.uid ~= without then
				(parts :: any)[slot] = copy(part, without)
			end
		end
	end
	return { uid = item.uid, id = item.id, parts = parts }
end

local function holderIn(gun: Item, uid: string): Item?
	if gun.uid == uid then
		return gun
	end
	for _, part in gun.parts or {} do
		local found = holderIn(part, uid)
		if found then
			return found
		end
	end
	return nil
end

-- Hands the parts on `old` over to `new` where they fit.
local function handOver(data: Types.GunSlots, old: Item, new: Item)
	local part = Parts.get(new.id)
	for _, slot in part and part.slots or {} do
		local there = old.parts and old.parts[slot.name]
		local kind = there and Parts.get(there.id)
		if
			there
			and kind
			and Fit.suits(data, slot, kind) == nil
			and not (new.parts and new.parts[slot.name])
		then
			local parts: { [string]: Item } = new.parts or {}
			parts[slot.name] = there
			new.parts = parts;
			(old.parts :: any)[slot.name] = nil
		end
	end
end

-- The gun's own muzzle device goes on the new barrel, and back when it comes off.
local function follow(data: Types.GunSlots, gun: Item, old: Item?, new: Item?)
	local root: { [string]: Item } = gun.parts or {}
	local part = new and Parts.get(new.id)
	for _, slot in part and part.slots or {} do
		local there = root[slot.name]
		local kind = there and Parts.get(there.id)
		local parts: { [string]: Item } = (new :: Item).parts or {}
		if REPLACED[slot.name] and there and kind and there ~= new and parts[slot.name] == nil then
			if Fit.suits(data, slot, kind) == nil then
				parts[slot.name] = there;
				(new :: Item).parts = parts
				root[slot.name] = nil
			end
		end
	end
	for _, slot in data.slots do
		local there = old and old.parts and old.parts[slot.name]
		local kind = there and Parts.get(there.id)
		if new == nil and REPLACED[slot.name] and there and kind and root[slot.name] == nil then
			if Fit.suits(data, slot, kind) == nil then
				root[slot.name] = there;
				((old :: Item).parts :: any)[slot.name] = nil
			end
		end
	end
	gun.parts = root
end

-- Puts a part in, or takes one out with nil. What was there comes back, still
-- holding what doesn't fit the new part. Changes nothing when there's a problem.
function Fit.swap(gun: Item, holder: string, slot: string, new: Item?): (Item?, Problem?, Part?, Part?)
	local data = GunData[gun.id]
	if data == nil then
		return nil, "slot", nil, nil
	end
	local function change(target: Item, item: Item?): Item?
		local at = holderIn(target, holder) :: Item
		local parts: { [string]: Item } = at.parts or {}
		local old = parts[slot]
		if item and old then
			handOver(data, old, item)
		end
		parts[slot] = item :: any
		at.parts = parts
		if at == target then
			follow(data, target, old, item)
		end
		return old
	end
	if holderIn(gun, holder) == nil then
		return nil, "slot", nil, nil
	end
	local trial = copy(gun, new and new.uid)
	if holderIn(trial, holder) == nil then
		return nil, "slot", nil, nil -- onto itself
	end
	local known = false
	for _, spot in Fit.spots(trial) do
		if spot.holder.uid == holder and spot.slot.name == slot then
			known = true
			if spot.closed and new then
				return nil, "covered", nil, nil
			end
		end
	end
	if not known then
		return nil, "slot", nil, nil
	end
	change(trial, if new then copy(new) else nil)
	local problem, part, other = Fit.fault(trial)
	if problem then
		return nil, problem, part, other
	end
	return change(gun, new), nil, nil, nil
end

-- Whether a part could go there, or with nil whether it could come out.
function Fit.check(gun: Item, holder: string, slot: string, new: Item?): Problem?
	local trial = copy(gun)
	local _, problem = Fit.swap(trial, holder, slot, if new then copy(new) else nil)
	return problem
end

-- The slots that have to be filled before it fires.
function Fit.missing(gun: Item): { Slot }
	local found = {}
	local data = GunData[gun.id]
	for _, spot in Fit.spots(gun) do
		if spot.slot.must and spot.item == nil and not spot.closed and data then
			table.insert(found, spot.slot)
		end
	end
	return found
end

-- Every part that would go in a place, as the gun is now. The ones that would
-- need something else changed first come with the reason.
export type Choice = { part: Part, problem: Problem?, other: Part? }

function Fit.choices(gun: Item, holder: string, slot: string): { Choice }
	local spot = Fit.spot(gun, holder, slot)
	local data = GunData[gun.id]
	local found: { Choice } = {}
	if spot == nil or data == nil then
		return found
	end
	for _, part in Parts.list do
		if Fit.suits(data, spot.slot, part) == nil then
			local trial = copy(gun)
			local _, problem, about, other = Fit.swap(trial, holder, slot, { uid = "?", id = part.id })
			local reason = if about and about ~= part then about else other
			table.insert(found, { part = part, problem = problem, other = reason })
		end
	end
	return found
end

-- The same text for two guns that look and shoot the same.
function Fit.look(gun: Item): string
	local words = { gun.id }
	for _, spot in Fit.spots(gun) do
		if spot.item then
			table.insert(words, `{spot.path}={spot.item.id}`)
		end
	end
	return table.concat(words, " ")
end

-- Takes off whatever makes a saved gun impossible, and hands it back.
function Fit.mend(gun: Item): { Item }
	local loose: { Item } = {}
	while true do
		local problem, part = Fit.fault(gun)
		if problem == nil then
			return loose
		end
		local spots = Fit.spots(gun)
		for i = #spots, 1, -1 do
			local spot = spots[i]
			if spot.item and (part == nil and spot.part == nil or part ~= nil and spot.part == part) then
				table.insert(loose, spot.item);
				(spot.holder.parts :: any)[spot.slot.name] = nil
				break
			end
		end
	end
end

-- Everything that can end up somewhere on this gun.
function Fit.reach(gunId: string): { [string]: boolean }
	local found: { [string]: boolean } = {}
	local data = GunData[gunId]
	local queue: { Slot } = if data then table.clone(data.slots) else {}
	while #queue > 0 do
		local slot = table.remove(queue) :: Slot
		for _, part in Parts.list do
			if not found[part.id] and Fit.suits(data, slot, part) == nil then
				found[part.id] = true
				for _, own in part.slots or {} do
					table.insert(queue, own)
				end
			end
		end
	end
	return found
end

-- The gun as it leaves the factory, without a magazine.
function Fit.factory(gun: Item, newUid: () -> string)
	local data = GunData[gun.id]
	if data == nil then
		return
	end
	local paths = {}
	for path in data.factory do
		table.insert(paths, path)
	end
	table.sort(paths) -- parents come before their children
	for _, path in paths do
		local holder = gun
		local names = string.split(path, "/")
		for i = 1, #names - 1 do
			holder = (holder.parts :: { [string]: Item })[names[i]]
		end
		local parts: { [string]: Item } = holder.parts or {}
		if parts[names[#names]] == nil then
			parts[names[#names]] = { uid = newUid(), id = data.factory[path] }
		end
		holder.parts = parts
	end
end

return Fit
