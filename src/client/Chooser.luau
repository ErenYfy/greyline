--!strict
-- A short list for the controller, at the left edge: up and down go through it, right
-- takes what is lit, left closes it. Walking and looking go on as usual.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local CalloutLayout = require(ReplicatedStorage.Shared.Menu.CalloutLayout)
local Dusk = require("./Dusk")
local Input = require("./Input")
local MenuSounds = require("./MenuSounds")
local Own = require("./Own")
local SheetView = require("./SheetView")

local Chooser = {}

local STAY = 6 -- seconds it waits after the last press

local lines: { string } = {}
local chosen = 1
local closesAt = 0
local ready = false
local take: ((number) -> ())? = nil

local function close()
	if take then
		take = nil
		Input.grab(nil)
	end
end

local function key(name: string): boolean
	local done = take
	if done == nil or string.sub(name, 1, 4) ~= "DPad" then
		return false
	end
	closesAt = os.clock() + STAY
	if name == "DPadUp" or name == "DPadDown" then
		chosen = (chosen - 1 + (if name == "DPadUp" then -1 else 1)) % #lines + 1
		MenuSounds.play("menu/hover")
	else
		close()
		if name == "DPadRight" then
			MenuSounds.play("menu/click")
			done(chosen)
		end
	end
	return true
end

-- Opens it, or closes it when it's open.
function Chooser.open(list: { string }, taken: (number) -> ())
	if take then
		close()
		return
	elseif not ready then
		return -- nothing of it is used at home
	end
	lines, chosen, take, closesAt = list, 1, taken, os.clock() + STAY
	Input.grab(key)
end

function Chooser.start()
	ready = true
	local view = SheetView.new(Own.screen("Chooser", 2))
	RunService.RenderStepped:Connect(function()
		if take and (os.clock() > closesAt or Input.inMenu() or Input.over()) then
			close()
		end
		local camera = workspace.CurrentCamera
		if take and camera then
			view:draw(Dusk.dim(CalloutLayout.choose(lines, chosen, camera.ViewportSize.Y)))
		else
			view:draw({})
		end
	end)
end

return Chooser
