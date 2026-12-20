--!strict
-- NPC entities: registry, per-limb health with the same armor and hit-zone
-- rules as players, death, and the scheduler that ticks every brain at
-- 5-10 Hz (staggered), or 1 Hz when no player is within 600 studs.
--
-- Brains are plain handles: { tick, onShot, onNoise, destroy }. Senses hooks
-- in with Npc.setSensesHook so every brain sees fresh perception each tick.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Ammo = require(ReplicatedStorage.Shared.Ammo)
local ArmorSlots = require(ReplicatedStorage.Shared.ArmorSlots)
local Ballistics = require(ReplicatedStorage.Shared.Ballistics)
local EquipSlots = require(ReplicatedStorage.Shared.EquipSlots)
local GearMods = require(ReplicatedStorage.Shared.GearMods)
local Health = require(ReplicatedStorage.Shared.Health)
local HitZones = require(ReplicatedStorage.Shared.HitZones)
local Items = require(ReplicatedStorage.Shared.Items)
local NpcLogic = require(ReplicatedStorage.Shared.NpcLogic)
local Perception = require(ReplicatedStorage.Shared.Perception)
local Types = require(ReplicatedStorage.Shared.Types)
local Weapons = require(ReplicatedStorage.Shared.Weapons)
local GearLook = require(ReplicatedStorage.Shared.GearLook)
local NpcBody = require(script.Parent.NpcBody)

type BodyPart = Types.BodyPart
type ItemInstance = Types.ItemInstance
type GridState = Types.GridState

export type Faction = "drifter" | "yard"
export type Kind = "drifter" | "foreman" | "guard"

export type Loadout = {
	primary: ItemInstance?,
	holster: ItemInstance?,
	helmet: ItemInstance?,
	armor: ItemInstance?,
	rig: ItemInstance?,
	belt: ItemInstance?,
	backpack: ItemInstance?,
	headset: ItemInstance?,
	faceCover: ItemInstance?,
	eyewear: ItemInstance?,
	pockets: GridState,
}

-- A noise as one NPC heard it: `position` is its guess (with error), not the true source.
export type HeardEvent = {
	position: Vector3,
	kind: string,
	source: Instance?,
	team: string?,
	time: number,
	strength: number, -- 0..1
}

export type BrainHandle = {
	tick: (dt: number) -> (),
	onShot: (from: Vector3) -> (),
	onNoise: (event: HeardEvent) -> (),
	destroy: () -> (),
}

export type Awareness = { level: number, lastSeen: Perception.Vec3?, lastHeard: Perception.Vec3? }

-- What one NPC knows about one player.
export type TargetInfo = {
	player: Player,
	character: Model,
	awareness: Awareness,
	visible: boolean, -- line of sight on the last check
	lastVisibleAt: number, -- os.clock() of the last sighting (0 = never)
	position: Vector3, -- last seen root position
	head: Vector3, -- last seen head position
	velocity: Vector3, -- last seen velocity
}

export type PerceptionState = {
	targets: { [Player]: TargetInfo },
	target: TargetInfo?, -- best visible target at or above Perception.ALERT
	suspect: TargetInfo?, -- best visible target at or above Perception.SUSPICIOUS but not yet alert
	lastHeard: Vector3?,
	lastHeardAt: number,
	lastHeardKind: string?,
}

export type CombatState = {
	equipped: ("primary" | "holster")?,
	lastShot: number,
	reloadingUntil: number,
	rayParams: RaycastParams, -- excludes the NPC's own model
}

export type Npc = {
	id: string,
	model: Model,
	humanoid: Humanoid,
	root: BasePart,
	head: BasePart,
	faction: Faction,
	kind: Kind,
	tier: string,
	health: Health.HealthState,
	loadout: Loadout,
	brain: any,
	blackboard: any,
	alive: boolean,
	-- Beyond the contract:
	leader: Npc?, -- guards: their boss
	group: string?, -- drifters spawned together share a group id
	senses: Perception.Senses,
	perception: PerceptionState,
	combat: CombatState,
	spawnPosition: Vector3,
	far: boolean, -- no player within NpcLogic.FAR_DISTANCE: skip perception
	nearestPlayerDistance: number,
	nextTickAt: number,
	lastTickAt: number,
	lastShotAt: number, -- os.clock() when last hit by a bullet (0 = never)
	lastAttacker: (Player | Npc)?,
}

export type SpawnSpec = {
	kind: Kind,
	faction: Faction,
	tier: string,
	position: Vector3,
	loadout: Loadout,
	brain: (npc: Npc) -> BrainHandle,
	leader: Npc?,
	group: string?,
	-- Alias for `group` used by the Director.
	groupId: string?,
	-- Initial blackboard values; a brain may replace the table but should keep these.
	blackboard: { [string]: any }?,
	senses: Perception.Senses?,
}

