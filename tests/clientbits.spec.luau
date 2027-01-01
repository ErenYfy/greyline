--!strict
-- Small things on a player's own screen that only go wrong in the real game:
-- models that come late, and things that come back after being far away.
local fs = require("@lune/fs")
local harness = require("./harness")
local instances = require("./instances")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local Vector3, CFrame = harness.Vector3, roblox.CFrame

-- Runs one file of src/client with these services and other client files.
local function load(
	name: string,
	services: { [string]: any },
	fakes: { [string]: any },
	more: { [string]: any }?
): (any, (number) -> ())
	local clock = 100
	local function shared(path: string): any
		return setmetatable({ path = path }, {
			__index = function(_, inner)
				return shared(if path == "" then inner else `{path}/{inner}`)
			end,
		})
	end
	services.ReplicatedStorage = { Shared = shared("") }
	local environment = setmetatable({
		CFrame = CFrame,
		Vector3 = Vector3,
		Enum = roblox.Enum,
		os = {
			clock = function()
				return clock
			end,
		},
		workspace = { CurrentCamera = { CFrame = CFrame.new() } },
		game = {
			GetService = function(_, service)
				return if service == "ContentProvider"
					then { PreloadAsync = function() end }
					else services[service]
			end,
		},
		require = function(what: any)
			local path = if type(what) == "string" then what else what.path
			return fakes[path] or harness.shared(path)
		end,
	}, { __index = getfenv() })
	for key, value in more or {} do
		environment[key] = value
	end
	local source = fs.readFile(`src/client/{name}.luau`)
	local run = luau.load(luau.compile(source), { debugName = name, environment = environment :: any })
	return run(), function(seconds: number)
		clock += seconds
	end
end

