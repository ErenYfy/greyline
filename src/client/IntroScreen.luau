--!strict
-- Shows the introduction (Shared/Intro): a page in the lobby the first time, and
-- the hints in a raid.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Input = require("./Input")
local Intro = require(ReplicatedStorage.Shared.Intro)
local Net = require(ReplicatedStorage.Shared.Net)
local Settings = require("./Settings")

local IntroScreen = {}

IntroScreen.solve = Intro.solve

function IntroScreen.click() end

-- The lobby opens it by itself until it was read.
function IntroScreen.wanted(): boolean
	return Settings.loaded() and not Settings.get().cards
end

function IntroScreen.close()
	Settings.change("cards", true)
end

-- The hints of a raid.
function IntroScreen.start()
	local gui = Instance.new("ScreenGui")
	gui.Name = "Hints"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	local label = Instance.new("TextLabel")
	label.AnchorPoint = Vector2.new(0.5, 0)
	label.Position = UDim2.fromScale(0.5, 0.86)
	label.Size = UDim2.fromOffset(700, 24)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamMedium
	label.TextSize = 16
	label.TextColor3 = Color3.fromRGB(232, 228, 214)
	label.TextStrokeTransparency = 0.6
	label.Text = ""
	label.Parent = gui

	local did: { [string]: boolean } = {}
	for _, hint in Intro.HINTS do
		for _, action in hint.by do
			Input.onPressed(action :: any, function()
				did[action] = true
			end)
		end
	end
	local running = false
	local state: Intro.State? = nil
	Net.event("RaidState").OnClientEvent:Connect(function(raid: any)
		running = raid.phase == "running"
	end)
	Net.event("RaidResult").OnClientEvent:Connect(function()
		running = false
	end)
	RunService.Heartbeat:Connect(function(dt)
		local character = Players.LocalPlayer.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local alive = humanoid ~= nil and humanoid.Health > 0
		local text: string? = nil
		if running and alive and Settings.loaded() then
			local now = state or Intro.new(Settings.get().hints)
			state = now
			local over = false
			-- Opening the gear counts, but nothing else moves on behind a menu.
			text, over = Intro.step(now, if Input.inMenu() then 0 else dt, did)
			if over then
				Settings.change("hints", now.at - 1)
			end
		elseif not running then
			state = nil
		end
		table.clear(did)
		label.Text = if text and not Input.inMenu() then Input.show(text) else ""
	end)
end

return IntroScreen
