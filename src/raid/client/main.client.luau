--!strict
-- Raid client: wires input, HUD, weapon and inventory together.
-- Controls: WASD move, Shift sprint (intent only, the server sets speed),
-- LMB fire, RMB aim, R reload, T check weapon, 1/2 primary/sidearm,
-- 4-9 quick slots (press the same key again to cancel what it started),
-- Backspace cancel the current action, Tab inventory, X time and extracts.

local ContextActionService = game:GetService("ContextActionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")

local ActionBar = require(ReplicatedStorage.Client.ActionBar)
local HealthView = require(ReplicatedStorage.Client.HealthView)
local InventoryScreen = require(ReplicatedStorage.Client.InventoryScreen)
local ItemInfo = require(ReplicatedStorage.Client.ItemInfo)
local Toast = require(ReplicatedStorage.Client.Toast)
local Net = require(ReplicatedStorage.Shared.Net)
local Hud = require(script.Parent.Hud)
local ScreenEffects = require(script.Parent.ScreenEffects)
local StatusHud = require(script.Parent.StatusHud)
local WeaponController = require(script.Parent.WeaponController)

type CheckInfo = {
	magDefId: string?,
	approx: string?,
	chambered: boolean,
	chamberedAmmo: string?,
}

local gui = Hud.mount()
StatusHud.mount(gui)
ScreenEffects.mount(gui)
ActionBar.mount(gui)
Toast.mount(gui)
local inventory = InventoryScreen.new(gui, "Search a crate or body to loot it.")
local finished = false

-- Quick slot that started the current action, so a second press cancels it.
local lastQuickKey: string? = nil
local lastQuickTime = 0
local actionKey: string? = nil
local healthFraction = 1

local function setInventoryOpen(open: boolean)
	if finished then
		open = false
	end
	inventory:setVisible(open)
	StatusHud.setInventoryOpen(open)
	WeaponController.setEnabled(not open)
	if not open then
		Net.send("CloseContainer")
		inventory:setSide(nil)
	end
end

WeaponController.start()

Net.on("InventoryUpdated", function(view)
	inventory:setInventory(view)
	StatusHud.setInventory(view)
end)
Net.on("ContainerOpened", function(id: string, title: string, grid)
	-- Unsearched items come as footprint-only placeholders in grid.hidden.
	inventory:setSide({ id = `world:{id}`, title = string.upper(title), grid = grid, hidden = grid.hidden })
	if not inventory:isVisible() then
		setInventoryOpen(true)
	end
end)
Net.on("ContainerClosed", function()
	inventory:setSide(nil)
end)
Net.on("SearchProgress", function(id: string, revealed: number, total: number)
	inventory:setSearch(id, revealed, total)
end)
Net.on("WeaponState", function(state)
	local wasReloading = WeaponController.getState().reloading
	WeaponController.setState(state)
	if state.reloading and not wasReloading then
		Hud.showWeaponText("Reloading...")
	end
end)
Net.on("ShotFired", WeaponController.onShotFired)
Net.on("RaidInfo", Hud.setRaidInfo)
Net.on("ExtractProgress", Hud.setExtract)
Net.on("Notify", function(text: string)
	Toast.show(text, 5)
end)
Net.on("HealthState", function(snap: HealthView.Snapshot)
	if finished then
		return
	end
	local hp, max = HealthView.total(snap)
	healthFraction = if max > 0 then hp / max else 1
	inventory:setHealth(snap)
	StatusHud.setHealth(snap)
	ScreenEffects.setHealth(snap)
	WeaponController.setSwayMultiplier(HealthView.swayMultiplier(snap))
end)
Net.on("DamageTaken", function(_part: string?, fromPosition: Vector3?)
	if finished then
		return
	end
	Hud.hurt(healthFraction)
	StatusHud.damageFrom(fromPosition)
end)
Net.on("ActionProgress", function(label: string?, seconds: number?)
	ActionBar.set(label, seconds)
	if label ~= nil and os.clock() - lastQuickTime < 1 then
		actionKey = lastQuickKey
	else
		actionKey = nil
	end
end)
Net.on("Movement", function(state: StatusHud.MovementState)
	StatusHud.setMovement(state)
	inventory:setMovement(state)
end)
Net.on("RaidResult", function(result)
	finished = true
	setInventoryOpen(false)
	ActionBar.set(nil)
	WeaponController.destroy()
	StatusHud.clear()
	ScreenEffects.destroy()
	Hud.showResult(result.result, result.detail, function()
		Net.request("ReturnToHideout")
	end)
end)

-- Tab is the inventory key, so the default player list (also on Tab) is turned off.
-- It would show who is in the raid, which an extraction shooter keeps hidden.
-- The default tool hotbar is off too: number keys belong to equip and quick slots.
pcall(function()
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, false)
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
	-- Health lives in our own body panel; the stock bar would give away exact HP.
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Health, false)
end)

local function checkWeapon()
	task.spawn(function()
		local info = Net.request("CheckWeapon") :: CheckInfo?
		if info == nil then
			Hud.showWeaponText("No weapon in hands")
			return
		end
		local chamber = if info.chambered then "round chambered" else "chamber empty"
		if info.magDefId == nil then
			Hud.showWeaponText(`No magazine  ·  {chamber}`)
		else
			Hud.showWeaponText(`{ItemInfo.approxText(info.approx)}  ·  {chamber}`)
		end
	end)
end

UserInputService.InputBegan:Connect(function(input, processed)
	-- Tab is handled even when Roblox marks it processed (core UI listens to it too).
	if input.KeyCode == Enum.KeyCode.Tab then
		setInventoryOpen(not inventory:isVisible())
		return
	end
	if processed or finished then
		return
	end
	local key = InventoryScreen.QUICK_KEYS[input.KeyCode]
	if input.KeyCode == Enum.KeyCode.Escape and inventory:isVisible() then
		setInventoryOpen(false)
	elseif input.KeyCode == ActionBar.CANCEL_KEY then
		if ActionBar.isActive() then
			Net.send("CancelAction")
		end
	elseif key ~= nil then
		-- With the inventory open, 4-9 binds the hovered item instead.
		if inventory:isVisible() then
			return
		end
		StatusHud.showQuickSlots(key)
		if ActionBar.isActive() and actionKey == key then
			Net.send("CancelAction")
		else
			lastQuickKey = key
			lastQuickTime = os.clock()
			Net.send("UseQuickSlot", key)
		end
	elseif inventory:isVisible() then
		return
	elseif input.KeyCode == Enum.KeyCode.X then
		-- Not O: the default camera uses I/O for zoom and swallows them.
		Hud.showInfo()
	elseif input.KeyCode == Enum.KeyCode.T then
		checkWeapon()
	end
end)

-- Shift sends the intent to sprint; the server decides speed and stamina.
local sprinting = false
local function setSprinting(on: boolean)
	if on ~= sprinting then
		sprinting = on
		Net.send("Sprinting", on)
	end
end
local function sprint(_name: string, inputState: Enum.UserInputState): Enum.ContextActionResult
	setSprinting(inputState == Enum.UserInputState.Begin)
	return Enum.ContextActionResult.Pass
end
ContextActionService:BindAction("Sprint", sprint, false, Enum.KeyCode.LeftShift)
UserInputService.WindowFocusReleased:Connect(function()
	setSprinting(false)
end)

local view = Net.request("GetInventory")
if view ~= nil then
	inventory:setInventory(view)
	StatusHud.setInventory(view)
end
