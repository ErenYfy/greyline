--!strict
-- Streaming takes parts away from a screen and may bring the very same ones
-- back. What the effects changed on them has to be gone by then.
local fs = require("@lune/fs")
local harness = require("./harness")
local instances = require("./instances")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local task = require("@lune/task")
local Vector3 = harness.Vector3

-- Runs a file of client/Effects with `needs` for the client files it requires.
local function run(name: string, workspace: any, services: { [string]: any }, needs: { [string]: any })
	local function shared(path: string): any
		return setmetatable({ path = path }, {
			__index = function(_, child)
				return shared(if path == "" then child else `{path}/{child}`)
			end,
		})
	end
	services.ReplicatedStorage = { Shared = shared("") }
	local environment = setmetatable({
		CFrame = roblox.CFrame,
		Color3 = roblox.Color3,
		Vector3 = Vector3,
		workspace = workspace,
		RaycastParams = {
			new = function()
				return {}
			end,
		},
		task = task,
		game = {
			GetService = function(_, service)
				return services[service]
			end,
		},
		require = function(what: any)
			return if type(what) == "string" then needs[what] else harness.shared(what.path)
		end,
	}, { __index = getfenv() })
	local source = fs.readFile(`src/client/Effects/{name}.luau`)
	luau.load(source, { debugName = `client/{name}`, environment = environment :: any })().start()
end

return {
	["a wet floor that leaves and comes back doesn't get darker each time"] = function()
		local came, went, frame = instances.signal(), instances.signal(), instances.signal()
		local floor = {
			IsA = function(_, class)
				return class == "BasePart"
			end,
			Name = "asphalt",
			Size = Vector3.new(40, 1, 40),
			Position = Vector3.zero,
			Color = roblox.Color3.fromRGB(100, 100, 100),
			Reflectance = 0,
		}
		local map = {
			DescendantAdded = came,
			DescendantRemoving = went,
			GetDescendants = function()
				return { floor }
			end,
		}
		run("Wet", {
			WaitForChild = function()
				return map
			end,
			GetAttribute = function()
				return 1
			end,
			Raycast = function()
				return nil
			end,
		}, { RunService = { Heartbeat = frame } }, {})
		local dry = floor.Color
		frame.fire(1 / 60)
		assert(floor.Color ~= dry, "it never got wet")
		local wet = floor.Color
		for _ = 1, 3 do
			went.fire(floor)
			assert(floor.Color == dry and floor.Reflectance == 0, "it left wet")
			frame.fire(1 / 60)
			came.fire(floor)
			frame.fire(1 / 60)
			assert(floor.Color == wet, "darker than before")
		end
	end,
}
