--!strict
-- Server-authoritative shooting. The client sends where it fired from and in
-- which direction; the server checks the weapon, chamber, fire rate and origin,
-- then does the raycast and applies the hit itself.
--
-- A weapon fires its chambered round; the next round is then fed from the
-- magazine. Reloading swaps in the fullest compatible magazine the player
-- carries (rig, then pockets, then backpack). An empty chamber costs extra
-- time to rack.
-- Shotgun shells fire several pellets (Ammo.pellets), each its own ray and hit.
-- Weapons with a fixed internal magazine (the M12's tube) never swap magazines:
-- reloading loads carried shells one at a time and firing interrupts it.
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
local MAX_PELLETS = 12 -- cap on rays (and ShotFired events) per shot

local pelletRng = Random.new()
-- Players loading an internal magazine shell by shell; the token cancels a load.
local shellLoads: { [Player]: number } = {}
local shellToken = 0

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
		-- Loading shells into a tube doesn't block the trigger: firing interrupts it.
		reloading = state ~= nil and state.reloadingUntil > os.clock() and shellLoads[player] == nil,
		loadingShells = shellLoads[player] ~= nil,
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
	shellLoads[player] = nil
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

-- A random direction within `degrees` of `direction` (uniform over the cone's disk).
local function scatter(direction: Vector3, degrees: number): Vector3
	if degrees <= 0 then
		return direction.Unit
	end
	local radius = math.tan(math.rad(degrees)) * math.sqrt(pelletRng:NextNumber())
	local angle = pelletRng:NextNumber() * math.pi * 2
	local frame = CFrame.lookAt(Vector3.zero, direction.Unit)
	local right = frame.RightVector * (math.cos(angle) * radius)
	local up = frame.UpVector * (math.sin(angle) * radius)
	return (frame.LookVector + right + up).Unit
end

export type TraceHit = { model: Model, hitbox: string, position: Vector3 }

-- Casts every pellet of one round from `origin` along `direction`, applies the
-- hits and tells all clients. `shooterId` is the shooter's UserId (0 for AI).
-- Hits on player characters go through RaidHealth.applyBulletHit, everything
-- else with a Humanoid through RaidHealth.applyNpcHit. Returns what was hit.
function Combat.traceShot(
	shooterId: number,
	origin: Vector3,
	direction: Vector3,
	ammoId: string,
	stats: Weapons.WeaponStats,
	params: RaycastParams,
	attacker: any
): { TraceHit }
	local ammo = Ammo.get(ammoId)
	local hits: { TraceHit } = {}
	if ammo == nil then
		return hits
	end
	local pellets = math.min(Ammo.pelletCount(ammo), MAX_PELLETS)
	local cone = if pellets > 1 then stats.pelletSpread or 0 else 0
	for _ = 1, pellets do
		local dir = scatter(direction, cone)
		local result = Workspace:Raycast(origin, dir * stats.range, params)
		local hitPos = if result then result.Position else origin + dir * stats.range
		local hitCharacter: Model? = nil
		if result ~= nil then
			local part = result.Instance
			local model = part:FindFirstAncestorOfClass("Model")
			local humanoid = model and model:FindFirstChildOfClass("Humanoid")
			if model ~= nil and humanoid ~= nil and humanoid.Health > 0 then
				hitCharacter = model
				local hitbox = hitboxName(part)
				local victim = Players:GetPlayerFromCharacter(model)
				if victim ~= nil then
					raidHealth().applyBulletHit(victim, hitbox, ammoId, origin, result.Position)
				else
					raidHealth().applyNpcHit(model, hitbox, ammoId, origin, result.Position, attacker)
				end
				table.insert(hits, { model = model, hitbox = hitbox, position = result.Position })
			end
		end
		Net.fireAll("ShotFired", shooterId, origin, hitPos, hitCharacter ~= nil)
	end
	return hits
end

local function cancelShellLoad(player: Player, state: RaidPlayers.State)
	if shellLoads[player] ~= nil then
		shellLoads[player] = nil
		state.reloadingUntil = 0
	end
end

local function onFire(player: Player, rawOrigin: unknown, rawDirection: unknown)
	local state = RaidPlayers.get(player)
	if state == nil or not state.alive or state.finished then
		return
	end
	-- Pulling the trigger stops loading shells; the shell in hand is not loaded.
	cancelShellLoad(player, state)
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

	Noise.emit(origin, "gunshot", character, nil)
	Combat.traceShot(player.UserId, origin, direction.Unit, ammoId, stats, params, player)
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

-- The carried loose round of the weapon's caliber to load next: the kind on
-- top of the tube if there is more of it, else the first one found.
local function nextShell(data: ProfileData, weapon: ItemInstance, tube: ItemInstance): string?
	local top = Magazine.top(tube) or weapon.chambered
	if top ~= nil and Inventory.countAmmo(data, top) > 0 then
		return top
	end
	for _, holder in Inventory.carriedGrids(data) do
		for _, entry in holder.grid.entries do
			if Magazine.canLoad(tube, entry.item.defId) then
				return entry.item.defId
			end
		end
	end
	return nil
end

-- Internal magazine: one shell every `reloadTime` seconds until the tube is
-- full, the shells run out, or the player fires, switches weapon or dies.
-- With an empty chamber the first shell goes straight into the chamber.
local function loadShells(
	player: Player,
	state: RaidPlayers.State,
	weapon: ItemInstance,
	stats: Weapons.WeaponStats
)
	shellToken += 1
	local token = shellToken
	shellLoads[player] = token
	local weaponUid = weapon.uid
	task.spawn(function()
		while shellLoads[player] == token do
			local data = PlayerData.get(player)
			local current = equippedItem(player)
			local tube = if current then current.mag else nil
			if data == nil or current == nil or current.uid ~= weaponUid or tube == nil then
				break
			end
			local roomInChamber = current.chambered == nil
			local shell = nextShell(data, current, tube)
			if shell == nil or (not roomInChamber and not Magazine.canLoad(tube, shell)) then
				break
			end
			local untilTime = os.clock() + stats.reloadTime
			state.reloadingUntil = untilTime
			Combat.pushWeaponState(player)
			task.wait(stats.reloadTime)
			local s = RaidPlayers.get(player)
			local d = PlayerData.get(player)
			local again = equippedItem(player)
			if
				shellLoads[player] ~= token
				or s == nil
				or d == nil
				or not s.alive
				or s.finished
				or again == nil
				or again.uid ~= weaponUid
				or again.mag == nil
				or s.reloadingUntil ~= untilTime
			then
				break
			end
			if Inventory.consume(d, shell, 1) < 1 then
				break
			end
			if again.chambered == nil then
				again.chambered = shell
			else
				Magazine.push(again.mag :: ItemInstance, shell, 1)
			end
			onInventoryChanged(player)
		end
		if shellLoads[player] == token then
			shellLoads[player] = nil
			state.reloadingUntil = 0
		end
		Combat.pushWeaponState(player)
	end)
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
	if stats.internalMag then
		local tube = item.mag
		if tube ~= nil then
			local shell = nextShell(data, item, tube)
			if shell ~= nil and (item.chambered == nil or Magazine.canLoad(tube, shell)) then
				loadShells(player, state, item, stats)
			elseif item.chambered == nil and Magazine.count(tube) > 0 then
				-- No shells to add: just work the pump.
				state.reloadingUntil = now + stats.chamberTime
				local untilTime = state.reloadingUntil
				Combat.pushWeaponState(player)
				task.delay(stats.chamberTime, function()
					local s = RaidPlayers.get(player)
					local weapon = equippedItem(player)
					if
						s == nil
						or weapon == nil
						or weapon.uid ~= item.uid
						or s.reloadingUntil ~= untilTime
					then
						return
					end
					s.reloadingUntil = 0
					local tubeNow = weapon.mag
					if weapon.chambered == nil and tubeNow ~= nil then
						weapon.chambered = Magazine.pop(tubeNow)
					end
					Combat.pushWeaponState(player)
				end)
			end
		end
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
