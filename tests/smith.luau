--!strict
-- Builds guns to order, as somebody with a trader's shelf would: tries every
-- part on every place and keeps what gets closer. For specs.
local harness = require("./harness")
local Gunsmith = harness.shared("Gunsmith")
local Inventory = harness.shared("Inventory")
local Items = harness.shared("Items")
local Measure = harness.shared("Gunsmith/Measure")
local Orders = harness.shared("Progress/Orders")

local Smith = {}

local made = 0
local function uid(): string
	made += 1
	return `smith{made}`
end

local STEP = { rounds = 10, recoil = 20, aim = 60, spread = 5, speed = 200, noise = 40, weight = 1 }

-- How far a gun is from the order, in rough steps; 0 is there.
local function away(task: any, gun: any): number
	local numbers, kinds, total = Measure.of(gun), Measure.kinds(gun), 0
	for _, kind in task.has or {} do
		total += if kinds[kind] then 0 else 3
	end
	for id, most in task.most or {} do
		total += math.max(0, numbers[id] - most) / STEP[id]
	end
	for id, least in task.least or {} do
		total += math.max(0, least - numbers[id]) / STEP[id]
	end
	return total
end

-- As the shop hands it over, with the smallest magazine for it.
function Smith.new(id: string, sold: (id: string) -> boolean): any
	local gun = { uid = uid(), id = id } :: any
	Gunsmith.factory(gun, uid)
	local best: any = nil
	for _, def in Items.list do
		local fits = def.magazine and def.magazine.fits
		if fits and table.find(fits, id) and sold(def.id) and (best == nil or def.price < best.price) then
			best = def
		end
	end
	if best then
		gun.parts = gun.parts or {}
		gun.parts.magazine = { uid = uid(), id = best.id }
	end
	return gun
end

-- The gun changed until it is what the order wants, or nil when it can't be.
function Smith.build(task: any, id: string, sold: (id: string) -> boolean): any
	local gun = Smith.new(id, sold)
	for _ = 1, 14 do
		if Orders.fits(task, gun) then
			return gun
		end
		local best, least: number = nil :: any, away(task, gun)
		for _, spot in Gunsmith.spots(gun) do
			if spot.closed then
				continue
			end
			for _, choice in Gunsmith.choices(gun, spot.holder.uid, spot.slot.name) do
				if choice.problem ~= nil or not sold(choice.part.id) then
					continue
				end
				local trial = Inventory.copy(gun)
				local part = { uid = uid(), id = choice.part.id } :: any
				local _, problem = Gunsmith.swap(trial, spot.holder.uid, spot.slot.name, part)
				if problem == nil and #Gunsmith.missing(trial) == 0 then
					-- A mount alone helps nothing yet, but something can go on it.
					local score = away(task, trial)
						- (if choice.part.slots and spot.part == nil then 0.001 else 0)
						+ (Items.get(choice.part.id).price or 0) * 1e-9
					if score < least - 1e-6 then
						best, least = trial, score
					end
				end
			end
		end
		if best == nil then
			return nil
		end
		gun = best
	end
	return if Orders.fits(task, gun) then gun else nil
end

function Smith.price(gun: any): number
	local total = 0
	Inventory.walk(gun, function(item: any)
		total += Items.get(item.id).price
		return false
	end)
	return total
end

return Smith
