--!strict
-- Plays the gear screen on a pretend phone, with a pretend controller and with a
-- mouse: the real Input, Pointer and InventoryScreen on services that only
-- remember what was connected.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")

local harness = require("./harness")
local instances = require("./instances")
local Inventory = harness.shared("Inventory")
local Choice = harness.shared("Menu/ChoiceLayout")
local Layout = harness.shared("Menu/InventoryLayout")
local Moves = harness.shared("Menu/InventoryMoves")
local Touch = harness.shared("Menu/Touch")
local Zoom = harness.shared("Menu/Zoom")

local Enum, Vector2, UDim2 = roblox.Enum :: any, roblox.Vector2, roblox.UDim2

-- An instance of the interface: children, and whatever is set on it.
local function thing(class: string, parent: any?): any
	local self: any = { ClassName = class, Parent = parent, kids = {} }
	self.GetPropertyChangedSignal = instances.signal
	self.ClearAllChildren = function()
		self.kids = {}
	end
	self.FindFirstAncestorOfClass = function() end
	self.CaptureFocus = function() end
	self.ReleaseFocus = function() end
	return self
end

local function client(width: number, height: number): any
	local world: any = { asked = {}, now = 0, bound = nil }
	local input: any = {
		InputBegan = instances.signal(),
		InputChanged = instances.signal(),
		InputEnded = instances.signal(),
		LastInputTypeChanged = instances.signal(),
		WindowFocused = instances.signal(),
		WindowFocusReleased = instances.signal(),
		TextBoxFocusReleased = instances.signal(),
		GamepadDisconnected = instances.signal(),
		mouse = Vector2.new(-1, -1),
		down = {},
	}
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
	input.IsKeyDown = function(_, key)
		return input.down[key.Name] == true
	end
	input.IsGamepadButtonDown = function(_, _, key)
		return input.down[key.Name] == true
	end
	local frame = instances.signal()
	local services: any = {
		ContentProvider = {},
		UserInputService = input,
		RunService = { RenderStepped = frame },
		Lighting = { ClockTime = 12 },
		ReplicatedFirst = {
			GetAttribute = function() end,
		},
		ContextActionService = {
			BindActionAtPriority = function(_, _, act)
				world.bound = act
			end,
			UnbindAction = function()
				world.bound = nil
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

	local person, stash = Inventory.new("@person", "me"), Inventory.new("@stash", "@stash")
	local function put(root: any, id: string, uid: string, count: number?)
		local item = Inventory.new(id, uid)
		item.count = count
		assert(Inventory.add(root, item) == nil, id)
	end
	person.parts =
		{ rig = Inventory.new("rig_grimwald_t56", "rig"), backpack = Inventory.new("daypack", "pack") }
	put(stash, "mag_ar556_30", "mag")
	put(stash, "bandage", "bandage")
	put(person.parts.backpack, "ammo_556_fmj", "ammo", 40)
	world.person, world.stash = person, stash
	local nothing = function() end
	local stubs: any = {
		Beside = { name = nothing },
		Own = {
			screen = function()
				local gui = thing("ScreenGui")
				gui.AbsoluteSize = Vector2.new(width, height)
				gui.AbsolutePosition = Vector2.new(0, -36) -- the bar at the top
				return gui
			end,
		},
		Health = { body = nothing, onChange = nothing },
		Habits = {
			brought = nothing,
			hidden = nothing,
			keyOf = nothing,
			onChanged = nothing,
			setKey = nothing,
			wants = nothing,
			want = nothing,
			wantedLines = function()
				return {}
			end,
			marker = function()
				return function()
					return false
				end
			end,
		},
		Interact = {
			nearby = function()
				return {}
			end,
			onSearch = nothing,
			stop = nothing,
		},
		Containers = { shut = nothing },
		Mirror = {
			new = function()
				return { frame = {}, refresh = nothing, rest = nothing }
			end,
		},
		MapPage = { chart = nothing, start = nothing, look = nothing },
		MenuSounds = { play = nothing },
		ProgressClient = { get = nothing },
		Tripwires = { set = nothing },
		Models = {
			shelf = function()
				return "Items"
			end,
			with = nothing, -- they never arrive
		},
		InventoryClient = {
			person = function()
				return person
			end,
			stash = function()
				return stash
			end,
			roots = function()
				return { me = person, ["@stash"] = stash }
			end,
			ask = function(name, ...)
				table.insert(world.asked, { name = name, args = { ... } })
			end,
			onChanged = nothing,
			onRefused = nothing,
			leave = nothing,
		},
	}
	local loaded: any = {}
	local load: (string) -> any
	local environment = {
		game = {
			GetService = function(_, name)
				return assert(services[name], name)
			end,
		},
		Instance = { new = thing },
		Enum = Enum,
		UDim = roblox.UDim,
		UDim2 = UDim2,
		Color3 = roblox.Color3,
		Vector2 = Vector2,
		Vector3 = roblox.Vector3,
		CFrame = roblox.CFrame,
		Font = roblox.Font,
		ColorSequence = roblox.ColorSequence,
		NumberSequence = roblox.NumberSequence,
		NumberSequenceKeypoint = roblox.NumberSequenceKeypoint,
		os = setmetatable({
			clock = function()
				return world.now
			end,
		}, { __index = os }),
		require = function(what: any)
			if type(what) == "string" then
				return load(string.sub(what, 3))
			end
			if what.path == "/Shared/Net" then
				return {} -- nothing is sent here
			end
			return harness.shared(string.match(what.path, "^/Shared/(.+)$") :: string)
		end,
	}
	function load(name: string): any
		if stubs[name] == nil and loaded[name] == nil then
			local file = `src/client/{name}.luau`
			loaded[name] = luau.load(fs.readFile(file), {
				debugName = file,
				environment = setmetatable(table.clone(environment), { __index = getfenv() }) :: any,
			})()
		end
		return stubs[name] or loaded[name]
	end
	load("Input").start()
	load("Pointer").start()
	-- The real one, which says what it was told.
	local Turntable = load("Turntable")
	local show, turn = Turntable.show, Turntable.turn
	function Turntable.show(self: any, item: any)
		world.shown = if item then item.uid else nil
		show(self, item)
	end
	function Turntable.turn(self: any, by: any)
		world.turned = by
		turn(self, by)
	end
	local screen = load("InventoryScreen")
	screen.start()
	screen.open()
	world.asked = {}

	function world.pass(seconds: number)
		for _ = 1, math.ceil(seconds * 60) do
			world.now += 1 / 60
			frame.fire(1 / 60)
		end
	end
	function world.use(kind: string)
		input.LastInputTypeChanged.fire(Enum.UserInputType[kind])
	end
	-- Where things are on the page, and how far that is moved to the left.
	local scale = Zoom.scale(width, height)
	world.wide = math.max(width, math.floor(1920 * scale + 0.5))
	world.pan = world.wide - width -- it opens at the far right
	world.layout = Layout.solve({
		width = world.wide,
		height = height,
		scale = scale,
		lobby = true,
		person = person,
		others = { stash },
		scroll = {},
	})
	-- The middle of an item on the screen.
	function world.at(uid: string): any
		for _, tile in world.layout.tiles do
			if tile.item.uid == uid then
				return Vector2.new(tile.x + tile.w / 2 - world.pan, tile.y + tile.h / 2)
			end
		end
		error(`{uid} isn't there`)
	end
	function world.box(uid: string): any
		for _, tile in world.layout.tiles do
			if tile.item.uid == uid then
				return { x = tile.x - world.pan, y = tile.y, w = tile.w, h = tile.h }
			end
		end
		error(`{uid} isn't there`)
	end
	-- One finger, told the way Roblox does: without the bar at the top.
	function world.finger(id: any, what: string, at: any?)
		id.UserInputType = Enum.UserInputType.Touch
		id.Position = if at then Vector2.new(at.X, at.Y - 36) else id.Position
		input[`Input{what}`].fire(id, false)
	end
	function world.pad(key: string, state: string, position: any?)
		assert(world.bound, "the controller has no cursor")
		world.bound("", Enum.UserInputState[state], {
			KeyCode = Enum.KeyCode[key],
			Position = position or Vector2.zero,
		})
	end
	world.input, world.load = input, load
	return world
end

local PHONES = { { 844, 390 }, { 667, 375 }, { 932, 430 }, { 1024, 768 } }

local function only(world: any): any
	assert(#world.asked == 1, `{#world.asked} asks`)
	return world.asked[1]
end

return {
	["letters can be read on a phone, and nothing changes on a big screen"] = function()
		for _, size in PHONES do
			local w, h = Zoom.page(size[1], size[2])
			assert(math.min(w / 1920, h / 1080) >= Zoom.SMALLEST - 0.01 and w >= size[1] and h >= size[2])
		end
		for _, size in { { 1920, 1080 }, { 1366, 768 }, { 3440, 1440 } } do
			local w, h = Zoom.page(size[1], size[2])
			assert(w == size[1] and h == size[2], "a big screen got a bigger page")
		end
		assert(
			Zoom.keep(-5, 900, 800) == 0 and Zoom.keep(500, 900, 800) == 100 and Zoom.keep(9, 800, 800) == 0
		)
	end,

	["a finger taps, holds, swipes, and a second one turns"] = function()
		local finger = Touch.down(nil, 1, 100, 100, 0)
		assert(Touch.move(finger, 1, 104, 103) == nil, "a shaky tap moved")
		assert(Touch.step(finger, 0.1) == nil)
		local left, tap = Touch.up(finger, 1)
		assert(left == nil and tap.kind == "tap")

		finger = Touch.down(nil, 1, 100, 100, 0)
		assert(Touch.step(finger, 0.3).kind == "hold")
		local same, turn = Touch.down(finger, 2, 0, 0, 0.4)
		assert(same == finger and turn.kind == "turn")
		assert(Touch.up(finger, 2) == finger, "the second finger let go for the first")
		local _, drop = Touch.up(finger, 1)
		assert(drop.kind == "drop")

		finger = Touch.down(nil, 1, 100, 100, 0)
		local swipe = Touch.move(finger, 1, 100, 60)
		assert(swipe.kind == "swipe" and swipe.dy == -40)
		assert(Touch.step(finger, 1) == nil, "a swipe turned into a hold")
	end,

	["on a phone a finger that stays carries an item from the stash to the bag"] = function()
		for _, size in PHONES do
			local world = client(size[1], size[2])
			world.use("Touch")
			local finger = {}
			local from = world.at("mag")
			assert(from.X > 0 and from.X < size[1], "the stash isn't on the screen")
			local to
			for _, zone in world.layout.zones do
				if zone.holder == "pack" and zone.grid == 1 then
					to = Vector2.new(
						zone.x + world.layout.cell * 2.5 - world.pan,
						zone.y + world.layout.cell * 1.5
					)
				end
			end
			world.finger(finger, "Began", from)
			world.pass(0.4)
			world.finger(finger, "Changed", to)
			world.pass(0.05)
			world.finger(finger, "Ended", to)
			local ask = only(world)
			assert(ask.name == "move" and ask.args[2] == "mag", ask.name)
			assert(ask.args[4].holder == "pack", "not in the bag")
			world.pass(0.1)
		end
	end,

	["a tap opens the menu, and a tap on a line does it, once"] = function()
		local world = client(844, 390)
		world.use("Touch")
		local at = world.at("bandage")
		local finger = {}
		world.finger(finger, "Began", at)
		world.pass(0.05)
		world.finger(finger, "Ended", at)
		assert(#world.asked == 0, "a tap moved something")
		finger = {}
		local _, box = Choice.solve({
			width = 844,
			height = 390,
			scale = Zoom.scale(844, 390),
			x = at.X,
			y = at.Y,
			item = world.box("bandage"),
			name = "Bandage",
			choices = Moves.choices(
				{ me = world.person, ["@stash"] = world.stash },
				"me",
				"@stash",
				world.stash.grids[1][2].item
			),
			why = {},
		})
		local line = Vector2.new(box.x + 20, box.y + 45) -- "Take", under the name of it
		world.finger(finger, "Began", line)
		world.pass(0.05)
		world.finger(finger, "Ended", line)
		local ask = only(world)
		assert(ask.name == "pick" and ask.args[2] == "bandage", ask.name)
	end,

	["a swipe moves the page and never an item"] = function()
		local world = client(844, 390)
		world.use("Touch")
		local at = world.at("mag")
		local finger = {}
		world.finger(finger, "Began", at)
		for i = 1, 12 do
			world.finger(finger, "Changed", at + Vector2.new(i * 30, 0))
			world.pass(0.02)
		end
		world.finger(finger, "Ended")
		assert(#world.asked == 0)
		-- Now the worn things are on the screen: a tap there finds the rig's column.
		world.pan = math.max(0, world.pan - 360)
		local pack = world.at("ammo")
		finger = {}
		world.finger(finger, "Began", pack)
		world.pass(0.35)
		world.finger(finger, "Changed", world.at("mag"))
		world.pass(0.02)
		world.finger(finger, "Ended", world.at("mag"))
		assert(#world.asked <= 1)
	end,

	["with a controller the stick moves the cursor and A carries"] = function()
		local world = client(1920, 1080)
		world.use("Gamepad1")
		world.pass(0.05)
		local Pointer = world.load("Pointer")
		local function go(to: any)
			for _ = 1, 600 do
				local off = to - Pointer.at()
				if off.Magnitude < 8 then
					break
				end
				local push = off.Unit * math.clamp(off.Magnitude / 120, 0.3, 1)
				world.pad("Thumbstick1", "Change", Vector2.new(push.X, -push.Y))
				world.pass(1 / 60)
			end
			world.pad("Thumbstick1", "Change", Vector2.zero)
			assert((to - Pointer.at()).Magnitude < 12, "the cursor didn't get there")
		end
		go(world.at("mag"))
		world.pad("ButtonY", "Begin")
		assert(only(world).name == "pick", "Y doesn't move quickly")
		world.asked = {}
		world.pad("ButtonA", "Begin")
		local place = world.at("ammo") + Vector2.new(world.layout.cell * 2, 0)
		go(place)
		world.pad("ButtonA", "End")
		local ask = only(world)
		assert(ask.name == "move" and ask.args[2] == "mag", ask.name)
		world.asked = {}
		world.pad("ButtonB", "Begin")
		world.pass(0.05)
		assert(world.bound == nil, "the cursor stays when the screen is closed")
	end,

	["the keys next to the menu do what they say"] = function()
		local world = client(1920, 1080)
		local input = world.input
		local button = { UserInputType = Enum.UserInputType.MouseButton1, KeyCode = "Unknown" }
		local function click()
			input.InputBegan.fire(button, true)
			world.pass(0.05)
			input.InputEnded.fire(button)
			world.pass(0.05)
		end
		-- Twice: a window with the thing in it, which can be turned and closed.
		input.mouse = world.at("mag")
		click()
		assert(world.shown == nil)
		click()
		assert(world.shown == "mag" and #world.asked == 0)
		input.mouse = Vector2.new(960, 400)
		input.InputBegan.fire(button, true)
		input.mouse = Vector2.new(990, 400)
		world.pass(0.05)
		input.InputEnded.fire(button)
		assert(world.turned and world.turned.X ~= nil and #world.asked == 0)
		-- What is behind it goes on working, and B or the cross shuts it.
		input.mouse = world.at("bandage")
		input.down = { LeftControl = true }
		click()
		assert(only(world).name == "pick" and world.shown == "mag")
	end,

	["shift and a drag ask how many, and enter says yes"] = function()
		local world = client(1920, 1080)
		local input = world.input
		local button = { UserInputType = Enum.UserInputType.MouseButton1, KeyCode = "Unknown" }
		input.mouse = world.at("ammo")
		input.down = { LeftShift = true }
		input.InputBegan.fire(button, true)
		input.mouse = world.at("bandage") + Vector2.new(world.layout.cell * 4, world.layout.cell * 4)
		world.pass(0.05)
		input.InputEnded.fire(button)
		assert(#world.asked == 0, "it didn't ask")
		input.InputBegan.fire(
			{ UserInputType = Enum.UserInputType.Keyboard, KeyCode = Enum.KeyCode.Return },
			false
		)
		local ask = only(world)
		assert(ask.name == "move" and ask.args[5] == 20, tostring(ask.args[5]))
	end,

	["the mouse still drags, and picking up a phone mid-drag drops nothing"] = function()
		local world = client(1920, 1080)
		local input = world.input
		local button = { UserInputType = Enum.UserInputType.MouseButton1, KeyCode = "Unknown" }
		input.mouse = world.at("ammo")
		input.InputBegan.fire(button, true)
		input.mouse = world.at("bandage") + Vector2.new(world.layout.cell * 3, world.layout.cell * 3)
		world.pass(0.05)
		input.InputEnded.fire(button)
		assert(only(world).name == "move")
		world.asked = {}
		input.mouse = world.at("ammo")
		input.InputBegan.fire(button, true)
		input.mouse = Vector2.new(5, 500)
		world.pass(0.05)
		world.use("Touch")
		world.pass(0.05)
		input.InputEnded.fire(button)
		assert(#world.asked == 0, "it fell on the ground")
	end,

	["what lies over every page takes the press alone"] = function()
		local world = client(1920, 1080)
		local input = world.input
		local button = { UserInputType = Enum.UserInputType.MouseButton1, KeyCode = "Unknown" }
		local over, got = true, 0
		world.load("Pointer").onCovered(function()
			got += if over then 1 else 0
			return over
		end)
		input.mouse = world.at("bandage")
		input.down = { LeftControl = true }
		local function click()
			input.InputBegan.fire(button, true)
			world.pass(0.05)
			input.InputEnded.fire(button)
			world.pass(0.05)
		end
		click()
		assert(got == 1 and #world.asked == 0, "the page heard it too")
		over = false
		click()
		assert(only(world).name == "pick")
	end,

	["pressed once it stays, until it's pressed again or you run"] = function()
		local world = client(1920, 1080)
		local Input = world.load("Input")
		world.load("InventoryScreen").close()
		local keyboard = Enum.UserInputType.Keyboard
		local aim = { UserInputType = Enum.UserInputType.MouseButton2, KeyCode = "Unknown" }
		local run = { UserInputType = keyboard, KeyCode = Enum.KeyCode.LeftShift }
		local left = { UserInputType = keyboard, KeyCode = Enum.KeyCode.Q }
		local right = { UserInputType = keyboard, KeyCode = Enum.KeyCode.E }
		local function tap(key: any)
			world.input.InputBegan.fire(key, false)
			world.input.InputEnded.fire(key)
		end
		tap(aim)
		assert(not Input.held("aim"), "it stays without having been asked to")
		for _, action in { "aim", "leanLeft", "leanRight" } do
			Input.latch(action, true)
		end
		tap(aim)
		assert(Input.held("aim"))
		tap(aim)
		assert(not Input.held("aim"))
		tap(aim)
		tap(left)
		assert(Input.held("aim") and Input.held("leanLeft"))
		tap(right)
		assert(Input.held("leanRight") and not Input.held("leanLeft"))
		tap(run)
		assert(Input.held("aim") and Input.held("leanRight"), "the run key holds the breath now")
		tap(aim)
		assert(not Input.held("aim"))
		tap(aim)
		Input.latch("aim", false)
		assert(not Input.held("aim"), "it stays after switching back")
	end,
}
