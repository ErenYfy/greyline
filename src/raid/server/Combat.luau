--!strict
-- Server-authoritative shooting. The client sends where it fired from and in
-- which direction; the server checks the weapon, ammo, fire rate and origin,
-- then does the raycast and applies damage itself.
-- Lag compensation (rewinding targets to the shooter's view) comes in Phase 4.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

local Net = require(ReplicatedStorage.Shared.Net)
local Types = require(ReplicatedStorage.Shared.Types)
local Validate = require(ReplicatedStorage.Shared.Validate)
local Weapons = require(ReplicatedStorage.Shared.Weapons)
local Inventory = require(ServerScriptService.Common.Inventory)
local PlayerData = require(ServerScriptService.Common.PlayerData)
local RateLimiter = require(ServerScriptService.Common.RateLimiter)
local RaidPlayers = require(script.Parent.RaidPlayers)

local MAX_ORIGIN_OFFSET = 7 -- studs between the claimed muzzle origin and the server's head position
local RATE_TOLERANCE = 0.8 -- accept shots slightly faster than rpm for network jitter

local Combat = {}

local onInventoryChanged: (Player) -> () = function(_player: Player) end

local function equippedItem(player: Player): (Types.ItemInstance?, Weapons.WeaponStats?)
	local state = RaidPlayers.get(player)
	local data = PlayerData.get(player)
	if state == nil or data == nil or state.equipped == nil then
		return nil, nil
	end
	local item = Inventory.getSlot(data, state.equipped)
	if item == nil then
		return nil, nil
	end
	return item, Weapons.get(item.defId)
end

function Combat.pushWeaponState(player: Player)
	local state = RaidPlayers.get(player)
	local item, stats = equippedItem(player)
	local data = PlayerData.get(player)
	Net.fireClient("WeaponState", player, {
		equipped = if state then state.equipped else nil,
		itemId = if item then item.defId else nil,
		loaded = if item then item.loaded or 0 else 0,
		magSize = if stats then stats.magSize else 0,
		reserve = if stats and data then Inventory.countAmmo(data, stats.ammoId) else 0,
		reloading = state ~= nil and state.reloadingUntil > os.clock(),
	})
end

-- Visible stand-in weapon welded to the right hand (real models in Phase 4).
local function updateVisual(player: Player)
	local character = player.Character
	if character == nil then
		return
	end
	local old = character:FindFirstChild("WeaponVisual")
	if old then
		old:Destroy()
	end
	local item = equippedItem(player)
	local hand = character:FindFirstChild("RightHand") :: BasePart?
	if item == nil or hand == nil then
		return
	end
	local isRifle = item.defId == "ar556_sentry"
	local p = Instance.new("Part")
	p.Name = "WeaponVisual"
	p.Size = if isRifle then Vector3.new(0.35, 0.6, 3.4) else Vector3.new(0.3, 0.55, 1.1)
	p.Color = Color3.fromRGB(38, 40, 38)
	p.Material = Enum.Material.Metal
	p.CanCollide = false
	p.CanQuery = false
	p.Massless = true
	p.CFrame = hand.CFrame * CFrame.new(0, -0.2, -p.Size.Z / 2 + 0.4)
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = hand
	weld.Part1 = p
	weld.Parent = p
	p.Parent = character
end

function Combat.equip(player: Player, slot: ("primary" | "holster")?)
	local state = RaidPlayers.get(player)
	if state == nil then
		return
	end
	state.equipped = slot
	state.reloadingUntil = 0
	updateVisual(player)
	Combat.pushWeaponState(player)
end

local function onFire(player: Player, rawOrigin: unknown, rawDirection: unknown)
	local state = RaidPlayers.get(player)
	if state == nil or not state.alive or state.finished then
		return
	end
	local origin = Validate.vector(rawOrigin, 5000)
	local direction = Validate.vector(rawDirection, 1.1)
	if origin == nil or direction == nil or direction.Magnitude < 0.9 then
		return
	end
	local item, stats = equippedItem(player)
	if item == nil or stats == nil then
		return
	end
	local now = os.clock()
	if now < state.reloadingUntil then
		return
	end
	if now - state.lastShot < Weapons.secondsPerShot(stats) * RATE_TOLERANCE then
		return
	end
	if (item.loaded or 0) < 1 then
		return
	end
	local character = player.Character
	local head = character and character:FindFirstChild("Head") :: BasePart?
	if character == nil or head == nil then
		return
	end
	if (origin - head.Position).Magnitude > MAX_ORIGIN_OFFSET then
		return
	end

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character }

	-- The claimed origin must be reachable from the head (no shooting from inside a wall).
	local toOrigin = origin - head.Position
	if toOrigin.Magnitude > 0.05 and Workspace:Raycast(head.Position, toOrigin, params) ~= nil then
		return
	end

	state.lastShot = now
	item.loaded = (item.loaded or 0) - 1

	local result = Workspace:Raycast(origin, direction.Unit * stats.range, params)
	local hitPos = if result then result.Position else origin + direction.Unit * stats.range
	local hitCharacter: Model? = nil
	if result ~= nil then
		local model = result.Instance:FindFirstAncestorOfClass("Model")
		local humanoid = model and model:FindFirstChildOfClass("Humanoid")
		if model ~= nil and humanoid ~= nil and humanoid.Health > 0 then
			local multiplier = Weapons.PartMultiplier[result.Instance.Name] or 1
			humanoid:TakeDamage(stats.damage * multiplier)
			hitCharacter = model
		end
	end
	Net.fireAll("ShotFired", player.UserId, origin, hitPos, hitCharacter ~= nil)
	Combat.pushWeaponState(player)
