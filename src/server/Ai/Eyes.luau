--!strict
-- Every question the enemies ask the map: does a line get through, can someone
-- stand here. People and things on the ground never count as walls.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Grenades = require("../Grenades")
local Health = require("../Health")
local Ground = require(ReplicatedStorage.Shared.Map.Ground)
local Muffling = require(ReplicatedStorage.Shared.Muffling)
local WorldSounds = require(ReplicatedStorage.Shared.WorldSounds)

local Eyes = {}

local SEE_THROUGH = 0.2 -- glass and mesh fences above this transparency
local PANES = 4 -- see-through parts it will look past
local STEP = 4.5 -- how much higher or lower the ground may be
local ONTO = 2 -- higher than this and it is the top of a car or a crate, not the floor
local ROOM = Vector3.new(2.4, 3.6, 2.4) -- what a person needs around them
local REFRESH = 1
local UNDER = 4.2 -- studs from the middle of a body to just under the soles

Eyes.rays = 0 -- counted up; the scheduler reads and resets it

local ignored: { Instance } = {}
local freshAt = -math.huge
local always: { Instance } = {}

function Eyes.ignore(folder: Instance)
	table.insert(always, folder)
	freshAt = -math.huge
end

local function ignore(): { Instance }
	local now = os.clock()
	if now - freshAt > REFRESH then
		freshAt = now
		ignored = table.clone(always)
		for _, name in { "Loot", "Bodies" } do
			local folder = workspace:FindFirstChild(name)
			if folder then
				table.insert(ignored, folder)
			end
		end
		for _, player in Players:GetPlayers() do
			if player.Character then
				table.insert(ignored, player.Character)
			end
		end
		for _, sleeper in Health.sleepers() do
			table.insert(ignored, sleeper)
		end
	end
	return ignored
end

local function params(): RaycastParams
	local p = RaycastParams.new()
	p.FilterType = Enum.RaycastFilterType.Exclude
	p.FilterDescendantsInstances = ignore()
	p.IgnoreWater = true
	return p
end

-- What stops bullets and eyes at a door is a part nobody sees (server/Doors).
local function shut(part: Instance): boolean
	return part.Name == "Leaf" and part:IsA("BasePart") and part.Material ~= Enum.Material.Glass
end

-- Where a line from here is stopped, or nil when it gets all the way.
function Eyes.stop(from: Vector3, to: Vector3): Vector3?
	local p = params()
	for _ = 1, PANES do
		Eyes.rays += 1
		local hit = workspace:Raycast(from, to - from, p)
		if hit == nil then
			return nil
		elseif hit.Instance.Transparency <= SEE_THROUGH or shut(hit.Instance) then
			return hit.Position
		end
		p:AddToFilter(hit.Instance)
	end
	return nil
end

function Eyes.clear(from: Vector3, to: Vector3): boolean
	return Eyes.stop(from, to) == nil
end

local CLOSELY = 130 -- studs; further away one house is like the other

-- How many walls a sound comes through on its way to this ear, as for a player
-- (client/Walls).
function Eyes.walls(ear: Vector3, from: Vector3): number
	if (from - ear).Magnitude > CLOSELY then
		return if Eyes.clear(from, ear) then 0 else Muffling.HOUSE
	end
	local p = params()
	return Muffling.walls(ear, from, function(at, move)
		Eyes.rays += 1
		local hit = workspace:Raycast(at, move, p)
		if hit == nil then
			return nil, nil
		end
		local solid = hit.Instance:IsA("Terrain") or (hit.Instance :: BasePart).Anchored
		return hit.Position, if solid then Muffling.wall(hit.Material.Name) else 0
	end)
end

-- What somebody has under their boots.
function Eyes.floor(root: BasePart): WorldSounds.Ground?
	Eyes.rays += 1
	local hit = workspace:Raycast(root.Position, Vector3.new(0, -UNDER, 0), params())
	return if hit then WorldSounds.ground(hit.Material.Name, hit.Instance:GetAttribute("Ground")) else nil
end

-- Whether nothing but the wood of one door is between them.
function Eyes.thin(from: Vector3, to: Vector3): boolean
	local p = params()
	Eyes.rays += 1
	local hit = workspace:Raycast(from, to - from, p)
	if hit == nil or hit.Instance.Name ~= "Leaf" or hit.Instance.Material ~= Enum.Material.Wood then
		return false
	end
	p:AddToFilter(hit.Instance)
	Eyes.rays += 1
	return workspace:Raycast(hit.Position, to - hit.Position, p) == nil
end

-- Smoke hides people but stops nothing.
function Eyes.sees(from: Vector3, to: Vector3): boolean
	return not Grenades.smoked(from, to) and Eyes.clear(from, to)
end

-- Lower than the canal: under water, or just a low street of the other town.
local function flooded(at: Vector3): boolean
	Eyes.rays += 1
	local p = params()
	p.IgnoreWater = false
	local top = Vector3.new(at.X, Ground.WATER + 1, at.Z)
	local hit = workspace:Raycast(top, at - top, p)
	return hit ~= nil and hit.Material == Enum.Material.Water
end

-- The ground at this spot if a person fits there, else nil.
function Eyes.ground(near: Vector3): Vector3?
	Eyes.rays += 1
	local hit = workspace:Raycast(near + Vector3.new(0, STEP, 0), Vector3.new(0, -STEP * 2.2, 0), params())
	if hit == nil or hit.Normal.Y < 0.7 or (hit.Position.Y < Ground.WATER and flooded(hit.Position)) then
		return nil
	end
	if hit.Position.Y > near.Y + ONTO and hit.Instance ~= workspace.Terrain then
		return nil
	end
	local overlap = OverlapParams.new()
	overlap.FilterType = Enum.RaycastFilterType.Exclude
	overlap.FilterDescendantsInstances = ignore()
	overlap.RespectCanCollide = true
	overlap.MaxParts = 1
	-- Starts above knee height, so kerbs and slopes don't count.
	local middle = CFrame.new(hit.Position + Vector3.new(0, 1.4 + ROOM.Y / 2, 0))
	if #workspace:GetPartBoundsInBox(middle, ROOM, overlap) > 0 then
		return nil
	end
	return hit.Position
end

return Eyes
