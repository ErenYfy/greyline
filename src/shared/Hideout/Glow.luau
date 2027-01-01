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

-- How much of its brightness each may give. Fires burn as they always did.
function Glow.shares(lamps: { Lamp }): { number }
	local shares = {}
	for i, lamp in lamps do
		if lamp.fire then
			shares[i] = 1
			continue
		end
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
		shares[i] = if others > 0 then math.clamp((Glow.MOST - fires) / others, LEAST, 1) else 1
	end
	return shares
end

return Glow
