--!strict
-- Every gun in the game by id: its figures are in Figures, its points in Points.
local Figures = require("@self/Figures")
local GunData = require("./Gunsmith/Data/Guns")
local Make = require("@self/Make")
local Points = require("@self/Points")
local Types = require("@self/Types")

export type Gun = Types.Gun
export type Rig = Types.Rig
export type FireMode = Types.FireMode
export type ReloadKind = Types.ReloadKind

local list: { Types.Gun } = {}
local byId: { [string]: Types.Gun } = {}
for id, figures in Figures do
	local data = assert(GunData[id], `{id} has no gunsmith data`)
	local rig = assert(Points[id], `{id} has no points`)
	local gun = Make.gun(id, figures, data.caliber, data.class, rig)
	table.insert(list, gun)
	byId[id] = gun
end
-- The same order everywhere, so one seed gives the same raid.
table.sort(list, function(a: Types.Gun, b: Types.Gun)
	return a.id < b.id
end)

return {
	list = list,
	get = function(id: string): Types.Gun?
		return byId[id]
	end,
}
