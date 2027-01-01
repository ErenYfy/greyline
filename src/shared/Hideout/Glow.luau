--!strict
-- How bright each lamp down here may be. Every station brings its own lamps, and
-- light goes through walls, so a finished hideout had ten times the light of one
-- room: in Studio all of it was pure white. Where many lamps reach a place, each
-- gives less.
local Glow = {}

export type Lamp = { at: { number }, range: number, bright: number, fire: boolean }

-- The sum of all lamps three feet over the floor. Measured in Studio with every
-- station finished: at 3 a white wall was ten times too bright, at 0.5 it is
-- about 190 of 255.
Glow.MOST = 0.5
-- And of lanterns and fires: where nothing was built, ten of them made every wall
-- a bright orange: in Studio they were blown out at a sum of 1.2. At this much a fire
-- is a bright place with dark ones between.
Glow.FIRES = 0.45
local LEFT = 0.2 -- beside a fire a lamp is still seen to be on
local LEAST = 0.05 -- a lamp stays one
local UNDER = 6 -- and is judged this far below itself

local function reach(lamp: Lamp, at: { number }): number
	local a = lamp.at
	local far = math.sqrt((a[1] - at[1]) ^ 2 + (a[2] - at[2]) ^ 2 + (a[3] - at[3]) ^ 2) / lamp.range
	return if far < 1 then lamp.bright * (1 - far * far) ^ 2 else 0
end

-- What all of them give at a place, each with its share.
function Glow.sum(lamps: { Lamp }, shares: { number }, at: { number }): number
	local all = 0
	for i, lamp in lamps do
		all += reach(lamp, at) * shares[i]
	end
	return all
end

-- How much of its brightness each may give. Fires come first, lamps get the rest.
function Glow.shares(lamps: { Lamp }): { number }
	local shares = {}
	for i, lamp in lamps do
		local under = { lamp.at[1], lamp.at[2] - UNDER, lamp.at[3] }
		local fires, others = 0, 0
		for _, other in lamps do
			local here = reach(other, under)
			if other.fire then
				fires += here
			else
				others += here
			end
		end
		if lamp.fire then
			shares[i] = math.clamp(Glow.FIRES / math.max(fires, 1e-3), LEAST, 1)
		else
			local left = math.max(Glow.MOST - fires, LEFT)
			shares[i] = if others > 0 then math.clamp(left / others, LEAST, 1) else 1
		end
	end
	return shares
end

return Glow
