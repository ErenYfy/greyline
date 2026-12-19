--!strict
-- Raid client: wires input, HUD, weapon and inventory together.
-- Controls: WASD move, Shift sprint, LMB fire, RMB aim, R reload, T check mag,
-- 1/2 primary/sidearm, Tab inventory, X time and extracts, E interact.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")

local InventoryScreen = require(ReplicatedStorage.Client.InventoryScreen)
local Toast = require(ReplicatedStorage.Client.Toast)
local Net = require(ReplicatedStorage.Shared.Net)
local Hud = require(script.Parent.Hud)
local WeaponController = require(script.Parent.WeaponController)

local player = Players.LocalPlayer

local WALK_SPEED = 12
local SPRINT_SPEED = 18

local gui = Hud.mount()
Toast.mount(gui)
local inventory = InventoryScreen.new(gui, "Search a crate or body to loot it.")
local finished = false

local function setInventoryOpen(open: boolean)
	if finished then
		open = false
	end
	inventory:setVisible(open)
	WeaponController.setEnabled(not open)
	if not open then
		Net.send("CloseContainer")
		inventory:setSide(nil)
	end
end

WeaponController.start()

Net.on("InventoryUpdated", function(view)
	inventory:setInventory(view)
end)
Net.on("ContainerOpened", function(id: string, title: string, grid)
	inventory:setSide({ id = `world:{id}`, title = string.upper(title), grid = grid })
	if not inventory:isVisible() then
		setInventoryOpen(true)
	end
end)
Net.on("ContainerClosed", function()
	inventory:setSide(nil)
end)
Net.on("WeaponState", function(state)
	local wasReloading = WeaponController.getState().reloading
	WeaponController.setState(state)
	if state.reloading then
		Hud.showMag(0, state.magSize, nil, true)
	elseif wasReloading then
		Hud.showMag(state.loaded, state.magSize, state.reserve, false)
	end
end)
Net.on("ShotFired", WeaponController.onShotFired)
Net.on("RaidInfo", Hud.setRaidInfo)
Net.on("ExtractProgress", Hud.setExtract)
Net.on("Notify", function(text: string)
	Toast.show(text, 5)
end)
Net.on("RaidResult", function(result)
	finished = true
	setInventoryOpen(false)
	WeaponController.destroy()
	Hud.showResult(result.result, result.detail, function()
		Net.request("ReturnToHideout")
	end)
end)

-- Tab is the inventory key, so the default player list (also on Tab) is turned off.
-- It would show who is in the raid, which an extraction shooter keeps hidden.
pcall(function()
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, false)
end)

UserInputService.InputBegan:Connect(function(input, processed)
	-- Tab is handled even when Roblox marks it processed (core UI listens to it too).
	if input.KeyCode == Enum.KeyCode.Tab then
		setInventoryOpen(not inventory:isVisible())
		return
	end
	if processed then
		return
	end
	if input.KeyCode == Enum.KeyCode.Escape and inventory:isVisible() then
		setInventoryOpen(false)
	elseif input.KeyCode == Enum.KeyCode.X then
		-- Not O: the default camera uses I/O for zoom and swallows them.
		Hud.showInfo()
	elseif input.KeyCode == Enum.KeyCode.T then
		local s = WeaponController.getState()
		Hud.showMag(s.loaded, s.magSize, s.reserve, s.reloading)
	end
end)

-- Sprint while Shift is held (server-side speed checks arrive with anti-cheat hardening).
local function sprint(_name: string, inputState: Enum.UserInputState): Enum.ContextActionResult
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.WalkSpeed = if inputState == Enum.UserInputState.Begin then SPRINT_SPEED else WALK_SPEED
	end
	return Enum.ContextActionResult.Pass
end
ContextActionService:BindAction("Sprint", sprint, false, Enum.KeyCode.LeftShift)

player.CharacterAdded:Connect(function(character)
	local humanoid = character:WaitForChild("Humanoid") :: Humanoid
	humanoid.WalkSpeed = WALK_SPEED
	local last = humanoid.Health
	humanoid.HealthChanged:Connect(function(health)
		if health < last then
			Hud.hurt(health / humanoid.MaxHealth)
		end
		last = health
	end)
end)

local view = Net.request("GetInventory")
if view ~= nil then
	inventory:setInventory(view)
end
