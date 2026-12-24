--!strict
-- Finds the underside of a gun, so a hand is on it and not next to it.
local GunTypes = require("../Guns/Types")

local Grip = {}

-- The lowest part of the gun at `z`, or at the nearest place that was measured.
function Grip.under(rig: GunTypes.Rig, z: number): Vector3
	local line = rig.grips.under
	for i = 2, #line do
		local a, b = line[i - 1], line[i]
		if z <= b.Z then
			return a:Lerp(b, math.clamp((z - a.Z) / (b.Z - a.Z), 0, 1))
		end
	end
	return line[#line]
end

return Grip
