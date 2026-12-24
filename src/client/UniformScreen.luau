--!strict
-- Lets you pick your uniform in the lobby (Wear/UniformLayout).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Input = require("./Input")
local Net = require(ReplicatedStorage.Shared.Net)
local Sheet = require(ReplicatedStorage.Shared.Menu.Sheet)
local SheetView = require("./SheetView")
local UniformLayout = require(ReplicatedStorage.Shared.Wear.UniformLayout)
local Uniforms = require(ReplicatedStorage.Shared.Wear.Uniforms)

local UniformScreen = {}

local gui: ScreenGui
local view: SheetView.SheetView
local sheet: Sheet.Sheet = {}
local picked = Uniforms.DEFAULT

local function draw()
	if not gui.Enabled then
		return
	end
	local size = gui.AbsoluteSize
	local at = UserInputService:GetMouseLocation()
	sheet = UniformLayout.solve(picked, size.X, size.Y)
	local _, hover = Sheet.at(sheet, at.X, at.Y)
	view:draw(sheet, hover)
end

function UniformScreen.open()
	gui.Enabled = true
	Input.setMenu(true)
	draw()
end

function UniformScreen.start()
	gui = Instance.new("ScreenGui")
	gui.Name = "Uniform"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 5
	gui.Enabled = false
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	view = SheetView.new(gui)
	Net.event("Uniform").OnClientEvent:Connect(function(id: string)
		picked = id
		draw()
	end)
	Input.onPressed("inventory", function()
		gui.Enabled = false -- the stash opens instead
	end)
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(draw)
	UserInputService.InputChanged:Connect(draw)
	UserInputService.InputBegan:Connect(function(input)
		local press = input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		if not gui.Enabled or not press then
			return
		end
		local at = UserInputService:GetMouseLocation()
		local action = Sheet.at(sheet, at.X, at.Y)
		if action and action.name == "pick" then
			Net.event("Uniform"):FireServer(action.arg)
		elseif action and action.name == "close" then
			gui.Enabled = false
			-- After this click, or the lobby below would take it too.
			task.defer(Input.setMenu, false)
		end
	end)
end

return UniformScreen
