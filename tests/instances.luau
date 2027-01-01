--!strict
-- Pretend instances for specs: enough of a character to shoot at, drop and
-- search. Nothing here moves by itself or renders.
local harness = require("./harness")

local instances = {}

local CLASSES: { [string]: { string } } = {
	Part = { "BasePart" },
	MeshPart = { "BasePart" },
	SurfaceAppearance = {},
	SpawnLocation = { "BasePart" },
	Motor6D = {},
	AnimationConstraint = { "Constraint" },
	BallSocketConstraint = { "Constraint" },
	Model = {},
	PointLight = { "Light" },
	SpotLight = { "Light" },
}

-- Fires with a thing and a tag whenever one loses it.
instances.untagged = nil :: any

function instances.signal(): any
	local self = { listeners = {} :: { any } }
	function self.Connect(_, listener)
		table.insert(self.listeners, listener)
		return {
			Disconnect = function()
				local at = table.find(self.listeners, listener)
				if at then
					table.remove(self.listeners, at)
				end
			end,
		}
	end
	function self.Once(_, listener)
		local done = false
		table.insert(self.listeners, function(...)
			if not done then
				done = true
				listener(...)
			end
		end)
	end
	function self.fire(...)
		-- Each listener has its own thread, so it can wait.
		for _, listener in table.clone(self.listeners) do
			local thread = coroutine.create(listener)
			local ok, problem = coroutine.resume(thread, ...)
			if not ok then
				error(`{problem}\n{debug.traceback(thread)}`, 0)
			end
		end
	end
	return self
end

instances.untagged = instances.signal()

