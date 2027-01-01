--!strict
-- One pointer for every menu: the mouse, a finger, or a cursor that the left
-- stick of a controller moves. Menus ask only this, never the mouse.
--
--              mouse          finger               controller
--   pressed    left button    tap, hold            A
--   more       right button   (a tap on an item)   X
--   scrolled   wheel          swipe                right stick
--   turned     R              second finger        Y
--   back       Tab            (tabs at the top)    B
--   flipped    (clicks)       (taps)               LT, RT
local ContextActionService = game:GetService("ContextActionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Input = require("./Input")
local Own = require("./Own")
local Style = require(ReplicatedStorage.Shared.Menu.Style)
local Touch = require(ReplicatedStorage.Shared.Menu.Touch)

export type Kind = Input.Device
-- What a press came from. A "hold" is a finger that stays on something.
export type Press = "mouse" | "tap" | "hold" | "pad"

local Pointer = {}

local SPEED = 1.1 -- screen heights per second, with the stick all the way
local SLOW = 0.18 -- the stick doesn't count below this
local STICKY, STICKS = 3, 0.5 -- frames it stays slow, and how slow
local SCROLL = 1400 -- pixels per second
local WHEEL = 90 -- pixels for one step of the wheel
local ACTION = "MenuPointer"
local NOWHERE = Vector2.new(-1e4, -1e4)

local gui: ScreenGui
local cursor: Frame
local always = false -- the lobby is all menu
local resting = false -- a controller walks now, there is nothing to point at
local active = false -- the controller moves the cursor now
local at = Vector2.zero -- of the cursor or the finger
local pan = Vector2.zero
local sticky = 0
local finger: Touch.Finger? = nil
local left, right = Vector2.zero, Vector2.zero -- the two sticks

local pressed: { (more: boolean, press: Press, used: boolean) -> () } = {}
local released: { () -> () } = {}
local scrolled: { (pixels: number) -> boolean? } = {}
local moved: { (by: Vector2) -> () } = {}
local turned: { () -> () } = {}
local back: { () -> () } = {}
local confirmed: { () -> () } = {}
local typed = 0 -- when something was last typed into a box
local flipped: { (by: number) -> () } = {}
local covers: { (at: Vector2) -> boolean } = {}

-- `more` is the right button; `used` means that Roblox gave the press to a
-- button of its own already.
function Pointer.onPressed(callback: (more: boolean, press: Press, used: boolean) -> ())
	table.insert(pressed, callback)
end

function Pointer.onReleased(callback: () -> ())
	table.insert(released, callback)
end

-- Return true when something scrolled; otherwise a swipe moves the page.
function Pointer.onScrolled(callback: (pixels: number) -> boolean?)
	table.insert(scrolled, callback)
end

-- The page should move by this much.
function Pointer.onMoved(callback: (by: Vector2) -> ())
	table.insert(moved, callback)
end

function Pointer.onTurned(callback: () -> ())
	table.insert(turned, callback)
end

-- Enter: whatever the one light button of the page does.
function Pointer.onConfirmed(callback: () -> ())
	table.insert(confirmed, callback)
end

function Pointer.onBack(callback: () -> ())
	table.insert(back, callback)
end

-- The page before or the next one.
function Pointer.onFlipped(callback: (by: number) -> ())
	table.insert(flipped, callback)
end

-- There is something to click under it in this frame: a stick gets slower there, so
-- that it stops on a button.
function Pointer.over()
	sticky = STICKY
end

-- Something that lies over every page: when it says that a press was for it,
-- nobody else hears of that press.
function Pointer.onCovered(callback: (at: Vector2) -> boolean)
	table.insert(covers, callback)
end

-- In the lobby there is always a menu.
function Pointer.stay()
	always = true
end

function Pointer.rest(on: boolean)
	resting = on
end

function Pointer.kind(): Kind
	return Input.device()
end

-- Where it is on the screen. A finger that isn't there is nowhere.
function Pointer.at(): Vector2
	local kind = Input.device()
	if kind == "touch" then
		return if finger then at else NOWHERE
	elseif kind == "pad" then
		return at
	end
	return UserInputService:GetMouseLocation()
end

-- Where it is on the lobby's page, which may be bigger than the screen.
function Pointer.onPage(): Vector2
	return Pointer.at() + pan
end

-- How far the page is moved on the screen.
function Pointer.pan(): Vector2
	return pan
end

function Pointer.setPan(by: Vector2)
	pan = by
end

local function call(list: { () -> () })
	for _, callback in list do
		callback()
	end
end

local function press(more: boolean, how: Press, used: boolean)
	if not more and how ~= "hold" then
		for _, callback in covers do
			if callback(Pointer.at()) then
				return
			end
		end
	end
	for _, callback in pressed do
		callback(more, how, used)
	end
end

local function scroll(pixels: number): boolean
	local any = false
	for _, callback in scrolled do
		any = callback(pixels) == true or any
	end
	return any
end

local function move(by: Vector2)
	for _, callback in moved do
		callback(by)
	end
end

local function act(event: Touch.Event?)
	if event == nil then
		return
	elseif event.kind == "tap" then
		press(false, "tap", false)
		call(released)
	elseif event.kind == "hold" then
		press(false, "hold", false)
	elseif event.kind == "drop" then
		call(released)
	elseif event.kind == "turn" then
		call(turned)
	elseif event.kind == "swipe" then
		local down = scroll(-event.dy)
		move(Vector2.new(-event.dx, if down then 0 else -event.dy))
	end
end

-- Touches come without the bar at the top and the notch, our screens with them.
local function place(input: InputObject): Vector2
	return Vector2.new(input.Position.X, input.Position.Y) - gui.AbsolutePosition
end

-- Backspace goes back and Enter presses the light button, as long as there is a menu
-- and nobody types.
local function keyboard()
	UserInputService.TextBoxFocusReleased:Connect(function()
		typed = os.clock()
	end)
	UserInputService.InputBegan:Connect(function(input, used)
		if
			used
			or UserInputService:GetFocusedTextBox()
			or os.clock() - typed < 0.3
			or resting
			or not (always or Input.inMenu())
		then
			return
		elseif input.KeyCode == Enum.KeyCode.Backspace then
			call(back)
		elseif input.KeyCode == Enum.KeyCode.Return or input.KeyCode == Enum.KeyCode.KeypadEnter then
			call(confirmed)
		end
	end)
end

local function touches()
	UserInputService.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch then
			local on = place(input)
			local event
			local first = finger == nil
			finger, event = Touch.down(finger, input, on.X, on.Y, os.clock())
			if first then
				at = on
			end
			act(event)
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		local now = finger
		if now and input.UserInputType == Enum.UserInputType.Touch then
			local on = place(input)
			local event = Touch.move(now, input, on.X, on.Y)
			at = Vector2.new(now.x, now.y)
			act(event)
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		local now = finger
		if now and input.UserInputType == Enum.UserInputType.Touch then
			local still, event = Touch.up(now, input)
			act(event) -- while the finger still counts as there
			finger = still
		end
	end)
