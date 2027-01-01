--!strict
-- A gun as a player might build it, for pictures: a dot or holo sight (on a mount where the
-- gun needs one), sometimes another handguard, a foregrip, a light, something on the muzzle
-- and a bigger magazine. The same seed is always the same build.
local harness = require("../../tests/harness")
local Fit = harness.shared("Gunsmith/Fit")
local Gunsmith = harness.shared("Gunsmith")
local Inventory = harness.shared("Inventory")
local Parts = harness.shared("Gunsmith/Parts")

local function typical(gun: any, seed: number, uid: () -> string)
	local own = seed
	for _, letter in { string.byte(gun.id, 1, -1) } do
		own = (own * 31 + letter) % 1000003
	end
	math.randomseed(own)
	local function put(kind: string, word: string?): boolean
		local found: { { any } } = {}
		for _, spot in Fit.spots(gun) do
			for _, part in Parts.list do
				if
					part.kind == kind
					and not spot.closed
					and (word == nil or string.find(part.id, word))
					and (spot.part == nil or spot.part.kind == kind)
					and Fit.fits(gun.id, spot.slot, part.id)
				then
					table.insert(found, { spot, part.id })
				end
			end
		end
		for _ = 1, math.min(8, #found) do
			local one = table.remove(found, math.random(1, #found)) :: any
			local _, problem =
				Gunsmith.swap(gun, one[1].holder.uid, one[1].slot.name, Inventory.new(one[2], uid()))
			if problem == nil then
				return true
			end
		end
		return false
	end
	if math.random() < 0.5 then
		put("handguard")
	end
	local sight = if math.random() < 0.5 then "^optic_dot" else "^optic_[hr][od]l?"
	if not put("optic", sight) and not put("optic", "^optic_dot") and put("mount") then
		local _ = put("optic", sight) or put("optic", "^optic_dot") or put("optic", "^optic_[hr]")
	end
	put("foregrip")
	put("tactical", if math.random() < 0.7 then "light" else nil)
	put("muzzle", if math.random() < 0.5 then "supp" else nil)
	put("magazine")
end

return typical
