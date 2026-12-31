--!strict
-- The light somebody carries, for the eyes of enemies: how brightly it falls on
-- whoever stands in it.
local Beam = {}

Beam.REACH = 60 -- studs, the most a light in Roblox does
Beam.GUN = 62 -- degrees across, as client/Lamps draws it
local MIDDLE = 11 -- degrees from the middle in which it's brightest
local BRIGHT = 0.95
local OUTER = 0.55 -- of that at the edge

function Beam.lights(offset: Vector3, way: Vector3, wide: number): number
	local away = offset.Magnitude
	if away >= Beam.REACH or away < 0.1 then
		return 0
	end
	local off = math.deg(math.acos(math.clamp(offset:Dot(way.Unit) / away, -1, 1)))
	if off > wide / 2 then
		return 0
	end
	local edge = math.clamp((off - MIDDLE) / math.max(1, wide / 2 - MIDDLE), 0, 1)
	return BRIGHT * (1 + (OUTER - 1) * edge) * (1 - (away / Beam.REACH) ^ 2)
end

return Beam
