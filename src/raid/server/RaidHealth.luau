--!strict
-- Per-player body health during a raid. The pure Health module holds the
-- rules; this service owns each player's HealthState, turns bullet hits into
-- armor and body damage, ticks bleeding and hunger, applies fall damage and
-- keeps the client (and Humanoid.Health) in sync.
--
-- All times passed to Health use os.clock(), the same clock ItemUse uses.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Ammo = require(ReplicatedStorage.Shared.Ammo)
local ArmorSlots = require(ReplicatedStorage.Shared.ArmorSlots)
local Ballistics = require(ReplicatedStorage.Shared.Ballistics)
local Config = require(ReplicatedStorage.Shared.Config)
local Health = require(ReplicatedStorage.Shared.Health)
local HitZones = require(ReplicatedStorage.Shared.HitZones)
local Net = require(ReplicatedStorage.Shared.Net)
local Types = require(ReplicatedStorage.Shared.Types)
local PlayerData = require(ServerScriptService.Common.PlayerData)
local Npc = require(script.Parent.AI.Npc)

type BodyPart = Types.BodyPart
type HealthState = Health.HealthState

export type BulletResult = {
	died: boolean,
	penetrated: boolean,
	ricochet: boolean,
	part: BodyPart?,
}

export type Options = {
	-- Armor durability changed (refresh the inventory view).
	onArmorChanged: ((Player) -> ())?,
}

type Entry = {
	state: HealthState,
	humanoid: Humanoid?,
	connections: { RBXScriptConnection },
	dirty: boolean,
	armorDirty: boolean,
	lastPush: number,
	lastPain: boolean,
	lastPainkiller: boolean,
	fallPeak: number?,
	dead: boolean, -- death already handled (callbacks fired)
	fallGraceUntil: number,
}

local TICK_INTERVAL = 0.25 -- Health.tick rate (4 Hz)
local PUSH_INTERVAL = 0.25 -- at most 4 health pushes per second
local IDLE_PUSH_INTERVAL = 5 -- energy and hydration drift slowly; refresh now and then
local SAFE_DROP = 14 -- studs a player can fall without damage
local DAMAGE_PER_STUD = 2.2 -- per leg, beyond the safe drop
local FRACTURE_PER_STUD = 1 / 30
local FALL_GRACE = 2 -- seconds after spawning in which landings never hurt
local LEGS: { BodyPart } = { "leftLeg", "rightLeg" }

-- Hits on non-player humanoids (AI) scale plain damage by part.
local NPC_MULTIPLIER: { [BodyPart]: number } = {
	head = 2.5,
	thorax = 1,
	stomach = 0.9,
	leftArm = 0.6,
	rightArm = 0.6,
	leftLeg = 0.65,
	rightLeg = 0.65,
}

local RaidHealth = {}

local entries: { [Player]: Entry } = {}
local diedCallbacks: { (Player) -> () } = {}
local onArmorChanged: (Player) -> () = function(_player: Player) end

local random = Random.new()
local function rng(): number
	return random:NextNumber()
end

local function mirror(entry: Entry)
	local humanoid = entry.humanoid
	if humanoid == nil or humanoid.Health <= 0 or entry.state.dead then
		return
	end
	local hp, max = Health.total(entry.state)
	humanoid.MaxHealth = 100
	-- Never 0 while alive: Humanoid.Health 0 is what triggers the death flow.
	humanoid.Health = math.clamp(hp / max * 100, 1, 100)
end

local function push(player: Player, entry: Entry, now: number)
	entry.dirty = false
	entry.lastPush = now
	entry.lastPain = Health.inPain(entry.state, now)
	entry.lastPainkiller = now < entry.state.painkillerUntil
	Net.fireClient("HealthState", player, Health.snapshot(entry.state, now))
	if entry.armorDirty then
		entry.armorDirty = false
		onArmorChanged(player)
	end
end

