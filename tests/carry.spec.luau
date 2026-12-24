--!strict
-- How others see a soldier move: the server's rough poses, and the smooth ones
-- each screen makes of them.
local fs = require("@lune/fs")
local harness = require("./harness")
local instances = require("./instances")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local Server = require("./server")
local Vector3 = harness.Vector3

local FRAME = 1 / 60

-- Runs the real client/Carry with these soldiers around.
local function screen(soldiers: { any }): (seconds: number) -> ()
	local frame = instances.signal()
	local function shared(path: string): any
		return setmetatable({ path = path }, {
			__index = function(_, name)
				return shared(if path == "" then name else `{path}/{name}`)
			end,
		})
	end
	local services: { [string]: any } = {
		ReplicatedStorage = { Shared = shared("") },
		RunService = { PreAnimation = frame },
		CollectionService = {
			GetInstanceAddedSignal = instances.signal,
			GetInstanceRemovedSignal = instances.signal,
			GetTagged = function()
				return soldiers
			end,
		},
	}
	local environment = setmetatable({
		CFrame = roblox.CFrame,
		Vector3 = Vector3,
		workspace = { CurrentCamera = { CFrame = roblox.CFrame.new(0, 5, 20) } },
		game = {
			GetService = function(_, name)
				return services[name]
			end,
		},
		require = function(what: any)
			return harness.shared(what.path)
		end,
	}, { __index = getfenv() })
	local source = fs.readFile("src/client/Carry.luau")
	luau.load(source, { debugName = "client/Carry", environment = environment :: any })().start()
	return function(seconds)
		for _ = 1, math.round(seconds / FRAME) do
			frame.fire(FRAME)
		end
	end
end

local function soldier(): (any, any)
	local body = instances.character(nil, Vector3.new(0, 3, 0))
	body.GetPivot = function()
		return body:FindFirstChild("HumanoidRootPart").CFrame
	end
	return body, body:FindFirstChild("LowerTorso"):FindFirstChild("Root")
end

return {
	["a small look up isn't sent as a new pose, a big one is"] = function()
		local world = Server.new()
		local carry = world.load("Carry")
		local body = instances.character(nil, Vector3.new(0, 3, 0))
		carry.add(body)
		local neck = body:FindFirstChild("Head"):FindFirstChild("Neck")
		local before = neck.C0
		body:SetAttribute("Pitch", 6)
		assert(neck.C0 == before, "sent for 6 degrees")
		body:SetAttribute("Pitch", 12)
		assert(neck.C0 ~= before, "hits would miss")
	end,
	["a screen moves a soldier smoothly to where the server puts them"] = function()
		local body, root = soldier()
		local up = root.C0.Y
		local pass = screen({ body })
		pass(0.1)
		body:SetAttribute("Crouched", true)
		local last, steps = root.C0.Y, 0
		for _ = 1, 40 do
			pass(FRAME)
			local now = root.C0.Y
			assert(now <= last and last - now < 0.5, "jumps")
			steps += if now < last then 1 else 0
			last = now
		end
		assert(steps > 8 and up - last > 1, `{steps} steps, {up - last} studs`)
		-- The same place the server would have put them.
		local world = Server.new()
		local other = instances.character(nil, Vector3.new(0, 3, 0))
		world.load("Carry").add(other)
		other:SetAttribute("Crouched", true)
		pass(1)
		for _, thing in other:GetDescendants() do
			if thing:IsA("Motor6D") then
				local here = body:FindFirstChild(thing.Part1.Name):FindFirstChild(thing.Name)
				assert(here.C0:FuzzyEq(thing.C0, 1e-3), `{thing.Name} is somewhere else`)
			end
		end
	end,
	["a rough step of the server in between doesn't show"] = function()
		local body, root = soldier()
		local pass = screen({ body })
		pass(0.1)
		body:SetAttribute("Crouched", true)
		pass(FRAME)
		local here = root.C0.Y
		root.C0 = roblox.CFrame.new(0, -2.2, 0) -- arrives a moment later
		pass(FRAME)
		assert(here - root.C0.Y < 0.5, "jumped to it")
	end,
	["a dead soldier is left alone, and one still arriving comes later"] = function()
		local body, root = soldier()
		local head = body:FindFirstChild("Head")
		head.Parent = nil
		local pass = screen({ body })
		pass(1)
		head.Parent = body
		pass(1)
		body:SetAttribute("Crouched", true)
		pass(1)
		assert(root.C0.Y < -1.5, "never came")
		body:FindFirstChildOfClass("Humanoid").Health = 0
		pass(FRAME)
		root.C0 = roblox.CFrame.new()
		pass(1)
		assert(root.C0 == roblox.CFrame.new(), "moves a dead body")
	end,
}
