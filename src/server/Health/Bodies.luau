--!strict
-- Turns a dead character into a limp body that stays where it fell.
local Debris = game:GetService("Debris")

local Bodies = {}

local MOST = 80 -- bodies in the world; the oldest go first
local LEAVE = 1 -- seconds before the body stops being its player's character
local PUSH = 9 -- studs per second the last hit gives the part it struck

local folder: Folder? = nil
local lying: { Model } = {}

local function loosen(motor: Motor6D)
	local upper, lower = motor.Part0, motor.Part1
	if upper == nil or lower == nil then
		return
	end
	local from, to = Instance.new("Attachment"), Instance.new("Attachment")
	from.CFrame, to.CFrame = motor.C0, motor.C1
	from.Parent, to.Parent = upper, lower
	local joint = Instance.new("BallSocketConstraint")
	joint.Attachment0, joint.Attachment1 = from, to
	joint.LimitsEnabled = true
	joint.UpperAngle = if motor.Name == "Neck" or motor.Name == "Waist" then 25 else 65
	joint.TwistLimitsEnabled = true
	joint.TwistLowerAngle, joint.TwistUpperAngle = -30, 30
	joint.Parent = lower
	motor.Enabled = false
end

-- Drops the character. `struck` is the part the last bullet hit. With `now` the
-- body is cut loose at once, before Roblox clears up after a leaving player.
function Bodies.drop(character: Model, player: Player?, now: boolean, struck: BasePart?, direction: Vector3?)
	for _, thing in character:GetDescendants() do
		if thing:IsA("Motor6D") and thing.Name ~= "Root" then
			loosen(thing)
		elseif thing:IsA("BasePart") and thing.Parent == character then
			thing.CanCollide = thing.Name ~= "HumanoidRootPart"
			thing.CollisionGroup = "Debris" -- lies on the ground, never in anyone's way
		end
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") and root:CanSetNetworkOwnership() then
		root:SetNetworkOwner(nil)
	end
	if struck and direction then
		struck:ApplyImpulse(direction * PUSH * struck.AssemblyMass)
	end
	-- A new character replaces the old one, unless the player let go of it first.
	local function letGo()
		if character.Parent == nil then
			return
		end
		if player and player.Character == character then
			player.Character = nil
		end
		local home = folder
		if home == nil then
			home = Instance.new("Folder")
			home.Name = "Bodies"
			home.Parent = workspace
			folder = home
		end
		character.Parent = home
		table.insert(lying, character)
		if #lying > MOST then
			Debris:AddItem(table.remove(lying, 1) :: Model, 0)
		end
	end
	if now then
		letGo()
	else
		task.delay(LEAVE, letGo)
	end
end

return Bodies