export type BulletResult = { died: boolean, penetrated: boolean, part: BodyPart? }

local HEALTH_INTERVAL = 0.25
local CORPSE_SECONDS = 180

local Npc = {}

local alive: { Npc } = {}
local byModel: { [Model]: Npc } = {}
local diedCallbacks: { (npc: Npc, killer: (Player | Npc)?) -> () } = {}
local sensesHook: ((npc: Npc, dt: number) -> ())? = nil
local nextId = 0
local spawnIndex = 0

local folder = Instance.new("Folder")
folder.Name = "NPCs"
folder.Parent = workspace
Npc.folder = folder

local random = Random.new()
local function rng(): number
	return random:NextNumber()
end

local function mirror(npc: Npc)
	if not npc.alive or npc.humanoid.Health <= 0 then
		return
	end
	local hp, max = Health.total(npc.health)
	npc.humanoid.MaxHealth = 100
	npc.humanoid.Health = math.clamp(hp / max * 100, 1, 100)
end

local function die(npc: Npc, killer: (Player | Npc)?)
	if not npc.alive then
		return
	end
	npc.alive = false
	npc.health.dead = true
	local index = table.find(alive, npc)
	if index ~= nil then
		table.remove(alive, index)
	end
	if npc.humanoid.Health > 0 then
		npc.humanoid.Health = 0
	end
	local brain = npc.brain
	if brain ~= nil then
		local ok, err = pcall(brain.destroy)
		if not ok then
			warn(`[Npc] {npc.id} brain destroy failed: {err}`)
		end
	end
	NpcBody.setWeaponVisual(npc.model, nil)
	for _, callback in diedCallbacks do
		task.spawn(callback, npc, killer)
	end
	local model = npc.model
	task.delay(CORPSE_SECONDS, function()
		byModel[model] = nil
		model:Destroy()
	end)
end

local function defaultEquipped(loadout: Loadout): ("primary" | "holster")?
	if loadout.primary ~= nil and Weapons.get(loadout.primary.defId) ~= nil then
		return "primary"
	elseif loadout.holster ~= nil and Weapons.get(loadout.holster.defId) ~= nil then
		return "holster"
	end
	return nil
end

-- The weapon the NPC holds, with its stats.
function Npc.weapon(npc: Npc): (ItemInstance?, Weapons.WeaponStats?)
	local slot = npc.combat.equipped
	local item = if slot == "primary"
		then npc.loadout.primary
		elseif slot == "holster" then npc.loadout.holster
		else nil
	if item == nil then
		return nil, nil
	end
	return item, Weapons.get(item.defId)
end

-- Switch to another weapon slot (cancels a reload) and update the visual.
function Npc.equip(npc: Npc, slot: ("primary" | "holster")?)
	npc.combat.equipped = slot
	npc.combat.reloadingUntil = 0
	local item = Npc.weapon(npc)
	local def = if item then Items.get(item.defId) else nil
	if def == nil then
		NpcBody.setWeaponVisual(npc.model, nil)
	elseif def.slot == "primary" then
		NpcBody.setWeaponVisual(npc.model, "long")
	else
		NpcBody.setWeaponVisual(npc.model, "short")
	end
end

-- What an NPC visibly wears: its real gear, worn kit included (Drifters roll
-- face covers, eyewear and headsets as real items; Director). The Foreman
-- always hides his face behind an eye-slot balaclava stand-in.
local function gearFor(spec: SpawnSpec): GearLook.Loadout
	local l = spec.loadout
	local function id(item: Types.ItemInstance?): string?
		return if item then item.defId else nil
	end
	local fallback: { [string]: string? } = {}
	if spec.kind == "foreman" then
		fallback.faceCover = "balaclava_slot"
	end
	local worn = EquipSlots.wornLooks(l :: any, fallback, Items.get)
	return {
		helmet = id(l.helmet),
		armor = id(l.armor),
		rig = id(l.rig),
		belt = id(l.belt),
		backpack = id(l.backpack),
		parts = GearMods.lookParts(l :: any),
		faceCover = worn.faceCover,
		eyewear = worn.eyewear,
		headset = worn.headset,
	}
end

