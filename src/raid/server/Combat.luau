--!strict
-- Server-authoritative shooting. The client sends where it fired from and in
-- which direction; the server checks the weapon, chamber, fire rate and origin,
-- then does the raycast and applies the hit itself.
--
-- A weapon fires its chambered round; the next round is then fed from the
-- magazine. Reloading swaps in the fullest compatible magazine the player
-- carries (rig, then pockets, then backpack). An empty chamber costs extra
-- time to rack.
-- Lag compensation (rewinding targets to the shooter's view) comes in Phase 4.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

local Ammo = require(ReplicatedStorage.Shared.Ammo)
local Grid = require(ReplicatedStorage.Shared.Grid)
local Items = require(ReplicatedStorage.Shared.Items)
local Magazine = require(ReplicatedStorage.Shared.Magazine)
local Net = require(ReplicatedStorage.Shared.Net)
local Types = require(ReplicatedStorage.Shared.Types)
local Validate = require(ReplicatedStorage.Shared.Validate)
local Weapons = require(ReplicatedStorage.Shared.Weapons)
local Inventory = require(ServerScriptService.Common.Inventory)
local PlayerData = require(ServerScriptService.Common.PlayerData)
local RateLimiter = require(ServerScriptService.Common.RateLimiter)
local RaidPlayers = require(script.Parent.RaidPlayers)
local Noise = require(script.Parent.AI.Noise)

type ItemInstance = Types.ItemInstance
type GridState = Types.GridState
type ProfileData = PlayerData.ProfileData

local MAX_ORIGIN_OFFSET = 7 -- studs between the claimed muzzle origin and the server's head position
local RATE_TOLERANCE = 0.8 -- accept shots slightly faster than rpm for network jitter

local Combat = {}

local onInventoryChanged: (Player) -> () = function(_player: Player) end

-- Written in parallel with this module; required on first use.
local function raidHealth(): any
	return require(script.Parent.RaidHealth) :: any
end

local function equippedItem(player: Player): (ItemInstance?, Weapons.WeaponStats?)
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
	local item = equippedItem(player)
	local mag = if item then item.mag else nil
	Net.fireClient("WeaponState", player, {
		equipped = if state then state.equipped else nil,
		itemId = if item then item.defId else nil,
		magDefId = if mag then mag.defId else nil,
		chambered = item ~= nil and item.chambered ~= nil,
		magCount = if mag then Magazine.count(mag) else nil,
		magCapacity = if mag then Magazine.capacity(mag) else 0,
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
	local def = Items.get(item.defId)
	local isLong = def ~= nil and def.slot == "primary"
	local p = Instance.new("Part")
	p.Name = "WeaponVisual"
	p.Size = if isLong then Vector3.new(0.35, 0.6, 3.4) else Vector3.new(0.3, 0.55, 1.1)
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

-- Accessories (hats, vests) sit over a body part: count the hit on that part.
local function hitboxName(part: BasePart): string
	local accessory = part.Parent
	if accessory ~= nil and accessory:IsA("Accessory") then
		local weld = part:FindFirstChild("AccessoryWeld")
		if weld ~= nil and weld:IsA("Weld") then
			local body = (weld :: Weld).Part1
			if body ~= nil then
				return body.Name
			end
		end
	end
	return part.Name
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
	local ammoId = item.chambered
	if ammoId == nil or Ammo.get(ammoId) == nil then
		return
	end
	local now = os.clock()
	if now < state.reloadingUntil then
		return
	end
	if now - state.lastShot < Weapons.secondsPerShot(stats) * RATE_TOLERANCE then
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
	local mag = item.mag
	item.chambered = if mag then Magazine.pop(mag) else nil

	local result = Workspace:Raycast(origin, direction.Unit * stats.range, params)
	local hitPos = if result then result.Position else origin + direction.Unit * stats.range
	local hitCharacter: Model? = nil
	if result ~= nil then
		local part = result.Instance
		local model = part:FindFirstAncestorOfClass("Model")
		local humanoid = model and model:FindFirstChildOfClass("Humanoid")
		if model ~= nil and humanoid ~= nil and humanoid.Health > 0 then
			hitCharacter = model
			local victim = Players:GetPlayerFromCharacter(model)
			if victim ~= nil then
				raidHealth().applyBulletHit(victim, hitboxName(part), ammoId, origin, result.Position)
			else
				raidHealth().applyNpcHit(model, hitboxName(part), ammoId, origin, result.Position, player)
			end
		end
	end
	Noise.emit(origin, "gunshot", character, nil)
	Net.fireAll("ShotFired", player.UserId, origin, hitPos, hitCharacter ~= nil)
	Combat.pushWeaponState(player)
end

-- The fullest magazine for `weapon` in rig, pockets, then backpack holding more
-- than `minCount` rounds. Ties go to the earlier container.
local function findReloadMag(data: ProfileData, weapon: ItemInstance, minCount: number): (string?, string?)
	local bestGrid: string?, bestUid: string? = nil, nil
	local bestCount = minCount
	for _, holder in Inventory.carriedGrids(data) do
		for uid, entry in holder.grid.entries do
			local count = Magazine.count(entry.item)
			if count > bestCount and Magazine.compatible(weapon.defId, entry.item.defId) then
				bestGrid, bestUid, bestCount = holder.id, uid, count
			end
		end
	end
	return bestGrid, bestUid
end

local function carriedGrid(data: ProfileData, id: string): GridState?
	for _, holder in Inventory.carriedGrids(data) do
		if holder.id == id then
			return holder.grid
		end
	end
	return nil
end

-- Puts the old magazine where the new one was, else anywhere free on the player.
local function stowMag(
	data: ProfileData,
	grid: GridState,
	mag: ItemInstance,
	placement: Types.Placement
): boolean
	if Grid.place(grid, mag, placement) then
		return true
	end
	local turned: Types.Placement = { x = placement.x, y = placement.y, rotated = not placement.rotated }
	if Grid.place(grid, mag, turned) or Grid.autoPlace(grid, mag) ~= nil then
		return true
	end
	for _, holder in Inventory.carriedGrids(data) do
		if Grid.autoPlace(holder.grid, mag) ~= nil then
			return true
		end
	end
	return false
end

local function swapMag(data: ProfileData, weapon: ItemInstance, gridId: string, uid: string): boolean
	local grid = carriedGrid(data, gridId)
	local entry = if grid then grid.entries[uid] else nil
	if grid == nil or entry == nil or not Magazine.compatible(weapon.defId, entry.item.defId) then
		return false
	end
	local newMag = entry.item
	local placement = entry.placement
	Grid.remove(grid, uid)
	local old = weapon.mag
	if old ~= nil and not stowMag(data, grid, old, placement) then
		local restored = Grid.place(grid, newMag, placement)
		assert(restored, "magazine restore failed")
		return false
	end
	weapon.mag = newMag
	return true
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
	local currentCount = if item.mag then Magazine.count(item.mag) else 0
	local gridId, magUid = findReloadMag(data, item, currentCount)
	local needsChamber = item.chambered == nil
	local duration: number
	if gridId ~= nil and magUid ~= nil then
		duration = stats.reloadTime + (if needsChamber then stats.chamberTime else 0)
	elseif needsChamber and currentCount > 0 then
		-- Nothing better to swap in: just rack a round from the current magazine.
		duration = stats.chamberTime
	else
		return
	end
	local untilTime = now + duration
	state.reloadingUntil = untilTime
	Combat.pushWeaponState(player)
	local weaponUid = item.uid
	task.delay(duration, function()
		local s = RaidPlayers.get(player)
		local d = PlayerData.get(player)
		local weapon = equippedItem(player)
		if
			s == nil
			or d == nil
			or weapon == nil
			or weapon.uid ~= weaponUid
			or not s.alive
			or s.finished
			or s.reloadingUntil ~= untilTime
		then
			return
		end
		s.reloadingUntil = 0
		if gridId ~= nil and magUid ~= nil and not swapMag(d, weapon, gridId, magUid) then
			Net.fireClient(
				"Notify",
				player,
				"Reload failed: the magazine moved or there is no room for the old one."
			)
			Combat.pushWeaponState(player)
			return
		end
		local mag = weapon.mag
		if weapon.chambered == nil and mag ~= nil then
			weapon.chambered = Magazine.pop(mag)
		end
		Combat.pushWeaponState(player)
		onInventoryChanged(player)
	end)
end

-- Approximate magazine fill and chamber status, as the player would feel it.
type CheckResult = {
	magDefId: string?,
	approx: Magazine.Approx,
	chambered: boolean,
	chamberedAmmo: string?,
}

local function onCheckWeapon(player: Player): CheckResult?
	local state = RaidPlayers.get(player)
	local item = equippedItem(player)
	if state == nil or item == nil or not state.alive or state.finished then
		return nil
	end
	local mag = item.mag
	return {
		magDefId = if mag then mag.defId else nil,
		approx = if mag then Magazine.approx(mag) else "empty",
		chambered = item.chambered ~= nil,
		chamberedAmmo = item.chambered,
	}
end

function Combat.start(inventoryChanged: (Player) -> ())
	onInventoryChanged = inventoryChanged
	-- 750 rpm = 12.5 shots/s; allow a little over the fastest weapon.
	Net.listen("Fire", RateLimiter.new(16, 20), onFire)
	Net.listen("Reload", RateLimiter.new(2, 3), onReload)
	Net.handle("CheckWeapon", RateLimiter.new(1, 3), onCheckWeapon)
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
