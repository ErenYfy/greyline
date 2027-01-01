--!strict
-- Turns a dead character into a limp body that stays where it fell.
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Collapse = require(ReplicatedStorage.Shared.Health.Collapse)
local Movement = require(ReplicatedStorage.Shared.Movement)
local Zones = require(ReplicatedStorage.Shared.Health.Zones)

local Bodies = {}

local MOST = 80 -- bodies in the world; the oldest go first
local LEAVE = 1 -- seconds before the body stops being its player's character
local PUSH = 6 -- studs per second the last hit gives the part it struck, on top of the fall

local folder: Folder? = nil
local lying: { Model } = {}

-- Its joint, now limp.
local function loosen(motor: Motor6D): BallSocketConstraint?
	local upper, lower = motor.Part0, motor.Part1
	local limits = Collapse.LIMITS[(string.gsub(string.gsub(motor.Name, "Left", ""), "Right", ""))]
	if upper == nil or lower == nil or limits == nil then
		return nil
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
	joint.MaxFrictionTorque = Collapse.STIFF
	joint.Parent = lower
	motor.Enabled = false
	return joint
end

-- What the last hit and their own speed do to them, seen from the body.
local function plan(character: Model, root: BasePart, struck: BasePart?, direction: Vector3?): Collapse.Fall
	local at = root.CFrame
	local lean = character:GetAttribute("Lean")
	return Collapse.plan({
		zone = if struck then Zones.of(struck.Name) else nil,
		push = if direction then at:VectorToObjectSpace(direction) else Vector3.zero,
		velocity = at:VectorToObjectSpace(root.AssemblyLinearVelocity),
		crouched = Movement.depth(character) > 0.5,
		prone = character:GetAttribute("Prone") == true,
		lean = if type(lean) == "number" then lean else 0,
		roll = math.random(),
	})
end

-- What still holds goes loose after its time, and in the end the body lies still.
local function fallDown(character: Model, root: BasePart, fall: Collapse.Fall)
	local joints: { BallSocketConstraint } = {}
	local parts: { BasePart } = {}
	local function letGo(motor: Motor6D)
		local joint = if motor.Parent then loosen(motor) else nil
		if joint then
			table.insert(joints, joint)
		end
	end
	for _, thing in character:GetDescendants() do
		if thing:IsA("Motor6D") and thing.Name ~= "Root" then
			local after = fall.stiff[thing.Name]
			if after then
				task.delay(after, function()
					letGo(thing)
				end)
			else
				letGo(thing)
			end
		elseif thing:IsA("BasePart") and thing.Parent == character then
			thing.CanCollide = thing.Name ~= "HumanoidRootPart"
			thing.CollisionGroup = "Debris" -- lies on the ground, never in anyone's way
			table.insert(parts, thing)
		end
	end
	if root:CanSetNetworkOwnership() then
		root:SetNetworkOwner(nil)
	end
	local at, hips = root.CFrame, root.CFrame * Vector3.new(0, -1, 0)
	for _, part in parts do
		local speed, spin = Collapse.starts(fall, part.Name, at:VectorToObjectSpace(part.Position - hips))
		part.AssemblyLinearVelocity = at:VectorToWorldSpace(speed)
		part.AssemblyAngularVelocity = at:VectorToWorldSpace(spin)
	end
	task.delay(Collapse.RESTS, function()
		for _, joint in joints do
			joint.MaxFrictionTorque = Collapse.HEAVY
		end
	end)
end

-- Drops the character. `struck` is the part the last bullet hit. With `now` the
-- body is cut loose at once, before Roblox clears up after a leaving player.
function Bodies.drop(character: Model, player: Player?, now: boolean, struck: BasePart?, direction: Vector3?)
	local root = character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		fallDown(character, root, plan(character, root, struck, direction))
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
