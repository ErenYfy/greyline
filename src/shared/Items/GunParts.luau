--!strict
-- Gun parts and magazines as items. Only the ones that go on a gun that is in
-- the game, and only when there is something to show for them: a model of their
-- own, or a piece of the gun they come on.
local Fit = require("../Gunsmith/Fit")
local Guns = require("../Guns")
local Numbers = require("../Gunsmith/Numbers")
local Parts = require("../Gunsmith/Parts")
local Types = require("./Types")

local wanted: { [string]: boolean } = {}
local fits: { [string]: { string } } = {}
for _, gun in Guns.list do
	local data = Fit.data(gun.id)
	for id in Fit.reach(gun.id) do
		local part = Parts.get(id)
		if part and (part.made or (data and data.art[id])) then
			wanted[id] = true
			fits[id] = fits[id] or {}
			table.insert(fits[id], gun.id)
		end
	end
end

-- Clips and speedloaders don't stay on the gun, so no place on it takes them.
for _, part in Parts.list do
	for _, id in if part.kind == "magazine" then part.guns or {} else {} do
		local known = Guns.get(id)
		if part.made and known and known.inside then
			wanted[part.id] = true
			fits[part.id] = fits[part.id] or {}
			table.insert(fits[part.id], id)
		end
	end
end

local list: { Types.Def } = {}
for _, part in Parts.list do
	local numbers = Numbers[part.id]
	if wanted[part.id] and numbers then
		table.insert(list, {
			id = part.id,
			name = part.name,
			short = part.short,
			size = { w = numbers.w, h = numbers.h },
			weight = numbers.kg,
			price = numbers.price,
			stack = 1,
			slots = {},
			part = part.id,
			guns = fits[part.id],
			magazine = if part.kind == "magazine"
				then {
					caliber = part.caliber :: string,
					size = part.rounds :: number,
					fits = fits[part.id],
				}
				else nil,
		})
	end
end

return list
