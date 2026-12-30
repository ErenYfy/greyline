--!strict
-- A pretend player in the lobby: every real page of the client, talking to the
-- real lobby server (server.luau). Only what stands in the world behind the
-- pages is missing. Clicks go where a mouse would, on what is really drawn.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")

local harness = require("./harness")
local instances = require("./instances")
local signal = instances.signal

local Enum, Vector2, UDim2 = roblox.Enum :: any, roblox.Vector2, roblox.UDim2
local HERE = Vector2.new(0, 0)

local Player = {}

-- The client files in the order the lobby starts them, without the 3D ones.
local STARTS = {
	"Input",
	"Pointer",
	"Settings",
	"InventoryClient",
	"Habits",
	"InventoryScreen",
	"QuestScreen",
	"TraderScreen",
	"ProgressClient",
	"UniformScreen",
	"HideoutScreen",
	"InsuranceScreen",
	"GunsmithScreen",
	"MarketScreen",
	"PlayerScreen",
	"LobbyScreen",
	"SettingsScreen",
}

-- What stands in the world. It comes with the models, and there are none here.
local STAGE = { "/Shared/Map/Builder", "/Shared/Models", "/Shared/GunModel" }

local function copy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local new = {}
	for key, inner in value do
		new[key] = copy(inner)
	end
	return new
end

-- An instance on the screen: its parent, and whatever is set on it.
local function thing(class: string, size: any): any
	local self: any = {
		ClassName = class,
		Name = class,
		Visible = true,
		Text = "",
		CameraType = "Custom",
		FieldOfView = 70,
	}
	local kids: { any } = {}
	local signals: { [string]: any } = {}
	local methods: any = {
		GetPropertyChangedSignal = function(_, name)
			signals[name] = signals[name] or signal()
			return signals[name]
		end,
		GetChildren = function()
			return table.clone(kids)
		end,
		GetDescendants = function()
			return {}
		end,
		ClearAllChildren = function()
			table.clear(kids)
		end,
		Destroy = function() end,
		IsA = function(_, other)
			return other == class
		end,
		FindFirstChild = function() end,
		FindFirstAncestorOfClass = function() end,
		CaptureFocus = function() end,
		ReleaseFocus = function() end,
	}
	return setmetatable(self, {
		__index = function(_, name)
			if methods[name] then
				return methods[name]
			elseif name == "AbsoluteSize" or name == "ViewportSize" then
				local own = rawget(self, "Size")
				return if own and own.X.Scale == 0 then Vector2.new(own.X.Offset, own.Y.Offset) else size
			elseif name == "FocusLost" or name == "Activated" then
				signals[name] = signals[name] or signal()
				return signals[name]
			end
			return nil
		end,
	})
end

