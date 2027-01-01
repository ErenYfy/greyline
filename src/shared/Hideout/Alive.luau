--!strict
-- What moves in the hideout by itself: lamps when the power goes and comes, fires, the fan.
local Flicker = require("../Effects/Flicker")

local Alive = {}

local DYING = 0.5 -- seconds the lamps stutter before they are out
local STRIKE = 0.7 -- and before a tube is steady
local BEAT = 16 -- a second
local CALM = 0.6 -- a stove wavers less than a fire in a drum
local FAR = 40 -- studs further from the generator: a second later
local LAST = 2.4 -- but no room waits longer
local TOP, SPIN_UP, SPIN_DOWN = 9, 0.5, 0.35 -- radians a second; how fast it gets there

-- How long after the generator starts a room that far from it has light.
function Alive.delay(far: number): number
	return math.min(LAST, far / FAR)
end

-- Share of a lamp's light, `since` seconds after the power came or went.
function Alive.lamp(since: number, delay: number, seed: number, on: boolean): number
	local t = if on then since - delay else since
	if t < 0 then
		return 0
	elseif t >= (if on then STRIKE else DYING) then
		return if on then 1 else 0
	end
	local lucky = Flicker.seed(math.floor(t * BEAT), seed, 1) > 0.5
	return if lucky then (if on then 0.8 else 0.5) else 0.06
end

-- Whether any lamp still changes.
function Alive.settled(since: number, on: boolean): boolean
	return since > (if on then LAST + STRIKE else DYING)
end

function Alive.fire(now: number, seed: number): number
	return 1 + (Flicker.fire(now, seed) - 1) * CALM
end

-- The fan's new speed: it takes its time to start, and longer to stop.
function Alive.turn(speed: number, dt: number, on: boolean): number
	local goal, pace = if on then TOP else 0, if on then SPIN_UP else SPIN_DOWN
	return speed + (goal - speed) * (1 - math.exp(-dt * pace))
end

return Alive
