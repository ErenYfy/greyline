--!strict
-- What a bad leg and a bad arm do to the one who has them. `limp` and `arm` are
-- what Health/Shown makes of the body: 0 is healthy, 1 as bad as it gets, below
-- 0 it's the left one. Painkillers take most of it away.
local Ease = require("../Core/Ease")

local Ailing = {}

-- Legs.
Ailing.HURRIES = 0.42 -- a bad leg carries for this much less of a step, the good one for more
Ailing.DRAGS = 0.3 -- of the speed is gone while the bad one carries
Ailing.JARS = 0.35 -- of the speed a landing costs on top
Ailing.BREAKS = 0.6 -- so much worse at once, and the leg gives way under them
Ailing.BUCKLES = 0.55 -- of the speed is gone then
Ailing.HEAVY = { 0.45, 1.3 } -- how loud the two steps are, the bad one first

-- Arms.
local SLOWER = 0.45 -- to bring the sights up
local TIRES = 0.9 -- faster, with the sights up
local LOOSE = 0.18 -- more of every kick gets through
local SAGS = 1.1 -- seconds from one giving in of the arm to the next, about

-- How many times faster than usual a step goes by. `side` is which foot carries,
-- 1 the right one. Over two steps it comes to nothing.
function Ailing.hurry(limp: number, side: number): number
	return 1 / (1 - Ailing.HURRIES * limp * side)
end

-- How much of the body is on the bad leg right now, 0 to 1.
function Ailing.load(limp: number, side: number): number
	return math.max(0, limp * side)
end

-- How loud a step is, and whether it is the right foot's.
function Ailing.step(limp: number, right: boolean): number
	if limp == 0 then
		return 1
	end
	local bad = (limp > 0) == right
	return 1 + (Ailing.HEAVY[if bad then 1 else 2] - 1) * math.min(1, math.abs(limp) * 1.3)
end

-- What bringing up the sights takes, holding them up costs, and every shot does.
function Ailing.slower(arm: number): number
	return 1 + SLOWER * math.abs(arm)
end

function Ailing.tires(arm: number): number
	return 1 + TIRES * math.abs(arm)
end

function Ailing.kick(arm: number): number
	return 1 + LOOSE * math.abs(arm)
end

-- The gun in a bad arm. The left one holds it up in front, so the muzzle sinks;
-- the right one has the grip, so the whole gun hangs and tips over. Now and then
-- the arm gives in and catches it again. With the sights up little of it is left.
function Ailing.gun(arm: number, aim: number, clock: number): CFrame
	local bad = math.abs(arm)
	if bad == 0 then
		return CFrame.identity
	end
	local free = 1 - 0.85 * aim
	-- Down quickly, up slowly, and never twice the same way.
	local t = clock / SAGS / 2.4
	local round, n = t % 1, math.floor(t)
	local deep = 0.35 + 0.65 * ((math.sin(n * 12.9898) * 43758.5453) % 1)
	local sag = Ease.window(round, 0, 0.12, 0.16, 0.55) * deep
	local down = bad * (1 + 0.7 * sag)
	if arm < 0 then
		return CFrame.new(0, -0.035 * down * free, 0)
			* CFrame.Angles(
				math.rad(-3.4 * down * free),
				math.rad(-1.2 * down * free),
				math.rad(2.2 * down * free)
			)
	end
	return CFrame.new(0.02 * down * free, -0.085 * down * free, 0.05 * down * free)
		* CFrame.Angles(math.rad(1.4 * down * free), math.rad(1.6 * down * free), math.rad(-5 * down * free))
end

return Ailing
