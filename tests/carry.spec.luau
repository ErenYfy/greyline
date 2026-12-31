--!strict
-- How others see a soldier move: the server's rough poses, and the smooth ones
-- each screen makes of them.
local fs = require("@lune/fs")
local harness = require("./harness")
local instances = require("./instances")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local Server = require("./server")
local Fit = harness.shared("Wear/Fit")
local Guns = harness.shared("Guns")
local Posture = harness.shared("View/Posture")
local Size = harness.shared("Guns/Size")
local Slung = harness.shared("Wear/Slung")
local Vector3 = harness.Vector3

local FRAME = 1 / 60

-- Runs the real client/Acts with these soldiers around.
local function screen(soldiers: { any }): ((seconds: number) -> (), any, any)
	local frame, fired, gone = instances.signal(), instances.signal(), instances.signal()
	local function shared(path: string): any
		return setmetatable({ path = path }, {
			__index = function(_, name)
				return shared(if path == "" then name else `{path}/{name}`)
			end,
		})
	end
	local clock = 100
	local services: { [string]: any } = {
		ReplicatedStorage = { Shared = shared("") },
		RunService = { PreSimulation = frame },
		Players = { LocalPlayer = {} },
		CollectionService = {
			GetInstanceAddedSignal = instances.signal,
			GetInstanceRemovedSignal = function()
				return gone
			end,
			GetTagged = function()
				return soldiers
			end,
		},
	}
	local fakes: { [string]: any } = {
		["./Sfx"] = { at = function() end },
		["./ItemView"] = {
			world = function(id)
				local item = { id = id, at = nil }
				item.place = function(_, at)
					item.at = at
				end
				item.size = function()
					return Vector3.one * 0.3
				end
				item.hide = function() end
				item.destroy = function() end
				return item
			end,
		},
		Net = {
			event = function()
				return { OnClientEvent = fired }
			end,
		},
	}
	local environment = setmetatable({
		CFrame = roblox.CFrame,
		Vector3 = Vector3,
		Enum = roblox.Enum,
		os = {
			clock = function()
				return clock
			end,
		},
		task = { delay = function() end },
		workspace = {
			CurrentCamera = {
				CFrame = roblox.CFrame.new(0, 5, 20),
				FieldOfView = 70,
				ViewportSize = roblox.Vector2.new(1920, 1080),
			},
		},
		game = {
			GetService = function(_, name)
				return services[name]
			end,
		},
		require = function(what: any)
			local path = if type(what) == "string" then what else what.path
			return fakes[path] or harness.shared(path)
		end,
	}, { __index = getfenv() })
	local source = fs.readFile("src/client/Acts.luau")
	luau.load(source, { debugName = "client/Acts", environment = environment :: any })().start()
	return function(seconds)
		for _ = 1, math.round(seconds / FRAME) do
			clock += FRAME
			frame.fire(FRAME)
		end
	end,
		fired,
		gone
end

local function soldier(): (any, any)
	local body = instances.character(nil, Vector3.new(0, 3, 0))
	return body, body:FindFirstChild("LowerTorso"):FindFirstChild("Root")
end

-- Where a joint is on the screen.
local function shown(motor: any): any
	return motor.C0 * (motor.Transform or roblox.CFrame.new())
end