function Npc.spawn(spec: SpawnSpec): Npc
	nextId += 1
	spawnIndex += 1
	local id = `npc_{nextId}`
	local body = NpcBody.build({
		kind = spec.kind,
		faction = spec.faction,
		hasArmor = spec.loadout.armor ~= nil or ArmorSlots.armorBlocked(spec.loadout),
		hasHelmet = spec.loadout.helmet ~= nil,
		seed = nextId,
		gear = gearFor(spec),
	})
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { body.model }
	params.IgnoreWater = true
	local now = os.clock()
	local npc: Npc = {
		id = id,
		model = body.model,
		humanoid = body.humanoid,
		root = body.root,
		head = body.head,
		faction = spec.faction,
		kind = spec.kind,
		tier = spec.tier,
		health = Health.new(),
		loadout = spec.loadout,
		brain = nil,
		blackboard = spec.blackboard,
		alive = true,
		leader = spec.leader,
		group = spec.group or spec.groupId,
		senses = (spec.senses or Perception.DEFAULT) :: any,
		perception = {
			targets = {},
			target = nil,
			suspect = nil,
			lastHeard = nil,
			lastHeardAt = 0,
			lastHeardKind = nil,
		},
		combat = {
			equipped = defaultEquipped(spec.loadout),
			lastShot = 0,
			reloadingUntil = 0,
			rayParams = params,
		},
		spawnPosition = spec.position,
		far = false,
		nearestPlayerDistance = math.huge,
		nextTickAt = now + NpcLogic.stagger(spawnIndex, NpcLogic.NEAR_INTERVAL),
		lastTickAt = now,
		lastShotAt = 0,
		lastAttacker = nil,
	}
	body.model:SetAttribute("NpcId", id)
	body.model:PivotTo(CFrame.new(spec.position + Vector3.new(0, 3.2, 0)))
	body.model.Parent = folder
	NpcBody.claimServerOwnership(body.model)
	byModel[body.model] = npc
	table.insert(alive, npc)
	Npc.equip(npc, npc.combat.equipped)

	body.humanoid.Died:Connect(function()
		-- Fell out of the map or was killed some other way.
		die(npc, npc.lastAttacker)
	end)

	npc.brain = spec.brain(npc)
	return npc
end

function Npc.all(): { Npc }
	return table.clone(alive)
end

function Npc.fromModel(model: Model): Npc?
	return byModel[model]
end

function Npc.count(faction: Faction?): number
	if faction == nil then
		return #alive
	end
	local n = 0
	for _, npc in alive do
		if npc.faction == faction then
			n += 1
		end
	end
	return n
end

function Npc.onDied(callback: (npc: Npc, killer: (Player | Npc)?) -> ())
	table.insert(diedCallbacks, callback)
end

-- Senses registers itself here so perception runs right before each brain tick.
function Npc.setSensesHook(hook: (npc: Npc, dt: number) -> ())
	sensesHook = hook
end

-- Turn to face a point (horizontal only). Turns off AutoRotate until the next move order.
function Npc.face(npc: Npc, point: Vector3)
	local root = npc.root
	local pos = root.Position
	local flat = Vector3.new(point.X, pos.Y, point.Z)
	if (flat - pos).Magnitude < 0.1 then
		return
	end
	npc.humanoid.AutoRotate = false
	root.CFrame = CFrame.lookAt(pos, flat)
end

-- Every grid the NPC carries: rig, pockets, then backpack.
function Npc.grids(npc: Npc): { GridState }
	local grids: { GridState } = {}
	local rig = npc.loadout.rig
	if rig ~= nil and rig.contents ~= nil then
		table.insert(grids, rig.contents)
	end
	table.insert(grids, npc.loadout.pockets)
	local pack = npc.loadout.backpack
	if pack ~= nil and pack.contents ~= nil then
		table.insert(grids, pack.contents)
	end
	return grids
end

local function armorFor(npc: Npc, part: BodyPart, zone: Types.HitZone?): (ItemInstance?, Types.ArmorDef?)
	-- Same rule as players: body armor, else an armored rig; helmet, else a
	-- face cover that covers the zone.
	return ArmorSlots.protector(npc.loadout, part, zone)
end

-- Same measurement as RaidHealth: where on the hitbox the round landed.
local function hitZone(model: Model, part: BodyPart, hitboxName: string, position: Vector3?): Types.HitZone?
	if position == nil then
		return nil
	end
	local boxName = if part == "head"
		then "Head"
		elseif part == "thorax" then (if model:FindFirstChild("UpperTorso")
			then "UpperTorso"
			else "Torso")
		elseif part == "stomach" then (if model:FindFirstChild("LowerTorso")
			then "LowerTorso"
			else "Torso")
		else hitboxName
	local box = model:FindFirstChild(boxName)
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

function Npc.applyBulletHit(
	npc: Npc,
	hitboxName: string,
	ammoId: string,
	fromPosition: Vector3,
	hitPosition: Vector3?,
	attacker: (Player | Npc)?
): BulletResult
	return Npc.applyRoundHit(npc, hitboxName, Ammo.get(ammoId), fromPosition, hitPosition, attacker)
end

