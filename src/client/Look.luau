--!strict
-- Tells the server how far up or down the player looks, so others see it.
local RunService = game:GetService("RunService")

local Net = require(game:GetService("ReplicatedStorage").Shared.Net)

local Look = {}

local EVERY = 0.12
local CHANGE = 2 -- degrees

function Look.start()
	local sent, waited = 0, 0
	RunService.Heartbeat:Connect(function(dt)
		waited += dt
		local camera = workspace.CurrentCamera
		if waited < EVERY or camera == nil then
			return
		end
		waited = 0
		local pitch = math.deg(math.asin(math.clamp(camera.CFrame.LookVector.Y, -1, 1)))
		if math.abs(pitch - sent) >= CHANGE then
			sent = pitch
			Net.event("Look"):FireServer(pitch)
		end
	end)
end

return Look
