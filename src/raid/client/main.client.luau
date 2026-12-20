--!strict
-- Raid client: wires input, HUD, weapon and inventory together.
-- Controls: WASD move, Shift sprint (intent only, the server sets speed),
-- LMB fire, RMB aim, R reload, T check weapon (mag check), L inspect weapon,
-- Alt+T tactical light/laser,
-- B fire mode, V fix a malfunction, C crouch, Z prone, hold Q/E lean,
-- 1/2/3 primary / slung primary / sidearm, G melee (LMB swings), 4-9 quick slots (press the same key again to cancel what
-- it started), Backspace cancel the current action, Tab inventory, X time and
-- extracts, F interact (prompts). With a med, food or drink in the hands
-- (UseAnims), LMB or Shift also cancel it.

local ContextActionService = game:GetService("ContextActionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")

local ActionBar = require(ReplicatedStorage.Client.ActionBar)
local HealthView = require(ReplicatedStorage.Client.HealthView)
local InventoryScreen = require(ReplicatedStorage.Client.InventoryScreen)
local ItemInfo = require(ReplicatedStorage.Client.ItemInfo)
local Toast = require(ReplicatedStorage.Client.Toast)
local Net = require(ReplicatedStorage.Shared.Net)
local UseAnim = require(ReplicatedStorage.Shared.UseAnim)
local Audio = require(script.Parent.Audio)
local HeadsetHearing = require(script.Parent.HeadsetHearing)
local Hud = require(script.Parent.Hud)
local MeleeController = require(script.Parent.MeleeController)
local Optics = require(script.Parent.Optics)
local ScreenEffects = require(script.Parent.ScreenEffects)
local StanceController = require(script.Parent.StanceController)
local StatusHud = require(script.Parent.StatusHud)
local BodyAnims = require(script.Parent.BodyAnims)
local Tracers = require(script.Parent.Tracers)
local UseAnims = require(script.Parent.UseAnims)
local WeaponController = require(script.Parent.WeaponController)

type CheckInfo = {
	magDefId: string?,
	approx: string?,
	chambered: boolean,
	chamberedAmmo: string?,
}

local gui = Hud.mount()
-- Sight pictures sit under every other HUD element.
Optics.mount(gui)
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

UserInputService.MouseIconEnabled = false

local function setInventoryOpen(open: boolean)
	if finished then
		open = false
	end
	inventory:setVisible(open)
	-- First person shows the crosshair, never the system cursor.
	UserInputService.MouseIconEnabled = open
	StatusHud.setInventoryOpen(open)
	WeaponController.setEnabled(not open)
	MeleeController.setEnabled(not open)
	StanceController.setEnabled(not open)
	if not open then
		Net.send("CloseContainer")
		inventory:setSide(nil)
	end
end

WeaponController.start()
MeleeController.start()
StanceController.start()
Tracers.start()
BodyAnims.start()
UseAnims.start()
Audio.start(StanceController.current)

local function isBroken(snap: HealthView.Snapshot, parts: { string }): boolean
	for _, name in parts do
		local p = snap.parts[name]
		if p ~= nil and (p.hp <= 0 or p.fracture) then
			return true
		end
	end
	return false
end

Net.on("InventoryUpdated", function(view)
	inventory:setInventory(view)
	StatusHud.setInventory(view)
	Hud.setInventory(view)
	HeadsetHearing.setInventory(view)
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
	MeleeController.setState(state.meleeId)
	Hud.setWeaponState(state)
	if state.reloading and not wasReloading then
		Hud.showWeaponText("Reloading...")
	end
	StatusHud.setMalfunction(if finished then nil else state.malfunction)
end)
Net.on("ShotFired", Tracers.onShotFired)
Net.on("BulletImpact", Tracers.onImpact)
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
	Hud.setHealth(healthFraction)
	inventory:setHealth(snap)
	StatusHud.setHealth(snap)
	ScreenEffects.setHealth(snap)
	WeaponController.setSwayMultiplier(HealthView.swayMultiplier(snap))
	WeaponController.setArmInjured(isBroken(snap, { "leftArm", "rightArm" }))
	StanceController.setLegsBroken(isBroken(snap, { "leftLeg", "rightLeg" }))
