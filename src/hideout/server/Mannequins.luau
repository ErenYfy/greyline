--!strict
-- Nobody walks in the lobby, so a dressed soldier for each player stands in
-- ReplicatedStorage.Mannequins under their user id. Their stash screen shows a
-- copy of it (client/Mirror), and their squad sees it beside its own (client/MenuPlace).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Characters = require(ServerScriptService.Common.Characters)
local Guns = require(ReplicatedStorage.Shared.Guns)
local Items = require(ReplicatedStorage.Shared.Items)
local Rig = require(ServerScriptService.Common.Rig)
local Saves = require(ServerScriptService.Common.Saves)
local Soldiers = require(ServerScriptService.Common.Soldiers)
local Uniforms = require(ServerScriptService.Common.Uniforms)
local Wear = require(ServerScriptService.Common.Wear)
local Written = require(ReplicatedStorage.Shared.Gunsmith.Written)

local Mannequins = {}

local OFTEN = 0.25 -- seconds between looks at what they have on
local AWAY = CFrame.new(0, 500, 0)

local models: { [Player]: Model } = {}
local folder = Instance.new("Folder")
folder.Name = "Mannequins"

-- For their squad: you see your own from what you carry.
local function arm(model: Model, person: Items.Item)
	local worn: { [string]: Items.Item } = person.parts or {}
	local text: string? = nil
	for _, slot in Written.HELD do
		local item = worn[slot]
		if item and Guns.get(item.id) then
			text = Written.write(item)
			break
		end
	end
	if model:GetAttribute("Gun") ~= text then
		model:SetAttribute("Gun", text)
	end
end

local function dress(player: Player)
	local model, data = models[player], Saves.data(player)
	if model and data and data.person then
		Wear.follow(model, data.person, Uniforms.of(player), Soldiers.look(player))
		Wear.swing(model, "VisorDown", false) -- so you see the face
		arm(model, data.person)
	end
end

local function make(player: Player)
	if models[player] then
		return
	end
	local model = Rig.new(Characters.look())
	if player.Parent == nil or models[player] then
		model:Destroy()
		return
	end
	model.Name = tostring(player.UserId)
	-- Joints only put a body together in the world, and only parts that are free.
	local root = model:FindFirstChild("HumanoidRootPart") :: BasePart
	root.Anchored = true
	model:PivotTo(AWAY)
	model.Parent = workspace
	task.wait()
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = true
		end
	end
	if player.Parent == nil then
		model:Destroy()
		return
	end
	model.Parent = folder
	models[player] = model
	dress(player)
end

function Mannequins.start()
	folder.Parent = ReplicatedStorage
	Saves.onLoaded(make)
	Players.PlayerRemoving:Connect(function(player)
		local model = models[player]
		models[player] = nil
		if model then
			model:Destroy()
		end
	end)
	task.spawn(function()
		while true do
			task.wait(OFTEN)
			for player in models do
				dress(player)
			end
		end
	end)
end

return Mannequins
