--!strict
-- The screen on the way between the hideout and a raid: the loading screen of
-- the next place, already up. Roblox shows it from the moment a teleport starts.
local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local TeleportService = game:GetService("TeleportService")

local Leaving = {}

local function set()
	local screen = require(ReplicatedFirst:WaitForChild("First").Screen).new()
	local camera = workspace.CurrentCamera
	local size = if camera then camera.ViewportSize else Vector2.new(1920, 1080)
	screen:draw({
		width = size.X,
		height = size.Y,
		place = if ReplicatedFirst:GetAttribute("Place") == "raid" then "hideout" else "raid",
		travel = true,
		passed = 0,
		step = "Connecting",
		share = 0,
		tip = math.random(1, 100),
		skip = false,
	})
	TeleportService:SetTeleportGui(screen.gui :: any)
end

function Leaving.start()
	set()
	local camera = workspace.CurrentCamera
	if camera then
		camera:GetPropertyChangedSignal("ViewportSize"):Connect(set)
	end
	-- It is used up by a try, also by one that fails.
	Players.LocalPlayer.OnTeleport:Connect(function(state)
		if state == Enum.TeleportState.Failed then
			set()
		end
	end)
end

return Leaving
