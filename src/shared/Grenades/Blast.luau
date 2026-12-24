--!strict
-- What a fragmentation grenade does to one body part at a distance.
local Grenades = require("../Grenades")

local Blast = {}

local MOST = 5 -- fragments into one body part

-- How many fragments hit something with this face (square studs) turned to it.
function Blast.hits(frag: Grenades.Frag, face: number, distance: number, roll: () -> number): number
	if distance >= frag.reach then
		return 0
	end
	local d = math.max(distance, 1.5)
	local expected = math.min(frag.pieces * face / (4 * math.pi * d * d), MOST)
	local count = math.floor(expected)
	return if roll() < expected - count then count + 1 else count
end

-- Fragments lose their force quickly.
function Blast.force(frag: Grenades.Frag, distance: number): number
	return 1 - 0.6 * math.clamp(distance / frag.reach, 0, 1)
end

function Blast.pressure(frag: Grenades.Frag, distance: number): number
	local near = 1 - math.clamp(distance / frag.pressureReach, 0, 1)
	return frag.pressure * near * near
end

return Blast