local function markDead(player: Player, entry: Entry)
	entry.state.dead = true
	push(player, entry, os.clock())
	for _, callback in diedCallbacks do
		task.spawn(callback, player)
	end
end

-- The Health state says dead: kill the character so the normal death flow runs.
local function kill(player: Player, entry: Entry)
	if entry.dead then
		return
	end
	entry.dead = true
	markDead(player, entry)
	local humanoid = entry.humanoid
	if humanoid ~= nil and humanoid.Health > 0 then
		humanoid.Health = 0
	end
end

local function applyFall(player: Player, entry: Entry, drop: number)
	if drop <= SAFE_DROP or entry.state.dead then
		return
	end
	local over = drop - SAFE_DROP
	local hit: Health.HitInfo = {
		damage = over * DAMAGE_PER_STUD,
		lightBleedChance = 0,
		heavyBleedChance = 0,
		fractureChance = math.clamp(over * FRACTURE_PER_STUD, 0, 0.8),
	}
	local now = os.clock()
	local died = false
	for _, part in LEGS do
		if Health.applyHit(entry.state, part, hit, now, rng).died then
			died = true
		end
	end
	entry.dirty = true
	if died then
		kill(player, entry)
	else
		mirror(entry)
	end
end

-- Fresh health for a newly spawned character. `carried` keeps energy and
-- hydration from an earlier state (not used yet: each raid starts full).
function RaidHealth.init(player: Player, carried: { energy: number, hydration: number }?)
	RaidHealth.remove(player)
	local state = Health.new()
	if carried ~= nil then
		state.energy = math.clamp(carried.energy, 0, 100)
		state.hydration = math.clamp(carried.hydration, 0, 100)
	end
	local entry: Entry = {
		state = state,
		humanoid = nil,
		connections = {},
		dirty = true,
		armorDirty = false,
		lastPush = 0,
		lastPain = false,
		lastPainkiller = false,
		fallPeak = nil,
		dead = false,
		fallGraceUntil = os.clock() + FALL_GRACE,
	}
	entries[player] = entry

	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if character ~= nil and humanoid ~= nil then
		local char: Model = character
		entry.humanoid = humanoid
		-- The default character script regenerates Humanoid.Health; health is ours.
		local function removeRegen(child: Instance)
			if child.Name == "Health" and child:IsA("Script") then
				child:Destroy()
			end
		end
		for _, child in char:GetChildren() do
			removeRegen(child)
		end
		table.insert(entry.connections, char.ChildAdded:Connect(removeRegen))
		humanoid.MaxHealth = 100
		humanoid.Health = 100
		table.insert(
			entry.connections,
			humanoid.StateChanged:Connect(function(_old, new)
				local root = char:FindFirstChild("HumanoidRootPart") :: BasePart?
				if root == nil then
					return
				end
				-- Spawn placement is not a fall.
				local counts = os.clock() >= entry.fallGraceUntil
				if counts and new == Enum.HumanoidStateType.Freefall then
					entry.fallPeak = math.max(entry.fallPeak or -math.huge, root.Position.Y)
				elseif
					counts
					and (new == Enum.HumanoidStateType.Landed or new == Enum.HumanoidStateType.Running)
				then
					local peak = entry.fallPeak
					entry.fallPeak = nil
					if peak ~= nil then
						applyFall(player, entry, peak - root.Position.Y)
					end
				elseif not counts or new ~= Enum.HumanoidStateType.Jumping then
					-- Grace period, swimming, climbing, seated: no fall.
					entry.fallPeak = nil
				end
			end)
		)
		table.insert(
			entry.connections,
			humanoid.Died:Connect(function()
				-- Died some other way (fell out of the map, reset).
				if not entry.dead then
					entry.dead = true
					markDead(player, entry)
				end
			end)
		)
	end
	push(player, entry, os.clock())
end

function RaidHealth.remove(player: Player)
	local entry = entries[player]
	if entry == nil then
		return
	end
	entries[player] = nil
	for _, connection in entry.connections do
		connection:Disconnect()
	end
