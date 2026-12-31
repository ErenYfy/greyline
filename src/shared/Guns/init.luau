--!strict
-- Every gun in the game by id: its figures are in Figures, its points in Points
-- and where hands hold it in Grips.
local Figures = require("@self/Figures")
local Grips = require("@self/Grips")
local GunData = require("./Gunsmith/Data/Guns")
local Make = require("@self/Make")
local Points = require("@self/Points")
local Types = require("@self/Types")

export type Gun = Types.Gun
export type Rig = Types.Rig
export type Device = Types.Device
export type FireMode = Types.FireMode
export type ReloadKind = Types.ReloadKind
export type Jam = Types.Jam
export type Magnifies = Types.Magnifies

local list: { Types.Gun } = {}
local byId: { [string]: Types.Gun } = {}
for id, figures in Figures do
	local data = assert(GunData[id], `{id} has no gunsmith data`)
	local at = assert(Points[id], `{id} has no points`)
	local rig = {
		points = at.points,
		pivots = at.pivots,
		min = at.min,
		max = at.max,
		grips = assert(Grips[id], `{id} isn't measured, run tools/holds/grips.py`),
	}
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
