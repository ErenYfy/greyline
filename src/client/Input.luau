--!strict
-- Key bindings in one place. Held actions are read every frame, pressed ones
-- call back once. Keys typed into a text box or used by a menu are ignored.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Keys = require(ReplicatedStorage.Shared.Keys)
local Look = require(ReplicatedStorage.Shared.Menu.Look)
local Pad = require(ReplicatedStorage.Shared.Pad)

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
	| "zoomIn"
	| "zoomOut"
	| "quickList"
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

-- Keys that stay as they are. The others are in Shared/Keys, because players can
-- change them, and the buttons of a controller in Shared/Pad.
local BINDINGS: { [Action]: { EnumItem } } = {
	leave = { Enum.KeyCode.Backspace }, -- walking in the hideout
	quick4 = { Enum.KeyCode.Four },
	quick5 = { Enum.KeyCode.Five },
	quick6 = { Enum.KeyCode.Six },
	quick7 = { Enum.KeyCode.Seven },
	quick8 = { Enum.KeyCode.Eight },
	quick9 = { Enum.KeyCode.Nine },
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

-- On a controller: what each button that is down does, or that it waits whether
-- it's held.
type Down = { action: Action?, tap: Action? }
local down: { [string]: Down } = {}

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
	table.clear(down)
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

-- What the buttons are called in "[F]  Open", for whoever plays with them.
local buttons: { [string]: string } = setmetatable({}, {
	__index = function(_, id: string)
		return Pad.label(id, over)
	end,
}) :: any

-- "[F]  Open" with the key this player has it on.
function Input.show(text: string): string
	return Keys.show(custom, text, if device == "pad" then buttons else nil)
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
			or deviceOf(input.UserInputType) == "pad"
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
	return latched[action] == true or (not latching[action] and held[action] == true)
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

-- Lets go of something that stays on, such as running once one stands.
function Input.rest(action: Action)
	latched[action] = nil
end

-- `stays` is whether the next press lets go of it.
local function press(action: Action, stays: boolean)
	if (menu and action ~= menu) or (over and menu == nil and table.find(PAGES, action)) then
		return
	end
	held[action] = not stays or nil
	if shut then
		return
	end
	-- Holding the breath ends nothing.
	for _, other in if action == "sprint" and Input.held("aim") then {} else ENDS[action] or {} do
		latched[other] = nil
	end
	if stays or latching[action] then
		latched[action] = if latched[action] then nil else true
	end
	for _, callback in pressed[action] or {} do
		callback()
	end
end

local function release(action: Action)
	held[action] = nil
	if action == "aim" and not latching.aim then
		latched.sprint = nil -- it held the breath, and isn't to run off now
		if device == "pad" then
			latched.leanLeft, latched.leanRight = nil, nil -- no button for it any more
		end
	end
end

local function padPress(action: Action)
	press(action, Pad.STAYS[action] == true and not (action == "sprint" and Input.held("aim")))
end

local function padDown(button: string)
	local this: Down = {}
	down[button] = this
	local tap, hold = Pad.pick(button, {
		LB = down.ButtonL1 ~= nil and menu == nil,
		aim = Input.held("aim") and menu == nil,
		over = over and menu == nil,
	})
	if menu or hold == nil or tap == nil then
		if tap then
			this.action = tap :: Action
			padPress(tap :: Action)
		end
		return
	end
	this.tap = tap :: Action
	task.delay(Pad.HOLD, function()
		if down[button] == this then
			this.tap, this.action = nil, hold :: Action
			padPress(hold :: Action)
		end
	end)
end

local function padUp(button: string)
	local this = down[button]
	down[button] = nil
	if this and this.tap then
		padPress(this.tap)
		release(this.tap)
	elseif this and this.action then
		release(this.action)
	end
end

function Input.start()
	read()
	Pad.sony(UserInputService:GetStringForKeyCode(Enum.KeyCode.ButtonA) == "ButtonCross")
	UserInputService.WindowFocused:Connect(read)
	Look.named = Input.show
	device = deviceOf(UserInputService:GetLastInputType()) or device
	UserInputService.LastInputTypeChanged:Connect(function(kind)
		local new = deviceOf(kind) or device
		if new == "pad" and device ~= "pad" then
			Pad.sony(UserInputService:GetStringForKeyCode(Enum.KeyCode.ButtonA) == "ButtonCross")
		end
		device = new
	end)
	UserInputService.InputBegan:Connect(function(input, processed)
		local grab = grabber
		if grab and UserInputService:GetFocusedTextBox() == nil and grab(keyOf(input)) then
			return
		end
		if processed then
			return
		elseif deviceOf(input.UserInputType) == "pad" then
			padDown(input.KeyCode.Name)
			return
		end
		local action = actionOf(input)
		if action then
			press(action, false)
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if deviceOf(input.UserInputType) == "pad" then
			padUp(input.KeyCode.Name)
			return
		end
		local action = actionOf(input)
		if action then
			release(action)
		end
	end)
	-- Alt-tabbing never sends the key's release.
	UserInputService.WindowFocusReleased:Connect(function()
		table.clear(held)
		table.clear(down)
	end)
	-- Nor may a controller whose battery is empty: the gun would fire on.
	UserInputService.GamepadDisconnected:Connect(function()
		table.clear(held)
		table.clear(latched)
		table.clear(down)
	end)
end

return Input