end

function RaidHealth.get(player: Player): HealthState?
	local entry = entries[player]
	return if entry then entry.state else nil
end

-- Something outside this module changed the state (meds, food): push and mirror.
function RaidHealth.changed(player: Player)
	local entry = entries[player]
	if entry == nil then
		return
	end
	entry.dirty = true
	if entry.state.dead then
		kill(player, entry)
	else
		mirror(entry)
	end
end

function RaidHealth.onDied(callback: (Player) -> ())
	table.insert(diedCallbacks, callback)
end

local function armorFor(
	player: Player,
	part: BodyPart,
	zone: Types.HitZone?
): (Types.ItemInstance?, Types.ArmorDef?)
	local data = PlayerData.get(player)
	if data == nil then
		return nil, nil
	end
	-- Helmet (else an armored face cover) for the head; body armor or an
	-- armored rig for the torso.
	return ArmorSlots.protector(data.loadout, part, zone)
end

-- Which zone of the part the bullet hit, from where it landed on the hitbox.
local function hitZone(player: Player, part: BodyPart, hitboxName: string, position: Vector3?): Types.HitZone?
	local character = player.Character
	if position == nil or character == nil then
		return nil
	end
	-- Accessories (hats) count as the part they sit on; measure against that part.
	local boxName = if part == "head"
		then "Head"
		elseif part == "thorax" then (if character:FindFirstChild("UpperTorso")
			then "UpperTorso"
			else "Torso")
		elseif part == "stomach" then (if character:FindFirstChild("LowerTorso")
			then "LowerTorso"
			else "Torso")
		else hitboxName
	local box = character:FindFirstChild(boxName)
	if box == nil or not box:IsA("BasePart") then
		return nil
	end
	local p = box.CFrame:PointToObjectSpace(position)
	local half = box.Size / 2
	return HitZones.fromLocal(
		part,
		math.clamp(p.X / half.X, -1, 1),
		math.clamp(p.Y / half.Y, -1, 1),
		math.clamp(p.Z / half.Z, -1, 1)
	)
end

function RaidHealth.applyBulletHit(
	victim: Player,
	hitboxName: string,
	ammoId: string,
	fromPosition: Vector3,
	hitPosition: Vector3?
): BulletResult
	return RaidHealth.applyRoundHit(victim, hitboxName, Ammo.get(ammoId), fromPosition, hitPosition)
end

-- A hit resolved like a round through armor and the hit zone: a bullet's
-- AmmoStats, or a melee strike in the same shape (Melee.strike).
function RaidHealth.applyRoundHit(
	victim: Player,
	hitboxName: string,
	ammo: Ammo.AmmoStats?,
	fromPosition: Vector3,
	hitPosition: Vector3?
): BulletResult
	local result: BulletResult = { died = false, penetrated = false, ricochet = false, part = nil }
	local entry = entries[victim]
	local part = Health.partFromHitbox(hitboxName)
	if entry == nil or entry.state.dead or part == nil or ammo == nil then
		return result
	end
	result.part = part
	if RunService:IsStudio() then
		local distance = hitPosition and (hitPosition - fromPosition).Magnitude or 0
		print(
			`[RaidHealth] Studio: {victim.Name} hit in {hitboxName} by {ammo.id} from {math.floor(distance)} studs`
		)
		if Config.Debug.StudioGodMode then
			return result
		end
	end

	local zone = hitZone(victim, part, hitboxName, hitPosition)
	local armorItem, armorDef = armorFor(victim, part, zone)
	local armorState: Ballistics.ArmorState? = nil
	if armorItem ~= nil and armorDef ~= nil then
		armorState = { def = armorDef, durability = armorItem.durability or armorDef.durability }
	end
	local outcome = Ballistics.resolve(ammo, part, armorState, rng, zone)
	result.penetrated = outcome.penetrated
	result.ricochet = outcome.ricochet
	if armorItem ~= nil and armorState ~= nil and outcome.armorLoss > 0 then
		local left = math.max(0, armorState.durability - outcome.armorLoss)
		armorItem.durability = math.floor(left * 100 + 0.5) / 100
		entry.armorDirty = true
	end

	local now = os.clock()
	local hit = Health.applyHit(entry.state, part, Ballistics.toHitInfo(outcome), now, rng)
	entry.dirty = true
	Net.fireClient("DamageTaken", victim, part, fromPosition)
	if hit.died then
		result.died = true
		kill(victim, entry)
	else
		mirror(entry)
	end
	return result
