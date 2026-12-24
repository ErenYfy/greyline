--!strict
-- Makes an enemy's body: the same plain R15 soldier the players have.
local Rig = require("../Rig")

local Body = {}

local SKIN = {
	Color3.fromRGB(224, 190, 160),
	Color3.fromRGB(201, 160, 130),
	Color3.fromRGB(150, 106, 78),
	Color3.fromRGB(104, 72, 54),
}

export type Body = { model: Model, humanoid: Humanoid, root: BasePart, head: BasePart }

function Body.make(kind: string, at: Vector3, parent: Instance, random: () -> number): Body
	local skin = SKIN[math.floor(random() * #SKIN) + 1]
	local description = Instance.new("HumanoidDescription")
	description.HeadColor = skin -- clothes colour the rest (Client/Wear)
	-- The plain blocks all gear is made for (Shared/Wear/Soldier).
	description.BodyTypeScale = 0
	description.ProportionScale = 0
	local model = Rig.new(description)
	model.Name = kind
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	model:SetAttribute("Enemy", kind)
	model:SetAttribute("Crouched", false)
	local humanoid = model:FindFirstChildOfClass("Humanoid") :: Humanoid
	humanoid.BreakJointsOnDeath = false
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	for _, state in
		{
			Enum.HumanoidStateType.Climbing,
			Enum.HumanoidStateType.Swimming,
			Enum.HumanoidStateType.Seated,
			Enum.HumanoidStateType.FallingDown,
		}
	do
		humanoid:SetStateEnabled(state, false)
	end
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.CollisionGroup = "Enemies"
		end
	end
	local root = model:FindFirstChild("HumanoidRootPart") :: BasePart
	local height = humanoid.HipHeight + root.Size.Y / 2
	model:PivotTo(CFrame.new(at + Vector3.new(0, height, 0)) * CFrame.Angles(0, random() * 6.28, 0))
	model.Parent = parent
	root:SetNetworkOwner(nil)
	return {
		model = model,
		humanoid = humanoid,
		root = root,
		head = model:FindFirstChild("Head") :: BasePart,
	}
end

return Body
