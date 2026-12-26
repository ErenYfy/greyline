--!strict
-- The uniform page of the lobby. Wear/UniformLayout decides what it looks like.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local InventoryClient = require("./InventoryClient")
local Money = require(ReplicatedStorage.Shared.Economy.Money)
local Net = require(ReplicatedStorage.Shared.Net)
local Set = require(ReplicatedStorage.Shared.Menu.Set)
local Sheet = require(ReplicatedStorage.Shared.Menu.Sheet)
local UniformLayout = require(ReplicatedStorage.Shared.Wear.UniformLayout)
local Uniforms = require(ReplicatedStorage.Shared.Wear.Uniforms)

local UniformScreen = {}

local picked = Uniforms.DEFAULT

function UniformScreen.solve(width: number, height: number, notes: { [string]: string }): Sheet.Sheet
	local stash = InventoryClient.stash()
	return UniformLayout.solve(picked, width, height, stash and Money.has(stash), notes)
end

function UniformScreen.soldier(): Set.Shot?
	return Set.WORN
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
