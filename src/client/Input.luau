--!strict
-- Key bindings in one place. Held actions are read every frame, pressed ones
-- call back once. Keys typed into a text box or used by a menu are ignored.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Keys = require(ReplicatedStorage.Shared.Keys)
local Look = require(ReplicatedStorage.Shared.Menu.Look)

export type Device = "mouse" | "touch" | "pad"

export type Action =
	"fire"
	| "aim"
	| "reload"
	| "mode"
	| "sprint"
	| "crouch"
	| "prone"
	| "leanLeft"
	| "leanRight"
	| "aside"
	| "point"
	| "callHelp"
	| "callCome"
	| "check"
	| "inventory"
	| "interact"
	| "leave"
	| "dropPack"
	| "map"
	| "heal"
	| "raid"
	| "grenade"
	| "nextGrenade"
	| "melee"
	| "primary"
	| "secondary"
	| "holster"
	| "nextGun"
	| "lamps"
	| "headLight"
	| "nightVision"
	| "visor"
	| "quick4"
	| "quick5"
	| "quick6"
	| "quick7"
	| "quick8"
	| "quick9"
	| "callout"
	| "settings"

-- The keyboard and mouse are in Shared/Keys, because players can change them.
local BINDINGS: { [Action]: { EnumItem } } = {
	fire = { Enum.KeyCode.ButtonR2 },
	aim = { Enum.KeyCode.ButtonL2 },
	reload = { Enum.KeyCode.ButtonX },
	mode = { Enum.KeyCode.DPadLeft },
	sprint = { Enum.KeyCode.ButtonL3 },
	inventory = { Enum.KeyCode.ButtonSelect },
	interact = { Enum.KeyCode.ButtonY },
	crouch = { Enum.KeyCode.ButtonB },
	heal = { Enum.KeyCode.DPadUp },
	grenade = { Enum.KeyCode.ButtonR1 },
	nextGrenade = { Enum.KeyCode.DPadRight },
	melee = { Enum.KeyCode.ButtonR3 },
	leave = { Enum.KeyCode.Backspace }, -- walking in the hideout
	nextGun = { Enum.KeyCode.DPadDown },
	quick4 = { Enum.KeyCode.Four },
	quick5 = { Enum.KeyCode.Five },
	quick6 = { Enum.KeyCode.Six },
	quick7 = { Enum.KeyCode.Seven },
	quick8 = { Enum.KeyCode.Eight },
	quick9 = { Enum.KeyCode.Nine },
}

-- What these buttons are called in "[F]  Open", for whoever plays with them.
local BUTTONS: { [string]: string } = {
	fire = "RT",
	aim = "LT",
	reload = "X",
	mode = "Left",
	sprint = "LS",
	inventory = "View",
	interact = "Y",
	crouch = "B",
	heal = "Up",
	grenade = "RB",
	nextGrenade = "Right",
	melee = "RS",
}

local Input = {}

local device: Device = "mouse"

local held: { [Action]: boolean } = {}
local pressed: { [Action]: { () -> () } } = {}

-- Those a player presses once instead of holding them down.
local latching: { [Action]: boolean } = {}
local latched: { [Action]: boolean } = {}
-- What lets go of them again: lying down does, and leaning to the other side. The
-- run key doesn't end aiming, because it holds the breath then.
local ENDS: { [Action]: { Action } } = {
	sprint = { "leanLeft", "leanRight" },
	aim = { "sprint" }, -- running on would hold the breath
	crouch = { "sprint" },
	prone = { "sprint", "leanLeft", "leanRight" },
	leanLeft = { "leanRight" },
	leanRight = { "leanLeft" },
}

local PAGES: { Action } = { "inventory", "map", "settings", "callout" }

local menu: Action? = nil -- the one key that still works while a menu is open
local over = false -- the raid is, for this player
local shut = false -- nothing is seen yet: keys can be held, but do nothing
local custom: Keys.Custom = {}
local actions = Keys.all(custom)
local grabber: ((key: string) -> boolean)? = nil

