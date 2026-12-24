--!strict
-- Which zone a body part belongs to, and which side of it was hit.
local Types = require("../Items/Types")

export type Zone = Types.Zone
export type Area = Types.Area

local Zones = {}

-- Most important first. Everything that goes through all zones uses this order.
Zones.list = { "head", "thorax", "stomach", "leftArm", "rightArm", "leftLeg", "rightLeg" } :: { Zone }

Zones.name = {
	head = "Head",
	thorax = "Chest",
	stomach = "Stomach",
	leftArm = "Left arm",
	rightArm = "Right arm",
	leftLeg = "Left leg",
	rightLeg = "Right leg",
} :: { [Zone]: string }

-- Losing one of these is death.
Zones.vital = { head = true, thorax = true } :: { [Zone]: boolean }

-- Only these have bones to break.
Zones.limb = { leftArm = true, rightArm = true, leftLeg = true, rightLeg = true } :: { [Zone]: boolean }

local PARTS: { [string]: Zone } = {
	Head = "head",
	UpperTorso = "thorax",
	HumanoidRootPart = "thorax",
	LowerTorso = "stomach",
	LeftUpperArm = "leftArm",
	LeftLowerArm = "leftArm",
	LeftHand = "leftArm",
	RightUpperArm = "rightArm",
	RightLowerArm = "rightArm",
	RightHand = "rightArm",
	LeftUpperLeg = "leftLeg",
	LeftLowerLeg = "leftLeg",
	LeftFoot = "leftLeg",
	RightUpperLeg = "rightLeg",
	RightLowerLeg = "rightLeg",
	RightFoot = "rightLeg",
}

function Zones.of(partName: string): Zone?
	return PARTS[partName]
end

function Zones.is(value: unknown): boolean
	return type(value) == "string" and Zones.name[value :: any] ~= nil
end

-- `point` is the hit in the part's own space, `size` the part's size. The
-- front of a part is -Z. Limbs are covered all around, so they have no areas.
function Zones.area(zone: Zone, point: Vector3, size: Vector3): Area?
	local x, y, z = point.X / size.X * 2, point.Y / size.Y * 2, point.Z / size.Z * 2
	local sideways = math.abs(x) > math.abs(z)
	if zone == "head" then
		if y > 0.5 then
			return "top"
		elseif sideways then
			return "ears"
		elseif z > 0 then
			return "back"
		end
		return if y > -0.25 then "face" else "jaw"
	elseif zone == "thorax" or zone == "stomach" then
		if sideways then
			return "side"
		end
		return if z > 0 then "back" else "front"
	end
	return nil
end

return Zones