return {
	["what a hand picks up fits into it, also when its model comes late"] = function()
		for size, seen in { [0.4] = true, [2] = false } :: { [number]: boolean } do
			local pieces: { [string]: any } = {}
			local at: any, gone = nil, false
			local item = {
				shape = function()
					return { size = Vector3.one * (if next(pieces) then size else 0.3), pieces = pieces }
				end,
				place = function(_, new)
					at = new
				end,
				destroy = function()
					gone = true
				end,
			}
			local FreeHand, wait = load("FreeHand", {}, {
				["./ItemView"] = {
					world = function()
						return item
					end,
				},
				["./Sleeves"] = {},
			})
			FreeHand.reach("take", Vector3.new(0, -2, -3), "bandage")
			wait(0.3)
			local hand = FreeHand.step(CFrame.new(), Vector3.new(0, -1, -1), false, 1 / 60)
			assert(at.Position.Y < -1000, "nobody knows yet how to hold it")
			pieces.a = {}
			wait(0.05)
			hand = FreeHand.step(CFrame.new(), Vector3.new(0, -1, -1), false, 1 / 60)
			assert(gone ~= seen, `size {size}`)
			if seen then
				-- Its middle is in the hand: models stand on their lowest point.
				local middle = at.Position + Vector3.new(0, size / 2, 0)
				assert((middle - hand).Magnitude < 0.2, tostring(middle - hand))
			end
		end
	end,
	["a door that comes back stands as it does on the server"] = function()
		local frame, came, left = instances.signal(), instances.signal(), instances.signal()
		local attributes: { [string]: any } = { Turn = 90, Hinge = CFrame.new(5, 0, 0) }
		local stands: any = nil
		local axis = CFrame.new(4, 3.5, 0.1)
		local handle: any = { at = attributes.Hinge * axis, Name = "Handle_a" }
		function handle.IsA()
			return true
		end
		function handle.GetPivot()
			return handle.at
		end
		function handle.PivotTo(_, at)
			handle.at = at
		end
		local look = {
			GetPivot = function()
				return stands or attributes.Hinge
			end,
			GetDescendants = function()
				return { handle }
			end,
			PivotTo = function(_, at)
				handle.at = at * (stands or attributes.Hinge):Inverse() * handle.at -- it goes along
				stands = at
			end,
		}
		local door = {
			IsA = function()
				return true
			end,
			GetAttribute = function(_, name)
				return attributes[name]
			end,
			FindFirstChild = function()
				return look
			end,
		}
		local Doors, wait = load("Doors", {
			Players = {},
			RunService = { RenderStepped = frame, BindToRenderStep = function() end },
			CollectionService = {
				GetTagged = function()
					return {}
				end,
				GetInstanceAddedSignal = function()
					return came
				end,
				GetInstanceRemovedSignal = function()
					return left
				end,
			},
		}, {
			["./FreeHand"] = {},
			["./DoorSounds"] = {},
			["./GunController"] = {},
			["./Mover"] = {},
			["./Effects/Pool"] = {},
			["./Sleeves"] = {},
			["./Input"] = {},
			["./Interact"] = { onOffer = function() end },
			["./InventoryClient"] = {},
			Net = {},
		})
		local Layout = harness.shared("Map/Doors")
		local function at(turn: number): boolean
			return stands ~= nil and stands:FuzzyEq(Layout.at(attributes.Hinge, turn), 1e-3)
		end
		Doors.start()
		came.fire(door)
		frame.fire(1 / 60)
		assert(at(90), "an open one is open at once")
		left.fire(door)
		attributes.Turn = 0 -- somebody shut it meanwhile
		came.fire(door)
		frame.fire(1 / 60)
		assert(at(0), "it still looks open")
		attributes.Turn = 90
		frame.fire(1 / 60)
		assert(not at(90) and not at(0), "it swings from now on")
		wait(0.15)
		frame.fire(1 / 60)
		local down = (stands * axis):Inverse() * handle.at
		assert(math.abs(select(3, down:ToOrientation()) - math.rad(Layout.PRESSED)) < 0.01, "handle not down")
		assert(down.Position.Magnitude < 1e-3, "the handle left its axis")
		wait(1)
		frame.fire(1 / 60)
		assert(at(90) and handle.at:FuzzyEq(stands * axis, 1e-3), "it doesn't come to rest")
		-- Eased, it goes no faster than the hand.
		attributes.Turn, attributes.Slow = 86, true
		frame.fire(1 / 60)
		assert(not at(86) and not at(90))
	end,
	["a burning lamp on the switch board glows instead of showing its painted glass"] = function()
		local none = instances.signal()
		local board, switch = instances.new("Model", "MainsBoard"), instances.new("Part", "MainsSwitch")
		local lamps: { [string]: any } = {}
		for _, name in { "LampRed", "LampGreen" } do
			local lamp = instances.new("MeshPart", name, board)
			lamp.TextureID, lamp.Color = "painted", "white"
			instances.new("SurfaceAppearance", "Paint", lamp)
			lamps[name] = lamp
		end
		local tagged: { [string]: { any } } = { MainsSwitch = { switch }, MainsBoard = { board } }
		local Mains = load("Mains", {
			Players = {},
			RunService = { RenderStepped = none },
			CollectionService = {
				GetTagged = function(_, tag)
					return tagged[tag] or {}
				end,
				GetInstanceAddedSignal = function()
					return none
				end,
			},
		}, {
			["./FreeHand"] = {},
			["./Interact"] = { onOffer = function() end },
			["./Sfx"] = { ready = function() end },
			Net = {},
		}, {
			Color3 = roblox.Color3,
			Enum = roblox.Enum,
			Instance = { new = instances.new },
			workspace = {
				GetServerTimeNow = function()
					return 1000
				end,
			},
		})
		local function burns(name: string, on: boolean)
			local lamp = lamps[name]
			local light = lamp:FindFirstChildWhichIsA("Light")
			assert((light ~= nil and light.Enabled) == on, name)
			assert((lamp.TextureID == "") == on and (lamp.Color ~= "white") == on, name)
			assert((lamp:FindFirstChildWhichIsA("SurfaceAppearance") == nil) == on, name)
		end
		Mains.start()
		burns("LampRed", true)
		burns("LampGreen", false)
		switch:SetAttribute("On", 900)
		burns("LampRed", false)
		burns("LampGreen", true)
	end,
	["small things that lie about are drawn when they are near, big ones from far"] = function()
		local told, frame = instances.signal(), instances.signal()
		local drawn: { [string]: boolean? } = {}
		local camera = { CFrame = CFrame.new() }
		local LootNear = load("LootNear", { RunService = { Heartbeat = frame } }, {
			["./Containers"] = {},
			["./Lying"] = {
				put = function(_, id, _, laid)
					assert(laid)
					drawn[id] = true
				end,
			},
			Net = {
				event = function()
					return { OnClientEvent = told }
				end,
			},
		}, {
			workspace = { CurrentCamera = camera },
			Instance = {
				new = function()
					local part: any = { SetAttribute = function() end, AddTag = function() end }
					part.Destroy = function()
						drawn[part.Name] = nil
					end
					part.ClearAllChildren = part.Destroy
					return setmetatable({}, {
						__index = function(_, key)
							return if key == "Position" then part.CFrame.Position else part[key]
						end,
						__newindex = part,
					})
				end,
			},
		})
		LootNear.start()
		local at = CFrame.new(60, 0, 0)
		told.fire({
			a = { item = "bandage", at = at, laid = true },
			b = { item = "ar556_sentry", at = at, laid = true },
		}, {})
		assert(drawn.ar556_sentry and not drawn.bandage)
		camera.CFrame = CFrame.new(20, 0, 0)
		frame.fire(1)
		assert(drawn.bandage, "it's near now")
		camera.CFrame = CFrame.new(-10, 0, 0)
		frame.fire(1)
		assert(drawn.ar556_sentry and not drawn.bandage, "too far to see")
		told.fire({}, { "b" })
		frame.fire(1)
		assert(next(drawn) == nil)
	end,
	["an item to turn fits into its window from every side"] = function()
		local given: (() -> ())? = nil
		local source = { ClassName = "Model" }
		local parts = {
			{ CFrame = CFrame.new(4, 1, 2), Size = Vector3.new(6, 1, 0.4) },
			{ CFrame = CFrame.new(3, 0, 2), Size = Vector3.new(0.5, 2, 0.4) },
		} :: { any }
		for _, part in parts do
			part.IsA = function()
				return true
			end
		end
		source.Clone = function()
			return source
		end
		source.GetDescendants = function()
			return parts
		end
		local Turntable = load("Turntable", {}, {
			["./Models"] = {
				shelf = function()
					return "Items"
				end,
				find = function()
					return source
				end,
				with = function(_, back)
					given = back
				end,
			},
			Gunsmith = {
				moddable = function()
					return false
				end,
			},
			["Gunsmith/Pieces"] = {},
		})
		local size = roblox.Vector2.new(480, 220)
		local window: any = nil
		local environment = getfenv(Turntable.new)
		environment.Vector2 = roblox.Vector2
		environment.UDim2 = roblox.UDim2
		environment.Color3 = roblox.Color3
		local now = 100
		environment.os = {
			clock = function()
				return now
			end,
		}
		environment.task = {
			spawn = function(act: () -> ())
				act()
			end,
		}
		environment.Instance = {
			new = function(class: string): any
				local made: any = { AbsoluteSize = size }
				made.Destroy = function() end
				made.GetDescendants = function()
					return parts
				end
				window = if class == "ViewportFrame" then made else window
				return made
			end,
		}
		local shown = Turntable.new({})
		shown:show({ id = "wrench", uid = "w" })
		shown:follow(1 / 60) -- not there yet
		assert(not shown:ready() and window.Visible == false and given)
		given()
		shown:follow(1 / 60)
		assert(
			not shown:ready() and window.Visible and window.ImageTransparency > 0.9,
			"without its surfaces"
		)
		now += 0.5
		shown:follow(1 / 60)
		assert(shown:ready() and window.ImageTransparency == 0)
		for _, by in { { 0, 0 }, { 100, 0 }, { 100, 90 }, { 0, -400 }, { 300, 100 } } do
			shown:turn(roblox.Vector2.new(by[1], by[2]))
			for _ = 1, 120 do
				shown:follow(1 / 60)
			end
			local camera = window.CurrentCamera
			local slope = math.tan(math.rad(camera.FieldOfView / 2))
			for _, part in parts do
				for corner = 0, 7 do
					local at = part.CFrame
						* Vector3.new(
							(corner % 2 - 0.5) * part.Size.X,
							(corner // 2 % 2 - 0.5) * part.Size.Y,
							(corner // 4 - 0.5) * part.Size.Z
						)
					local seen = camera.CFrame:PointToObjectSpace(at)
					assert(seen.Z < 0, "it stands behind you")
					local high, wide = seen.Y / -seen.Z / slope, seen.X / -seen.Z / slope
					assert(
						math.abs(high) <= 1 and math.abs(wide) <= size.X / size.Y,
						`{by[1]} {by[2]}: cut off`
					)
				end
			end
		end
	end,

	["a raid stays black until what is near is here, but not for ever"] = function()
		local Curtain = load("Curtain", {
			ContentProvider = {},
			Players = { LocalPlayer = {} },
			RunService = {},
		}, { ["./Own"] = {}, ["./Input"] = {}, Net = {} })
		assert(Curtain.share(5, nil, 10) == 1, "it opened before anything was here")
		assert(Curtain.share(0.5, 0, 10) == 1, "it opened before the eyes stood right")
		assert(Curtain.share(1, 0.5, 10, true) < 1, "all was here, and it stays black")
		assert(Curtain.share(5.5, 5, 10) == 1, "it opened before it was drawn")
		assert(Curtain.share(8, 5, 10) == 0, "it stayed shut")
		assert(Curtain.share(12, nil, 10) == 0, "it waits for ever")
	end,

	["a slow street says how much of it is there"] = function()
		local ArriveLayout = harness.shared("Raid/ArriveLayout")
		local function says(got: number, all: number): string
			local sheet: any, words = {}, {}
			ArriveLayout.slow(sheet, 80, 1080, 1, got, all)
			for _, e in sheet do
				table.insert(words, e.text or "")
			end
			return table.concat(words, "|")
		end
		assert(string.find(says(140, 190), "140 of 190", 1, true))
		assert(string.find(says(190, 190), "Almost there", 1, true))
		assert(string.find(says(0, 0), "longer than usual", 1, true))
	end,

	["a night that comes as the menu closes isn't put back to day"] = function()
		local light: { [string]: any } = { ClockTime = 14, Brightness = 2, FogEnd = 300 }
		local Air = load("Air", { Lighting = light }, {})
		local air = Air.new({ ClockTime = 9, Brightness = 1 })
		air:put()
		assert(light.ClockTime == 9 and light.Brightness == 1)
		light.Brightness = 3 -- the weather goes on behind the menu
		air:put()
		assert(light.Brightness == 1)
		air.wants.Brightness = 0.5 -- another view of the same place
		air:put()
		assert(light.Brightness == 0.5)
		light.ClockTime = 1 -- night, in the moment the raid starts
		air:away()
		assert(light.ClockTime == 1, "day at one in the night")
		assert(light.Brightness == 3 and light.FogEnd == 300)
	end,

	["the light of one place is never taken for that of the game"] = function()
		local light: { [string]: any } = { ClockTime = 14, Brightness = 2, FogEnd = 300 }
		local Air = load("Air", { Lighting = light }, {})
		local menu, hideout =
			Air.new({ ClockTime = 9, Brightness = 1 }), Air.new({ Brightness = 0.1, FogEnd = 50 })
		menu:put()
		hideout:put()
		assert(light.ClockTime == 14 and light.Brightness == 0.1 and light.FogEnd == 50)
		menu:put() -- the menu is there before the hideout has gone
		hideout:away()
		assert(light.ClockTime == 9 and light.Brightness == 1 and light.FogEnd == 300)
		menu:away()
		assert(light.ClockTime == 14 and light.Brightness == 2, "the hideout's light in the raid")
	end,
	["the old map's canal isn't under the streets of the new town"] = function()
		local Here, Ground = harness.shared("Map/Here"), harness.shared("Map/Ground")
		local wet: any = nil
		for along = -900, 900, 10 do
			for _, at in { Vector3.new(along, Ground.WATER, 0), Vector3.new(0, Ground.WATER, along) } do
				wet = if Ground.height(at.X, at.Z) < Ground.WATER then at else wet
			end
		end
		assert(wet, "no canal at all")
		local water = load("Effects/Water", {}, { ["./Pool"] = {}, ["../Sfx"] = {} })
		assert(water.at(wet))
		Here.set(function(name)
			return if name == "Places" then "station_street" else nil
		end)
		local there = water.at(wet)
		Here.set(function()
			return nil
		end)
		assert(not there, "somebody wades through a street")
	end,
	["nothing of the town goes that anybody would miss, and a suitcase is full the moment it opens"] = function()
		local world, frame = instances.new("Model", "World"), instances.signal()
		local street = instances.new("Model", "Street", world)
		local function piece(name: string, size: any, away: number, parent: any, leaf: string?): any
			local part = instances.new("MeshPart", name)
			part.Size, part.CFrame, part.Position = size, CFrame.new(0, 0, -away), Vector3.new(0, 0, -away)
			part.Transparency, part.CastShadow, part.LocalTransparencyModifier = 0, true, 0
			if leaf then
				part:SetAttribute("Leaf", leaf)
			end
			part.Parent = parent
			return part
		end
		local case = instances.new("Model", "Suitcase", street)
		case:SetAttribute("Kind", "suitcase")
		local folds = piece("TopFolds", Vector3.new(1, 0.1, 0.6), 10, case)
		local lid = piece("Top", Vector3.new(2.2, 0.3, 1.6), 10, case)
		case.GetPivot = function()
			return lid.CFrame
		end
		case.ChildAdded, street.ChildAdded = instances.signal(), instances.signal()
		local lamp = piece("lamp", Vector3.new(0.4, 1, 0.4), 150, street)
		local near = piece("lamp", Vector3.new(0.4, 1, 0.4), 10, street)
		local basket = piece("basket", Vector3.new(2, 1.4, 2), 350, street)
		local bush = piece("bush", Vector3.new(1, 1, 1), 350, street, "fir")
		local level = harness.shared("Speed").LEVELS[1]
		local lighting = { FogEnd = 400 }
		local clutter = load("Clutter", {
			CollectionService = {
				GetTagged = function()
					return { case }
				end,
				GetInstanceAddedSignal = instances.signal,
				GetInstanceRemovedSignal = instances.signal,
			},
			Lighting = lighting,
			RunService = { Heartbeat = frame },
		}, {
			["./Speed"] = {
				now = function()
					return level
				end,
			},
		}, {
			task = {
				spawn = function(act: () -> ())
					act()
				end,
			},
			workspace = setmetatable(
				{ CurrentCamera = { CFrame = CFrame.new(), FieldOfView = 70 } },
				{ __index = world }
			),
		})
		clutter.start()
		frame.fire(1)
		local function hidden(part: any): boolean
			return part.LocalTransparencyModifier == 1
		end
		assert(hidden(folds) and not hidden(lid), "the cloth in a shut suitcase")
		assert(hidden(lamp) and not hidden(near), "only what is a few pixels big")
		assert(not hidden(basket), "a head could be behind it")
		assert(not hidden(bush), "leaves hide people")
		assert(not near.CastShadow and basket.CastShadow, "shadows")
		case:SetAttribute("Top", 5)
		assert(not hidden(folds), "empty for a moment")
		frame.fire(1)
		assert(not hidden(folds), "empty again")
		level = harness.shared("Speed").LEVELS[3]
		frame.fire(1)
		assert(not hidden(lamp) and near.CastShadow, "a better level brings it all back")
		lighting.FogEnd = -60
		frame.fire(1)
		assert(hidden(lid), "behind the mist")
	end,
	["the town is fetched in the hideout, but only once the menu is there and nobody else waits"] = function()
		local folder = instances.new("Folder", "TownFiles")
		local text = instances.new("StringValue", "1", folder)
		text.Value = "m11\np12\nm13"
		local got: { string }, ready, waited = {}, false, 0
		local content = { RequestQueueSize = 30 }
		function content.PreloadAsync(_, lot: { any })
			assert(ready, "before the menu was there")
			assert(content.RequestQueueSize <= 8, "the pages wait for pictures")
			for _, thing in lot do
				table.insert(got, thing.MeshId or thing.Texture)
			end
		end
		local ahead = load("TownAhead", {}, { ["./Own"] = {} }, {
			Instance = { new = instances.new },
			Enum = { MeshType = { FileMesh = 1 } },
			task = {
				spawn = function(act: () -> ())
					act()
				end,
				wait = function()
					waited += 1
					ready = waited > 5
					content.RequestQueueSize = if waited > 12 then 0 else 30
				end,
			},
			game = {
				GetService = function(_, name: string): any
					return ({
						ContentProvider = content,
						ReplicatedFirst = {
							GetAttribute = function()
								return ready
							end,
							SetAttribute = function() end,
						},
						ReplicatedStorage = {
							Shared = { TownFiles = { path = "TownFiles" } },
							FindFirstChild = function()
								return folder
							end,
						},
					} :: any)[name]
				end,
			},
		})
		ahead.start()
		local row = table.concat(got, " ")
		assert(row == "rbxassetid://11 rbxassetid://12 rbxassetid://13", row)
	end,
}
