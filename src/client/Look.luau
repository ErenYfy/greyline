--!strict
-- Tells the server how far up or down the player looks, so others see it, and
-- turns the view the right way when they start somewhere.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Net = require(game:GetService("ReplicatedStorage").Shared.Net)

local Look = {}

local EVERY = 0.12
local CHANGE = 2 -- degrees
local SETTLE = 4 -- frames the camera needs to get to its new body
local PATIENCE = 10 -- seconds until the server has put it in its place

-- The camera stays as it was when a new body comes, and in first person the body
-- turns with it: without this everybody would start looking north.
local function face(character: Model)
	local steps, gone = 0, os.clock() + PATIENCE
	local connection: RBXScriptConnection
	connection = RunService.PreRender:Connect(function()
		local facing, camera = character:GetAttribute("Facing"), workspace.CurrentCamera
		if typeof(facing) == "Vector3" and camera then
			camera.CFrame = CFrame.lookAlong(camera.CFrame.Position, facing)
			steps += 1
		end
		if steps >= SETTLE or os.clock() > gone then
			connection:Disconnect()
		end
	end)
end

function Look.start()
	local player = Players.LocalPlayer
	player.CharacterAdded:Connect(face)
	if player.Character then
		face(player.Character)
	end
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
