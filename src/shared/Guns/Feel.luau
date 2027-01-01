--!strict
-- What the rounds and the weight alone don't say: how each kind of gun behaves
-- in somebody's hands. Shares of the usual rifle, which is 1 in everything.
-- A pistol has no stock and flips, a machine gun drags the shooter sideways, a
-- sniper rifle throws the view off and takes its time to find back.
local Drills = require("./Drills")
local Figures = require("./Figures")
local Types = require("./Types")

export type Kind = Types.Kind

export type Feel = {
	climb: number, -- on top of what the round does: the view up
	side: number, -- and to the sides
	kick: number, -- the gun back
	tilt: number, -- the gun up
	pace: number, -- how quickly the gun comes back from a shot
	home: number, -- how quickly the view does
	belt: number, -- kg of rounds it carries that aren't in its weight
}

-- What the way its action works adds to that, shares again.
export type Action = { climb: number, side: number, kick: number, tilt: number, pace: number, rattle: number }

local Feel = {}

local SMALL = {
	["9x18"] = true,
	["9x19"] = true,
	["9x21"] = true,
	["45"] = true,
	["46"] = true,
	["57"] = true,
	["357"] = true,
}

local kinds: { [Kind]: Feel } = {
	rifle = { climb = 1, side = 1, kick = 1, tilt = 1, pace = 1, home = 1, belt = 0 },
	smg = { climb = 0.62, side = 0.85, kick = 0.85, tilt = 0.7, pace = 1.2, home = 1.2, belt = 0 },
	pistol = { climb = 1.4, side = 0.55, kick = 0.7, tilt = 3.8, pace = 0.68, home = 1.15, belt = 0 },
	shotgun = { climb = 1.1, side = 0.65, kick = 1.15, tilt = 1.1, pace = 0.55, home = 0.62, belt = 0 },
	marksman = { climb = 1.05, side = 0.8, kick = 1.2, tilt = 0.9, pace = 0.78, home = 0.75, belt = 0 },
	sniper = { climb = 1.6, side = 1.3, kick = 1.8, tilt = 1.3, pace = 0.5, home = 0.48, belt = 0 },
	machine = { climb = 1.55, side = 4, kick = 1.5, tilt = 1.2, pace = 0.8, home = 0.7, belt = 3 },
}

local actions: { [Drills.Works]: Action } = {
	gas = { climb = 1, side = 1, kick = 1, tilt = 1, pace = 1, rattle = 1 },
	short = { climb = 1, side = 1.08, kick = 1.04, tilt = 1.03, pace = 0.98, rattle = 1.15 },
	-- A pound of steel going back and forth under the cheek.
	long = { climb = 1.03, side = 1.28, kick = 1.08, tilt = 1.12, pace = 0.92, rattle = 1.45 },
	roller = { climb = 0.94, side = 0.85, kick = 1, tilt = 0.9, pace = 1.06, rattle = 0.8 },
	recoil = { climb = 1, side = 1.05, kick = 0.88, tilt = 1, pace = 0.85, rattle = 1.25 },
	blowback = { climb = 0.97, side = 1.1, kick = 1.15, tilt = 1.05, pace = 0.95, rattle = 1.5 },
	hand = { climb = 1, side = 1, kick = 1, tilt = 1, pace = 1, rattle = 0.7 },
}

function Feel.kind(figures: Figures.Figures, caliber: string, class: string): Kind
	if class == "pistol" then
		return "pistol"
	elseif caliber == "12" then
		return "shotgun"
	elseif figures.feed == "belt" then
		return "machine"
	elseif figures.action == "bolt" or caliber == "50" then
		return "sniper"
	elseif class == "marksman" then
		return "marksman"
	end
	return if SMALL[caliber] then "smg" else "rifle"
end

function Feel.of(kind: Kind): Feel
	return kinds[kind]
end

function Feel.action(works: Drills.Works): Action
	return actions[works]
end

return Feel
