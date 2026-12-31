--!strict
-- Models stay on the server until a player asks: the real server/Shelf and
-- client/Models with the messages between them.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local harness = require("./harness")
local instances = require("./instances")
local Lying = harness.shared("View/Lying")
local Vector3, CFrame = harness.Vector3, harness.CFrame

local PLAYER = { UserId = 1 }

local function shelf(library: any, name: string, models: { [string]: number })
	local folder = instances.new("Folder", name, library)
	for id, pieces in models do
		local model = instances.new("Model", id, folder)
		for i = 1, pieces do
			instances.new("Part", `Piece{i}`, model)
		end
	end
end

local function start(first: { string }, sleeves: boolean?): any
	local world: any = { now = 0, sent = {}, warned = {} }
	local up, down, beat = instances.signal(), instances.signal(), instances.signal()
	local replicated, storage = instances.new("Folder", "Everyone"), instances.new("Folder", "Server")
	local library = instances.new("Folder", "Assets", storage)
	shelf(library, "Guns", { rifle = 3, pistol = 2 })
	shelf(library, "Items", { soap = 1 })
	if sleeves then
		shelf(library, "Sleeves", { uniform = 6 })
	end
	local function path(at: string): any
		return setmetatable({ path = at }, {
			__index = function(_, name)
				return path(if at == "" then name else `{at}/{name}`)
			end,
		})
	end
	replicated.Shared = path("")
	local net = {
		event = function()
			return {
				OnServerEvent = up,
				OnClientEvent = down,
				FireServer = function(_, names)
					table.insert(world.sent, names)
					up.fire(PLAYER, names)
				end,
				FireClient = function(_, _, names)
					down.fire(names)
				end,
			}
		end,
	}
	-- A client sees nothing of what is in ServerStorage.
	local function load(file: string, own: any): any
		local models: any = nil
		local environment = setmetatable({
			game = {
				GetService = function(_, name: string)
					return assert(
						({
							ReplicatedStorage = replicated,
							ServerStorage = own,
							Players = { PlayerRemoving = instances.signal() },
							RunService = { Heartbeat = beat },
						} :: any)[name],
						name
					)
				end,
			},
			Instance = { new = instances.new },
			os = {
				clock = function()
					return world.now
				end,
			},
			task = {
				spawn = function(act)
					act()
				end,
			},
			warn = function(text)
				table.insert(world.warned, text)
			end,
			require = function(what: any)
				if what.path == "Net" then
					return net
				elseif what.path == "Models" then
					models = models or load("src/shared/Models.luau", own)
					return models
				end
				return harness.shared(what.path)
			end,
		}, { __index = getfenv() })
		return luau.load(fs.readFile(file), { debugName = file, environment = environment :: any })()
	end
	load("src/server/Shelf.luau", storage).start(first)
	world.up, world.replicated, world.library = up, replicated, library
	world.client = load("src/client/Models.luau", instances.new("Folder"))
	function world.pass(seconds: number)
		for _ = 1, math.round(seconds * 20) do
			world.now += 0.051
			beat.fire(0.05)
		end
	end
	return world
end

