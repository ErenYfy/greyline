--!strict
-- The uniform page of the lobby. Wear/UniformLayout decides what it looks like.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage.Shared.Net)
local Sheet = require(ReplicatedStorage.Shared.Menu.Sheet)
local UniformLayout = require(ReplicatedStorage.Shared.Wear.UniformLayout)
local Uniforms = require(ReplicatedStorage.Shared.Wear.Uniforms)

local UniformScreen = {}

local picked = Uniforms.DEFAULT

function UniformScreen.solve(width: number, height: number): Sheet.Sheet
	return UniformLayout.solve(picked, width, height)
end

function UniformScreen.click(action: Sheet.Action)
	if action.name == "pick" then
		Net.event("Uniform"):FireServer(action.arg)
	end
end

function UniformScreen.start()
	Net.event("Uniform").OnClientEvent:Connect(function(id: string)
		picked = id
	end)
end

return UniformScreen
