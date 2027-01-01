--!strict
-- Parts one would look at instead of past them with the sights up: a front sight that
-- isn't the one in use, irons at the side whose clamp is in the middle, a light on
-- top. They fade while aiming, as the gun's own front sight behind a dot does.
-- Empty mounts and suppressors stay, those are the player's choice.
local Guns = require("../Guns")
local Parts = require("../Gunsmith/Parts")

export type Box = { at: CFrame, size: Vector3, id: string } -- in the gun's own space

local InTheWay = {}

local KINDS: { [string]: true } = { frontsight = true, irons = true, tactical = true }
local WIDE = 0.01 -- studs around the line that have to be free
local SIDE = 0.05 -- studs from the middle from which irons are ones at the side

local function within(box: Box, point: Vector3): boolean
	local at, half = box.at:PointToObjectSpace(point), box.size / 2
	return math.abs(at.X) < half.X + WIDE
		and math.abs(at.Y) < half.Y + WIDE
		and math.abs(at.Z) < half.Z + WIDE
end

-- Whether the line from `from` onwards goes through the box.
function InTheWay.crosses(box: Box, from: Vector3, way: Vector3): boolean
	local at, along = box.at:PointToObjectSpace(from), box.at:VectorToObjectSpace(way)
	local near: number, far: number = 0, math.huge
	for _, axis in { "X", "Y", "Z" } do
		local p: number, d: number, half: number =
			(at :: any)[axis], (along :: any)[axis], (box.size :: any)[axis] / 2 + WIDE
		if math.abs(d) < 1e-6 then
			if math.abs(p) > half then
				return false
			end
			continue
		end
		local a, b = (-half - p) / d, (half - p) / d
		near = math.max(near, math.min(a, b))
		far = math.min(far, math.max(a, b))
	end
	return (far :: number) > near
end

-- The ids of the parts to fade, out of all pieces of the gun.
function InTheWay.parts(gun: Guns.Gun, boxes: { Box }): { [string]: true }
	local rear, front = gun.rig.points.RearAperture, gun.rig.points.FrontPost
	local way = (front - rear).Unit
	local from = rear - way -- the eye is a little behind the rear sight
	local used: { [string]: true } = {}
	local found: { [string]: true } = {}
	for _, box in boxes do
		local part = Parts.get(box.id)
		if part == nil or not KINDS[part.kind] then
			continue
		end
		if not gun.optic then
			if part.kind == "irons" then
				local own = part.points and (part.points.RearAperture or part.points.FrontPost)
				if own == nil or math.abs(own.X) < SIDE then
					used[box.id] = true
				end
			elseif part.kind == "frontsight" and within(box, front) then
				used[box.id] = true
			end
		end
		if InTheWay.crosses(box, from, way) then
			found[box.id] = true
		end
	end
	for id in used do
		found[id] = nil
	end
	return found
end

return InTheWay
