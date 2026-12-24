--!strict
-- Tells when somebody walked through something solid.
local PathfindingService = game:GetService("PathfindingService")

local Sight = require(game:GetService("ReplicatedStorage").Shared.Sight)

local Walls = {}

local HEIGHTS = { Vector3.zero, Vector3.new(0, 1.6, 0), Vector3.new(0, -1.4, 0) } -- from the body's middle
local ROUND = { 1.5, 3, 5, 8 } -- studs to the side somebody may have gone round a corner
local OVER = Vector3.new(0, 3.5, 0) -- jumping over it

local function clear(from: Vector3, to: Vector3): boolean
	for _, height in HEIGHTS do
		if Sight.stop(from + height, to + height) == nil then
			return true
		end
	end
	return false
end

-- Could a body have got from one place to the other without going through
-- anything? `length`: how far they may have walked meanwhile. When in doubt, yes.
function Walls.passable(from: Vector3, to: Vector3, length: number): boolean
	local move = to - from
	if move.Magnitude < 0.05 or clear(from, to) then
		return true
	end
	local flat = move * Vector3.new(1, 0, 1)
	local side = if flat.Magnitude > 0.01 then flat.Unit:Cross(Vector3.yAxis) else Vector3.xAxis
	for _, share in { 0.5, 0.15, 0.85 } do
		local on = from + move * share
		for _, out in ROUND do
			for _, way in { side, -side } do
				local via = on + way * out
				local walked = (via - from).Magnitude + (to - via).Magnitude
				if walked <= length and clear(from, via) and clear(via, to) then
					return true
				end
			end
		end
	end
	-- Off an edge and down, or up a ladder and on.
	for _, via in { Vector3.new(to.X, from.Y, to.Z), Vector3.new(from.X, to.Y, from.Z) } do
		if clear(from, via) and clear(via, to) then
			return true
		end
	end
	return clear(from, from + OVER) and clear(from + OVER, to + OVER) and clear(to + OVER, to)
end

local AGENT = { AgentRadius = 1, AgentHeight = 3, AgentCanJump = true, AgentCanClimb = true }
local CORNERS = 1.4 -- a found way has more corners than a walked one

-- The same with any number of corners and stairs, for after a pause in their
-- connection. Yields.
function Walls.walkable(from: Vector3, to: Vector3, length: number): boolean
	local path = PathfindingService:CreatePath(AGENT)
	local ok = pcall(function()
		path:ComputeAsync(from, to)
	end)
	if not ok then
		return true
	elseif path.Status ~= Enum.PathStatus.Success then
		return false
	end
	local walked, at = 0, from
	for _, point in path:GetWaypoints() do
		walked += (point.Position - at).Magnitude
		at = point.Position
	end
	return walked <= length * CORNERS
end

return Walls
