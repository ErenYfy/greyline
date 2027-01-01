--!strict
-- The real client/Wear and client/Nearby: soldiers wear pictures up close and
-- plain colours far away.
local fs = require("@lune/fs")
local harness = require("./harness")
local instances = require("./instances")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local Fit = harness.shared("Wear/Fit")
local Speed = harness.shared("Speed")
local CFrame, Vector3 = harness.CFrame, harness.Vector3

local WORN = { "uniform_field_wood", "armor_beat2", "helmet_anvil" }

local waiting: { any }? = nil -- what comes later, when a test wants to see the time before
local lightly = false -- whether this copy has the light models

local function piece(name: string, size: any): any
	local mesh = instances.new("MeshPart", name)
	mesh.Size, mesh.CFrame, mesh.TextureID = size, CFrame.new(), ""
	mesh.Transparency, mesh.LocalTransparencyModifier, mesh.CastShadow = 0, 0, true
	mesh.ApplyMesh = function()
		error("the whole game stands still for this one")
	end
	mesh.ClearAllChildren = function(me)
		for _, thing in me:GetChildren() do
			thing:Destroy()
		end
	end
	local look = instances.new("SurfaceAppearance", "Look", mesh)
	look.Clone = function()
		return instances.new("SurfaceAppearance", "Look")
	end
	mesh.Clone = function()
		return piece(name, size)
	end
	return mesh
end

local found: { string } = {} -- the models that were looked for
local came = instances.signal() -- a lamp that is there only now
local players: { any } = {}
local pulled: { any } = {} -- what was seen to go, and where to

local function screen(soldiers: { any }, lamp: any?, wall: any?): (any, (seconds: number) -> (), any)
	local frame, clock = instances.signal(), 1000
	local function shared(path: string): any
		return setmetatable({ path = path }, {
			__index = function(_, name)
				return shared(if path == "" then name else `{path}/{name}`)
			end,
		})
	end
	local camera = { CFrame = CFrame.new(), FieldOfView = 70 }
	local services: { [string]: any } = {
		ReplicatedStorage = { Shared = shared("") },
		RunService = {
			Heartbeat = frame,
			IsStudio = function()
				return false
			end,
		},
		Players = {
			LocalPlayer = { UserId = 1 },
			GetPlayers = function()
				return players
			end,
		},
		ContentProvider = { PreloadAsync = function() end },
		TweenService = {
			Create = function(_, weld, _, goals)
				return {
					Play = function()
						if goals.Size then
							weld.Size = goals.Size
							return
						end
						table.insert(pulled, { mesh = weld.Part1, to = goals.C0 })
					end,
				}
			end,
		},
		CollectionService = {
			GetInstanceAddedSignal = function(_, tag)
				return if tag == "MapLamp" then came else instances.signal()
			end,
			GetInstanceRemovedSignal = instances.signal,
			GetTagged = function(_, tag)
				return if tag == "Soldier" then soldiers elseif tag == "MapLamp" and lamp then { lamp } else {}
			end,
		},
	}
	local fakes: { [string]: any } = {
		["./Speed"] = {
			now = function()
				return Speed.LEVELS[3]
			end,
		},
		["./Own"] = { ray = function() end },
		["./Models"] = {
			with = function(_, act)
				if lightly then
					act()
				end
			end,
			here = function()
				return true
			end,
			missing = function(name)
				return name == "Wear/head_nobody" or not lightly and string.find(name, "WearLite/") ~= nil
			end,
			find = function(_, id)
				table.insert(found, id)
				local model = instances.new("Model", id)
				for _, placed in Fit.solve({ id }, { nightVisionDown = false, visorDown = false }) do
					piece(placed.name, placed.size).Parent = model
				end
				return model
			end,
		},
	}
	local function load(name: string): any
		local environment = setmetatable({
			CFrame = CFrame,
			Vector3 = Vector3,
			Color3 = roblox.Color3,
			Enum = roblox.Enum,
			TweenInfo = {
				new = function(time)
					return { Time = time }
				end,
			},
			Instance = { new = instances.new },
			os = {
				clock = function()
					return clock
				end,
			},
			task = {
				defer = function(act)
					act()
				end,
				delay = function(_, act, ...)
					if waiting then
						table.insert(waiting, table.pack(act, ...))
					else
						act(...)
					end
				end,
				spawn = function() end, -- new gear is there after the longest wait, see delay
			},
			workspace = {
				CurrentCamera = camera,
				GetAttribute = function() end,
				Raycast = function()
					return wall
				end,
			},
			game = {
				GetService = function(_, service)
					return services[service]
				end,
			},
			require = function(what: any)
				local path = if type(what) == "string" then what else what.path
				return fakes[path] or harness.shared(path)
			end,
		}, { __index = getfenv() })
		local source = fs.readFile(`src/client/{name}.luau`)
		return luau.load(source, { debugName = `client/{name}`, environment = environment :: any })()
	end
	fakes["./Wear"] = load("Wear")
	-- In this order, as in src/raid/client.
	local nearby = load("Nearby")
	nearby.start()
	fakes["./Wear"].start()
	return camera,
		function(seconds)
			for _ = 1, math.ceil(seconds / 0.35) do
				clock += 0.35
				frame.fire(0.35)
			end
		end,
		nearby
