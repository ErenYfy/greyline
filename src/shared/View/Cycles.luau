--!strict
-- Working the action by hand between two shots, as shares of the time it takes.
-- One for every kind of action, like the reloads.
export type Cycle = {
	hand: "trigger" | "support", -- which one does it
	lift: { number }?, -- a bolt handle turns up from, to, and down again from, to
	rack: { number }, -- back from, to, forward from, to
	sounds: { { at: number, name: string } },
	out: number, -- the empty case flies out
}

local Cycles = {}

local DELAY = 0.12 -- seconds of recoil first
local SHARE = 0.75 -- of the time between two shots

local cycles: { [string]: Cycle } = {
	bolt = {
		hand = "trigger",
		lift = { 0.18, 0.28, 0.7, 0.8 },
		rack = { 0.28, 0.46, 0.52, 0.7 },
		sounds = {
			{ at = 0.2, name = "boltUp" },
			{ at = 0.32, name = "chamberBack" },
			{ at = 0.58, name = "chamberForward" },
			{ at = 0.74, name = "boltDown" },
		},
		out = 0.44,
	},
	pump = {
		hand = "support",
		rack = { 0, 0.4, 0.48, 0.9 },
		sounds = { { at = 0.12, name = "chamberBack" }, { at = 0.6, name = "chamberForward" } },
		out = 0.36,
	},
}

function Cycles.get(action: string): Cycle?
	return cycles[action]
end

function Cycles.length(rpm: number): number
	return 60 / rpm * SHARE
end

-- How far along it is this long after a shot, or nil when it's done.
function Cycles.at(rpm: number, sinceShot: number): number?
	local progress = (sinceShot - DELAY) / Cycles.length(rpm)
	return if progress >= 0 and progress < 1 then progress else nil
end

return Cycles
