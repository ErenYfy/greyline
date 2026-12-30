--!strict
-- Key bindings in one place. Held actions are read every frame, pressed ones
-- call back once. Keys typed into a text box or used by a menu are ignored.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Keys = require(ReplicatedStorage.Shared.Keys)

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

local menu: Action? = nil -- the one key that still works while a menu is open
local over = false
local custom: Keys.Custom = {}
local actions = Keys.all(custom)
local grabber: ((key: string) -> boolean)? = nil

-- While a menu is open only the key that closes it still works.
function Input.setMenu(open: boolean, closes: Action?)
	menu = if open then closes or "inventory" else nil
	table.clear(held)
end

-- The end of the raid is told now, over everything else: no menu may open under it.
function Input.setOver(on: boolean)
	over = on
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
	return held[action] == true
end

function Input.onPressed(action: Action, callback: () -> ())
	pressed[action] = pressed[action] or {}
	table.insert(pressed[action], callback)
end

function Input.start()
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
		held[action] = true
		for _, callback in pressed[action] or {} do
			callback()
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		local action = actionOf(input)
		if action then
			held[action] = nil
		end
	end)
	-- Alt-tabbing never sends the key's release.
	UserInputService.WindowFocusReleased:Connect(function()
		table.clear(held)
	end)
end

return Input
