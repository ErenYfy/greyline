--!strict
-- The loading screen. Roblox sends ReplicatedFirst before everything else, so
-- keep this folder small. The rest of the game says how far it is through
-- attributes on ReplicatedFirst (client/Arriving): Step in words, Share from 0
-- to 1, and Ready.
local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local RunService = game:GetService("RunService")
local TeleportService = game:GetService("TeleportService")
local UserInputService = game:GetService("UserInputService")

local Screen = require(script:WaitForChild("Screen")) :: any

local SKIP = 12 -- seconds before one can go on without waiting
local FADE = 0.7
local TIP = 7 -- seconds
local SPEED = 6 -- how fast the bar catches up with what is done

local player = Players.LocalPlayer
local screen = Screen.new()
local since = os.clock()
local tip = math.random(1, 100)
local shown, skipped = 0, false

local function can(): boolean
	return os.clock() - since > SKIP and game:IsLoaded() and ReplicatedFirst:GetAttribute("Step") ~= nil
end

local function draw(dt: number)
	local share = ReplicatedFirst:GetAttribute("Share")
	local step = ReplicatedFirst:GetAttribute("Step")
	local goal = if type(share) == "number" then share else 0
	shown += (goal - shown) * math.min(1, dt * SPEED)
	if goal - shown < 0.005 then
		shown = goal
	end
	local news = ReplicatedFirst:GetAttribute("News")
	local size = screen.gui.AbsoluteSize
	screen:draw({
		width = size.X,
		height = size.Y,
		place = ReplicatedFirst:GetAttribute("Place"),
		step = if type(step) == "string" then step else "Connecting",
		share = shown,
		passed = os.clock() - since,
		tip = tip + (os.clock() - since) // TIP,
		skip = can(),
		news = if type(news) == "string" then news else nil,
	})
end

-- The same screen came along from the other place.
local arriving = TeleportService:GetArrivingTeleportGui()
local before = arriving and arriving:GetAttribute("Tip")
tip = if type(before) == "number" then before else tip
screen.gui.Parent = player:WaitForChild("PlayerGui")
draw(0)
ReplicatedFirst:RemoveDefaultLoadingScreen()
if arriving then
	arriving:Destroy()
end

local pressed = UserInputService.InputBegan:Connect(function(input)
	local kind = input.UserInputType
	local moved = kind == Enum.UserInputType.MouseMovement or kind == Enum.UserInputType.Focus
	skipped = skipped or (can() and not moved)
end)
while ReplicatedFirst:GetAttribute("Ready") ~= true and not skipped do
	draw(RunService.RenderStepped:Wait())
end
pressed:Disconnect()
local gone = 0
while gone < 1 do
	local dt = RunService.RenderStepped:Wait()
	gone = math.min(1, gone + dt / FADE)
	draw(dt)
	screen:fade(gone)
end
screen.gui:Destroy()