-- An instance with a parent, children, attributes and whatever else is set on it.
function instances.new(class: string, name: string?, parent: any?): any
	local children: { any } = {}
	local attributes: { [string]: any } = {}
	local changed: { [string]: any } = {}
	local tags: { [string]: boolean } = {}
	local values: { [string]: any } =
		{ Name = name or class, ClassName = class, Destroying = instances.signal() }
	if class == "Part" then
		values.Material = require("@lune/roblox").Enum.Material.Plastic
	end
	local self: any = {}
	local methods: { [string]: any } = {
		IsA = function(_, other)
			return class == other or table.find(CLASSES[class] or {}, other) ~= nil
		end,
		GetChildren = function()
			return table.clone(children)
		end,
		GetDescendants = function()
			local all = {}
			for _, child in children do
				table.insert(all, child)
				table.move(child:GetDescendants(), 1, #child:GetDescendants(), #all + 1, all)
			end
			return all
		end,
		FindFirstChild = function(_, wanted)
			for _, child in children do
				if child.Name == wanted then
					return child
				end
			end
			return nil
		end,
		FindFirstChildOfClass = function(_, wanted)
			for _, child in children do
				if child.ClassName == wanted then
					return child
				end
			end
			return nil
		end,
		FindFirstChildWhichIsA = function(_, wanted)
			for _, child in children do
				if child:IsA(wanted) then
					return child
				end
			end
			return nil
		end,
		FindFirstAncestorOfClass = function(me, wanted)
			local up = me.Parent
			while up and up.ClassName ~= wanted do
				up = up.Parent
			end
			return up
		end,
		WaitForChild = function(me, wanted)
			return assert(me:FindFirstChild(wanted), `{me.Name} has no {wanted}`)
		end,
		IsDescendantOf = function(me, other)
			local up = me.Parent
			while up and up ~= other do
				up = up.Parent
			end
			return up ~= nil
		end,
		SetAttribute = function(_, key, value)
			assert(
				not (type(value) == "table" or type(value) == "function"),
				`{key} can't be a {type(value)}`
			)
			assert(#key <= 100 and string.match(key, "^[%w_%.%-/]+$"), `an attribute can't be called {key}`)
			if attributes[key] ~= value then
				attributes[key] = value
				if changed[key] then
					changed[key].fire()
				end
			end
		end,
		GetAttributeChangedSignal = function(_, key)
			changed[key] = changed[key] or instances.signal()
			return changed[key]
		end,
		GetAttribute = function(_, key)
			return attributes[key]
		end,
		GetAttributes = function()
			return table.clone(attributes)
		end,
		CanSetNetworkOwnership = function()
			return true
		end,
		SetNetworkOwner = function() end,
		AddTag = function(_, tag)
			tags[tag] = true
		end,
		RemoveTag = function(me, tag)
			tags[tag] = nil
			instances.untagged.fire(me, tag)
		end,
		HasTag = function(_, tag)
			return tags[tag] == true
		end,
		ApplyImpulse = function() end,
		CurrentPhysicalProperties = { Density = 0.7, Friction = 0.3, Elasticity = 0.5 },
		GetMass = function()
			return 10
		end,
		SetTeleportData = function(me, data)
			me.data = data
		end,
		-- Moves a character by its middle part.
		PivotTo = function(me, to)
			local root = me:FindFirstChild("HumanoidRootPart")
			local from = root.CFrame:Inverse()
			for _, part in me:GetDescendants() do
				if part:IsA("BasePart") then
					part.CFrame = to * (from * part.CFrame)
					part.Position = part.CFrame.Position
				end
			end
		end,
		Destroy = function(me)
			for _, child in table.clone(children) do
				child:Destroy()
			end
			me.Destroying.fire()
			me.Parent = nil
		end,
		children = children,
	}
	function methods.Clone(me: any): any
		local copy = instances.new(class, me.Name)
		for key, value in values do
			if key ~= "Parent" and not (type(value) == "table" and value.listeners) then
				copy[key] = value
			end
		end
		for key, value in attributes do
			copy:SetAttribute(key, value)
		end
		for tag in tags do
			copy:AddTag(tag)
		end
		for _, child in children do
			child:Clone().Parent = copy
		end
		return copy
	end
	setmetatable(self, {
		__index = function(_, key)
			local value = values[key]
			if key == "WorldPosition" and values.Parent and values.Parent.CFrame then
				return values.Parent.CFrame * (values.Position or harness.Vector3.zero)
			end
			return if value ~= nil then value else methods[key]
		end,
		__newindex = function(me, key, value)
			if key == "Parent" then
				local old = values.Parent
				if old then
					table.remove(old.children, table.find(old.children, me) :: number)
				end
				if value then
					table.insert(value.children, me)
				end
			elseif key == "Health" and value <= 0 and (values.Health or 0) > 0 then
				values.Health = 0
				values.Died.fire()
				return
			end
			values[key] = value
			-- Two names for where a part is.
			if key == "CFrame" and value then
				values.Position = value.Position
			elseif key == "Position" and class == "Part" then
				local before = values.CFrame
				values.CFrame = harness.CFrame.new(value)
					* (if before then before.Rotation else harness.CFrame.new())
			end
		end,
	})
	if class == "Part" then
		self.Transparency = 0
		self.CFrame = harness.CFrame.new()
	end
	self.Parent = parent
	return self
end

-- The joints of an R15 body: where each sits in the part above and below it.
local JOINTS: { { any } } = {
	{ "Root", "HumanoidRootPart", "LowerTorso", { 0, -0.8, 0 }, { 0, 0, 0 } },
	{ "Waist", "LowerTorso", "UpperTorso", { 0, 0.2, 0 }, { 0, -0.8, 0 } },
	{ "LeftShoulder", "UpperTorso", "LeftUpperArm", { -1, 0.56, 0 }, { 0.5, 0.39, 0 } },
	{ "RightShoulder", "UpperTorso", "RightUpperArm", { 1, 0.56, 0 }, { -0.5, 0.39, 0 } },
	{ "LeftElbow", "LeftUpperArm", "LeftLowerArm", { 0, -0.33, 0 }, { 0, 0.26, 0 } },
	{ "LeftWrist", "LeftLowerArm", "LeftHand", { 0, -0.5, 0 }, { 0, 0.12, 0 } },
	{ "RightElbow", "RightUpperArm", "RightLowerArm", { 0, -0.33, 0 }, { 0, 0.26, 0 } },
	{ "RightWrist", "RightLowerArm", "RightHand", { 0, -0.5, 0 }, { 0, 0.12, 0 } },
	{ "LeftHip", "LowerTorso", "LeftUpperLeg", { -0.5, -0.2, 0 }, { 0, 0.42, 0 } },
	{ "RightHip", "LowerTorso", "RightUpperLeg", { 0.5, -0.2, 0 }, { 0, 0.42, 0 } },
	{ "LeftKnee", "LeftUpperLeg", "LeftLowerLeg", { 0, -0.4, 0 }, { 0, 0.38, 0 } },
	{ "RightKnee", "RightUpperLeg", "RightLowerLeg", { 0, -0.4, 0 }, { 0, 0.38, 0 } },
	{ "LeftAnkle", "LeftLowerLeg", "LeftFoot", { 0, -0.55, 0 }, { 0, 0.1, 0 } },
	{ "RightAnkle", "RightLowerLeg", "RightFoot", { 0, -0.55, 0 }, { 0, 0.1, 0 } },
}

-- Puts a whole character somewhere else, turned the same way or not.
function instances.move(character: any, middle: any)
	local root = character:FindFirstChild("HumanoidRootPart")
	local change = middle * root.CFrame:Inverse()
	for _, part in character:GetChildren() do
		if part:IsA("BasePart") and part.CFrame then
			part.CFrame = change * part.CFrame
			part.Position = part.CFrame.Position
		end
	end
end

-- A character looking along -Z, its middle at `at`.
function instances.character(parent: any, at: any?): any
	local character = instances.new("Model", "Soldier", parent)
	local V, C = harness.Vector3, harness.CFrame
	local size: { [string]: { any } } = {
		HumanoidRootPart = { V.new(2, 2, 1), C.new(0, 3, 0) },
		Head = { V.new(1.2, 1.2, 1.2), C.new(0, 4.6, 0) },
		UpperTorso = { V.new(2, 1.6, 1), C.new(0, 3.2, 0) },
		LowerTorso = { V.new(2, 0.4, 1), C.new(0, 2.2, 0) },
		LeftUpperArm = { V.new(1, 1.2, 1), C.new(-1.5, 3.4, 0) },
		LeftLowerLeg = { V.new(1, 1.2, 1), C.new(-0.5, 0.7, 0) },
		RightLowerLeg = { V.new(1, 1.2, 1), C.new(0.5, 0.7, 0) },
		LeftHand = { V.new(1, 0.3, 1), C.new(-1.5, 2.1, 0) },
		LeftUpperLeg = { V.new(1, 1.2, 1), C.new(-0.5, 1.5, 0) },
		RightUpperLeg = { V.new(1, 1.2, 1), C.new(0.5, 1.5, 0) },
		RightUpperArm = { V.new(1, 1.2, 1), C.new(1.5, 3.4, 0) },
		LeftLowerArm = { V.new(1, 1.1, 1), C.new(-1.5, 2.7, 0) },
		RightLowerArm = { V.new(1, 1.1, 1), C.new(1.5, 2.7, 0) },
		RightHand = { V.new(1, 0.3, 1), C.new(1.5, 2.1, 0) },
		LeftFoot = { V.new(1, 0.3, 1), C.new(-0.5, 0.15, 0) },
		RightFoot = { V.new(1, 0.3, 1), C.new(0.5, 0.15, 0) },
	}
	local feet = (at or V.new(0, 3, 0)) - V.new(0, 3, 0)
	for name, box in size do
		local part = instances.new("Part", name, character)
		local frame = C.new(feet) * box[2]
		part.Size, part.CFrame, part.Position = box[1], frame, frame.Position
		part.AssemblyMass = 10
		part.AssemblyLinearVelocity = V.zero
	end
	character.PrimaryPart = character:FindFirstChild("HumanoidRootPart")
	character.PivotTo = instances.move
	for _, joint in JOINTS do
		local motor = instances.new("Motor6D", joint[1], character:FindFirstChild(joint[3]))
		motor.Part0, motor.Part1 = character:FindFirstChild(joint[2]), character:FindFirstChild(joint[3])
		motor.C0, motor.C1, motor.Enabled = C.new(table.unpack(joint[4])), C.new(table.unpack(joint[5])), true
	end
	local neck = instances.new("Motor6D", "Neck", character:FindFirstChild("Head"))
	neck.Part0, neck.Part1 = character:FindFirstChild("UpperTorso"), character:FindFirstChild("Head")
	neck.C0, neck.C1, neck.Enabled = C.new(), C.new(), true
	for _, motor in character:GetDescendants() do
		if motor:IsA("Motor6D") then
			for i, part in { motor.Part0, motor.Part1 } do
				local place = instances.new("Attachment", `{motor.Name}RigAttachment`, part)
				place.CFrame = if i == 1 then motor.C0 else motor.C1
			end
		end
	end
	local humanoid = instances.new("Humanoid", "Humanoid", character)
	humanoid.Died = instances.signal()
	humanoid.Running = instances.signal()
	humanoid.HipHeight = 2
	humanoid.WalkSpeed = 16
	humanoid.SetStateEnabled = function() end
	humanoid.MoveTo = function(me, goal)
		me.goal = goal
	end
	local animator = instances.new("Animator", "Animator", humanoid)
	animator.LoadAnimation = function()
		return { Play = function() end, Stop = function() end, AdjustSpeed = function() end }
	end
	humanoid.Health = 100
	humanoid.RootPart = character:FindFirstChild("HumanoidRootPart")
	return character
end

-- The same, put together the way Roblox does it now: no Motor6Ds, but
-- constraints between attachments, which have no C0 to set.
function instances.fresh(parent: any, at: any?): any
	local character = instances.character(parent, at)
	for _, motor in character:GetDescendants() do
		if motor:IsA("Motor6D") then
			local ends = {}
			for i, part in { motor.Part0, motor.Part1 } do
				ends[i] = part:FindFirstChild(`{motor.Name}RigAttachment`)
			end
			for class, name in { AnimationConstraint = motor.Name, BallSocketConstraint = "Limits" } do
				local joint = instances.new(class, name, motor.Part1)
				joint.Attachment0, joint.Attachment1 = ends[1], ends[2]
			end
			motor:Destroy()
		end
	end
	return character
end

return instances
