--!strict
-- What a blow does once it lands: it goes on through the air, sticks in somebody
-- and is torn out again, or bounces off a wall with the hand still shaking.
local Ease = require("../Core/Ease")
local Melee = require("../Melee")

export type Kind = "air" | "person" | "hard"

export type Contact = {
	at: number, -- how far through the swing
	by: Vector3, -- where the hands are apart from it
	turn: Vector3, -- and how the weapon is turned, in radians
	head: Vector3, -- what the view does: radians up, unused, roll to the left
	over: boolean,
}

local Contact = {}

-- Seconds the swing is held up by what it hit.
Contact.HOLDS = { air = 0, person = 0.13, hard = 0.1 } :: { [Kind]: number }

local SINKS = 0.045 -- of the swing it still goes into somebody
local BACK = 0.14 -- of the swing it is thrown back by a wall
local THROWN = 0.12 -- seconds that takes
local DROPS = Vector3.new(0.25, -1.9, 0.35) -- and then the arm comes down
local WEIGHT = { slash = 1, back = 1, stab = 1.25, chop = 1.6 } -- of the knock

local function shiver(since: number, pace: number, fades: number): number
	return math.sin(since * pace) * math.exp(-since / fades)
end

-- `since` is seconds after it landed, `time` how long the whole swing takes.
function Contact.solve(kind: Kind, move: string, since: number, time: number): Contact
	local left = (1 - Melee.IMPACT) * time
	local weight = (WEIGHT :: any)[move] or 1
	-- Which way the blade was going across the view.
	local side = if move == "back" then -1 elseif move == "slash" then 1 else 0.25
	local down = if move == "chop" then 1 elseif move == "stab" then 0.35 else 0.2
	if kind == "air" then
		return {
			at = math.min(1, Melee.IMPACT + since / time),
			by = Vector3.zero,
			turn = Vector3.zero,
			head = Vector3.zero,
			over = since >= left,
		}
	end
	local holds = Contact.HOLDS[kind]
	local knock = weight * Ease.ramp(since, 0, 0.03) * math.exp(-since / 0.11)
	if kind == "person" then
		-- In with a jolt, held fast, then torn free.
		local sunk = SINKS * Ease.ramp(since, 0, 0.05)
		local free = math.max(0, since - holds)
		local shake = shiver(since, 60, 0.05) * 0.02 * weight
		local dig = Ease.ramp(since, 0.01, 0.06) * (1 - Ease.ramp(since, holds - 0.02, holds + 0.09))
		return {
			at = math.min(
				1,
				Melee.IMPACT + sunk + (1 - Melee.IMPACT - SINKS) * Ease.inQuad(math.min(1, free / left))
			),
			by = Vector3.new(-0.05 * side * dig + shake, -0.05 * down * dig, -0.1 * dig),
			turn = Vector3.new(-0.1 * down * dig + shake, 0.12 * side * dig, 0),
			head = Vector3.new(-0.026 * down - 0.006, 0, 0.022 * side) * knock,
			over = free >= left,
		}
	end
	-- Off the wall the way it came, ringing, and down.
	local off = Ease.outCubic(math.clamp(since / THROWN, 0, 1))
	local ring = shiver(since, 95, 0.07) * weight
	local lower = Ease.ramp(since, holds, holds + left)
	return {
		at = Melee.IMPACT - BACK * off * (if move == "stab" then 0.7 else 1),
		by = DROPS * lower * lower + Vector3.new(0.018 * ring, 0.014 * ring, 0.09 * off * (1 - lower)),
		turn = Vector3.new(0.05 * ring, 0.03 * ring, 0.07 * ring),
		head = Vector3.new(0.024 * down + 0.008, 0, -0.03 * side) * knock,
		over = since >= holds + left,
	}
end

return Contact
