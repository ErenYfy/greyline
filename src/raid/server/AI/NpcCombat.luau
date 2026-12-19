--!strict
-- NPC shooting with the same rules as players: the held weapon fires its
-- chambered round, the next one feeds from the magazine, fire rate comes from
-- Weapons rpm, reloads swap in the fullest compatible magazine the NPC carries
-- (rig, pockets, backpack) and take the weapon's reload time. Aim error comes
-- from AimModel. The server raycasts from the NPC's head; hits go through
-- RaidHealth (players) or Npc (other NPCs), and everyone gets ShotFired.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local AimModel = require(ReplicatedStorage.Shared.AimModel)
local Ammo = require(ReplicatedStorage.Shared.Ammo)
local Grid = require(ReplicatedStorage.Shared.Grid)
local Magazine = require(ReplicatedStorage.Shared.Magazine)
local Net = require(ReplicatedStorage.Shared.Net)
local NpcLogic = require(ReplicatedStorage.Shared.NpcLogic)
local Perception = require(ReplicatedStorage.Shared.Perception)
local Types = require(ReplicatedStorage.Shared.Types)
local Weapons = require(ReplicatedStorage.Shared.Weapons)
local RaidHealth = require(script.Parent.Parent.RaidHealth)
local Noise = require(script.Parent.Noise)
local Npc = require(script.Parent.Npc)

type Npc = Npc.Npc
type ItemInstance = Types.ItemInstance
type GridState = Types.GridState

export type FireOptions = {
	shotsInBurst: number?, -- 1 for the first shot of a burst (default 1)
	firstShot: boolean?, -- first shot after acquiring the target: AimModel.firstShotPenalty
	suppressed: boolean?, -- the NPC is under fire
	targetMoving: boolean?, -- defaults to targetVelocity > 2 studs/s
	lead: boolean?, -- lead a moving target by bullet travel time (default true)
}

local NpcCombat = {}

local MUZZLE_FORWARD = 1.2 -- studs in front of the head
local SUPPRESSED_WINDOW = 2.5 -- seconds after being hit that count as "under fire"
local NO_OPTIONS: FireOptions = table.freeze({})

local random = Random.new()
local function rng(): number
	return random:NextNumber()
end

local function toVec(v: Vector3): Perception.Vec3
	return { x = v.X, y = v.Y, z = v.Z }
end

-- Accessories (hats, vests) count as the body part they sit on (same as Combat).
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

function NpcCombat.muzzle(npc: Npc): Vector3
	local head = npc.head
	return head.Position + npc.root.CFrame.LookVector * MUZZLE_FORWARD - Vector3.new(0, 0.3, 0)
end

function NpcCombat.isReloading(npc: Npc): boolean
	return os.clock() < npc.combat.reloadingUntil
end

