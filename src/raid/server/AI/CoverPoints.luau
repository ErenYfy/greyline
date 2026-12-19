--!strict
-- Cover spots generated once from the built map: along both faces of every
-- full-height building wall, around tree trunks, and around crates (crates are
-- "low" cover: they only hide a standing NPC's legs and body, so they are used
-- only when no full cover is found). Each spot stores the direction it
-- protects from. Queries return the nearest free spot whose line of sight to
-- the threat, at head height, is blocked.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local NpcLogic = require(ReplicatedStorage.Shared.NpcLogic)
local Npc = require(script.Parent.Npc)
local Senses = require(script.Parent.Senses)

export type CoverPoint = {
	id: number,
	position: Vector3, -- on the ground
	normal: Vector3, -- unit, horizontal: points from the spot toward the cover (the protected direction)
	low: boolean,
	owner: any?,
}

local CoverPoints = {}

local CELL = 40
local WALL_STEP = 8
local WALL_GAP = 2.4 -- studs from the wall face to the spot
local WALL_END_MARGIN = 3
local TRUNK_SIDES = 6
local MIN_WALL_HEIGHT = 7
local HEAD_HEIGHT = 4.6 -- standing head above the ground
local CHEST_HEIGHT = 2.6 -- what a crate can hide
local FACING = 0.55 -- dot(normal, toThreat) needed for the spot to face the threat
local MAX_CHECKS = 5 -- LOS raycasts per query

local points: { CoverPoint } = {}
local grid: { [number]: { CoverPoint } } = {}
local claims: { [any]: CoverPoint } = {}
local scanned = false

local function cellKey(cx: number, cz: number): number
	-- Map is 2000 studs wide: cells stay well inside +-1000.
	return (cx + 1000) * 4096 + (cz + 1000)
end

local overlap = OverlapParams.new()
overlap.FilterType = Enum.RaycastFilterType.Exclude
overlap.FilterDescendantsInstances = { Npc.folder }

-- The spot must have room for a body (no wall corner or crate in the way).
local function clear(position: Vector3): boolean
	local parts = Workspace:GetPartBoundsInBox(
		CFrame.new(position + Vector3.new(0, 3, 0)),
		Vector3.new(2, 4.5, 2),
		overlap
	)
	for _, p in parts do
		if p.CanCollide then
			return false
		end
	end
	return true
end

local function add(position: Vector3, normal: Vector3, low: boolean)
	if not clear(position) then
		return
	end
	local point: CoverPoint = {
		id = #points + 1,
		position = position,
		normal = normal,
		low = low,
		owner = nil,
	}
	table.insert(points, point)
	local key = cellKey(math.floor(position.X / CELL), math.floor(position.Z / CELL))
	local bucket = grid[key]
	if bucket == nil then
		bucket = {}
		grid[key] = bucket
	end
	table.insert(bucket :: { CoverPoint }, point)
end

local function scanWall(wall: BasePart)
	local size = wall.Size
	local bottom = wall.Position.Y - size.Y / 2
	-- Lintels over doorways and short walls give no standing cover.
	if bottom > 1 or size.Y < MIN_WALL_HEIGHT or size.Z < 4 then
		return
	end
	local cf = wall.CFrame
	local right = Vector3.new(cf.RightVector.X, 0, cf.RightVector.Z)
	if right.Magnitude < 0.5 then
		return
	end
	right = right.Unit
	local half = size.Z / 2 - WALL_END_MARGIN
	local z = -half
	while z <= half + 0.01 do
		local centre = cf:PointToWorldSpace(Vector3.new(0, 0, z))
		local ground = Vector3.new(centre.X, bottom, centre.Z)
		local offset = size.X / 2 + WALL_GAP
		add(ground + right * offset, -right, false)
		add(ground - right * offset, right, false)
		z += WALL_STEP
	end
end

local function scanAround(part: BasePart, radius: number, sides: number, low: boolean)
	local centre = part.Position
	local bottom = centre.Y - (if low then part.Size.Y / 2 else 0)
	local groundY = if low then bottom else 0
	for i = 0, sides - 1 do
		local a = i / sides * math.pi * 2
		local dir = Vector3.new(math.cos(a), 0, math.sin(a))
		add(Vector3.new(centre.X, groundY, centre.Z) + dir * radius, -dir, low)
	end
end

-- Scan the map once. Call after Greybox.build and LootSpawner.spawn.
function CoverPoints.scan(): number
	if scanned then
		return #points
	end
	scanned = true
	local map = Workspace:FindFirstChild("Map")
	local buildings = map and map:FindFirstChild("Buildings")
	if buildings ~= nil then
		for _, d in buildings:GetDescendants() do
			if d:IsA("BasePart") and d.Name == "Wall" then
				scanWall(d)
			end
		end
	end
	local forest = map and map:FindFirstChild("Forest")
	if forest ~= nil then
		for _, d in forest:GetChildren() do
			if d:IsA("BasePart") and d.Name == "Trunk" then
				-- Trunks are cylinders lying on X, rotated upright: diameter is Size.Y.
				scanAround(d, d.Size.Y / 2 + 1.8, TRUNK_SIDES, false)
			end
		end
	end
	local containers = Workspace:FindFirstChild("Containers")
	if containers ~= nil then
		for _, d in containers:GetChildren() do
			if d:IsA("BasePart") and d.Name == "Crate" then
				scanAround(d, math.max(d.Size.X, d.Size.Z) / 2 + 1.8, 4, true)
			end
		end
	end
	return #points
