--!strict
-- The real server files with a pretend window, lamp, door and bottle: what
-- breaks stays broken for everyone.
local roblox = require("@lune/roblox")
local harness = require("./harness")
local instances = require("./instances")
local Server = require("./server")
local CFrame, Vector3 = harness.CFrame, harness.Vector3
local Enum = roblox.Enum :: any

local FAR = Vector3.new(0, 5, -40)

local function part(name: string, parent: any, at: any, material: any): any
	local made = instances.new("Part", name, parent)
	made.Size, made.CFrame, made.Material = Vector3.new(1, 1, 1), at, material
	made.AssemblyLinearVelocity, made.AssemblyAngularVelocity = Vector3.zero, Vector3.zero
	return made
end

local function model(name: string, parent: any, at: any, tag: string): any
	local made = instances.new("Model", name, parent)
	made.GetPivot = function()
		return at
	end
	made:AddTag(tag)
	return made
end

-- A raid server on flat ground with one of everything that breaks.
local function start(): any
	local world = Server.new()
	local map = instances.new("Folder", "Map", world.workspace)
	local window = model("window_house_6x6", map, CFrame.new(0, 2, -20), "Window")
	part("glass", window, CFrame.new(0, 5, -20), Enum.Material.Glass)
	part("planks", window, CFrame.new(0, 2, -20), Enum.Material.Wood)
	local lamp = part("Lamp", map, CFrame.new(20, 10, -20), Enum.Material.Plastic)
	lamp:AddTag("MapLamp")
	local light = instances.new("PointLight", "Light", lamp)
	light.Range, light.Brightness = 30, 1.2
	local housing = model("ceiling_light", map, CFrame.new(20, 11, -20), "LampModel")
	local bulb = part("glow", housing, CFrame.new(20, 10.7, -20), Enum.Material.Neon)
	local bottle = model("soda_bottle", map, CFrame.new(3, 0, 0), "Loose")
	part("glass", bottle, CFrame.new(3, 0.4, 0), Enum.Material.Glass)
	local can = model("tin_can", map, CFrame.new(-3, 0, 0), "Loose")
	local tin = part("steel", can, CFrame.new(-3, 0.2, 0), Enum.Material.Metal)
	local breakables, loose = world.load("Breakables"), world.load("Loose")
	local kinds = {}
	breakables.burst = function(kind)
		table.insert(kinds, kind)
	end
	breakables.start()
	loose.start()
	local grenades = world.load("Grenades")
	return {
		world = world,
		map = map,
		window = window,
		lamp = lamp,
		bulb = bulb,
		bottle = bottle,
		can = can,
		tin = tin,
		grenades = grenades,
		bursts = kinds,
	}
end

return {
	["a grenade thrown through a window breaks it, once"] = function()
		local s = start()
		s.grenades.start()
		local by = instances.character(s.world.workspace, Vector3.new(0, 3, 0))
		s.grenades.throw(by, "grenade_smoke", Vector3.new(0, 5, -10), Vector3.new(0, 8, -60))
		s.world.pass(0.5)
		assert(s.window:FindFirstChild("glass") == nil, "still whole")
		assert(s.window:FindFirstChild("planks"), "the frame is gone too")
		assert(#s.bursts == 1 and s.bursts[1] == "window", table.concat(s.bursts, " "))
		s.grenades.throw(by, "grenade_smoke", Vector3.new(0, 5, -10), Vector3.new(0, 8, -60))
		s.world.pass(0.5)
		assert(#s.bursts == 1, "broke again")
	end,
	["a blast puts out lamps, breaks bottles and throws cans"] = function()
		local s = start()
		s.world.load("Grenades").burst(Vector3.new(0, 1, 0), { damage = 0, reach = 0, inner = 1 }, "frag")
		assert(s.bottle.Parent == nil, "the bottle stands")
		assert(s.tin.AssemblyLinearVelocity.Magnitude > 3, "the can stands")
		assert(s.tin.Anchored == false)
		assert(s.lamp:HasTag("MapLamp"), "a lamp that far away")
		s.world.load("Grenades").burst(Vector3.new(20, 2, -18), { damage = 0, reach = 0, inner = 1 }, "frag")
		assert(not s.lamp:HasTag("MapLamp") and s.lamp:FindFirstChild("Light") == nil, "it still shines")
		assert(s.bulb.Material == Enum.Material.Glass, "it still glows")
		-- The can comes to rest and costs nothing again.
		s.tin.AssemblyLinearVelocity = Vector3.zero
		s.world.pass(2)
		assert(s.tin.Anchored == true, "still rolling")
	end,
	["whoever stands under a lamp is easier to see until it is shot out"] = function()
		local s = start()
		s.world.load("Weather").light = function()
			return 0
		end
		local glow = s.world.load("Ai/Glow")
		local body = instances.character(s.world.workspace, Vector3.new(20, 3, -20))
		local lit = glow.on(body, Vector3.new(20, 3, -20), 1)
		assert(lit > 0.4, `{lit}`)
		assert(glow.on(body, FAR + Vector3.new(-60, 0, 0), 10) == 0)
		s.lamp:RemoveTag("MapLamp")
		assert(glow.on(body, Vector3.new(20, 3, -20), 20) == 0, "still lit")
	end,
	["a bullet goes through a board and hits whoever stands behind it, slower"] = function()
		for material, reached in { WoodPlanks = true, Brick = false } do
			local world = Server.new()
			local guns, inventory = world.load("GunServer"), world.load("InventoryServer")
			local board = instances.new("Part", "Board", world.workspace)
			local victim = instances.character(world.workspace, Vector3.new(0, 3, -30))
			local chest = victim:FindFirstChild("UpperTorso")
			-- A board half a stud thick at 10 studs, and a chest at 30.
			world.wall = function(from: any, move: any, params: any): any
				for _, wall in
					{ { board, -10, -10.5, material }, { chest, -29.5, -30.5, "Plastic" } } :: { any }
				do
					local face = if move.Z < 0 then wall[2] else wall[3]
					local share = (face - from.Z) / move.Z
					local only = params.FilterType == Enum.RaycastFilterType.Include
					local listed = table.find(params.FilterDescendantsInstances, wall[1]) ~= nil
					if move.Z ~= 0 and share >= 0 and share <= 1 and only == listed then
						return {
							Instance = wall[1],
							Position = from + move * share,
							Distance = move.Magnitude * share,
							Normal = Vector3.new(0, 0, -math.sign(move.Z)),
							Material = Enum.Material[wall[4]],
						}
					end
				end
				return nil
			end
			local hits = {}
			guns.onHit(function(hit)
				table.insert(hits, { on = hit.result.Instance, speed = hit.speed })
			end)
			guns.start()
			inventory.start()
			local by = instances.character(world.workspace, Vector3.new(0, 3, 0))
			local gun = harness.shared("Guns").get("ar556_sentry")
			guns.shoot(by, gun, "ammo_556_fmj", Vector3.new(0, 3.2, -2), Vector3.new(0, 0, -1))
			world.pass(0.2)
			assert(hits[1].on == board, material)
			assert((hits[2] ~= nil) == reached, material)
			if reached then
				assert(hits[2].on == chest and hits[2].speed < hits[1].speed * 0.95)
				assert(#hits == 2, "through a person")
			end
		end
	end,
}