return {
	["a small look up isn't sent as a new pose, a big one is"] = function()
		local world = Server.new()
		local carry = world.load("Carry")
		local body = instances.character(nil, Vector3.new(0, 3, 0))
		carry.add(body)
		local neck = body:FindFirstChild("Head"):FindFirstChild("Neck")
		local before = neck.C0
		body:SetAttribute("Pitch", 5)
		assert(neck.C0 == before, "sent for 5 degrees")
		body:SetAttribute("Pitch", 12)
		assert(neck.C0 ~= before, "hits would miss")
	end,
	["a screen moves a soldier smoothly, and ends about where the server puts them"] = function()
		local body, root = soldier()
		local up = root.C0.Y
		local pass = screen({ body })
		pass(0.1)
		body:SetAttribute("Crouched", true)
		local last, steps = shown(root).Y, 0
		for _ = 1, 40 do
			pass(FRAME)
			local now = shown(root).Y
			assert(now <= last + 0.02 and last - now < 0.3, "jumps")
			steps += if now < last then 1 else 0
			last = now
		end
		assert(steps > 8 and up - last > 1, `{steps} steps, {up - last} studs`)
	end,
	["the head and the gun are where the server has them for hits"] = function()
		for _, how in
			{
				{},
				{ Low = true },
				{ Crouched = true },
				{ Prone = true, Crouched = true },
				{ Pitch = 30 },
				{ Lean = 1, Aside = 1 },
			} :: { any }
		do
			local world = Server.new()
			local carry = world.load("Carry")
			local body = instances.character(nil, Vector3.new(0, 3, 0))
			carry.add(body)
			body:SetAttribute("Holding", "ar556_sentry")
			for name, value in how do
				body:SetAttribute(name, value)
			end
			local pass = screen({ body })
			pass(1.5)
			-- Both ways from the middle of the body up to a part.
			local function place(names: { string }, seen: boolean): any
				local at = roblox.CFrame.new()
				for _, name in names do
					local part = body:FindFirstChild(Posture.JOINTS[name])
					local motor = part:FindFirstChild(name)
					at = at * (if seen then shown(motor) else motor.C0) * motor.C1:Inverse()
				end
				return at
			end
			local head = { "Root", "Waist", "Neck" }
			local off = (place(head, true).Position - place(head, false).Position).Magnitude
			assert(off < 0.5, `the head is {off} studs from where it is hit`)
			local mount = body:FindFirstChild("HeldGun"):FindFirstChild("GunMount")
			local chest = { "Root", "Waist" }
			local seen, real = place(chest, true) * shown(mount), place(chest, false) * mount.C0
			assert((seen.Position - real.Position).Magnitude < 0.5, "the gun is somewhere else")
			assert(seen.LookVector:Dot(real.LookVector) > 0.99, "the gun points somewhere else")
		end
	end,
	["a gun they don't hold hangs on the body, and leaves it for the hands"] = function()
		local world = Server.new()
		local carry = world.load("Carry")
		local body = instances.character(nil, Vector3.new(0, 3, 0))
		carry.add(body)
		local rifle, pistol = { id = "ar556_sentry", uid = "a" }, { id = "p9_warden", uid = "b" }
		local person = { id = "@person", uid = "p", parts = { primary = rifle, holster = pistol } }
		local function hanging(): number
			local count = 0
			for _, thing in body:GetChildren() do
				count += if string.find(thing.Name, "^SlungGun") then 1 else 0
			end
			return count
		end
		carry.arm(body, rifle)
		body:SetAttribute("Holding", rifle.id)
		carry.hang(body, person, {})
		assert(hanging() == 1, `{hanging()} guns on the body with the rifle in the hands`)
		local first = body:FindFirstChild("SlungGun1")
		carry.hang(body, person, {})
		assert(body:FindFirstChild("SlungGun1") == first, "made again though nothing changed")
		body:SetAttribute("Holding", nil)
		carry.hang(body, person, {})
		assert(hanging() == 2, `{hanging()} guns on the body with empty hands`)
		person.parts = {} :: any
		carry.hang(body, person, {})
		assert(hanging() == 0, "still there after somebody took them")
	end,
	["a gun on the back lies on the gear, off the ground and beside the head"] = function()
		for _, worn in { {}, { "armor_slab", "rig_haul4" }, { "armor_slab", "pack_ruck" } } do
			local back = 0.5
			for _, piece in Fit.solve(worn, {}) do
				if piece.body == "UpperTorso" and math.abs(piece.offset.X) - piece.size.X / 2 < 0.4 then
					back = math.max(back, piece.offset.Z + piece.size.Z / 2)
				end
			end
			for _, gun in Guns.list do
				local big = Size.gun(gun)
				local place = Slung.places(worn, { big })[1]
				if gun.hold == "pistol" then
					assert(place.body == "RightUpperLeg", gun.id)
					continue
				end
				local low, high, near = math.huge, -math.huge, math.huge
				for _, x in { big.rig.min.X, big.rig.max.X } do
					for _, z in { big.rig.min.Z, big.rig.max.Z } do
						local at = place.at * Vector3.new(x, (big.rig.min.Y + big.rig.max.Y) / 2, z)
						low, high, near = math.min(low, at.Y), math.max(high, at.Y), math.min(near, at.Z)
					end
				end
				assert(near > back - 0.05, `{gun.id} is {back - near} studs inside the gear`)
				assert(low > -3 and high < 1.6, `{gun.id} goes from {low} to {high}`)
			end
		end
	end,
	["everything they can do runs on a screen"] = function()
		local world = Server.new()
		local body = instances.character(nil, Vector3.new(0, 3, 0))
		world.load("Carry").add(body)
		body:SetAttribute("Holding", "ar556_sentry")
		local pass, fired = screen({ body })
		for _, act in
			{
				"pull grenade_frag",
				"throw grenade_frag",
				"swing melee_ram30",
				"heavy melee_ram30",
				"treat bandage",
				"ready melee_ram30",
				"yield",
			}
		do
			body:SetAttribute("HandsBusy", "x")
			body:SetAttribute("Act", act)
			pass(1)
		end
		body:SetAttribute("HandsBusy", nil)
		body:SetAttribute("Act", nil)
		body:SetAttribute("Voice", "charge 1")
		pass(0.5)
		for _, kind in { "loaded", "fast", "empty", "dud", "case", "feed", "stuck" } do
			body:SetAttribute("Reloading", kind)
			pass(1)
		end
		body:SetAttribute("Reloading", nil)
		fired.fire(body, "ar556_sentry")
		pass(0.5)
		body:SetAttribute("Holding", nil)
		pass(0.5)
	end,
	["a rough step of the server in between doesn't show"] = function()
		local body, root = soldier()
		local pass = screen({ body })
		pass(0.1)
		body:SetAttribute("Crouched", true)
		pass(FRAME)
		local here = shown(root).Y
		root.C0 = roblox.CFrame.new(0, -2.2, 0) -- arrives a moment later
		pass(FRAME)
		assert(math.abs(here - shown(root).Y) < 0.5, "jumped to it")
	end,
	["a dead soldier is left alone, and one still arriving comes later"] = function()
		local body, root = soldier()
		local head = body:FindFirstChild("Head")
		head.Parent = nil
		local pass = screen({ body })
		pass(1)
		assert(root.Transform == nil, "moves half a body")
		head.Parent = body
		pass(1)
		body:SetAttribute("Crouched", true)
		pass(1)
		assert(shown(root).Y < -1.5, "never came")
		body:FindFirstChildOfClass("Humanoid").Died.fire()
		assert(shown(root) == root.C0, "not back where the server has it")
		root.Transform = nil
		pass(1)
		assert(root.Transform == nil, "moves a dead body")
	end,
	["whoever leaves this screen while loading comes back whole"] = function()
		local world = Server.new()
		local body, root = soldier()
		world.load("Carry").add(body)
		body:SetAttribute("Holding", "ar556_sentry")
		local magazine, weld = instances.new("Part"), instances.new("Weld")
		magazine.Name = "Magazine"
		weld.C0 = roblox.CFrame.new(0, -0.5, 0)
		weld.Parent = magazine
		magazine.Parent = body:FindFirstChild("HeldGun")
		local rest = weld.C0
		local pass, _, gone = screen({ body })
		pass(0.6)
		body:SetAttribute("Reloading", "empty")
		pass(1)
		assert(weld.C0 ~= rest, "the magazine stays in the gun")
		gone.fire(body)
		assert(weld.C0 == rest, "the magazine floats next to the gun")
		assert(magazine.LocalTransparencyModifier == 0, "the magazine is gone")
		assert(shown(root) == root.C0, "stands wrong")
	end,
	["far away, the frames in between keep the pose"] = function()
		local body, root = instances.character(nil, Vector3.new(200, 3, 0)), nil
		root = body:FindFirstChild("LowerTorso"):FindFirstChild("Root")
		local pass = screen({ body })
		body:SetAttribute("Crouched", true)
		pass(1)
		for _ = 1, 4 do
			root.Transform = roblox.CFrame.new() -- what Roblox does before every frame
			pass(FRAME)
			assert(shown(root).Y < -1.5, "stands up for a frame")
		end
	end,
}
