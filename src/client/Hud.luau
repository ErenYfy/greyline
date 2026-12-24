--!strict
-- The little text there is, bottom right: how full the magazine is, for a moment
-- after looking, and the fire mode when it changes. Never a running count.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")

local Check = require(ReplicatedStorage.Shared.Guns.Check)
local GunController = require("./GunController")
local GunState = require(ReplicatedStorage.Shared.Guns.GunState)

local Hud = {}

local MODE_TEXT = { safe = "Safe", semi = "Semi", auto = "Auto" }
local MODE_SHOWN = 1.6 -- seconds

local function label(parent: Instance, position: UDim2, size: number, colour: Color3): TextLabel
	local text = Instance.new("TextLabel")
	text.AnchorPoint = Vector2.new(1, 1)
	text.Position = position
	text.Size = UDim2.fromOffset(360, size + 6)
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
	local lastGun: string?, lastMode, changedAt = nil, 0, -10
	RunService.Heartbeat:Connect(function()
		local gun, state = GunController.current()
		if gun and state then
			if gun.id ~= lastGun or state.mode ~= lastMode then
				lastGun, lastMode, changedAt = gun.id, state.mode, os.clock()
			end
			local fire = MODE_TEXT[GunState.fireMode(gun, state)]
			if GunController.knows() then
				local spares = if gun.inside then `{state.loose} rounds` else Check.spares(#state.spares)
				rounds.Text = Check.magazine(state.mag, gun.magSize)
				mode.Text = `{Check.chamber(state.chambered)}  ·  {spares}  ·  {fire}`
			else
				rounds.Text = ""
				mode.Text = if os.clock() - changedAt < MODE_SHOWN then fire else ""
			end
		else
			rounds.Text, mode.Text = "", ""
			lastGun = nil
		end
	end)
end

return Hud