end

local function mouse()
	UserInputService.InputBegan:Connect(function(input, used)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			press(false, "mouse", used)
		elseif input.UserInputType == Enum.UserInputType.MouseButton2 then
			press(true, "mouse", used)
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			call(released)
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseWheel then
			scroll(-input.Position.Z * WHEEL)
		end
	end)
end

local function stick(input: InputObject): Vector2
	local push = Vector2.new(input.Position.X, -input.Position.Y)
	return if push.Magnitude < SLOW then Vector2.zero else push * push.Magnitude
end

local function button(_: string, state: Enum.UserInputState, input: InputObject): Enum.ContextActionResult
	local key = input.KeyCode
	local begun = state == Enum.UserInputState.Begin
	if key == Enum.KeyCode.Thumbstick1 then
		left = stick(input)
	elseif key == Enum.KeyCode.Thumbstick2 then
		right = stick(input)
	elseif key == Enum.KeyCode.ButtonA then
		if begun then
			press(false, "pad", false)
		else
			call(released)
		end
	elseif begun and key == Enum.KeyCode.ButtonX then
		press(true, "pad", false)
	elseif begun and key == Enum.KeyCode.ButtonY then
		call(turned)
	elseif begun and key == Enum.KeyCode.ButtonB then
		call(back)
	elseif begun and (key == Enum.KeyCode.ButtonL2 or key == Enum.KeyCode.ButtonR2) then
		for _, callback in flipped do
			callback(if key == Enum.KeyCode.ButtonL2 then -1 else 1)
		end
	end
	return Enum.ContextActionResult.Sink -- or the soldier walks and jumps along
end

local function wake(on: boolean)
	active = on
	cursor.Visible = on
	left, right = Vector2.zero, Vector2.zero
	if on then
		at = gui.AbsoluteSize / 2
		ContextActionService:BindActionAtPriority(
			ACTION,
			button,
			false,
			Enum.ContextActionPriority.High.Value + 100,
			Enum.KeyCode.Thumbstick1,
			Enum.KeyCode.Thumbstick2,
			Enum.KeyCode.ButtonA,
			Enum.KeyCode.ButtonB,
			Enum.KeyCode.ButtonX,
			Enum.KeyCode.ButtonY,
			Enum.KeyCode.ButtonL2,
			Enum.KeyCode.ButtonR2
		)
	else
		ContextActionService:UnbindAction(ACTION)
	end
end

local function step(dt: number)
	local now = finger
	if now then
		act(Touch.step(now, os.clock()))
	end
	local wanted = Input.device() == "pad" and not resting and (always or Input.inMenu())
	if wanted ~= active then
		wake(wanted)
	end
	if not active then
		return
	end
	local size = gui.AbsoluteSize
	local by = left * SPEED * size.Y * dt * (if sticky > 0 then STICKS else 1)
	sticky = math.max(0, sticky - 1)
	local to = at + by
	at = Vector2.new(math.clamp(to.X, 0, size.X - 1), math.clamp(to.Y, 0, size.Y - 1))
	-- Pushing against the edge moves a page that is bigger than the screen.
	if to ~= at then
		move(to - at)
	end
	if right ~= Vector2.zero then
		local turn = right * SCROLL * dt
		if scroll(turn.Y) then
			turn = Vector2.new(turn.X, 0)
		end
		move(turn)
	end
	cursor.Position = UDim2.fromOffset(at.X, at.Y)
end

local function colour(c: Style.Colour): Color3
	return Color3.fromRGB(c[1], c[2], c[3])
end

function Pointer.start()
	gui = Own.screen("Pointer", 100)
	cursor = Instance.new("Frame")
	cursor.AnchorPoint = Vector2.new(0.5, 0.5)
	cursor.Size = UDim2.fromOffset(18, 18)
	cursor.BackgroundColor3 = colour(Style.accentHigh)
	cursor.BackgroundTransparency = 0.35
	cursor.Visible = false
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = cursor
	local edge = Instance.new("UIStroke")
	edge.Color = colour(Style.back)
	edge.Thickness = 2
	edge.Parent = cursor
	cursor.Parent = gui
	touches()
	mouse()
	keyboard()
	RunService.RenderStepped:Connect(step)
end

return Pointer
