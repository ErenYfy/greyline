--!strict
-- How a sound comes through walls: quieter, and with less of the high tones the
-- more there is in between. Next to an open door or a corner it comes round.
local Muffling = {}

-- The first thing from here along `move`, and how much of a wall it is: 1 for
-- brick, less for glass, 0 for what sound passes. Nil when nothing is there.
export type Cast = (from: Vector3, move: Vector3) -> (Vector3?, number?)

local MOST = 3 -- walls; more than that is as good as nothing left
local THICK = 1.2 -- studs behind a wall's face where the next one may begin
local AT = 0.8 -- studs; what is this close to the sound is what makes it
local CLOSE = 4 -- studs, nearer than that it's in the same room
local ROUND = 4 -- studs a sound finds a way past an edge
local BENT = 0.35 -- share of the wall still heard when it came round

local QUIETER = 0.75 -- each wall leaves this much of it
local HIGH, MID = -16, -5 -- decibels each wall takes from the high and middle tones

local function between(from: Vector3, to: Vector3, cast: Cast): number
	local walls = 0
	for _ = 1, 8 do
		local move = to - from
		if move.Magnitude <= AT then
			break
		end
		local at, wall = cast(from, move)
		if at == nil or (to - at).Magnitude <= AT then
			break
		end
		walls += wall or 1
		local on = at + move.Unit * THICK
		if walls >= MOST or (on - at).Magnitude >= (to - at).Magnitude then
			break
		end
		from = on
	end
	return math.min(walls, MOST)
end

-- How many walls lie between the ears and a sound. In the open that costs one look.
function Muffling.walls(ear: Vector3, source: Vector3, cast: Cast): number
	local move = source - ear
	if move.Magnitude < CLOSE then
		return 0
	end
	local straight = between(ear, source, cast)
	if straight == 0 then
		return 0
	end
	local side = Vector3.new(-move.Z, 0, move.X)
	side = if side.Magnitude > 0.01 then side.Unit else Vector3.new(1, 0, 0)
	local best = straight
	for _, way in { side, -side, Vector3.new(0, 1, 0) } do
		local past = source + way * ROUND
		local first = between(ear, past, cast)
		if first < best then
			best = math.min(best, first + between(past, source, cast))
		end
	end
	return best + (straight - best) * BENT
end

-- What is left of the volume, and decibels for the high and the middle tones.
function Muffling.effect(walls: number): (number, number, number)
	return QUIETER ^ walls, HIGH * walls, MID * walls
end

return Muffling
