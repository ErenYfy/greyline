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

local FIST = 0.18 -- studs a hand takes up, from its middle

-- The nearest place to `z` where nothing else hangs in the way of the hand: behind
-- it, or in front of it when there is no room up to the magazine.
function Grip.free(rig: GunTypes.Rig, z: number, front: number): number
	local line = rig.grips.under
	local back = line[#line].Z
	local free = z
	for _ = 1, 3 do
		for _, ends in rig.grips.busy or {} do
			if free > ends[1] - FIST and free < ends[2] + FIST then
				free = ends[2] + FIST
			end
		end
	end
	if free <= back then
		return free
	end
	for _, ends in rig.grips.busy or {} do
		free = math.min(free, ends[1] - FIST)
	end
	return if free >= front then free else math.min(z, back)
end

return Grip
