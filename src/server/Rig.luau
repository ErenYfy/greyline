--!strict
-- Gives a new R15 body the joints the rest of the game works with.
--
-- Since 2026 Roblox puts new characters together with AnimationConstraints,
-- whose C0 can't be set. Carry bends the waist, neck and legs through C0 and
-- Health/Bodies cuts Motor6Ds loose, so every body gets Motor6Ds in the same
-- places instead. They still work and Roblox leaves the ones it finds alone.
local Players = game:GetService("Players")

local Rig = {}

local AGAIN = 3 -- seconds until the next try when Roblox made no body

-- Name, the part above, the part below. Both have an attachment
-- "<name>RigAttachment" where they meet.
local JOINTS: { { string } } = {
	{ "Root", "HumanoidRootPart", "LowerTorso" },
	{ "Waist", "LowerTorso", "UpperTorso" },
	{ "Neck", "UpperTorso", "Head" },
	{ "LeftShoulder", "UpperTorso", "LeftUpperArm" },
	{ "LeftElbow", "LeftUpperArm", "LeftLowerArm" },
	{ "LeftWrist", "LeftLowerArm", "LeftHand" },
	{ "RightShoulder", "UpperTorso", "RightUpperArm" },
	{ "RightElbow", "RightUpperArm", "RightLowerArm" },
	{ "RightWrist", "RightLowerArm", "RightHand" },
	{ "LeftHip", "LowerTorso", "LeftUpperLeg" },
	{ "LeftKnee", "LeftUpperLeg", "LeftLowerLeg" },
	{ "LeftAnkle", "LeftLowerLeg", "LeftFoot" },
	{ "RightHip", "LowerTorso", "RightUpperLeg" },
	{ "RightKnee", "RightUpperLeg", "RightLowerLeg" },
	{ "RightAnkle", "RightLowerLeg", "RightFoot" },
}

local function motorOf(part: Instance, name: string): Motor6D?
	for _, child in part:GetChildren() do
		if child.Name == name and child:IsA("Motor6D") then
			return child
		end
	end
	return nil
end

-- Call once for a new body, before anything looks at its joints.
function Rig.prepare(character: Model)
	-- All new joints first: a head without a neck dies.
	local swapped: { [Instance]: boolean } = {}
	for _, joint in JOINTS do
		local name = joint[1]
		local upper, lower = character:FindFirstChild(joint[2]), character:FindFirstChild(joint[3])
		if upper == nil or lower == nil or motorOf(lower, name) then
			continue
		end
		local above = upper:FindFirstChild(`{name}RigAttachment`) :: Attachment?
		local below = lower:FindFirstChild(`{name}RigAttachment`) :: Attachment?
		if above == nil or below == nil then
			warn(`[Rig] {character.Name} has no place for its {name}`)
			continue
		end
		local motor = Instance.new("Motor6D")
		motor.Name = name
		motor.Part0, motor.Part1 = upper :: BasePart, lower :: BasePart
		motor.C0, motor.C1 = above.CFrame, below.CFrame
		motor.Parent = lower
		swapped[above], swapped[below] = true, true
	end
	if next(swapped) == nil then
		return
	end
	for _, thing in character:GetDescendants() do
		if thing:IsA("Constraint") then
			local from, to = thing.Attachment0, thing.Attachment1
			if from and to and swapped[from] and swapped[to] then
				thing:Destroy()
			end
		end
	end
end

-- A body for nobody in particular (enemies, mannequins). Yields. Asks Roblox's
-- servers, which can fail: a little later is better than never.
function Rig.new(description: HumanoidDescription): Model
	while true do
		local ok, made = pcall(function()
			return Players:CreateHumanoidModelFromDescriptionAsync(description, Enum.HumanoidRigType.R15)
		end)
		if ok then
			Rig.prepare(made)
			return made
		end
		warn(`[Rig] no body: {made}`)
		task.wait(AGAIN)
	end
end

return Rig
