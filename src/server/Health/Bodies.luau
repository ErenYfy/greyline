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
local LOOK = 6 -- studs of free floor it looks for around somebody who falls
local WIDE = { -0.9, 0, 0.9 } -- and as wide as the shoulders
local HEIGHTS = { -2.3, -1.2, 0.3 } -- from the middle of the body: kerb, bench, table
local OPENING = 0.05 -- seconds between two steps of the hips and knees stretching out

local folder: Folder? = nil
local lying: { Model } = {}

-- Its joint, now limp.
local function loosen(motor: Motor6D, fall: Collapse.Fall, age: number): BallSocketConstraint?
	local upper, lower = motor.Part0, motor.Part1
	local name = string.gsub(string.gsub(motor.Name, "Left", ""), "Right", "")
	local limits = Collapse.limits(fall, name, age)
	if upper == nil or lower == nil or limits == nil then
		return nil
	end
	-- Where the joint is at rest, however the soldier stood.
	local place = upper:FindFirstChild(`{motor.Name}RigAttachment`)
	local rest = if place and place:IsA("Attachment") then place.CFrame else motor.C0
	-- The cone is around the attachment's X, which goes along the limb.
	local along = CFrame.Angles(0, 0, math.rad(if limits.up then 90 else -90))
	local from, to = Instance.new("Attachment"), Instance.new("Attachment")
	local joint = Instance.new("BallSocketConstraint")
	local function set(to: Collapse.Limits)
		from.CFrame = rest * CFrame.Angles(math.rad(to.middle), 0, 0) * along
		joint.UpperAngle = to.cone
	end
	set(limits)
	to.CFrame = motor.C1 * along
	from.Parent, to.Parent = upper, lower
	joint.Attachment0, joint.Attachment1 = from, to
	joint.LimitsEnabled = true
	joint.TwistLimitsEnabled = true
	joint.TwistLowerAngle, joint.TwistUpperAngle = -limits.twist, limits.twist
	joint.MaxFrictionTorque = Collapse.STIFF
	joint.Parent = lower
	motor.Enabled = false
	if name == "Hip" or name == "Knee" then
		task.spawn(function()
			while age < Collapse.OPEN and joint.Parent do
				task.wait(OPENING)
				age += OPENING
				set(Collapse.limits(fall, name, age) or limits)
			end
		end)
	end
	return joint
end

-- How far the floor is clear this way, for what a body would bump into.
local function room(character: Model, root: BasePart, way: Vector3): number
	local p = RaycastParams.new()
	p.FilterType = Enum.RaycastFilterType.Exclude
	p.FilterDescendantsInstances = { character }
	p.CollisionGroup = "Debris"
	p.RespectCanCollide = true
	p.IgnoreWater = true
	local level = (root.CFrame:VectorToWorldSpace(way) * Vector3.new(1, 0, 1)).Unit
	local across = level:Cross(Vector3.yAxis)
	local free = LOOK
	for _, height in HEIGHTS do
		for _, beside in WIDE do
			local from = root.Position + across * beside + Vector3.new(0, height, 0)
			local hit = workspace:Raycast(from, level * LOOK, p)
			free = if hit then math.min(free, hit.Distance) else free
		end
	end
	return free
end

-- What the last hit and their own speed do to them, seen from the body.
local function plan(character: Model, root: BasePart, struck: BasePart?, direction: Vector3?): Collapse.Fall
	local at = root.CFrame
	local lean, far = character:GetAttribute("Lean"), character:GetAttribute("Laid")
	local laid = type(far) == "number" and far > 0.6
	local fall = Collapse.plan({
		zone = if struck then Zones.of(struck.Name) else nil,
		push = if direction then at:VectorToObjectSpace(direction) else Vector3.zero,
		velocity = at:VectorToObjectSpace(root.AssemblyLinearVelocity),
		crouched = Movement.depth(character) > 0.5,
		prone = character:GetAttribute("Prone") == true or laid,
		lean = if type(lean) == "number" then lean else 0,
		roll = math.random(),
	})
	if fall.name ~= "lie" then
		Collapse.aim(fall, function(way: Vector3): number
			return room(character, root, way)
		end)
	end
	return fall
end

