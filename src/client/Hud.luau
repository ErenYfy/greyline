--!strict
-- The little text there is: rounds and fire mode, bottom right.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")

local GunController = require("./GunController")
local GunState = require(ReplicatedStorage.Shared.Guns.GunState)

local Hud = {}

local MODE_TEXT = { safe = "SAFE", semi = "SEMI", auto = "AUTO" }

local function label(parent: Instance, position: UDim2, size: number, colour: Color3): TextLabel
	local text = Instance.new("TextLabel")
	text.AnchorPoint = Vector2.new(1, 1)
	text.Position = position
	text.Size = UDim2.fromOffset(220, size + 6)
	text.BackgroundTransparency = 1
	text.Font = Enum.Font.GothamMedium
	text.TextSize = size
	text.TextColor3 = colour
	text.TextXAlignment = Enum.TextXAlignment.Right
	text.TextStrokeTransparency = 0.8
	text.Parent = parent
	return text
end

function Hud.start()
	local gui = Instance.new("ScreenGui")
	gui.Name = "Hud"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	local rounds = label(gui, UDim2.new(1, -28, 1, -44), 24, Color3.fromRGB(235, 235, 230))
	local mode = label(gui, UDim2.new(1, -28, 1, -26), 12, Color3.fromRGB(170, 172, 165))
	UserInputService.MouseIconEnabled = false
	for _, kind in { Enum.CoreGuiType.Backpack, Enum.CoreGuiType.Health, Enum.CoreGuiType.EmotesMenu } do
		StarterGui:SetCoreGuiEnabled(kind, false)
	end
	RunService.Heartbeat:Connect(function()
		local gun, state = GunController.current()
		if gun and state then
			rounds.Text = `{GunState.rounds(state)}`
			mode.Text = `{MODE_TEXT[GunState.fireMode(gun, state)]}  ·  {#state.spares} mags`
		else
			rounds.Text, mode.Text = "", ""
		end
	end)
end

return Hud