end

local losParams = RaycastParams.new()
losParams.FilterType = Enum.RaycastFilterType.Exclude
losParams.FilterDescendantsInstances = { Npc.folder }
losParams.IgnoreWater = true

-- True when something opaque (not a character) sits between the spot's head height and the threat.
local function hidden(point: CoverPoint, threat: Vector3): boolean
	Senses.spend(1) -- counted against the shared budget, but cover checks are rare and always run
	local eye = point.position + Vector3.new(0, if point.low then CHEST_HEIGHT else HEAD_HEIGHT, 0)
	local aim = threat + Vector3.new(0, 1.5, 0)
	local result = Workspace:Raycast(eye, aim - eye, losParams)
	if result == nil then
		return false
	end
	local hit = result.Instance
	if hit.Transparency > 0.2 then
		return false
	end
	local model = hit:FindFirstAncestorOfClass("Model")
	if model ~= nil and model:FindFirstChildOfClass("Humanoid") ~= nil then
		return false
	end
	-- The blocker must be near the spot, not right next to the threat.
	return (result.Position - eye).Magnitude < (aim - eye).Magnitude - 2
end

type Candidate = { point: CoverPoint, score: number }

local function gather(
	from: Vector3,
	threat: Vector3,
	maxDistance: number,
	owner: any?,
	low: boolean
): { Candidate }
	local out: { Candidate } = {}
	local fromThreat = (threat - from).Magnitude
	local c0x, c1x = math.floor((from.X - maxDistance) / CELL), math.floor((from.X + maxDistance) / CELL)
	local c0z, c1z = math.floor((from.Z - maxDistance) / CELL), math.floor((from.Z + maxDistance) / CELL)
	for cx = c0x, c1x do
		for cz = c0z, c1z do
			local bucket = grid[cellKey(cx, cz)]
			if bucket == nil then
				continue
			end
			for _, point in bucket do
				if point.low ~= low or (point.owner ~= nil and point.owner ~= owner) then
					continue
				end
				local toThreat = threat - point.position
				local flatThreat = Vector3.new(toThreat.X, 0, toThreat.Z)
				local threatDist = flatThreat.Magnitude
				if threatDist < 1 or point.normal:Dot(flatThreat / threatDist) < FACING then
					continue
				end
				local d = (point.position - from).Magnitude
				local score = NpcLogic.coverScore(d, threatDist, maxDistance)
				if score == math.huge then
					continue
				end
				-- Don't run toward the threat to reach cover.
				score += math.max(0, fromThreat - threatDist) * 0.6
				table.insert(out, { point = point, score = score })
			end
		end
	end
	table.sort(out, function(a: Candidate, b: Candidate): boolean
		return a.score < b.score
	end)
	return out
end

function CoverPoints.release(owner: any)
	local point = claims[owner]
	if point ~= nil then
		claims[owner] = nil
		if point.owner == owner then
			point.owner = nil
		end
	end
end

local function claimPoint(point: CoverPoint, owner: any?)
	if owner == nil then
		return
	end
	CoverPoints.release(owner)
	point.owner = owner
	claims[owner] = point
end

-- Nearest free spot within `maxDistance` of `from` that hides from `threat` (a
-- character root position). With `owner`, the spot is claimed for it (its
-- previous claim is released). Prefers full cover; falls back to crates.
function CoverPoints.find(from: Vector3, threat: Vector3, maxDistance: number, owner: any?): Vector3?
	for _, low in { false, true } do
		local candidates = gather(from, threat, maxDistance, owner, low)
		for i = 1, math.min(MAX_CHECKS, #candidates) do
			local point = candidates[i].point
			if hidden(point, threat) then
				claimPoint(point, owner)
				return point.position
			end
		end
	end
	return nil
end

-- Claim the spot at `position` (as returned by find). False if someone else holds it.
function CoverPoints.claim(position: Vector3, owner: any): boolean
	local bucket = grid[cellKey(math.floor(position.X / CELL), math.floor(position.Z / CELL))]
	if bucket == nil then
		return false
	end
	for _, point in bucket do
		if (point.position - position).Magnitude < 0.5 then
			if point.owner ~= nil and point.owner ~= owner then
				return false
			end
			claimPoint(point, owner)
			return true
		end
	end
	return false
end

-- Still hidden from `threat` at the claimed spot? (one raycast)
function CoverPoints.stillHidden(position: Vector3, threat: Vector3): boolean
	local fake: CoverPoint = { id = 0, position = position, normal = Vector3.zero, low = false, owner = nil }
	return hidden(fake, threat)
end

function CoverPoints.count(): number
	return #points
end

return CoverPoints
