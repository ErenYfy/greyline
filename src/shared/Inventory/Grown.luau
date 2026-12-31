--!strict
-- How many cells a gun takes on top of its own: one longer with a big
-- suppressor, one higher with a magazine that is bigger than its usual one.
local Guns = require("../Guns")
local Items = require("../Items")
local Parts = require("../Gunsmith/Parts")
local Types = require("../Items/Types")

type Item = Types.Item
type Size = { w: number, h: number }

local Grown = {}

local BIG = 0.5 -- studs, for a suppressor

-- Whether this is a suppressor that makes a gun longer.
function Grown.long(id: string): boolean
	local part = Parts.get(id)
	local tip = part and part.points and part.points.Muzzle
	return part ~= nil
		and part.kind == "muzzle"
		and string.sub(id, 1, 5) == "supp_"
		and tip ~= nil
		and -tip.Z >= BIG
end

local usual: { [string]: Size | false } = {}

-- How big the magazine is that a gun comes with.
local function usualOf(id: string): Size?
	local known = usual[id]
	if known == nil then
		local gun, best = Guns.get(id), nil :: Types.Def?
		for _, def in Items.list do
			local mag = def.magazine
			if gun and mag and mag.size == gun.magSize and table.find(mag.fits, id) then
				if best == nil or def.price < best.price then
					best = def
				end
			end
		end
		local new: Size | false = if best then best.size else false
		usual[id] = new
		known = new
	end
	return known or nil
end

-- Whether this magazine makes that gun higher.
function Grown.high(gun: string, magazine: string): boolean
	local def, size = Items.get(magazine), usualOf(gun)
	return def ~= nil and size ~= nil and (def.size.w > size.w or def.size.h > size.h)
end

local function hasLong(item: Item): boolean
	for _, part in item.parts or {} do
		if Grown.long(part.id) or hasLong(part) then
			return true
		end
	end
	return false
end

-- Cells more in length and in height. Nothing for what isn't a gun.
function Grown.by(item: Item): (number, number)
	local def = Items.get(item.id)
	if def == nil or not def.gun or item.parts == nil then
		return 0, 0
	end
	local magazine = item.parts.magazine
	return if hasLong(item) then 1 else 0, if magazine and Grown.high(item.id, magazine.id) then 1 else 0
end

return Grown
