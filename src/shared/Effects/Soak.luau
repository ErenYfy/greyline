--!strict
-- How surfaces take up rain.
local Soak = {}

Soak.DARK = 0.34 -- darker by this share when soaked
Soak.SHINE = 0.09 -- reflectance on top

local FILLS, DRIES = 70, 420 -- seconds from dry to soaked in the heaviest rain, and back
local THICK = 2.5 -- studs, a floor is no thicker; walls stay as they are

local SOAKS: { [string]: boolean } = {
	asphalt = true,
	cobble = true,
	concrete = true,
	slabs = true,
	planks = true,
	roofing = true,
	rooftile = true,
}

-- Whether a piece of the map with this surface and size lies there like a floor.
function Soak.soaks(surface: string, x: number, y: number, z: number): boolean
	return SOAKS[surface] == true and y <= THICK and x > y * 2 and z > y * 2
end

function Soak.step(wet: number, rain: number, dt: number): number
	if rain > wet then
		return math.min(rain, wet + rain * dt / FILLS)
	end
	return math.max(rain, wet - dt / DRIES)
end

return Soak