-- Whether the NPC under fire right now (for AimModel's suppressed factor).
function NpcCombat.isSuppressed(npc: Npc): boolean
	return os.clock() - npc.lastShotAt < SUPPRESSED_WINDOW
end

local function bestMag(npc: Npc, weapon: ItemInstance, minCount: number): (GridState?, string?)
	local bestGrid: GridState?, bestUid: string? = nil, nil
	local bestCount = minCount
	for _, grid in Npc.grids(npc) do
		for uid, entry in grid.entries do
			local count = Magazine.count(entry.item)
			if count > bestCount and Magazine.compatible(weapon.defId, entry.item.defId) then
				bestGrid, bestUid, bestCount = grid, uid, count
			end
		end
	end
	return bestGrid, bestUid
end

local function weaponHasAmmo(npc: Npc, item: ItemInstance?): boolean
	if item == nil or Weapons.get(item.defId) == nil then
		return false
	end
	if item.chambered ~= nil then
		return true
	end
	local mag = item.mag
	if mag ~= nil and Magazine.count(mag) > 0 then
		return true
	end
	local grid = bestMag(npc, item, 0)
	return grid ~= nil
end

-- Any round to fire with the held weapon (chambered, in the mag, or a spare mag).
function NpcCombat.hasAmmo(npc: Npc): boolean
	return weaponHasAmmo(npc, (Npc.weapon(npc)))
end

-- Ready to pull the trigger right now (chambered and not reloading).
function NpcCombat.ready(npc: Npc): boolean
	local item = Npc.weapon(npc)
	return item ~= nil and item.chambered ~= nil and not NpcCombat.isReloading(npc)
end

-- Seconds between shots of the held weapon (0.5 with no weapon).
function NpcCombat.secondsPerShot(npc: Npc): number
	local _, stats = Npc.weapon(npc)
	return if stats then Weapons.secondsPerShot(stats) else 0.5
end

-- Out of ammo for the held weapon: switch to the other one if it can still fire.
local function switchIfDry(npc: Npc): boolean
	local other: "primary" | "holster" = if npc.combat.equipped == "primary" then "holster" else "primary"
	local otherItem = if other == "primary" then npc.loadout.primary else npc.loadout.holster
	if weaponHasAmmo(npc, otherItem) then
		Npc.equip(npc, other)
		return true
	end
	return false
end

-- Starts a reload when the chamber is empty and a better magazine (or a round
-- to rack) is available. True while a reload is running or was just started.
-- Switches weapons when the held one is dry.
function NpcCombat.reloadIfNeeded(npc: Npc): boolean
	if not npc.alive then
		return false
	end
	local now = os.clock()
	if now < npc.combat.reloadingUntil then
		return true
	end
	local item, stats = Npc.weapon(npc)
	if item == nil or stats == nil then
		switchIfDry(npc)
		return false
	end
	if item.chambered ~= nil then
		return false
	end
	local currentCount = if item.mag then Magazine.count(item.mag) else 0
	local grid, uid = bestMag(npc, item, currentCount)
	local duration: number
	if grid ~= nil and uid ~= nil then
		duration = stats.reloadTime + stats.chamberTime
	elseif currentCount > 0 then
		duration = stats.chamberTime
	else
		switchIfDry(npc)
		return false
	end
	local untilTime = now + duration
	npc.combat.reloadingUntil = untilTime
	local weaponUid = item.uid
	Noise.emit(npc.root.Position, "reload", npc.model, npc.faction)
	task.delay(duration, function()
		local weapon = Npc.weapon(npc)
		if
			not npc.alive
			or weapon == nil
			or weapon.uid ~= weaponUid
			or npc.combat.reloadingUntil ~= untilTime
		then
			return
		end
		npc.combat.reloadingUntil = 0
		if grid ~= nil and uid ~= nil then
			local entry = grid.entries[uid]
			if entry ~= nil and Magazine.compatible(weapon.defId, entry.item.defId) then
				local placement = entry.placement
				Grid.remove(grid, uid)
				local old = weapon.mag
				weapon.mag = entry.item
				if
					old ~= nil
					and not Grid.place(grid, old, placement)
					and Grid.autoPlace(grid, old) == nil
				then
					-- No room for the empty: try the other grids, else it's dropped.
					for _, g in Npc.grids(npc) do
						if Grid.autoPlace(g, old) ~= nil then
							break
						end
					end
				end
			end
		end
		local mag = weapon.mag
		if weapon.chambered == nil and mag ~= nil then
			weapon.chambered = Magazine.pop(mag)
		end
	end)
	return true
end

-- One unspread raycast along the aim: false when a same-faction NPC stands in the way.
function NpcCombat.clearShot(npc: Npc, targetPos: Vector3): boolean
	local origin = NpcCombat.muzzle(npc)
	local result = Workspace:Raycast(origin, targetPos - origin, npc.combat.rayParams)
	if result == nil then
		return true
	end
	local model = result.Instance:FindFirstAncestorOfClass("Model")
	local other = if model then Npc.fromModel(model) else nil
	return other == nil or not other.alive or other.faction ~= npc.faction
end

-- Fires one round at `targetPos`. False when it can't fire (no round, reloading,
-- too soon for the weapon's fire rate, dead).
function NpcCombat.fireAt(
	npc: Npc,
	targetPos: Vector3,
	targetVelocity: Vector3?,
	skill: AimModel.Skill,
	opts: FireOptions?
): boolean
	if not npc.alive then
		return false
	end
	local item, stats = Npc.weapon(npc)
	if item == nil or stats == nil then
		return false
	end
	local ammoId = item.chambered
	local ammo = if ammoId then Ammo.get(ammoId) else nil
	if ammoId == nil or ammo == nil then
		return false
	end
	local now = os.clock()
	if now < npc.combat.reloadingUntil or now - npc.combat.lastShot < Weapons.secondsPerShot(stats) then
		return false
	end
	npc.combat.lastShot = now
	local mag = item.mag
	item.chambered = if mag then Magazine.pop(mag) else nil

	local o: FireOptions = opts or NO_OPTIONS
	local origin = NpcCombat.muzzle(npc)
	local aimAt = targetPos
	local velocity = targetVelocity or Vector3.zero
	local flatVelocity = Vector3.new(velocity.X, 0, velocity.Z)
	local distance = (targetPos - origin).Magnitude
	if o.lead ~= false then
		aimAt += flatVelocity * (distance / math.max(ammo.velocity, 1))
	end
	local movingOpt = o.targetMoving
	local moving = if movingOpt ~= nil then movingOpt else flatVelocity.Magnitude > 2
	local suppressedOpt = o.suppressed
	local suppressed = if suppressedOpt ~= nil then suppressedOpt else NpcCombat.isSuppressed(npc)
	local spread = AimModel.spread(
		skill,
		distance,
		o.shotsInBurst or 1,
		moving,
		suppressed,
		NpcLogic.injury(npc.health, now)
	)
	if o.firstShot == true then
		spread *= AimModel.firstShotPenalty()
	end
	local aim = aimAt - origin
	if aim.Magnitude < 0.01 then
		aim = npc.root.CFrame.LookVector
	end
	local d = AimModel.sampleDirection(toVec(aim.Unit), spread, rng)
	local direction = Vector3.new(d.x, d.y, d.z)

	local result = Workspace:Raycast(origin, direction * stats.range, npc.combat.rayParams)
	local hitPos = if result then result.Position else origin + direction * stats.range
	local hitCharacter: Model? = nil
	if result ~= nil then
		local part = result.Instance
		local model = part:FindFirstAncestorOfClass("Model")
		local humanoid = model and model:FindFirstChildOfClass("Humanoid")
		if model ~= nil and humanoid ~= nil and humanoid.Health > 0 then
			hitCharacter = model
			local victim = Players:GetPlayerFromCharacter(model)
			if victim ~= nil then
				RaidHealth.applyBulletHit(victim, hitboxName(part), ammoId, origin, result.Position)
			else
				local other = Npc.fromModel(model)
				if other ~= nil then
					Npc.applyBulletHit(other, hitboxName(part), ammoId, origin, result.Position, npc)
				end
			end
		end
	end
	Noise.emit(origin, "gunshot", npc.model, npc.faction)
	Net.fireAll("ShotFired", 0, origin, hitPos, hitCharacter ~= nil)
	return true
end

return NpcCombat
