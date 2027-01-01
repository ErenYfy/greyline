--!strict
-- Every item in the game by id. Each file next to this one returns a list.
local Types = require("@self/Types")

export type Def = Types.Def
export type Item = Types.Item
export type Slot = Types.Slot
export type Zone = Types.Zone
export type Area = Types.Area
export type Ammo = Types.Ammo

local files: { { Types.Def } } = {
	require("@self/Guns"),
	require("@self/GunParts"),
	require("@self/Ammo"),
	require("@self/Medical"),
	require("@self/Food"),
	require("@self/Keys"),
	require("@self/Raid"),
	require("@self/Grenades"),
	require("@self/Melee"),
	require("@self/Goods"),
	require("@self/QuestTools"),
	require("@self/Cases"),
	require("@self/Headwear"),
	require("@self/Bodywear"),
}

local list: { Types.Def } = {}
local byId: { [string]: Types.Def } = {}
-- What a caliber is called: its plain round without the word for the kind, "5.56".
local calibers: { [string]: string } = {}
for _, file in files do
	for _, def in file do
		assert(byId[def.id] == nil, `item {def.id} is listed twice`)
		byId[def.id] = def
		table.insert(list, def)
		if def.ammo and calibers[def.ammo.caliber] == nil then
			calibers[def.ammo.caliber] = string.match(def.short, "^(.+) %S+$") or def.short
		end
	end
end

return {
	list = list,
	get = function(id: string): Types.Def?
		return byId[id]
	end,
	name = function(id: string): string
		local def = byId[id]
		return if def then def.name else id
	end,
	caliber = function(id: string): string
		return calibers[id] or id
	end,
}
