--!strict
-- Building guns out of parts: what fits, what it does, how it looks. Other
-- systems use this file; the rest of the folder is how it works.
local Build = require("@self/Build")
local Fit = require("@self/Fit")
local Parts = require("@self/Parts")
local Types = require("@self/Types")

export type Part = Types.Part
export type Problem = Fit.Problem
export type Spot = Fit.Spot
export type Choice = Fit.Choice
export type Layout = Build.Layout
export type Totals = Build.Totals

local BENCH: { [string]: boolean } = {
	barrel = true,
	gasblock = true,
	gastube = true,
	receiver = true,
	slide = true,
	handguard = true,
	tube = true,
	rail_ext = true,
}

return {
	part = Parts.get,
	-- Is this a gun that parts go on?
	moddable = function(id: string): boolean
		return Fit.data(id) ~= nil
	end,
	reach = Fit.reach,
	mend = Fit.mend,
	look = Fit.look,
	spots = Fit.spots,
	choices = Fit.choices,
	-- Could this part ever go there, whatever else is on? Quicker than `check`.
	suits = function(gun: string, slot: Types.Slot, id: string): boolean
		local data, part = Fit.data(gun), Parts.get(id)
		return data ~= nil and part ~= nil and Fit.suits(data, slot, part) == nil
	end,
	check = Fit.check,
	swap = Fit.swap,
	missing = Fit.missing,
	zoom = Fit.zoom,
	-- "@suppressor", "@dot" or "@scope", as in a part's rules.
	means = Fit.means,
	-- These need a bench: not in a raid.
	bench = function(kind: string): boolean
		return BENCH[kind] == true
	end,
	factory = Fit.factory,
	gun = Build.gun,
	layout = Build.layout,
	change = Build.change,
}
