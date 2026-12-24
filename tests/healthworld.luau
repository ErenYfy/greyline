--!strict
-- Runs server modules under Lune: just enough of Roblox to hold characters,
-- send remotes and let time pass by hand. Nothing here moves or renders.
local harness = require("./harness")
local fs = require("@lune/fs")
local luau = require("@lune/luau")

local server = {}

local CLASSES: { [string]: { string } } = {
	Part = { "BasePart" },
	Motor6D = {},
	Model = {},
}

local function signal(): any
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
		for _, listener in table.clone(self.listeners) do
			listener(...)
		end
	end
	return self
end

-- An instance with a parent, children, attributes and whatever else is set on it.
function server.instance(class: string, name: string?, parent: any?): any
	local children: { any } = {}
	local attributes: { [string]: any } = {}
	local values: { [string]: any } = { Name = name or class, ClassName = class, Destroying = signal() }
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
		ApplyImpulse = function() end,
		Destroy = function(me)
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

-- A character standing at the origin, looking along -Z.
function server.character(parent: any): any
	local character = server.instance("Model", "Soldier", parent)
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
	for name, at in size do
		local part = server.instance("Part", name, character)
		part.Size, part.CFrame, part.Position = at[1], at[2], at[2].Position
		part.AssemblyMass = 10
	end
	local neck = server.instance("Motor6D", "Neck", character.Head)
	neck.Part0, neck.Part1 = character:FindFirstChild("UpperTorso"), character:FindFirstChild("Head")
	neck.C0, neck.C1, neck.Enabled = C.new(), C.new(), true
	local humanoid = server.instance("Humanoid", "Humanoid", character)
	humanoid.Died = signal()
	humanoid.Health = 100
	humanoid.RootPart = character:FindFirstChild("HumanoidRootPart")
	return character
end

export type World = {
	require: (path: string) -> any,
	pass: (seconds: number) -> (),
	sent: (name: string) -> { { any } }, -- everything sent to clients, oldest first
	ask: (name: string, player: any, ...any) -> (), -- a client fires a remote
	workspace: any,
	time: () -> number,
}

-- `stand` replaces modules by name with simple tables.
function server.world(stand: { [string]: any }): World
	local clock = 100
	local delayed: { { at: number, run: () -> () } } = {}
	local heartbeat = signal()
	local remotes: { [string]: any } = {}
	local space = server.instance("Workspace", "Workspace")

	local function remote(name: string): any
		if remotes[name] == nil then
			local sent: { { any } } = {}
			remotes[name] = {
				sent = sent,
				OnServerEvent = signal(),
				FireClient = function(_, ...)
					table.insert(sent, { ... })
				end,
			}
		end
		return remotes[name]
	end
	stand.Net = { event = remote }

	local services: { [string]: any } = {
		Players = { PlayerRemoving = signal() },
		RunService = { Heartbeat = heartbeat },
		Debris = {
			AddItem = function(_, thing)
				thing:Destroy()
			end,
		},
	}
	-- Walking ReplicatedStorage.Shared.X gives the path of that file.
	local function folder(path: string): any
		return setmetatable({ path = path }, {
			__index = function(_, key)
				return folder(`{path}/{key}`)
			end,
		})
	end
	services.ReplicatedStorage = { Shared = folder("") }

	local cache: { [string]: any } = {}
	local load: (path: string) -> any

	local function environment(folderPath: string, own: string): any
		return setmetatable({
			CFrame = harness.CFrame,
			Vector3 = harness.Vector3,
			workspace = space,
			game = {
				GetService = function(_, name)
					return services[name]
				end,
			},
			Instance = {
				new = function(class: string)
					return server.instance(class)
				end,
			},
			Random = {
				new = function()
					return {
						NextNumber = function()
							return if stand.roll then stand.roll() else 1
						end,
					}
				end,
			},
			os = {
				clock = function()
					return clock
				end,
			},
			task = {
				spawn = function(run, ...)
					run(...)
				end,
				delay = function(seconds, run)
					table.insert(delayed, { at = clock + seconds, run = run })
				end,
			},
			require = function(target: any)
				if type(target) == "table" then
					local name = string.match(target.path, "[^/]+$") :: string
					return stand[name] or harness.shared(string.sub(target.path, 2))
				end
				local name = string.match(target, "[^/]+$") :: string
				if stand[name] then
					return stand[name]
				end
				return load(
					if string.sub(target, 1, 6) == "@self/" then `{own}/{name}` else `{folderPath}/{name}`
				)
			end,
		}, { __index = getfenv() })
	end

	function load(path: string): any
		if cache[path] == nil then
			local file = if fs.isFile(`{path}.luau`) then `{path}.luau` else `{path}/init.luau`
			local parent = string.match(path, "^(.*)/[^/]+$") :: string
			cache[path] = luau.load(
				fs.readFile(file),
				{ debugName = file, environment = environment(parent, path) :: any }
			)()
		end
		return cache[path]
	end

	return {
		require = function(path)
			return load(`src/server/{path}`)
		end,
		pass = function(seconds)
			for _ = 1, math.round(seconds * 30) do
				clock += 1 / 30
				heartbeat.fire(1 / 30)
				for i = #delayed, 1, -1 do
					if clock >= delayed[i].at then
						table.remove(delayed, i).run()
					end
				end
			end
		end,
		sent = function(name)
			return remote(name).sent
		end,
		ask = function(name, player, ...)
			remote(name).OnServerEvent.fire(player, ...)
		end,
		workspace = space,
		time = function()
			return clock
		end,
	}
end

return server