end

local function soldier(away: number): any
	local body = instances.character(nil, Vector3.new(0, 3, -away))
	body.Parent = instances.new("Folder", "World")
	body.ChildAdded = instances.signal()
	body.GetPivot = function(me)
		return me:FindFirstChild("HumanoidRootPart").CFrame
	end
	body:SetAttribute("Worn", table.concat(WORN, ","))
	return body
end

-- How many pieces have their pictures, and how many there are.
local function pictures(body: any): (number, number)
	local with, all = 0, 0
	for _, mesh in body:FindFirstChild("Gear"):GetChildren() do
		all += 1
		if mesh:FindFirstChildOfClass("SurfaceAppearance") then
			with += 1
		else
			assert(mesh.Color and mesh.Material == roblox.Enum.Material.Fabric, `{mesh.Name} has no colour`)
		end
	end
	return with, all
end

return {
	["whoever gets the light models, or the full ones again, is dressed all the while"] = function()
		lightly = true
		local body = soldier(300)
		local camera, pass = screen({ body })
		waiting = {}
		local function later()
			local now = waiting :: { any }
			waiting = {}
			for _, one in now do
				one[1](table.unpack(one, 2, one.n))
			end
		end
		local gear = body:FindFirstChild("Gear")
		local full = {}
		for _, mesh in gear:GetChildren() do
			full[mesh] = true
		end
		-- By name, how many full and light ones are seen.
		local function seen(): { [string]: { full: number, light: number } }
			local all = {}
			for _, mesh in gear:GetChildren() do
				all[mesh.Name] = all[mesh.Name] or { full = 0, light = 0 }
				local kind = if full[mesh] then "full" else "light"
				all[mesh.Name][kind] += if mesh.Transparency == 0 then 1 else 0
			end
			return all
		end
		local function check(light: boolean)
			for name, one in seen() do
				assert(one.full + one.light > 0, `{name} is gone for a moment`)
			end
			later()
			local some = 0
			for name, one in seen() do
				assert(one.full + one.light == 1, `{name} is there {one.full + one.light} times`)
				some += one.light
			end
			assert((some > 0) == light, `{some} are light`)
		end
		pass(3)
		check(true)
		local count = #gear:GetChildren()
		camera.CFrame = CFrame.new(0, 3, -295)
		pass(3)
		check(false)
		camera.CFrame = CFrame.new()
		pass(30)
		check(true)
		assert(#gear:GetChildren() == count, "new ones each time")
		-- What comes off takes its light one along.
		body:SetAttribute("Worn", table.concat({ WORN[1], WORN[2] }, ","))
		later()
		assert(body:FindFirstChild("Gear") == gear and #gear:GetChildren() < count)
		check(true)
		local fulls = {}
		for _, mesh in gear:GetChildren() do
			fulls[mesh.Name] = fulls[mesh.Name] or full[mesh] or false
		end
		for name, there in fulls do
			assert(there, `the light {name} was left behind`)
		end
		lightly, waiting = false, nil
	end,
	["a burning lamp close by lights the own gun, one far off or behind a wall doesn't"] = function()
		local function glow(away: number, wall: any?): number
			local lamp = instances.new("Part", "Lamp")
			lamp.Position = Vector3.new(0, 10, -away)
			local light = instances.new("PointLight", "Light", lamp)
			light.Brightness, light.Range, light.Color = 2, 60, roblox.Color3.new(1, 0.8, 0.5)
			local _, pass, nearby = screen({}, lamp, wall)
			pass(1)
			return (nearby.glow())
		end
		local near, far = glow(12), glow(40)
		assert(near > 0.9 and far > 0 and far < near / 2 and glow(70) == 0)
		assert(glow(12, { Position = Vector3.new(0, 3, -4) }) == 0)
	end,
	-- The map comes with all of its lamps burning. Lost once when work was joined.
	["a lamp far away goes off, also one that comes later or burns only at night"] = function()
		local function make(away: number, night: boolean?): (any, any)
			local lamp = instances.new("Part", "Lamp")
			lamp.Position = Vector3.new(0, 10, -away)
			lamp:SetAttribute("Night", night)
			local light = instances.new("PointLight", "Light", lamp)
			light.Brightness, light.Range, light.Color = 2, 60, roblox.Color3.new(1, 0.8, 0.5)
			light.Enabled = true
			return lamp, light
		end
		for _, case in { { 20, nil, true }, { 900, nil, false }, { 20, true, false } } :: { any } do
			local lamp, light = make(case[1], case[2])
			local _, pass = screen({}, lamp)
			pass(1)
			assert(light.Enabled == case[3], `{case[1]} studs away, night {case[2]}`)
		end
		local _, pass = screen({})
		pass(1)
		local lamp, light = make(900)
		came.fire(lamp)
		pass(1)
		assert(not light.Enabled, "one that came later burns on")
	end,
	["gear keeps its pictures close by and has none far away"] = function()
		local near, far = soldier(30), soldier(500)
		local camera, pass = screen({ near, far })
		local with, all = pictures(near)
		assert(all > 10 and with == all, "plain up close")
		assert(pictures(far) == 0, "pictures from the start")
		pass(2)
		assert(pictures(near) == all and pictures(far) == 0)

		-- Through a scope everything is there, and stays a while.
		camera.FieldOfView = 10
		pass(0.4)
		assert(pictures(far) == all, "plain in a scope")
		camera.FieldOfView = 70
		pass(5)
		assert(pictures(far) == all, "gone with every look")
		pass(20)
		assert(pictures(far) == 0, "never let go of")

		-- They come closer, and change clothes far away.
		far:PivotTo(CFrame.new(0, 3, -100))
		pass(0.4)
		assert(pictures(far) == all)
		far:PivotTo(CFrame.new(0, 3, -600))
		pass(25)
		far:SetAttribute("Worn", WORN[1])
		local still, left = pictures(far)
		assert(still == 0 and left < all, "new clothes come with pictures")
		far:PivotTo(CFrame.new(0, 3, -50))
		pass(0.4)
		assert(pictures(far) == left)
	end,
	["what is taken off a body goes at once towards the hands, and the rest closes up"] = function()
		for _, dead in { true, false } do
			local body = soldier(30)
			body:FindFirstChildOfClass("Humanoid").Health = if dead then 0 else 100
			body:SetAttribute("Worn", table.concat(WORN, ",") .. ",rig_split6,pack_assault")
			local hands = soldier(27)
			table.clear(pulled)
			table.clear(players)
			table.insert(players, { Character = hands })
			local _, pass = screen({ body })
			pass(1)
			local gear = body:FindFirstChild("Gear")
			local function off(what: string, left: { string })
				local before = #pulled
				local last = body:GetAttribute("Worn")
				body:SetAttribute("Worn", table.concat(left, ","))
				assert(body:FindFirstChild("Gear") == gear, `{what}: dressed anew`)
				local shown: { [string]: any } = {}
				for _, mesh in gear:GetChildren() do
					shown[mesh.Name] = mesh
				end
				local want = 1 -- the head
				for _, piece in Fit.solve(left) do
					want += 1
					local mesh = shown[piece.name]
					assert(
						mesh and (mesh.Size - piece.size).Magnitude < 1e-3,
						`{what}: {piece.name} doesn't fit`
					)
				end
				assert(#gear:GetChildren() == want, `{what}: {#gear:GetChildren()} pieces, not {want}`)
				assert((#pulled > before) == dead, `{what}: {#pulled - before} pulled off, from {last}`)
			end
			if dead then
				local function thick(): number
					local all = 0
					for _, mesh in gear:GetChildren() do
						all += mesh.Size.Z
					end
					return all
				end
				local before = thick()
				body:SetAttribute("PackEmptied", 2)
				assert(thick() < before - 0.4, `still {thick()} thick`)
				body:SetAttribute("PackEmptied", nil)
				assert(math.abs(thick() - before) < 1e-3)
				table.clear(pulled)
			end
			off("armor", { WORN[1], WORN[3], "rig_split6" })
			off("helmet", { WORN[1], "rig_split6" })
			off("rig", { WORN[1] })
			-- Looks let go of far away must not come back to what is gone.
			body:PivotTo(CFrame.new(0, 3, -900))
			pass(25)
			body:PivotTo(CFrame.new(0, 3, -30))
			pass(1)
			assert(pictures(body) == select(2, pictures(body)))
			body:SetAttribute("Worn", table.concat(WORN, ","))
			assert(body:FindFirstChild("Gear") ~= gear, "nothing put on")
		end
		-- Hair comes out from under a helmet: that is put on, the helmet doesn't wait for it.
		local body = soldier(30)
		body:FindFirstChildOfClass("Humanoid").Health = 0
		body:SetAttribute("Soldier", "old,2,crew,1,none")
		screen({ body })
		table.clear(pulled)
		table.clear(found)
		body:SetAttribute("Worn", `{WORN[1]},{WORN[2]}`)
		assert(#pulled > 0, "the helmet was just gone")
		for _, one in pulled do
			assert(one.mesh.Name ~= "Head_Under", `{one.mesh.Name} went along`)
		end
		assert(body:FindFirstChild("Gear"):FindFirstChild("Head_Hair"), "bald")
		table.clear(players)
	end,
	["everybody has a face, and nobody loses their head far away"] = function()
		local near, far = soldier(30), soldier(900)
		for _, body in { near, far } do
			instances.new("Decal", "face", body:FindFirstChild("Head"))
		end
		local _, pass = screen({ near, far })
		pass(2)
		for _, body in { near, far } do
			local plain = body:FindFirstChild("Head")
			assert(
				plain.Transparency == 1 and plain:FindFirstChild("face").Transparency == 1,
				"the smile shows"
			)
			local face = body:FindFirstChild("Gear"):FindFirstChild("Head_Face")
			assert(face and face.Transparency == 0 and face.LocalTransparencyModifier == 0, "no head")
		end
	end,
	["an enemy wears the head picked for it, a player the one they made"] = function()
		for _, case in
			{
				{ head = "head_miner_2", want = "head_miner_2" },
				{ head = "head_nobody", want = "head_soldier" }, -- not in the game yet
				{ look = "old,2,none,1,none", want = "head_old" },
			}
		do
			local body = soldier(30)
			body:SetAttribute("Head", case.head)
			body:SetAttribute("Soldier", case.look)
			table.clear(found)
			screen({ body })
			for _, id in found do
				assert(string.sub(id, 1, 5) ~= "head_" or id == case.want, `{id} instead of {case.want}`)
			end
			assert(table.find(found, case.want), `no {case.want}`)
			local face = body:FindFirstChild("Gear"):FindFirstChild("Head_Face")
			-- A made head is tinted; the others have their skin in the picture.
			assert(case.look == nil or face.Color, `{case.want} has the wrong skin`)
		end
	end,
}
