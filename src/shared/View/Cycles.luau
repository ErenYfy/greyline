--!strict
-- Working the action by hand between two shots, as shares of the time it takes.
-- One for every kind of action, like the reloads.
export type Lean = { at: number, turn: Vector3, move: Vector3? }
export type Cycle = {
	hand: "trigger" | "support", -- which one does it
	lift: { number }?, -- a bolt handle turns up from, to, and down again from, to
	rack: { number }, -- back from, to, forward from, to
	sounds: { { at: number, name: string } }, -- each as it arrives: handle up, bolt back, shut, handle down
	out: number, -- the empty case flies out
	lean: { Lean }, -- the gun goes with the hand that works it
	bumps: { { at: number, turn: Vector3, back: number } }, -- degrees and studs a second, as it stops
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
			{ at = 0.28, name = "boltUp" },
			{ at = 0.46, name = "chamberBack" },
			{ at = 0.7, name = "chamberForward" },
			{ at = 0.8, name = "boltDown" },
		},
		out = 0.44,
		lean = {
			{ at = 0.1, turn = Vector3.zero },
			{ at = 0.28, turn = Vector3.new(-0.6, 0.8, 5), move = Vector3.new(-0.015, -0.02, 0.01) },
			{ at = 0.45, turn = Vector3.new(1.6, -1, 6.5), move = Vector3.new(0, -0.03, 0.07) },
			{ at = 0.53, turn = Vector3.new(1.3, -0.8, 6), move = Vector3.new(0, -0.03, 0.06) },
			{ at = 0.69, turn = Vector3.new(-1, 0.4, 4), move = Vector3.new(0, -0.015, -0.02) },
			{ at = 0.81, turn = Vector3.new(-0.5, -0.4, -1.5), move = Vector3.new(0.005, -0.012, 0) },
			{ at = 1, turn = Vector3.zero },
		},
		bumps = {
			{ at = 0.28, turn = Vector3.new(0, 0, 22), back = 0 },
			{ at = 0.46, turn = Vector3.new(26, -8, 0), back = 0.45 },
			{ at = 0.7, turn = Vector3.new(-24, 6, 0), back = -0.35 },
			{ at = 0.8, turn = Vector3.new(-8, 0, -26), back = 0 },
		},
	},
	pump = {
		hand = "support",
		rack = { 0, 0.4, 0.48, 0.9 },
		sounds = { { at = 0.4, name = "chamberBack" }, { at = 0.9, name = "chamberForward" } },
		out = 0.36,
		lean = {
			{ at = 0, turn = Vector3.zero },
			{ at = 0.38, turn = Vector3.new(4.2, 2.4, 5), move = Vector3.new(-0.015, -0.035, 0.12) },
			{ at = 0.48, turn = Vector3.new(3.6, 2, 4.4), move = Vector3.new(-0.015, -0.03, 0.1) },
			{ at = 0.88, turn = Vector3.new(-2, -0.8, -1.2), move = Vector3.new(0, -0.012, -0.04) },
			{ at = 1, turn = Vector3.zero },
		},
		bumps = {
			{ at = 0.4, turn = Vector3.new(30, 8, 6), back = 0.6 },
			{ at = 0.9, turn = Vector3.new(-34, -6, -6), back = -0.5 },
		},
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