-- While a menu is open only the key that closes it still works.
function Input.setMenu(open: boolean, closes: Action?)
	menu = if open then closes or "inventory" else nil
	table.clear(held)
	table.clear(latched)
end

-- Once you are dead or out no page opens any more: it would lie behind the
-- result, and take the keys that turn its pages.
function Input.setOver(now: boolean)
	over = now
end

function Input.setShut(now: boolean)
	shut = now
end

function Input.shut(): boolean
	return shut
end

function Input.over(): boolean
	return over
end

function Input.inMenu(): boolean
	return menu ~= nil
end

function Input.setKeys(new: Keys.Custom)
	custom, actions = new, Keys.all(new)
	table.clear(held)
	table.clear(latched)
end

-- One press switches this on and the next one off, or it counts while it's held.
function Input.latch(action: Action, on: boolean)
	latching[action] = on or nil
	latched[action] = nil
end

-- "[F]  Open" with the key this player has it on.
function Input.show(text: string): string
	return Keys.show(custom, text, if device == "pad" then BUTTONS else nil)
end

-- What this player used last.
function Input.device(): Device
	return device
end

local function deviceOf(kind: Enum.UserInputType): Device?
	if kind == Enum.UserInputType.Touch then
		return "touch"
	elseif string.sub(kind.Name, 1, 7) == "Gamepad" then
		return "pad"
	elseif kind == Enum.UserInputType.Keyboard or string.sub(kind.Name, 1, 5) == "Mouse" then
		return "mouse"
	end
	return nil
end

-- Every key goes to `listener` first, by its name. When it returns true nothing
-- else happens. There is only one at a time; nil lets go.
function Input.grab(listener: ((key: string) -> boolean)?)
	grabber = listener
end

local function keyOf(input: InputObject): string
	return if input.UserInputType == Enum.UserInputType.Keyboard
		then input.KeyCode.Name
		else input.UserInputType.Name
end

local function actionOf(input: InputObject): Action?
	local action = actions[keyOf(input)]
	if action then
		return action :: Action
	end
	for other, buttons in BINDINGS do
		if table.find(buttons, input.KeyCode :: EnumItem) then
			return other
		end
	end
	return nil
end

function Input.held(action: Action): boolean
	if shut then
		return false
	end
	return if latching[action] then latched[action] == true else held[action] == true
end

function Input.onPressed(action: Action, callback: () -> ())
	pressed[action] = pressed[action] or {}
	table.insert(pressed[action], callback)
end

-- What is printed on the keys of this keyboard, which can change while one plays.
local function read()
	Keys.read(function(key)
		return UserInputService:GetStringForKeyCode((Enum.KeyCode :: any)[key])
	end)
end

function Input.start()
	read()
	UserInputService.WindowFocused:Connect(read)
	Look.named = Input.show
	device = deviceOf(UserInputService:GetLastInputType()) or device
	UserInputService.LastInputTypeChanged:Connect(function(kind)
		device = deviceOf(kind) or device
	end)
	UserInputService.InputBegan:Connect(function(input, processed)
		local grab = grabber
		if grab and UserInputService:GetFocusedTextBox() == nil and grab(keyOf(input)) then
			return
		end
		local action = actionOf(input)
		if action == nil or processed or (menu and action ~= menu) then
			return
		end
		if over and menu == nil and table.find(PAGES, action) then
			return
		end
		held[action] = true
		if shut then
			return
		end
		for _, other in ENDS[action] or {} do
			latched[other] = nil
		end
		if latching[action] then
			latched[action] = if latched[action] then nil else true
		end
		for _, callback in pressed[action] or {} do
			callback()
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		local action = actionOf(input)
		if action then
			held[action] = nil
		end
		if action == "aim" and not latching.aim then
			latched.sprint = nil -- it held the breath, and isn't to run off now
		end
	end)
	-- Alt-tabbing never sends the key's release.
	UserInputService.WindowFocusReleased:Connect(function()
		table.clear(held)
	end)
end

return Input