-- A hit resolved like a round: a bullet's AmmoStats, or a melee strike in
-- the same shape (Melee.strike).
function Npc.applyRoundHit(
	npc: Npc,
	hitboxName: string,
	ammo: Ammo.AmmoStats?,
	fromPosition: Vector3,
	hitPosition: Vector3?,
	attacker: (Player | Npc)?
): BulletResult
	local result: BulletResult = { died = false, penetrated = false, part = nil }
	local part = Health.partFromHitbox(hitboxName)
	if not npc.alive or npc.health.dead or part == nil or ammo == nil then
		return result
	end
	result.part = part

	local zone = hitZone(npc.model, part, hitboxName, hitPosition)
	local armorItem, armorDef = armorFor(npc, part, zone)
	local armorState: Ballistics.ArmorState? = nil
	if armorItem ~= nil and armorDef ~= nil then
		armorState = { def = armorDef, durability = armorItem.durability or armorDef.durability }
	end
	local outcome = Ballistics.resolve(ammo, part, armorState, rng, zone)
	result.penetrated = outcome.penetrated
	if armorItem ~= nil and armorState ~= nil and outcome.armorLoss > 0 then
		local left = math.max(0, armorState.durability - outcome.armorLoss)
		armorItem.durability = math.floor(left * 100 + 0.5) / 100
	end

	local now = os.clock()
	if attacker ~= nil then
		npc.lastAttacker = attacker
	end
	npc.lastShotAt = now
	local hit = Health.applyHit(npc.health, part, Ballistics.toHitInfo(outcome), now, rng)
	if hit.died then
		result.died = true
		die(npc, attacker)
		return result
	end
	mirror(npc)
	local brain = npc.brain
	if brain ~= nil then
		local ok, err = pcall(brain.onShot, fromPosition)
		if not ok then
			warn(`[Npc] {npc.id} onShot failed: {err}`)
		end
	end
	return result
end

-- Meds and other outside changes to npc.health: re-check death and mirror.
function Npc.healthChanged(npc: Npc)
	if npc.health.dead then
		die(npc, npc.lastAttacker)
	else
		mirror(npc)
	end
end

-- Positions of living raid characters, refreshed once per frame for the scheduler.
local playerRoots: { Vector3 } = {}
local function refreshPlayerRoots()
	table.clear(playerRoots)
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if root ~= nil and humanoid ~= nil and humanoid.Health > 0 then
			table.insert(playerRoots, root.Position)
		end
	end
end

local function nearestPlayer(position: Vector3): number
	local best = math.huge
	for _, p in playerRoots do
		local d = (p - position).Magnitude
		if d < best then
			best = d
		end
	end
	return best
end

local function healthStep(dt: number, now: number)
	for i = #alive, 1, -1 do
		local npc = alive[i]
		local state = npc.health
		-- NPCs don't starve; only bleeding matters.
		state.energy = 100
		state.hydration = 100
		local before = Health.total(state)
		if Health.tick(state, dt, now) then
			die(npc, npc.lastAttacker)
		elseif Health.total(state) ~= before then
			mirror(npc)
		end
	end
end

local function brainStep(now: number)
	local refreshed = false
	-- Iterate a snapshot by index: a brain may kill or spawn NPCs while ticking.
	for i = #alive, 1, -1 do
		local npc = alive[i]
		if npc == nil or not npc.alive or now < npc.nextTickAt then
			continue
		end
		if not refreshed then
			refreshPlayerRoots()
			refreshed = true
		end
		local dt = math.min(now - npc.lastTickAt, 1.5)
		npc.lastTickAt = now
		npc.nearestPlayerDistance = nearestPlayer(npc.root.Position)
		npc.far = npc.nearestPlayerDistance > NpcLogic.FAR_DISTANCE
		npc.nextTickAt = now
			+ NpcLogic.tickInterval(npc.nearestPlayerDistance) * (0.9 + random:NextNumber() * 0.2)
		local hook = sensesHook
		if hook ~= nil and not npc.far then
			local ok, err = pcall(hook, npc, dt)
			if not ok then
				warn(`[Npc] {npc.id} senses failed: {err}`)
			end
		end
		local brain = npc.brain
		if brain ~= nil and npc.alive then
			local ok, err = pcall(brain.tick, dt)
			if not ok then
				warn(`[Npc] {npc.id} brain failed: {err}`)
			end
		end
	end
end

local started = false
function Npc.start()
	if started then
		return
	end
	started = true
	local healthAccumulated = 0
	RunService.Heartbeat:Connect(function(dt)
		local now = os.clock()
		healthAccumulated += dt
		if healthAccumulated >= HEALTH_INTERVAL then
			healthStep(math.min(healthAccumulated, 1), now)
			healthAccumulated = 0
		end
		brainStep(now)
	end)
end

return Npc
