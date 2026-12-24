--!strict
-- Key bindings in one place. Held actions are read every frame, pressed ones
-- call back once. Keys typed into a text box or used by a menu are ignored.
local UserInputService = game:GetService("UserInputService")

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
	| "nightVision"
	| "visor"
	| "quick4"
	| "quick5"
	| "quick6"
	| "quick7"
	| "quick8"
	| "quick9"

local BINDINGS: { [Action]: { EnumItem } } = {
	fire = { Enum.UserInputType.MouseButton1, Enum.KeyCode.ButtonR2 },
	aim = { Enum.UserInputType.MouseButton2, Enum.KeyCode.ButtonL2 },
	reload = { Enum.KeyCode.R, Enum.KeyCode.ButtonX },
	mode = { Enum.KeyCode.B, Enum.KeyCode.DPadLeft },
	sprint = { Enum.KeyCode.LeftShift, Enum.KeyCode.ButtonL3 },
	inventory = { Enum.KeyCode.Tab, Enum.KeyCode.ButtonSelect },
	interact = { Enum.KeyCode.F, Enum.KeyCode.ButtonY },
	leave = { Enum.KeyCode.Backspace }, -- walking in the hideout
	crouch = { Enum.KeyCode.C, Enum.KeyCode.LeftControl, Enum.KeyCode.ButtonB },
	prone = { Enum.KeyCode.Z },
	leanLeft = { Enum.KeyCode.Q },
	leanRight = { Enum.KeyCode.E },
	aside = { Enum.KeyCode.LeftAlt },
	point = { Enum.UserInputType.MouseButton3 },
	callHelp = { Enum.KeyCode.Y },
	callCome = { Enum.KeyCode.U },
	check = { Enum.KeyCode.X },
	heal = { Enum.KeyCode.H, Enum.KeyCode.DPadUp },
	raid = { Enum.KeyCode.O },
	grenade = { Enum.KeyCode.G, Enum.KeyCode.ButtonR1 },
	nextGrenade = { Enum.KeyCode.T, Enum.KeyCode.DPadRight },
	melee = { Enum.KeyCode.V, Enum.KeyCode.ButtonR3 },
	primary = { Enum.KeyCode.One },
	secondary = { Enum.KeyCode.Two },
	holster = { Enum.KeyCode.Three },
	lamps = { Enum.KeyCode.L },
	nightVision = { Enum.KeyCode.N },
	visor = { Enum.KeyCode.J },
	nextGun = { Enum.KeyCode.DPadDown },
	quick4 = { Enum.KeyCode.Four },
	quick5 = { Enum.KeyCode.Five },
	quick6 = { Enum.KeyCode.Six },
	quick7 = { Enum.KeyCode.Seven },
	quick8 = { Enum.KeyCode.Eight },
	quick9 = { Enum.KeyCode.Nine },
}

local Input = {}

local held: { [Action]: boolean } = {}
local pressed: { [Action]: { () -> () } } = {}

local menuOpen = false

-- While a menu is open only the key that closes it still works.
function Input.setMenu(open: boolean)
	menuOpen = open
	table.clear(held)
end

function Input.inMenu(): boolean
	return menuOpen
end

local function actionOf(input: InputObject): Action?
	for action, keys in BINDINGS do
		for _, key in keys do
			if (input.KeyCode :: EnumItem) == key or (input.UserInputType :: EnumItem) == key then
				return action
			end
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
	UserInputService.InputBegan:Connect(function(input, processed)
		local action = actionOf(input)
		if action == nil or processed or (menuOpen and action ~= "inventory") then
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
