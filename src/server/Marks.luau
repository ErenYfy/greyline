--!strict
-- Lays the marks of the new town (Map/Marks) as invisible parts. What a map
-- brings along itself stays as it is and isn't doubled.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Data = require(ReplicatedStorage.Shared.Map.Marks)
local Ride = require(ReplicatedStorage.Shared.View.Ride)

local Marks = {}

local function key(tag: string, id: unknown): string
	return if tag == "Extract" then `{tag} {id}` else tag
end

function Marks.lay()
	local now = Data.now()
	local there: { [string]: boolean } = {}
	for _, tag in { "Extract", "PlayerSpawn", "EnemySpawn", "EnemyPatrol" } do
		for _, part in CollectionService:GetTagged(tag) do
			there[key(tag, part:GetAttribute("Id"))] = true
		end
	end
	local middle = Vector3.zero
	for _, mark in now do
		middle += mark.at / #now
	end
	for _, mark in now do
		if there[key(mark.tag, mark.attributes.Id)] then
			continue
		end
		local part = Instance.new("Part")
		part.Name = mark.tag
		part.Size = mark.size or Vector3.one
		part.Transparency = 1
		part.Material = if mark.solid then Enum.Material.Fabric else Enum.Material.Plastic
		part.Anchored = true
		part.CanCollide, part.CanQuery, part.CanTouch = mark.solid == true, mark.solid == true, false
		-- Those who start look into the town, if nothing says where it is open.
		local ahead = Vector3.new(middle.X, mark.at.Y, middle.Z)
		part.CFrame = if mark.tag == "PlayerSpawn" and mark.way == nil
			then CFrame.lookAt(mark.at, ahead)
			else CFrame.new(mark.at) * (mark.way or CFrame.identity)
		for name, value in mark.attributes do
			part:SetAttribute(name, value)
		end
		if mark.ride then
			part:SetAttribute("RideWay", Ride.write(mark.ride))
			part:SetAttribute("RideEye", mark.eye)
		end
		part:SetAttribute("Door", mark.door)
		if mark.walk then
			part:SetAttribute("WalkWay", Ride.write(mark.walk))
		end
		part.Parent = workspace
		part:AddTag(mark.tag)
	end
end

return Marks