return {
	["everyone knows whether there are sleeves of their own for first person"] = function()
		local without, with = start({}), start({}, true)
		assert(without.replicated:FindFirstChild("Assets"):GetAttribute("Sleeves") == false)
		assert(with.replicated:FindFirstChild("Assets"):GetAttribute("Sleeves") == true)
		with.client.with({ "Sleeves/uniform" }, function() end)
		with.pass(0.2)
		assert(with.client.find("Sleeves", "uniform"), "the sleeves never came")
	end,
	["only what is asked for is sent"] = function()
		local world = start({ "Items/soap" })
		local out = world.replicated:FindFirstChild("Assets")
		assert(out:FindFirstChild("Items"):FindFirstChild("soap") and not out:FindFirstChild("Guns"))
		assert(world.client.here({ "Items/soap" }) and not world.client.here({ "Guns/rifle" }))
		local got = 0
		world.client.with({ "Guns/rifle", "Items/soap" }, function()
			got += 1
		end)
		assert(got == 0)
		world.pass(0.2)
		assert(got == 1 and #world.sent == 1 and #world.sent[1] == 1)
		assert(world.client.find("Guns", "rifle") and not world.client.find("Guns", "pistol"))
	end,
	["a model counts once all of it is here"] = function()
		local world = start({ "Guns/rifle" })
		local rifle = world.replicated:FindFirstChild("Assets"):FindFirstChild("Guns"):FindFirstChild("rifle")
		local late = rifle:GetChildren()[3]
		late.Parent = nil
		assert(world.client.find("Guns", "rifle") == nil, "half a gun")
		late.Parent = rifle
		assert(world.client.find("Guns", "rifle") == rifle)
	end,
	["a model the game doesn't have is named once and holds nothing up"] = function()
		local world = start({})
		local got = 0
		for _ = 1, 3 do
			world.client.with({ "Guns/spoon", "Guns/pistol" }, function()
				got += 1
			end)
			world.pass(0.2)
		end
		assert(got == 3 and #world.warned == 1 and world.client.missing("Guns/spoon"))
		assert(world.client.find("Guns", "spoon") == nil and world.client.find("Guns", "pistol"))
	end,
	["nonsense from a cheat moves nothing"] = function()
		local world = start({})
		for _, names in
			{ "Guns/rifle", { 5 }, { "../Guns/rifle" }, { "Guns/" }, { string.rep("a", 500) } } :: { any }
		do
			world.up.fire(PLAYER, names)
		end
		assert(#world.replicated:FindFirstChild("Assets"):GetDescendants() == 0)
		-- Nobody can ask for ever.
		local moved = 0
		for i = 1, 300 do
			instances.new("Model", `extra{i}`, world.library:FindFirstChild("Items"))
			world.up.fire(PLAYER, { `Items/extra{i}` })
		end
		moved = #world.replicated:FindFirstChild("Assets"):FindFirstChild("Items"):GetChildren()
		assert(moved < 60, `{moved} models`)
	end,
	["things lie on their flat side with their lowest point on the ground"] = function()
		-- A gun: thin from left to right, its grip hanging down.
		local gun = {
			{ at = CFrame.new(0, 0, -1), size = Vector3.new(0.2, 0.3, 3) },
			{ at = CFrame.new(0, -0.5, 0) * CFrame.Angles(0.3, 0, 0), size = Vector3.new(0.15, 0.8, 0.2) },
		}
		local vest = { { at = CFrame.new(0, 3, 0.1), size = Vector3.new(2, 2, 1.2) } }
		local bottle = { { at = CFrame.new(0, 0.5, 0), size = Vector3.new(0.3, 1, 0.3) } }
		local function height(boxes: { any }, stands: boolean): number
			local at = Lying.solve(boxes, stands)
			local low, high = math.huge, -math.huge
			for _, box in boxes do
				local moved, half = at * box.at, box.size / 2
				for i = 0, 7 do
					local corner = Vector3.new(
						if i % 2 == 0 then half.X else -half.X,
						if i // 2 % 2 == 0 then half.Y else -half.Y,
						if i // 4 == 0 then half.Z else -half.Z
					)
					local y = (moved * corner).Y
					low, high = math.min(low, y), math.max(high, y)
				end
			end
			harness.near(low, 0, 1e-4)
			return high
		end
		harness.near(height(gun, false), 0.2, 1e-4)
		harness.near(height(vest, false), 1.2, 1e-4)
		harness.near(height(bottle, true), 1, 1e-4)
		-- The vest lies on its back: what was in front looks up.
		assert((Lying.solve(vest, false) * CFrame.new()).LookVector.Y > 0.99)
	end,
}
