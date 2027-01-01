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
	["a rifle leans on stairs and slopes, and doesn't hang over an edge"] = function()
		local size = Vector3.new(4, 0.3, 1)
		local function lay(height: (any) -> number?, normal: any?): any
			local at = CFrame.new(0, height(Vector3.new(0, 0, 0)) :: number, 0)
			return Lying.rest(at, size, normal or Vector3.new(0, 1, 0), height)
		end
		local flat = lay(function()
			return 0
		end)
		harness.near(flat.Position.Y, 0, 1e-4)
		harness.near(flat.UpVector.Y, 1, 1e-4)
		-- A slope of 1 in 4: along it.
		local slope = lay(function(at)
			return at.X / 4
		end)
		harness.near(slope.RightVector.Y / slope.RightVector.X, 0.25, 1e-3)
		harness.near(slope.Position.Y, 0, 1e-3)
		-- Steps, one stud long and half as high: both ends at the steps' height, nothing in them.
		local function steps(at: any): number
			return math.floor(at.X) * 0.5
		end
		local stairs = lay(steps)
		assert(stairs.RightVector.Y > 0.35, "lies flat in the stairs")
		for i = -4, 4 do
			local under = stairs * Vector3.new(i * 0.45, 0, 0)
			assert(under.Y > steps(under) - 0.3, `{under.Y} in the step at {steps(under)}`)
		end
		-- What one walks on there is a smooth ramp under the steps' edges.
		local function ramp(at: any): (number, number)
			local under = at.X * 0.5 - 0.5
			return under, Lying.tread("0,0.1,0.2,0.3,0.4,0.5", (at.X + 8) % 1) -- not real steps, but their edges
		end
		local soft = CFrame.new(0, -0.5, 0)
		local gun = Lying.rest(soft, size, Vector3.new(-0.447, 0.894, 0), ramp)
		harness.near(gun.RightVector.Y / gun.RightVector.X, 0.5, 1e-3)
		assert(gun.Position.Y > -0.05 and gun.Position.Y < 0.05, `{gun.Position.Y}`)
		local tin = Lying.rest(soft, Vector3.new(0.4, 0.4, 0.4), Vector3.new(-0.447, 0.894, 0), ramp)
		harness.near(tin.UpVector.Y, 1, 1e-4) -- level on its step
		-- Gravel over the ground: on it, not in it. Two places along X, three along Z.
		harness.near(Lying.rise("2:01234f", 0.9, 0.9), 0.9, 1e-4)
		harness.near(Lying.rise("2:01234f", 0.1, 0.5), 0.06, 1e-4)
		harness.near(Lying.rise("2:01234f", 1, 0), 0.18, 1e-4)
		assert(Lying.rise("", 0.5, 0.5) == 0 and Lying.rise("3:0", 0.5, 0.5) == 0)
		local gravel = lay(function(at)
			return if at.X == 0 and at.Z == 0 then 0 else Lying.rise("1:4", 0.5, 0.5)
		end)
		harness.near(gravel.Position.Y, 0.24, 1e-3)
		-- Half over a deep hole, or beside a crate: it stays flat.
		for _, side in { -9, 2.5 } do
			local edge = lay(function(at)
				return if at.X > 0.5 then side else 0
			end)
			harness.near(edge.UpVector.Y, 1, 1e-4)
			harness.near(edge.Position.Y, 0, 1e-4)
		end
	end,
	["what falls starts in the hand, never goes through the floor and ends where it lies"] = function()
		local hand, on = CFrame.new(0, 3.4, 0) * Lying.HELD, CFrame.new(0, 0, -2)
		harness.near((Lying.fall(hand, on, 0).Position - hand.Position).Magnitude, 0, 1e-4)
		assert(Lying.fall(hand, on, 1) == on)
		local last = 3.4
		for i = 1, 100 do
			local y = Lying.fall(hand, on, i / 100).Position.Y
			assert(y > -1e-6 and y < last + 0.15)
			last = y
		end
		assert(Lying.lasts(3.4) < 0.5)
	end,
}
