--!strict
-- A pretend player: every real page of the client, talking to the real server of
-- the lobby or the raid (server.luau). Only what stands in the world is missing,
-- and what the hands hold. Clicks go where a mouse would, on what is really drawn.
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
	"HandbookScreen",
	"MailScreen",
	"HideoutScreen",
	"InsuranceScreen",
	"GunsmithScreen",
	"MarketScreen",
	"PlayerScreen",
	"LobbyScreen",
	"SettingsScreen",
}
local RAID = {
	"Input",
	"Pointer",
	"Settings",
	"SettingsScreen",
	"InventoryClient",
	"LootNear",
	"Interact",
	"Habits",
	"InventoryScreen",
	"Hud",
	"Calls",
	"Health",
	"ProgressClient",
	"Watching",
	"Ending",
	"RaidHud",
	"Outlook",
	"Compass",
	"Callouts",
	"Beside",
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
		children = kids,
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
		SetAttribute = function() end,
		AddTag = function() end,
		GetAttribute = function() end,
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

-- `world` has booted as the lobby, or as the raid; `player` has joined it.
function Player.new(world: any, player: any, width: number, height: number, raid: boolean?): any
	local me: any = { width = width, height = height, sheets = {}, asked = {}, said = {} }
	local full = Vector2.new(width, height)
	local input: any = { mouse = Vector2.new(-1, -1), down = {}, MouseIconEnabled = true }
	for _, name in
		{
			"InputBegan",
			"InputChanged",
			"InputEnded",
			"LastInputTypeChanged",
			"WindowFocused",
			"WindowFocusReleased",
			"TextBoxFocusReleased",
			"GamepadDisconnected",
		}
	do
		input[name] = signal()
	end
	input.GetLastInputType = function()
		return Enum.UserInputType.MouseMovement
	end
	input.GetStringForKeyCode = function()
		return ""
	end
	input.GetMouseLocation = function()
		return input.mouse
	end
	input.GetFocusedTextBox = function() end
	input.IsMouseButtonPressed = function()
		return false
	end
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

	-- What the server sends arrives a frame later, as a copy. With `me.slow` (seconds
	-- one way) it takes that long both ways, now and then longer, always in order.
	local dice = player.UserId * 7919
	local function random(): number
		dice = (dice * 16807 + 11) % 2147483647
		return dice / 2147483647
	end
	local sending: { { at: number, name: string, sent: any } } = {}
	local function takes(): number
		local slow = me.slow or 0
		local more = if random() < 0.05 then 2 else random() * 0.3
		return slow * (1 + more)
	end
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
						if me.slow then
							local before = sending[#sending]
							local at = math.max(world.now + takes(), if before then before.at else 0)
							table.insert(sending, { at = at, name = name, sent = sent })
						else
							world.ask(player, name, table.unpack(sent, 1, sent.n))
						end
					end,
				}
			return events[name]
		end,
	}
	local heard, came = 0, 0 -- up to where the line has brought it
	local arrives: { [number]: number } = {}
	local function deliver()
		while sending[1] and sending[1].at <= world.now do
			local one = table.remove(sending, 1) :: any
			if table.find(world.players, player) then
				world.ask(player, one.name, table.unpack(one.sent, 1, one.sent.n))
			end
		end
		while came < #world.sent do
			came += 1
			arrives[came] = if me.slow then world.now + takes() else 0
		end
		while heard < came and arrives[heard + 1] <= world.now do
			heard += 1
			arrives[heard] = nil
			local message = world.sent[heard]
			if message.to == player and events[message.name] then
				if string.match(message.name, "No$") then
					table.insert(me.said, message.args[#message.args])
				end
				-- With nothing in between, as in "every kind of thing", the rest still arrives.
				local args = copy(message.args)
				events[message.name].OnClientEvent.fire(table.unpack(args, 1, table.maxn(args)))
			end
		end
	end

	-- Parts this client makes for itself, like what lies about: they can be found.
	local tagged: { [any]: { [string]: boolean } } = {}
	local function solid(part: any)
		local attributes: { [string]: any } = {}
		tagged[part] = {}
		function part.AddTag(_, tag: string)
			tagged[part][tag] = true
		end
		function part.HasTag(_, tag: string)
			return tagged[part] ~= nil and tagged[part][tag] == true
		end
		function part.SetAttribute(_, name: string, value: any)
			attributes[name] = value
		end
		function part.GetAttribute(_, name: string)
			return attributes[name]
		end
		function part.Destroy()
			tagged[part] = nil
		end
		function part.IsA(_, class: string)
			return class == "Part" or class == "BasePart" or class == "PVInstance"
		end
		local about = getmetatable(part)
		local index = about.__index
		function about.__index(self: any, name: any)
			if name == "Position" then
				return self.CFrame and self.CFrame.Position
			end
			return index(self, name)
		end
	end

	local gui = thing("PlayerGui", full)
	local camera = thing("Camera", full)
	camera.CFrame = roblox.CFrame.new(0, 5, 0)
	-- Good enough: straight ahead is the middle.
	camera.WorldToViewportPoint = function(_, at: any)
		local seen = camera.CFrame:PointToObjectSpace(at)
		return roblox.Vector3.new(width / 2 + seen.X, height / 2 - seen.Y, -seen.Z), seen.Z < 0
	end
	local steps: { [string]: (number) -> () } = {}
	-- This player as their own game sees them. Everybody else is just there.
	local own = setmetatable({
		GetAttributeChangedSignal = function()
			return signal() -- nobody here goes from the lobby into a raid
		end,
		WaitForChild = function()
			return gui
		end,
		FindFirstChild = function()
			return gui
		end,
		FindFirstChildOfClass = function()
			return gui
		end,
		CharacterAdded = signal(),
	}, {
		__index = player,
	})
	local function seen(who: any): any
		return if who == player then own else who
	end
	local services: any = {
		UserInputService = input,
		RunService = {
			RenderStepped = frame,
			Heartbeat = frame,
			BindToRenderStep = function(_, name: string, _: number, step: (number) -> ())
				steps[name] = step
			end,
		},
		TweenService = {
			Create = function()
				return { Play = function() end, Cancel = function() end }
			end,
		},
		ContextActionService = { BindActionAtPriority = function() end, UnbindAction = function() end },
		Debris = { AddItem = function() end },
		SoundService = {},
		TweenService = {
			Create = function(_, what: any, _, goal: { [string]: any })
				return {
					Play = function()
						for name, value in goal do
							what[name] = value
						end
					end,
				}
			end,
		},
		Lighting = if raid then world.lighting else thing("Lighting", full),
		StarterGui = { SetCoreGuiEnabled = function() end },
		GuiService = {},
		ReplicatedFirst = {
			GetAttribute = function(_, name: string)
				return name == "Ready" -- the loading screen is gone
			end,
		},
		CollectionService = {
			GetTagged = function(_, tag: string)
				local all = if raid then world.tagged(tag) else {}
				for part, tags in tagged do
					if tags[tag] then
						table.insert(all, part)
					end
				end
				return all
			end,
			GetInstanceAddedSignal = function()
				return { Connect = function() end }
			end,
			GetInstanceRemovedSignal = function()
				return { Connect = function() end }
			end,
		},
		ContentProvider = { PreloadAsync = function() end },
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
			LocalPlayer = own,
			GetPlayers = function()
				local all = {}
				for i, who in world.players do
					all[i] = seen(who)
				end
				return all
			end,
			GetPlayerByUserId = function(_, id: number)
				for _, who in world.players do
					if who.UserId == id then
						return seen(who)
					end
				end
				return nil
			end,
		},
	}
	local nothing = function() end
	local function path(at: string): any
		return setmetatable({ path = at }, {
			__index = function(_, name)
				if name == "FindFirstChild" then
					return nothing
				end
				return path(`{at}/{name}`)
			end,
		})
	end
	services.ReplicatedStorage = path("")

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
		MenuPlace = {
			where = function()
				return roblox.CFrame.new()
			end,
			frame = nothing,
			hide = nothing,
			rest = nothing,
			squad = nothing,
			lit = no,
			veil = function()
				return 0
			end,
			cut = nothing,
			stall = nothing,
			visit = nothing,
			ready = no,
		},
		HideoutPlace = {
			early = nothing,
			aloft = nothing,
			frame = nothing,
			hide = function()
				me.atRange = false
			end,
			near = function()
				return if me.atRange then "bench" else nil
			end,
			spots = empty,
			pointed = nothing,
			toRange = function()
				me.atRange = true
			end,
			switch = function()
				return false, true
			end,
		},
		Health = {
			body = nothing,
			onChange = nothing,
			use = nothing,
			using = nothing,
		},
		Mirror = {
			new = function()
				return { frame = thing("ViewportFrame", full), refresh = nothing, rest = nothing }
			end,
		},
		Leaving = {
			set = function(on: boolean)
				me.leaving = on
			end,
		},
		Curtain = {
			expect = nothing,
			prepare = nothing,
			now = function()
				return 0, 0
			end,
		},
		MenuSounds = { play = nothing, setVolume = nothing },
		Ears = { setVolume = nothing },
		Speed = {
			now = function()
				return { pictures = 3 }
			end,
			set = nothing,
			begin = nothing,
			onChange = nothing,
			frames = no,
			level = function()
				return 3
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
		Effects = { barrel = nothing, start = nothing, onLanded = nothing },
		GunController = {
			keys = nothing,
			step = nothing,
			practise = nothing,
			current = nothing,
			view = nothing,
			slung = nothing,
		},
	}

	stubs.Nearby = {
		start = nothing,
		glow = function()
			return 0, nil
		end,
	}
	if raid then
		-- The real ones: there is a body here, and things around it.
		stubs.Health, stubs.Interact = nil, nil
		stubs.MenuPlace.home = nothing
		stubs.MenuPlace.lit = function()
			return true
		end
		stubs.MenuPlace.ready = function()
			return true
		end
		stubs.Tripwires.using = nothing
		for name, share in { aimShare = 0, knows = false, rested = false } :: { [string]: any } do
			stubs.GunController[name] = function()
				return share
			end
		end
		stubs.GunController.jolt = nothing
		stubs.GunController.stow = nothing
		stubs.GunController.aside = nothing
		stubs.Mover = {
			stamina = function()
				return { legs = 100, arms = 100 }
			end,
			stance = function()
				return "stand"
			end,
			pace = function()
				return 1
			end,
		}
		stubs.Grenades = {
			label = function()
				return { text = "", fade = 1 }
			end,
		}
		stubs["Health/Treating"] = { start = nothing, begin = nothing, stop = nothing }
		stubs.FreeHand = {
			bend = nothing,
			bent = nothing,
			reach = nothing,
			stop = nothing,
			linger = nothing,
			kind = nothing,
		}
		stubs.Figure = { held = nothing }
		stubs.Ride = { leave = no, film = nothing, clear = nothing }
	end

	local loaded: { [string]: any } = {}
	local load: (string) -> any
	local space = setmetatable({
		CurrentCamera = camera,
		GetPartBoundsInRadius = empty,
	}, { __index = world.workspace })
	local sight: any = nil
	local environment: any = {
		game = {
			GetService = function(_, name)
				return assert(services[name], `no fake {name}`)
			end,
		},
		workspace = space,
		TweenInfo = { new = function() end },
		RaycastParams = {
			new = function()
				return { AddToFilter = nothing }
			end,
		},
		Instance = {
			new = function(class: string)
				local made = thing(class, full)
				if class == "Part" then
					solid(made)
				end
				return made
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
		TweenInfo = {
			new = function()
				return {}
			end,
		},
		UDim = roblox.UDim,
		UDim2 = UDim2,
		Color3 = roblox.Color3,
		Vector2 = Vector2,
		Vector3 = roblox.Vector3,
		CFrame = roblox.CFrame,
		NumberSequenceKeypoint = roblox.NumberSequenceKeypoint,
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
	}
	-- `own` is who asks, for "@self/x" and "../x".
	local function requireFrom(from: string): (any) -> any
		return function(what: any)
			if type(what) == "string" then
				local inside = string.match(what, "^@self/(.+)$")
				return load(if inside then `{from}/{inside}` else string.match(what, "^%.*/(.+)$") :: string)
			elseif raid and what.path == "/Shared/Sight" then
				sight = sight or me.run("src/shared/Sight.luau", "Sight")
				return sight
			elseif what.path == "/Shared/Net" then
				return net
			elseif table.find(STAGE, what.path) then
				return { needs = empty }
			end
			return harness.shared(string.match(what.path, "^/Shared/(.+)$") :: string)
		end
	end
	function me.run(file: string, name: string): any
		local mine = table.clone(environment)
		mine.require = requireFrom(name)
		return luau.load(fs.readFile(file), {
			debugName = file,
			environment = setmetatable(mine, { __index = getfenv() }) :: any,
		})()
	end
	function load(name: string): any
		if stubs[name] then
			return stubs[name]
		elseif loaded[name] == nil then
			local file = `src/client/{name}.luau`
			loaded[name] = me.run(if fs.isFile(file) then file else `src/client/{name}/init.luau`, name)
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

	for _, name in if raid then RAID else STARTS do
		load(name).start(if name == "Outlook" then load("RaidHud").outlook else nil)
	end

	me.others = {} -- who plays on the same server with a screen of their own
	function me.pass(seconds: number)
		local stop = world.now + seconds
		while world.now < stop - 1e-9 do
			world.pass(1 / 60)
			me.frame()
			for _, other in me.others do
				other.frame()
			end
		end
	end
	function me.frame()
		deliver()
		for i = #waiting, 1, -1 do
			if waiting[i].at <= world.now then
				resume(table.remove(waiting, i).thread)
			end
		end
		local head = player.Character and player.Character:FindFirstChild("Head")
		if head and raid and camera.CameraType ~= Enum.CameraType.Scriptable then
			camera.CFrame = head.CFrame
		end
		for _, step in steps do
			step(1 / 60)
		end
		frame.fire(1 / 60)
	end

	-- What can be seen now, and where on the screen its page begins. What moves
	-- with a page is found where the page is.
	local function visible(): { { sheet: any, at: any } }
		local all = {}
		for _, view in me.sheets do
			local at, on, there = HERE, view.parent, true
			while on do
				local position = rawget(on, "Position")
				if position then
					at += Vector2.new(position.X.Offset, position.Y.Offset)
				end
				there = there and rawget(on, "Visible") ~= false and rawget(on, "Enabled") ~= false
				on = rawget(on, "Parent")
			end
			if there and view.sheet then
				table.insert(all, { sheet = view.sheet, at = at })
			end
		end
		return all
	end

	me.visible = visible

	-- Everything with something behind it, with the middle of it on the screen.
	function me.buttons(): { any }
		local found = {}
		for _, view in visible() do
			for _, element in view.sheet do
				local middle = view.at + Vector2.new(element.x + element.w / 2, element.y + element.h / 2)
				local there = middle.X >= 0 and middle.Y >= 0 and middle.X < width and middle.Y < height
				if element.action and there then
					table.insert(found, { action = element.action, at = middle, text = element.text })
				end
			end
		end
		return found
	end

	-- The picture of an item, the last one drawn: where it is on the screen.
	function me.picture(id: string): any
		local found: any = nil
		for _, view in visible() do
			for _, e in view.sheet do
				if e.picture == id then
					found = { x = view.at.X + e.x, y = view.at.Y + e.y, w = e.w, h = e.h, gun = e.gun }
				end
			end
		end
		return found
	end

	-- Every word on the screen.
	function me.words(): string
		local list = {}
		for _, view in visible() do
			for _, element in view.sheet do
				if element.text and element.text ~= "" then
					table.insert(list, element.text)
				end
			end
		end
		return table.concat(list, " | ")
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
	function me.drag(from: any, to: any, key: string?, wait: number?)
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
		if wait then
			me.pass(wait)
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
