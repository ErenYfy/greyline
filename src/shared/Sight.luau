--!strict
-- What is solid between two places. People don't count, and neither do doors
-- anyone can open.
local Sight = {}

local PARTS = 4 -- open doors and furniture it will look past
local EDGE = 0.5 -- studs a thing may stick out of its furniture
local WALL = 7 -- studs; what is as tall as that is no furniture

-- Whether the thing at `at` lies in or on this part, seen from where the line hit it.
-- A floor from below and a wall it only stands close to are in the way all the same.
local function inside(part: BasePart, at: Vector3, normal: Vector3): boolean
	if part == workspace.Terrain or normal.Y < -0.5 then
		return false
	end
	local edge = if part.Size.Y >= WALL and normal.Y < 0.5 then 0 else EDGE
	local place, half = part.CFrame:PointToObjectSpace(at), part.Size / 2
	return math.abs(place.X) <= half.X + edge
		and math.abs(place.Y) <= half.Y + edge
		and math.abs(place.Z) <= half.Z + edge
end

-- Where a straight line is stopped, or nil. With `within`, whatever that place
-- is inside of doesn't count: a bed around the thing lying on it.
function Sight.stop(from: Vector3, to: Vector3, within: Vector3?): Vector3?
	local params = RaycastParams.new()
	params.CollisionGroup = "Debris" -- passes through people
	params.RespectCanCollide = true
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = {}
	for _ = 1, PARTS do
		local hit = workspace:Raycast(from, to - from, params)
		if hit == nil then
			return nil
		end
		local open = hit.Instance.CollisionGroup == "Doors"
		if not open and not (within and inside(hit.Instance :: BasePart, within, hit.Normal)) then
			return hit.Position
		end
		params:AddToFilter(hit.Instance)
	end
	return nil
end

-- Whether someone with their middle at `from` can get at a thing.
function Sight.reaches(from: Vector3, at: Vector3): boolean
	for _, eye in { from + Vector3.new(0, 1.6, 0), from } do
		for _, target in { at + Vector3.new(0, 0.5, 0), at + Vector3.new(0, 1.8, 0) } do
			if Sight.stop(eye, target, at) == nil then
				return true
			end
		end
	end
	return false
end

return Sight
