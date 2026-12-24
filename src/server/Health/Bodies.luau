--!strict
-- Turns a dead character into a limp body that stays where it fell.
local Debris = game:GetService("Debris")

local Bodies = {}

local MOST = 80 -- bodies in the world; the oldest go first
local LEAVE = 1 -- seconds before the body stops being its player's character
local PUSH = 9 -- studs per second the last hit gives the part it struck

local folder: Folder? = nil
local lying: { Model } = {}

-- How far each joint of a limp body goes. `middle` is halfway through what it can
-- bend, in degrees forward; `cone` is how far it goes from there to every side
-- and `twist` around itself. So knees fold back and elbows fold forward only.
type Limits = { middle: number, cone: number, twist: number, up: boolean? }
local LIMITS: { [string]: Limits } = {
	Waist = { middle = -10, cone = 25, twist = 45, up = true },
	Neck = { middle = -5, cone = 35, twist = 50, up = true },
	Shoulder = { middle = 50, cone = 85, twist = 45 },
	Elbow = { middle = 65, cone = 65, twist = 25 },
	Wrist = { middle = 0, cone = 20, twist = 15 },
	Hip = { middle = 40, cone = 55, twist = 25 },
	Knee = { middle = -62, cone = 62, twist = 12 },
	Ankle = { middle = 0, cone = 30, twist = 12 },
}
local STIFF = 30 -- a body isn't a rope

local function loosen(motor: Motor6D)
	local upper, lower = motor.Part0, motor.Part1
	local limits = LIMITS[(string.gsub(string.gsub(motor.Name, "Left", ""), "Right", ""))]
	if upper == nil or lower == nil or limits == nil then
		return
	end
	-- Where the joint is at rest, however the soldier stood.
	local place = upper:FindFirstChild(`{motor.Name}RigAttachment`)
	local rest = if place and place:IsA("Attachment") then place.CFrame else motor.C0
	-- The cone is around the attachment's X, which goes along the limb.
	local along = CFrame.Angles(0, 0, math.rad(if limits.up then 90 else -90))
	local from, to = Instance.new("Attachment"), Instance.new("Attachment")
	from.CFrame = rest * CFrame.Angles(math.rad(limits.middle), 0, 0) * along
	to.CFrame = motor.C1 * along
	from.Parent, to.Parent = upper, lower
	local joint = Instance.new("BallSocketConstraint")
	joint.Attachment0, joint.Attachment1 = from, to
	joint.LimitsEnabled = true
	joint.UpperAngle = limits.cone
	joint.TwistLimitsEnabled = true
	joint.TwistLowerAngle, joint.TwistUpperAngle = -limits.twist, limits.twist
	joint.MaxFrictionTorque = STIFF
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
