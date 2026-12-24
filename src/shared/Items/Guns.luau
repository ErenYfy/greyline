--!strict
-- Every gun without any parts on it, straight from its figures. Parts and
-- magazines are in GunParts, rounds in Ammo.
local Figures = require("../Guns/Figures")
local Fit = require("../Gunsmith/Fit")
local Guns = require("../Guns")
local Numbers = require("../Gunsmith/Numbers")
local Types = require("./Types")

local CELL = 0.61 -- studs of gun for one cell in the inventory
local LIGHTEST = 0.25 -- kg of bare gun, whatever its parts weigh

-- The figures weigh the gun with the parts it comes with.
local function bare(id: string, weight: number): number
	local data = Fit.data(id)
	for _, part in if data then data.factory else {} do
		local numbers = Numbers[part]
		weight -= if numbers then numbers.kg else 0
	end
	return math.max(LIGHTEST, math.floor(weight * 100 + 0.5) / 100)
end

local LONG: { Types.Slot } = { "primary", "secondary" }
local SHORT: { Types.Slot } = { "holster" }

local list: { Types.Def } = {}
for _, gun in Guns.list do
	local figures = Figures[gun.id]
	local data = Fit.data(gun.id)
	local pistol = data ~= nil and data.class == "pistol"
	local length = gun.rig.max.Z - gun.rig.min.Z
	table.insert(list, {
		id = gun.id,
		name = figures.name,
		short = figures.short,
		size = {
			w = math.clamp(math.ceil(length / CELL), 2, 7),
			h = if pistol then 1 else 2,
		},
		weight = bare(gun.id, figures.weight),
		price = figures.price,
		stack = 1,
		slots = if pistol then SHORT else LONG,
		gun = gun.id,
		holds = if gun.inside then { caliber = gun.caliber, size = gun.inside } else nil,
	})
end

return list
