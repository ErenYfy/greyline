--!strict
-- Pretend instances for specs: enough of a character to shoot at, drop and
-- search. Nothing here moves by itself or renders.
local harness = require("./harness")

local instances = {}

local CLASSES: { [string]: { string } } = {
	Part = { "BasePart" },
	Motor6D = {},
	Model = {},
}

function instances.signal(): any
	local self = { listeners = {} :: { any } }
	function self.Connect(_, listener)
		table.insert(self.listeners, listener)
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

-- An instance with a parent, children, attributes and whatever else is set on it.
function instances.new(class: string, name: string?, parent: any?): any
	local children: { any } = {}
	local attributes: { [string]: any } = {}
	local tags: { [string]: boolean } = {}
	local values: { [string]: any } =
		{ Name = name or class, ClassName = class, Destroying = instances.signal() }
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
		FindFirstAncestorOfClass = function(me, wanted)
			local up = me.Parent
			while up and up.ClassName ~= wanted do
				up = up.Parent
			end
			return up
		end,
		SetAttribute = function(_, key, value)
			attributes[key] = value
		end,
		GetAttribute = function(_, key)
			return attributes[key]
		end,
		CanSetNetworkOwnership = function()
			return true
		end,
		SetNetworkOwner = function() end,
		AddTag = function(_, tag)
			tags[tag] = true
		end,
		RemoveTag = function(_, tag)
			tags[tag] = nil
		end,
		HasTag = function(_, tag)
			return tags[tag] == true
		end,
		ApplyImpulse = function() end,
		Destroy = function(me)
			for _, child in table.clone(children) do
				child:Destroy()
			end
			me.Destroying.fire()
			me.Parent = nil
		end,
		children = children,
	}
	setmetatable(self, {
		__index = function(_, key)
			local value = values[key]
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
			elseif key == "Health" and value <= 0 and values.Health > 0 then
				values.Health = 0
				values.Died.fire()
				return
			end
			values[key] = value
		end,
	})
	self.Parent = parent
	return self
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
	}
	local feet = (at or V.new(0, 3, 0)) - V.new(0, 3, 0)
	for name, box in size do
		local part = instances.new("Part", name, character)
		local frame = C.new(feet) * box[2]
		part.Size, part.CFrame, part.Position = box[1], frame, frame.Position
		part.AssemblyMass = 10
	end
	local neck = instances.new("Motor6D", "Neck", character.Head)
	neck.Part0, neck.Part1 = character:FindFirstChild("UpperTorso"), character:FindFirstChild("Head")
	neck.C0, neck.C1, neck.Enabled = C.new(), C.new(), true
	local humanoid = instances.new("Humanoid", "Humanoid", character)
	humanoid.Died = instances.signal()
	humanoid.Health = 100
	humanoid.RootPart = character:FindFirstChild("HumanoidRootPart")
	return character
end

return instances