-- Takes a part of the pull of the world off a body part, so the body falls like
-- something heavy and not like something small.
local function ease(part: BasePart): VectorForce
	local at = Instance.new("Attachment")
	at.Name = "Middle"
	at.Parent = part
	local lift = Instance.new("VectorForce")
	lift.Attachment0 = at
	lift.ApplyAtCenterOfMass = false
	lift.RelativeTo = Enum.ActuatorRelativeTo.World
	lift.Force = Vector3.new(0, part:GetMass() * workspace.Gravity * (1 - Collapse.PULL), 0)
	lift.Parent = part
	return lift
end

-- Takes the hold off everything the body touches, so it can't stick to a wall.
-- Gives back what puts it on again.
local function slick(parts: { BasePart }): () -> ()
	local before: { PhysicalProperties? } = {}
	for i, part in parts do
		local now = part.CurrentPhysicalProperties
		before[i] = part.CustomPhysicalProperties
		part.CustomPhysicalProperties =
			PhysicalProperties.new(now.Density, Collapse.SLICK, now.Elasticity, 100, 1)
	end
	return function()
		for i, part in parts do
			(part :: any).CustomPhysicalProperties = before[i]
		end
	end
end

-- What still holds goes loose after its time, and in the end the body lies still.
local function fallDown(character: Model, root: BasePart, fall: Collapse.Fall)
	local joints: { BallSocketConstraint } = {}
	local parts: { BasePart } = {}
	local function letGo(motor: Motor6D, age: number)
		local joint = if motor.Parent then loosen(motor, fall, age) else nil
		if joint then
			table.insert(joints, joint)
		end
	end
	for _, thing in character:GetDescendants() do
		if thing:IsA("Motor6D") and thing.Name ~= "Root" then
			local after = fall.stiff[thing.Name]
			if after then
				task.delay(after, function()
					letGo(thing, after)
				end)
			else
				letGo(thing, 0)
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
	local lifts: { VectorForce } = {}
	for _, part in parts do
		table.insert(lifts, ease(part))
	end
	local at, hips = root.CFrame, root.CFrame * Vector3.new(0, -1, 0)
	for _, part in parts do
		local speed, spin = Collapse.starts(fall, part.Name, at:VectorToObjectSpace(part.Position - hips))
		part.AssemblyLinearVelocity = at:VectorToWorldSpace(speed)
		part.AssemblyAngularVelocity = at:VectorToWorldSpace(spin)
	end
	local guide = fall.guide
	if guide then
		-- Head and chest are led to where there is room for them.
		local way = at:VectorToWorldSpace(guide) * Vector3.new(1, 0, 1)
		for i, part in parts do
			if part.Name == "Head" or part.Name == "UpperTorso" then
				local lift = lifts[i]
				local push = way * part:GetMass()
				lift.Force += push
				task.delay(Collapse.GUIDED, function()
					lift.Force -= push
				end)
			end
		end
	end
	local propped = false
	local function rest()
		for _, joint in joints do
			joint.MaxFrictionTorque = Collapse.HEAVY
		end
		for _, lift in lifts do
			lift:Destroy()
		end
	end
	task.delay(Collapse.LOOKS, function()
		local chest = character:FindFirstChild("UpperTorso")
		if chest and chest:IsA("BasePart") and math.abs(chest.CFrame.UpVector.Y) > Collapse.STEEP then
			propped = true
			local rough = slick(parts)
			task.wait(Collapse.SLID - Collapse.LOOKS)
			rough()
			rest()
		end
	end)
	task.delay(Collapse.RESTS, function()
		if not propped then
			rest()
		end
	end)
end

-- Somebody in a bed stands beside it for the game (Ai/Enemy): the middle of the
-- body goes to where the body is, or it would swing around a point far off.
local function rise(character: Model, root: BasePart)
	local hips = character:FindFirstChild("LowerTorso")
	local joint = hips and hips:FindFirstChild("Root")
	if character:GetAttribute("Laid") == nil then
		return
	end
	if hips and hips:IsA("BasePart") and joint and joint:IsA("Motor6D") then
		local at = hips.CFrame
		joint.C0 = CFrame.new(0, -root.Size.Y / 2, 0)
		root.CFrame = at * joint.C1 * joint.C0:Inverse()
	end
end

-- Drops the character. `struck` is the part the last bullet hit. With `now` the
-- body is cut loose at once, before Roblox clears up after a leaving player.
function Bodies.drop(character: Model, player: Player?, now: boolean, struck: BasePart?, direction: Vector3?)
	local root = character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		rise(character, root)
		root.Anchored = false -- held by the hips nobody falls, only the chest folds over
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