end)
Net.on("DamageTaken", function(_part: string?, fromPosition: Vector3?)
	if finished then
		return
	end
	Hud.hurt(healthFraction)
	StatusHud.damageFrom(fromPosition)
end)
Net.on("ActionProgress", function(label: string?, seconds: number?, anim: string?, prop: string?)
	ActionBar.set(label, seconds, if anim ~= nil then "BACKSPACE / LMB / SHIFT  cancel" else nil)
	if label ~= nil and anim ~= nil then
		UseAnims.begin(anim, prop, seconds)
	else
		UseAnims.ended()
	end
	if label ~= nil and os.clock() - lastQuickTime < 1 then
		actionKey = lastQuickKey
	else
		actionKey = nil
	end
end)
Net.on("Movement", function(state: StatusHud.MovementState)
	StatusHud.setMovement(state)
	Hud.setStamina(state.stamina)
	inventory:setMovement(state)
	StanceController.onServerState(state.stance, state.lean)
end)
Net.on("RaidResult", function(result)
	finished = true
	setInventoryOpen(false)
	ActionBar.set(nil)
	UseAnims.stop()
	WeaponController.destroy()
	MeleeController.destroy()
	StatusHud.clear()
	ScreenEffects.destroy()
	UserInputService.MouseIconEnabled = true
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

-- Cancels the timed action: an item in the hands puts it away (UseAnims tells
-- the server), anything else (loading a mag) just stops.
local function cancelAction()
	if not UseAnims.cancel() then
		Net.send("CancelAction")
	end
end

-- T taps closer than this make a double tap (chamber check); held this long too.
local CHAMBER_CHECK_WINDOW = 0.35
local lastCheckPress = 0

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
			if info.approx ~= nil then
				Hud.setMagChecked(info.approx)
			end
		end
	end)
end

UserInputService.InputBegan:Connect(function(input, processed)
	-- Tab is handled even when Roblox marks it processed (core UI listens to it too).
	if input.KeyCode == Enum.KeyCode.Tab then
		setInventoryOpen(not inventory:isVisible())
		return
	end
	-- Studio: K cycles the primary through every rifle, J the holster through
	-- every handgun (and draws it).
	local studioCycle = if input.KeyCode == Enum.KeyCode.K
		then "StudioCyclePrimary"
		elseif input.KeyCode == Enum.KeyCode.J then "StudioCycleHolster"
		else nil
	if studioCycle ~= nil and RunService:IsStudio() and not finished then
		local cycle = ReplicatedStorage:FindFirstChild(studioCycle)
		if cycle ~= nil and cycle:IsA("RemoteEvent") then
			cycle:FireServer()
		end
		return
	end
	if processed or finished then
		return
	end
	local key = InventoryScreen.QUICK_KEYS[input.KeyCode]
	if input.KeyCode == Enum.KeyCode.Escape and inventory:isVisible() then
		setInventoryOpen(false)
	elseif input.KeyCode == ActionBar.CANCEL_KEY then
		if ActionBar.isActive() and UseAnim.cancels("cancelKey") then
			cancelAction()
		end
	elseif
		input.UserInputType == Enum.UserInputType.MouseButton1
		and not inventory:isVisible()
		and UseAnims.isActive()
		and UseAnim.cancels("fire")
	then
		-- The gun is lowered (WeaponController holds fire): the press puts the item away.
		UseAnims.cancel()
	elseif key ~= nil then
		-- With the inventory open, 4-9 binds the hovered item instead.
		if inventory:isVisible() then
			return
		end
		StatusHud.showQuickSlots(key)
		if ActionBar.isActive() and actionKey == key and UseAnim.cancels("sameQuickKey") then
			cancelAction()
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
		if
			UserInputService:IsKeyDown(Enum.KeyCode.LeftAlt)
			or UserInputService:IsKeyDown(Enum.KeyCode.RightAlt)
		then
			WeaponController.toggleTactical()
		else
			-- Tap: mag check. Tap twice or hold: chamber check.
			local pressedAt = os.clock()
			if pressedAt - lastCheckPress < CHAMBER_CHECK_WINDOW then
				lastCheckPress = 0
				WeaponController.chamberCheck()
			else
				lastCheckPress = pressedAt
				WeaponController.magCheck()
				checkWeapon()
				task.delay(CHAMBER_CHECK_WINDOW + 0.1, function()
					if lastCheckPress == pressedAt and UserInputService:IsKeyDown(Enum.KeyCode.T) then
						lastCheckPress = 0
						WeaponController.chamberCheck()
					end
				end)
			end
		end
	elseif input.KeyCode == Enum.KeyCode.B then
		local mode = WeaponController.cycleFireMode()
		if mode ~= nil then
			Hud.flashFireMode(mode)
		end
	elseif input.KeyCode == Enum.KeyCode.V then
		WeaponController.fixMalfunction()
	end
end)

-- Shift sends the intent to sprint; the server decides speed and stamina.
local sprinting = false
local function setSprinting(on: boolean)
	if on ~= sprinting then
		sprinting = on
		-- The server cancels too when it sees the sprint start.
		if on and UseAnims.isActive() and UseAnim.cancels("sprint") then
			UseAnims.cancel()
		end
		Net.send("Sprinting", on)
		WeaponController.setSprinting(on)
		StanceController.setSprinting(on)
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
	Hud.setInventory(view)
	HeadsetHearing.setInventory(view)
end