end

-- Non-player humanoids. NPCs registered in AI/Npc get the full per-limb,
-- armor and hit-zone treatment there; anything else keeps plain Humanoid damage.
-- Call shape (Combat): applyNpcHit(model, hitboxName, ammoId, fromPosition, hitPosition, attacker)
function RaidHealth.applyNpcHit(
	model: Model,
	hitboxName: string,
	ammoId: string,
	fromPosition: Vector3?,
	hitPosition: Vector3?,
	attacker: Player?
): { died: boolean, part: BodyPart? }
	return RaidHealth.applyNpcRoundHit(
		model,
		hitboxName,
		Ammo.get(ammoId),
		fromPosition,
		hitPosition,
		attacker
	)
end

-- applyNpcHit with the round given directly (a melee strike, Melee.strike).
function RaidHealth.applyNpcRoundHit(
	model: Model,
	hitboxName: string,
	ammo: Ammo.AmmoStats?,
	fromPosition: Vector3?,
	hitPosition: Vector3?,
	attacker: Player?
): { died: boolean, part: BodyPart? }
	local npc = Npc.fromModel(model)
	if npc ~= nil then
		local origin = fromPosition or (if hitPosition then hitPosition else model:GetPivot().Position)
		local result = Npc.applyRoundHit(npc, hitboxName, ammo, origin, hitPosition, attacker)
		return { died = result.died, part = result.part }
	end
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local part = Health.partFromHitbox(hitboxName)
	if humanoid == nil or humanoid.Health <= 0 or part == nil or ammo == nil then
		return { died = false, part = part }
	end
	humanoid:TakeDamage(ammo.damage * NPC_MULTIPLIER[part])
	return { died = humanoid.Health <= 0, part = part }
end

local function step(now: number, dt: number)
	for player, entry in entries do
		local state = entry.state
		if state.dead then
			continue
		end
		local hpBefore = Health.total(state)
		if Health.tick(state, dt, now) then
			kill(player, entry)
			continue
		end
		if Health.total(state) ~= hpBefore then
			entry.dirty = true
			mirror(entry)
		end
		if
			Health.inPain(state, now) ~= entry.lastPain
			or (now < state.painkillerUntil) ~= entry.lastPainkiller
			or now - entry.lastPush >= IDLE_PUSH_INTERVAL
		then
			entry.dirty = true
		end
	end
end

function RaidHealth.start(options: Options?)
	if options ~= nil and options.onArmorChanged ~= nil then
		onArmorChanged = options.onArmorChanged
	end
	local accumulated = 0
	RunService.Heartbeat:Connect(function(dt)
		local now = os.clock()
		accumulated += dt
		if accumulated >= TICK_INTERVAL then
			-- Long hitches are capped so a frozen server doesn't bleed everyone out at once.
			step(now, math.min(accumulated, 1))
			accumulated = 0
		end
		for player, entry in entries do
			-- Track the highest point of a fall between ticks.
			if entry.fallPeak ~= nil then
				local character = player.Character
				local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
				if root ~= nil then
					entry.fallPeak = math.max(entry.fallPeak :: number, root.Position.Y)
				end
			end
			if entry.dirty and now - entry.lastPush >= PUSH_INTERVAL then
				push(player, entry, now)
			end
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		RaidHealth.remove(player)
	end)
end

return RaidHealth
