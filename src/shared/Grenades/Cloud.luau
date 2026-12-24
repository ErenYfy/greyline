--!strict
-- How big a smoke cloud is over time, and whether it hides something.
local Grenades = require("../Grenades")

local Cloud = {}

local GROWS = 5 -- seconds
local FADES = 9

-- Studs. Zero once it's gone.
function Cloud.radius(smoke: Grenades.Smoke, age: number): number
	if age <= 0 or age >= smoke.seconds then
		return 0
	end
	local grown = 1 - (1 - math.clamp(age / GROWS, 0, 1)) ^ 2
	local left = math.clamp((smoke.seconds - age) / FADES, 0, 1)
	return smoke.radius * grown * left
end

-- The middle of the cloud, above where the grenade lies.
function Cloud.middle(position: Vector3, radius: number): Vector3
	return position + Vector3.new(0, radius * 0.45, 0)
end

-- Whether a line of sight goes through thick smoke. The edge is too thin to hide.
function Cloud.hides(position: Vector3, radius: number, from: Vector3, to: Vector3): boolean
	if radius <= 0 then
		return false
	end
	local middle, line = Cloud.middle(position, radius), to - from
	local length = line.Magnitude
	local along = if length > 0 then math.clamp((middle - from):Dot(line.Unit), 0, length) else 0
	local closest = if length > 0 then from + line.Unit * along else from
	return (closest - middle).Magnitude < radius * 0.75
end

return Cloud