end

local function onReload(player: Player)
	local state = RaidPlayers.get(player)
	local data = PlayerData.get(player)
	local item, stats = equippedItem(player)
	if state == nil or data == nil or item == nil or stats == nil or not state.alive or state.finished then
		return
	end
	local now = os.clock()
	if now < state.reloadingUntil then
		return
	end
	local need = stats.magSize - (item.loaded or 0)
	if need <= 0 or Inventory.countAmmo(data, stats.ammoId) <= 0 then
		return
	end
	state.reloadingUntil = now + stats.reloadTime
	Combat.pushWeaponState(player)
	local uid = item.uid
	task.delay(stats.reloadTime, function()
		local current = equippedItem(player)
		local s = RaidPlayers.get(player)
		local d = PlayerData.get(player)
		if
			s == nil
			or d == nil
			or current == nil
			or current.uid ~= uid
			or not s.alive
			or s.reloadingUntil == 0
		then
			return
		end
		s.reloadingUntil = 0
		local taken = Inventory.consume(d, stats.ammoId, stats.magSize - (current.loaded or 0))
		current.loaded = (current.loaded or 0) + taken
		Combat.pushWeaponState(player)
		onInventoryChanged(player)
	end)
end

function Combat.start(inventoryChanged: (Player) -> ())
	onInventoryChanged = inventoryChanged
	-- 750 rpm = 12.5 shots/s; allow a little over the fastest weapon.
	Net.listen("Fire", RateLimiter.new(16, 20), onFire)
	Net.listen("Reload", RateLimiter.new(2, 3), onReload)
	Net.listen("Equip", RateLimiter.new(4, 6), function(player: Player, rawSlot: unknown)
		local slot = Validate.oneOf(rawSlot, { "primary", "holster", "none" })
		if slot == nil then
			return
		end
		Combat.equip(
			player,
			if slot == "primary" then "primary" elseif slot == "holster" then "holster" else nil
		)
	end)
end

-- Inventory changes can move the equipped weapon away; re-check it.
function Combat.refresh(player: Player)
	local state = RaidPlayers.get(player)
	if state ~= nil and state.equipped ~= nil and equippedItem(player) == nil then
		state.equipped = nil
	end
	updateVisual(player)
	Combat.pushWeaponState(player)
end

return Combat
