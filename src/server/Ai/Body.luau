--!strict
-- Makes an enemy's body: the same plain R15 soldier the players have.
local Players = game:GetService("Players")

local Body = {}

local SKIN = {
	Color3.fromRGB(224, 190, 160),
	Color3.fromRGB(201, 160, 130),
	Color3.fromRGB(150, 106, 78),
	Color3.fromRGB(104, 72, 54),
}
-- Drifters wear whatever they found; the Yard Crew has its work clothes.
local CLOTHES: { [string]: { { Color3 } } } = {
	drifter = {
		{ Color3.fromRGB(96, 88, 70), Color3.fromRGB(62, 62, 58) },
		{ Color3.fromRGB(72, 76, 66), Color3.fromRGB(82, 74, 60) },
		{ Color3.fromRGB(84, 72, 60), Color3.fromRGB(58, 64, 72) },
		{ Color3.fromRGB(70, 72, 76), Color3.fromRGB(70, 66, 56) },
	},
	guard = { { Color3.fromRGB(58, 70, 86), Color3.fromRGB(48, 54, 62) } },
	foreman = { { Color3.fromRGB(110, 66, 42), Color3.fromRGB(46, 46, 48) } },
}
-- Roblox's own walking animations, the ones every player has.
local ANIMATIONS: { [string]: string } = {
	idle = "rbxassetid://507766388",
	walk = "rbxassetid://507777826",
	run = "rbxassetid://507767714",
}
local RUNNING = 12.5 -- studs per second

export type Body = { model: Model, humanoid: Humanoid, root: BasePart, head: BasePart }

local function animate(humanoid: Humanoid)
	local animator = humanoid:FindFirstChildOfClass("Animator")
	if animator == nil then
		animator = Instance.new("Animator")
		animator.Parent = humanoid
	end
	local tracks: { [string]: AnimationTrack } = {}
	for name, id in ANIMATIONS do
		local animation = Instance.new("Animation")
		animation.AnimationId = id
		local track = (animator :: Animator):LoadAnimation(animation)
		track.Priority = if name == "idle"
			then Enum.AnimationPriority.Idle
			else Enum.AnimationPriority.Movement
		track.Looped = true
		tracks[name] = track
	end
	local playing: string? = nil
	local function show(name: string, speed: number)
		if playing ~= name then
			if playing then
				tracks[playing]:Stop(0.2)
			end
			playing = name
			tracks[name]:Play(0.2)
		end
		tracks[name]:AdjustSpeed(speed)
	end
	show("idle", 1)
	humanoid.Running:Connect(function(speed)
		if speed < 0.75 then
			show("idle", 1)
		elseif speed < RUNNING then
			show("walk", speed / 11)
		else
			show("run", speed / 16)
		end
	end)
end

function Body.make(kind: string, at: Vector3, parent: Instance, random: () -> number): Body
	local function pick<T>(list: { T }): T
		return list[math.floor(random() * #list) + 1]
	end
	local skin, clothes = pick(SKIN), pick(CLOTHES[kind] or CLOTHES.drifter)
	local description = Instance.new("HumanoidDescription")
	description.HeadColor = skin
	description.TorsoColor = clothes[1]
	description.LeftArmColor = clothes[1]
	description.RightArmColor = clothes[1]
	description.LeftLegColor = clothes[2]
	description.RightLegColor = clothes[2]
	local model =
		Players:CreateHumanoidModelFromDescriptionAsync(description, Enum.HumanoidRigType.R15) :: Model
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
			part.CollisionGroup = "Players"
		end
	end
	local root = model:FindFirstChild("HumanoidRootPart") :: BasePart
	local height = humanoid.HipHeight + root.Size.Y / 2
	model:PivotTo(CFrame.new(at + Vector3.new(0, height, 0)) * CFrame.Angles(0, random() * 6.28, 0))
	model.Parent = parent
	root:SetNetworkOwner(nil)
	animate(humanoid)
	return {
		model = model,
		humanoid = humanoid,
		root = root,
		head = model:FindFirstChild("Head") :: BasePart,
	}
end

return Body
