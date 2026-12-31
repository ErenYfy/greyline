--!strict
-- The places where enemies spend their time in peace (shared/Ai/Outings): fires in
-- a drum (tag `Fire`) and the furniture that can be searched (Map/Containers).
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Layout = require(ReplicatedStorage.Shared.Map.Containers)
local Thoughts = require(ReplicatedStorage.Shared.Ai.Thoughts)

type Haunt = Thoughts.Haunt

local Haunts = {}

local DRUM = 1.4 -- bigger fires than this aren't for warming up
local FLAMES = 2.75 -- studs from the ground to where a drum burns
local LEVEL = 0.7 -- furniture that has fallen over isn't searched

local known: { [Instance]: Haunt } = {}

local function flat(v: Vector3): Vector3?
	local level = v * Vector3.new(1, 0, 1)
	return if level.Magnitude > 0.1 then level.Unit else nil
end

local function fire(part: Instance)
	local size = part:GetAttribute("Size")
	if part:IsA("BasePart") and (type(size) ~= "number" or size <= DRUM) then
		known[part] = { kind = "fire", at = part.Position - Vector3.new(0, FLAMES, 0), high = FLAMES }
	end
end

local function furniture(model: Instance)
	local kind = Layout.get(model:GetAttribute("Kind"))
	if kind == nil or not model:IsA("Model") then
		return
	end
	local foot, scale = model:GetPivot(), model:GetAttribute("Scale")
	local way = flat(-foot.LookVector) -- the front is +Z
	if way and foot.UpVector.Y > LEVEL then
		local high = kind.middle.Y * (if type(scale) == "number" then scale else 1)
		known[model] = { kind = "search", at = foot.Position, way = way, high = high }
	end
end

function Haunts.near(at: Vector3, reach: number): { Haunt }
	local list = {}
	for _, haunt in known do
		if (haunt.at - at).Magnitude <= reach then
			table.insert(list, haunt)
		end
	end
	return list
end

function Haunts.start()
	for tag, add in { Fire = fire, [Layout.TAG] = furniture } do
		CollectionService:GetInstanceAddedSignal(tag):Connect(add)
		CollectionService:GetInstanceRemovedSignal(tag):Connect(function(thing)
			known[thing] = nil
		end)
		for _, thing in CollectionService:GetTagged(tag) do
			add(thing)
		end
	end
end

return Haunts