-- `world` has booted as the lobby; `player` has joined it.
function Player.new(world: any, player: any, width: number, height: number): any
	local me: any = { width = width, height = height, sheets = {}, asked = {}, said = {} }
	local full = Vector2.new(width, height)
	local input: any = { mouse = Vector2.new(-1, -1), down = {}, MouseIconEnabled = true }
	for _, name in
		{ "InputBegan", "InputChanged", "InputEnded", "LastInputTypeChanged", "WindowFocusReleased" }
	do
		input[name] = signal()
	end
	input.GetLastInputType = function()
		return Enum.UserInputType.MouseMovement
	end
	input.GetMouseLocation = function()
		return input.mouse
	end
	input.GetFocusedTextBox = function() end
	input.IsKeyDown = function(_, key)
		return input.down[key.Name] == true
	end
	input.IsGamepadButtonDown = function()
		return false
	end
	me.input = input

	local frame = signal()
	local waiting: { { at: number, thread: thread } } = {}
	local function resume(made: thread, ...: any)
		local ok, problem = coroutine.resume(made, ...)
		if not ok then
			error(`{problem}\n{debug.traceback(made)}`, 0)
		end
	end
	local fakeTask = {
		spawn = function(f: any, ...: any)
			local made = coroutine.create(f)
			resume(made, ...)
			return made
		end,
		defer = function(f: () -> ())
			table.insert(waiting, { at = world.now, thread = coroutine.create(f) })
		end,
		delay = function(seconds: number, f: () -> ())
			local made = coroutine.create(f)
			table.insert(waiting, { at = world.now + seconds, thread = made })
			return made
		end,
		wait = function(seconds: number?)
			table.insert(waiting, { at = world.now + (seconds or 0), thread = coroutine.running() })
			return coroutine.yield()
		end,
		cancel = function(made: thread)
			for i = #waiting, 1, -1 do
				if waiting[i].thread == made then
					table.remove(waiting, i)
				end
			end
		end,
	}

	-- What the server sends arrives a frame later, as a copy.
	local events: { [string]: any } = {}
	local net: any = {
		event = function(name: string)
			assert(table.find(world.net.names, name), `there is no message {name}`)
			events[name] = events[name]
				or {
					OnClientEvent = signal(),
					FireServer = function(_, ...)
						table.insert(me.asked, name)
						local sent = copy({ n = select("#", ...), ... })
						world.ask(player, name, table.unpack(sent, 1, sent.n))
					end,
				}
			return events[name]
		end,
	}
	local heard = 0
	local function deliver()
		while heard < #world.sent do
			heard += 1
			local message = world.sent[heard]
			if message.to == player and events[message.name] then
				if string.match(message.name, "No$") then
					table.insert(me.said, message.args[#message.args])
				end
				events[message.name].OnClientEvent.fire(table.unpack(copy(message.args)))
			end
		end
	end

	local gui = thing("PlayerGui", full)
	local camera = thing("Camera", full)
	local services: any = {
		UserInputService = input,
		RunService = { RenderStepped = frame, BindToRenderStep = function() end },
		ContextActionService = { BindActionAtPriority = function() end, UnbindAction = function() end },
		Lighting = thing("Lighting", full),
		StarterGui = { SetCoreGuiEnabled = function() end },
		CollectionService = {
			GetTagged = function()
				return {}
			end,
		},
		ContentProvider = { PreloadAsync = function() end },
		Debris = { AddItem = function() end },
		HttpService = {
			GenerateGUID = function()
				return "guid"
			end,
		},
		SocialService = {
			CanSendGameInviteAsync = function()
				return true
			end,
			PromptGameInvite = function()
				me.friends = true
			end,
		},
		Players = {
			LocalPlayer = {
				UserId = player.UserId,
				Name = player.Name,
				DisplayName = player.DisplayName,
				GetAttribute = function(_, name)
					return player:GetAttribute(name)
				end,
				GetAttributeChangedSignal = function(_, name)
					return player:GetAttributeChangedSignal(name)
				end,
				WaitForChild = function()
					return gui
				end,
			},
			GetPlayers = function()
				return world.players
			end,
		},
	}
	local function path(at: string): any
		return setmetatable({ path = at }, {
			__index = function(_, name)
				return path(`{at}/{name}`)
			end,
		})
	end
	services.ReplicatedStorage = path("")

	local nothing = function() end
	local no = function()
		return false
	end
	local empty = function()
		return {}
	end
	local stubs: { [string]: any } = {
		Models = {
			here = no,
			missing = no,
			with = nothing,
			light = nothing,
			find = nothing,
			shelf = function()
				return "Items"
			end,
			tally = function()
				return 0, 0
			end,
		},
		MenuPlace = { frame = nothing, hide = nothing, cut = nothing, stall = nothing, ready = no },
		HideoutPlace = {
			frame = nothing,
			hide = nothing,
			near = nothing,
			spots = empty,
			pointed = nothing,
		},
		Health = {
			body = nothing,
			onChange = nothing,
			use = nothing,
			using = nothing,
		},
		Mirror = {
			new = function()
				return { frame = thing("ViewportFrame", full), refresh = nothing }
			end,
		},
		MenuSounds = { play = nothing, setVolume = nothing },
		Ears = { setVolume = nothing },
		Speed = {
			now = function()
				return { pictures = 3 }
			end,
		},
		Interact = {
			nearby = empty,
			onSearch = nothing,
			onOffer = nothing,
			onFirst = nothing,
			busy = no,
			stop = nothing,
			rummage = nothing,
		},
		Tripwires = { set = nothing },
		Effects = { barrel = nothing, start = nothing },
		GunController = { keys = nothing, step = nothing, practise = nothing, current = nothing },
	}

	local loaded: { [string]: any } = {}
	local load: (string) -> any
	local environment: any = {
		game = {
			GetService = function(_, name)
				return assert(services[name], `no fake {name}`)
			end,
		},
		workspace = {
			CurrentCamera = camera,
			GetServerTimeNow = function()
				return world.workspace:GetServerTimeNow()
			end,
			GetAttribute = nothing,
		},
		Instance = {
			new = function(class: string)
				return thing(class, full)
			end,
		},
		task = fakeTask,
		Random = {
			new = function()
				return {
					NextInteger = function(_, from, to)
						return math.random(from, to)
					end,
					NextNumber = function(_, from, to)
						return (from or 0) + math.random() * ((to or 1) - (from or 0))
					end,
				}
			end,
		},
		Enum = Enum,
		UDim = roblox.UDim,
		UDim2 = UDim2,
		Color3 = roblox.Color3,
		Vector2 = Vector2,
		Vector3 = roblox.Vector3,
		CFrame = roblox.CFrame,
		Rect = roblox.Rect,
		Font = roblox.Font,
		ColorSequence = roblox.ColorSequence,
		NumberSequence = roblox.NumberSequence,
		os = setmetatable({
			clock = function()
				return world.now
			end,
			time = function()
				return math.floor(world.workspace:GetServerTimeNow())
			end,
		}, { __index = os }),
		require = function(what: any)
			if type(what) == "string" then
				return load(string.sub(what, 3))
			elseif what.path == "/Shared/Net" then
				return net
			elseif table.find(STAGE, what.path) then
				return { needs = empty }
			end
			return harness.shared(string.match(what.path, "^/Shared/(.+)$") :: string)
		end,
	}
	function load(name: string): any
		if stubs[name] then
			return stubs[name]
		elseif loaded[name] == nil then
			local file = `src/client/{name}.luau`
			loaded[name] = luau.load(fs.readFile(file), {
				debugName = file,
				environment = setmetatable(table.clone(environment), { __index = getfenv() }) :: any,
			})()
		end
		return loaded[name]
	end
	me.load = load

	-- What is drawn, and in what.
	local SheetView = load("SheetView")
	local new, draw = SheetView.new, SheetView.draw
	function SheetView.new(parent: any)
		local view = new(parent)
		view.parent = parent
		table.insert(me.sheets, view)
		return view
	end
	function SheetView.draw(self: any, sheet: any, hover: any)
		self.sheet = sheet
		return draw(self, sheet, hover)
	end

	for _, name in STARTS do
		load(name).start()
	end

	function me.pass(seconds: number)
		local stop = world.now + seconds
		while world.now < stop - 1e-9 do
			world.pass(1 / 60)
			deliver()
			for i = #waiting, 1, -1 do
				if waiting[i].at <= world.now then
					resume(table.remove(waiting, i).thread)
				end
			end
			frame.fire(1 / 60)
		end
	end

	-- Everything with something behind it that can be seen now, with the middle
	-- of it on the screen. What moves with a page is found where the page is.
	function me.buttons(): { any }
		local found = {}
		for _, view in me.sheets do
			local at, on, seen = HERE, view.parent, true
			while on do
				local position = rawget(on, "Position")
				if position then
					at += Vector2.new(position.X.Offset, position.Y.Offset)
				end
				seen = seen and rawget(on, "Visible") ~= false and rawget(on, "Enabled") ~= false
				on = rawget(on, "Parent")
			end
			for _, element in if seen then view.sheet or {} else {} do
				local middle = at + Vector2.new(element.x + element.w / 2, element.y + element.h / 2)
				local there = middle.X >= 0 and middle.Y >= 0 and middle.X < width and middle.Y < height
				if element.action and there then
					table.insert(found, { action = element.action, at = middle, text = element.text })
				end
			end
		end
		return found
	end

	function me.click(at: any, right: boolean?)
		local button = {
			UserInputType = if right
				then Enum.UserInputType.MouseButton2
				else Enum.UserInputType.MouseButton1,
			KeyCode = "Unknown",
		}
		input.mouse = at
		me.pass(1 / 60)
		input.InputBegan.fire(button, false)
		me.pass(1 / 30)
		input.InputEnded.fire(button)
		me.pass(1 / 30)
	end

	-- Presses here, takes it there and lets go.
	function me.drag(from: any, to: any, key: string?)
		local button = { UserInputType = Enum.UserInputType.MouseButton1, KeyCode = "Unknown" }
		input.mouse = from
		me.pass(1 / 60)
		input.InputBegan.fire(button, false)
		for i = 1, 4 do
			input.mouse = from:Lerp(to, i / 4)
			me.pass(1 / 60)
		end
		if key then
			me.key(key)
		end
		input.InputEnded.fire(button)
		me.pass(1 / 60)
	end

	function me.wheel(at: any, steps: number)
		input.mouse = at
		me.pass(1 / 60)
		input.InputChanged.fire({
			UserInputType = Enum.UserInputType.MouseWheel,
			KeyCode = "Unknown",
			Position = roblox.Vector3.new(at.X, at.Y, steps),
		}, false)
		me.pass(1 / 60)
	end

	-- The first one with this action, and with this argument when one is given.
	function me.press(name: string, arg: any?): boolean
		for _, button in me.buttons() do
			if button.action.name == name and (arg == nil or button.action.arg == arg) then
				me.click(button.at)
				return true
			end
		end
		return false
	end

	function me.key(name: string)
		local key = { UserInputType = Enum.UserInputType.Keyboard, KeyCode = Enum.KeyCode[name] }
		input.InputBegan.fire(key, false)
		me.pass(1 / 60)
		input.InputEnded.fire(key)
		me.pass(1 / 60)
	end
	return me
end

return Player
