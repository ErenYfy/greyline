--!strict
-- Key bindings in one place. Held actions are read every frame, pressed ones
-- call back once. Keys typed into a text box or used by a menu are ignored.
local UserInputService = game:GetService("UserInputService")

export type Action = "fire" | "aim" | "reload" | "mode" | "sprint" | "crouch" | "heal"

local BINDINGS: { [Action]: { EnumItem } } = {
	fire = { Enum.UserInputType.MouseButton1, Enum.KeyCode.ButtonR2 },
	aim = { Enum.UserInputType.MouseButton2, Enum.KeyCode.ButtonL2 },
	reload = { Enum.KeyCode.R, Enum.KeyCode.ButtonX },
	mode = { Enum.KeyCode.B, Enum.KeyCode.DPadLeft },
	sprint = { Enum.KeyCode.LeftShift, Enum.KeyCode.ButtonL3 },
	crouch = { Enum.KeyCode.C, Enum.KeyCode.LeftControl, Enum.KeyCode.ButtonB },
	heal = { Enum.KeyCode.H, Enum.KeyCode.DPadUp },
}

local Input = {}

local held: { [Action]: boolean } = {}
local pressed: { [Action]: { () -> () } } = {}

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
		if action == nil or processed then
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
