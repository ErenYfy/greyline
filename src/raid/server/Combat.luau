--!strict
-- Server-authoritative shooting. The client sends where it fired from and in
-- which direction; the server checks the weapon, chamber, fire mode, rate,
-- condition and origin, applies spread, and flies the round as a projectile
-- (gravity, drag, travel time) itself.
--
-- A weapon fires its chambered round; the next round is then fed from the
-- magazine. Reloading swaps in the fullest compatible magazine the player
-- carries (rig, then pockets, then backpack). An empty chamber costs extra
-- time to rack.
-- Shotgun shells fire several pellets (Ammo.pellets), each its own projectile.
-- Weapons with a fixed internal magazine (the M12's tube) never swap magazines:
-- reloading loads carried shells one at a time and firing interrupts it.
--
-- Projectiles: a Heartbeat loop steps every live round with Projectile.step
-- and tests each segment two ways. The world and NPCs: a raycast that excludes
-- the shooter and EVERY player character. Players: their hitboxes rewound by
-- the shooter's ping (HitboxHistory). Players are only ever tested the second
-- way, so one round can't hit a player twice. The nearer hit wins.
--
-- Condition: each shot wears the weapon and heats it (WeaponCondition); heat
-- cools over time and slows the fire rate; a malfunction blocks the trigger
-- until FixMalfunction (a timed action under the ItemUse lock).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

local Ammo = require(ReplicatedStorage.Shared.Ammo)
local EquipSlots = require(ReplicatedStorage.Shared.EquipSlots)
local Grid = require(ReplicatedStorage.Shared.Grid)
local Items = require(ReplicatedStorage.Shared.Items)
local Magazine = require(ReplicatedStorage.Shared.Magazine)
local Melee = require(ReplicatedStorage.Shared.Melee)
local Net = require(ReplicatedStorage.Shared.Net)
local Projectile = require(ReplicatedStorage.Shared.Projectile) :: any
local Recoil = require(ReplicatedStorage.Shared.Recoil)
local Types = require(ReplicatedStorage.Shared.Types)
local UseAnim = require(ReplicatedStorage.Shared.UseAnim)
local Validate = require(ReplicatedStorage.Shared.Validate)
local WeaponArt = require(ReplicatedStorage.Shared.WeaponArt)
local WeaponCondition = require(ReplicatedStorage.Shared.WeaponCondition)
local WeaponMods = require(ReplicatedStorage.Shared.WeaponMods)
local Weapons = require(ReplicatedStorage.Shared.Weapons)
local Inventory = require(ServerScriptService.Common.Inventory)
local ItemUse = require(ServerScriptService.Common.ItemUse)
local PlayerData = require(ServerScriptService.Common.PlayerData)
local RateLimiter = require(ServerScriptService.Common.RateLimiter)
local HitboxHistory = require(script.Parent.HitboxHistory)
local Movement = require(script.Parent.Movement)
local RaidHealth = require(script.Parent.RaidHealth)
local RaidPlayers = require(script.Parent.RaidPlayers)
local Vec = require(script.Parent.Vec)
local Noise = require(script.Parent.AI.Noise)

type ItemInstance = Types.ItemInstance
type GridState = Types.GridState
type Handling = Types.Handling
type ProfileData = PlayerData.ProfileData

local MAX_ORIGIN_OFFSET = 7 -- studs between the claimed muzzle origin and the server's head position
local RATE_TOLERANCE = 0.8 -- accept shots slightly faster than rpm for network jitter
local SEMI_MIN_INTERVAL = 0.07 -- fastest a semi-auto trigger can be pulled
local MAX_PELLETS = 12 -- cap on projectiles (and ShotFired events) per shot
local MAX_FLIGHT = 3 -- seconds a round may fly
local DEFAULT_DRAG = 0.08
local MOVING_SPEED = 2 -- studs/s of horizontal speed that counts as moving for spread
local COOL_INTERVAL = 0.1
local BUSY_AFTER_SHOT = 0.3 -- seconds after a shot the weapon counts as firing (ModOps)

local FIRE_MODES: { string } = { "semi", "auto", "bolt", "pump" }
local WEAPON_SLOTS: { Types.WeaponSlot } = EquipSlots.WEAPONS

local rng = Random.new()
-- Players loading an internal magazine shell by shell; the token cancels a load.
local shellLoads: { [Player]: number } = {}
local shellToken = 0
-- A malfunction being cleared: which weapon, and when the action ends.
type Fixing = { uid: string, endsAt: number }
local fixing: { [Player]: Fixing } = {}
-- Rounded heat last sent in WeaponState, so cooling only pushes on change.
local sentHeat: { [Player]: number } = {}
-- What the current reload is, for animations only (the server's own timing
-- is reloadingUntil): "tactical" | "empty" | "rack" | "shell", and its length.
type ReloadInfo = { kind: string, seconds: number }
local reloadInfo: { [Player]: ReloadInfo } = {}

local Combat = {}

-- Uid of the weapon in hand at the last equip: an inventory swap between the
-- two primary slots puts a different gun in the equipped slot, which must
-- reset like a fresh draw (no reload carrying over to the other gun).
local equippedUid: { [Player]: string } = {}

local onInventoryChanged: (Player) -> () = function(_player: Player) end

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

-- The melee weapon in the player's melee slot and its stats (nil without one).
local function meleeItem(player: Player): (ItemInstance?, Types.MeleeDef?)
	local data = PlayerData.get(player)
	local item = if data then Inventory.getSlot(data, "melee") else nil
	local stats = if item then Melee.statsOf(Items.get(item.defId)) else nil
	if item == nil or stats == nil then
		return nil, nil
	end
	return item, stats
end

-- The melee weapon in hand: drawn (melee key) and still in the melee slot.
function Combat.meleeInHand(player: Player): (ItemInstance?, Types.MeleeDef?)
	local state = RaidPlayers.get(player)
	if state == nil or not state.meleeDrawn then
		return nil, nil
	end
	return meleeItem(player)
end

-- Handling over the weapon's whole part tree (recoil, ergonomics, velocity, loudness...).
function Combat.handlingOf(item: ItemInstance): Handling
	return WeaponMods.aggregate(item)
end

-- The weapon's selected fire mode, falling back to its first (default) mode.
function Combat.fireModeOf(item: ItemInstance, stats: Weapons.WeaponStats): Types.FireMode
	local modes = stats.fireModes
	local selected = item.fireMode
	if selected ~= nil and table.find(modes, selected) ~= nil then
		return selected
	end
	if #modes > 0 then
		return modes[1]
	end
	return if stats.fireMode == "auto" then "auto" else "semi"
end

-- Path of the first empty required slot, nil when the weapon is complete.
local function missingPart(item: ItemInstance): string?
	local _, missing = WeaponMods.isComplete(item)
	return missing
end

local function roundTo(x: number, step: number): number
	return math.floor(x / step + 0.5) * step
end

local function isFixing(player: Player): boolean
	local f = fixing[player]
	return f ~= nil and f.endsAt > os.clock() and ItemUse.busy(player)
end

function Combat.pushWeaponState(player: Player)
	local state = RaidPlayers.get(player)
	local item, stats = equippedItem(player)
	local melee = Combat.meleeInHand(player)
	local mag = if item then item.mag else nil
	local heat = if item then roundTo(item.heat or 0, 0.05) else 0
	sentHeat[player] = heat
	-- Reload animation: the kind and length go to the owner in WeaponState and,
	-- as character attributes, to everyone else (third-person pose).
	local busy = state ~= nil and state.reloadingUntil > os.clock()
	local info = if busy then reloadInfo[player] else nil
	if not busy then
		reloadInfo[player] = nil
	end
	local character = player.Character
	if character ~= nil then
		character:SetAttribute("WeaponAction", if info then info.kind else nil)
		character:SetAttribute("WeaponActionSeconds", if info then info.seconds else nil)
	end
	Net.fireClient("WeaponState", player, {
		-- "melee" while the melee weapon is in hand (no gun then).
		equipped = if melee ~= nil then "melee" elseif state then state.equipped else nil,
		itemId = if item then item.defId else nil,
		meleeId = if melee then melee.defId else nil,
		magDefId = if mag then mag.defId else nil,
		chambered = item ~= nil and item.chambered ~= nil,
		magCount = if mag then Magazine.count(mag) else nil,
		magCapacity = if mag then Magazine.capacity(mag) else 0,
		-- Loading shells into a tube doesn't block the trigger: firing interrupts it.
		reloading = state ~= nil and state.reloadingUntil > os.clock() and shellLoads[player] == nil,
		loadingShells = shellLoads[player] ~= nil,
		-- Phase 4.
		weaponId = if item then item.defId else nil,
		fireMode = if item and stats then Combat.fireModeOf(item, stats) else nil,
		fireModes = if stats then stats.fireModes else nil,
		malfunction = if item then item.malfunction else nil,
		fixing = isFixing(player),
		durability = if item then math.floor((item.durability or 100) + 0.5) else nil,
		heat = heat,
		-- Part tree flattened: slot path -> part id ("handguard/rail_bottom" = "grip_vert_post").
		mods = if item then WeaponMods.flatten(item) else nil,
		-- First empty required slot path; the weapon can't fire while set.
		incomplete = if item and stats then missingPart(item) else nil,
		handling = if item and stats then Combat.handlingOf(item) else nil,
		-- Animation only: which reload this is and how long the server times it.
		reloadKind = if info then info.kind else nil,
		reloadSeconds = if info then info.seconds else nil,
	})
end

local function noPhysics(part: BasePart)
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Massless = true
	part.Anchored = false
end

local function weldTo(anchor: BasePart, part: BasePart)
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = anchor
	weld.Part1 = part
	weld.Parent = part
end

local function findAttachment(root: Instance, name: string): Attachment?
	local found = root:FindFirstChild(name, true)
	return if found ~= nil and found:IsA("Attachment") then found :: Attachment else nil
end

-- Moves `model` so its attachment `from` lands on the world frame `target`.
local function alignTo(model: Model, from: Attachment, target: CFrame)
	model:PivotTo(target * from.WorldCFrame:Inverse() * model:GetPivot())
end

local function assetModel(folderName: string, id: string): Model?
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local folder = if assets then assets:FindFirstChild(folderName) else nil
	local model = if folder then folder:FindFirstChild(id) else nil
	return if model ~= nil and model:IsA("Model") then model :: Model else nil
end

-- The art model from Assets with its mods mounted, welded to `anchor`; nil
-- when the weapon has no art yet (mods without art are skipped). With `at`
-- the handle is placed there (slung on the back), else the grip goes in the
-- right hand.
local function assetVisual(item: ItemInstance, anchor: BasePart, name: string, at: CFrame?): Model?
	local source = assetModel("Weapons", item.defId)
	if source == nil then
		return nil
	end
	local model = source:Clone()
	local handle = model.PrimaryPart or model:FindFirstChild("Handle")
	if handle == nil or not handle:IsA("BasePart") then
		model:Destroy()
		return nil
	end
	model.Name = name
	if at ~= nil then
		model:PivotTo(at * (handle :: BasePart).CFrame:ToObjectSpace(model:GetPivot()))
	else
		local handGrip = findAttachment(anchor, "RightGripAttachment")
		local target = if handGrip then handGrip.WorldCFrame else anchor.CFrame * CFrame.new(0, -0.2, 0)
		local grip = findAttachment(model, "RightGrip")
		if grip ~= nil then
			alignTo(model, grip, target)
		else
			model:PivotTo(target)
		end
	end
	-- Parts with art, down the tree: each snaps onto Mount_<slot> of the model
	-- it hangs on (its parent part's art, else the gun's own model). Factory
	-- parts the weapon art already has (its Group attributes) aren't drawn again.
	local artGroups: { [string]: boolean } = {}
	for _, d in model:GetDescendants() do
		local group = d:GetAttribute("Group")
		if d:IsA("BasePart") and type(group) == "string" then
			artGroups[group] = true
		end
	end
	local defaults = WeaponMods.defaultsOf(item.defId)
	local function mountParts(node: ItemInstance, host: Model, prefix: string, factory: boolean)
		for name, part in node.mods or {} do
			local path = if prefix == "" then name else `{prefix}/{name}`
			local isFactory = factory and defaults[path] == part.defId
			local baked = WeaponArt.bakedInWeapon(part.defId, isFactory, path, name, artGroups)
			local partSource = if baked then nil else assetModel("Mods", part.defId)
			local mount = findAttachment(host, `Mount_{name}`)
			local nextHost = host
			if partSource ~= nil and mount ~= nil then
				local partModel = partSource:Clone()
				local partMount = findAttachment(partModel, "Mount")
				if partMount ~= nil then
					alignTo(partModel, partMount, mount.WorldCFrame)
				else
					partModel:PivotTo(mount.WorldCFrame)
				end
				partModel.Parent = model
				nextHost = partModel
			end
			mountParts(part, nextHost, path, isFactory)
		end
	end
	mountParts(item, model, "", true)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			local part = d :: BasePart
			noPhysics(part)
			if part ~= handle then
				weldTo(handle :: BasePart, part)
			end
		end
	end
	noPhysics(handle :: BasePart)
	weldTo(anchor, handle :: BasePart)
	return model
end

-- Where a slung primary's handle sits: on the back of the upper torso, muzzle
-- up over one shoulder (-Z is the muzzle, so the X turn points it up). The
-- second slung gun (pistol in hand, both primaries on the back) crosses the
-- first.
local function slingFrame(torso: BasePart, index: number): CFrame
	local tilt = if index == 1 then -40 else 40
	return torso.CFrame
		* CFrame.new(0, -0.55, 0.75 + (index - 1) * 0.25)
		* CFrame.Angles(0, 0, math.rad(tilt))
		* CFrame.Angles(math.rad(90), 0, 0)
end

-- A plain stand-in block when the weapon has no art.
local function standInVisual(item: ItemInstance, anchor: BasePart, name: string, at: CFrame): BasePart
	local def = Items.get(item.defId)
	local isLong = def ~= nil and def.slot == "primary"
	local p = Instance.new("Part")
	p.Name = name
	p.Size = if isLong then Vector3.new(0.35, 0.6, 3.4) else Vector3.new(0.3, 0.55, 1.1)
	p.Color = Color3.fromRGB(38, 40, 38)
	p.Material = Enum.Material.Metal
	noPhysics(p)
	p.CFrame = at * CFrame.new(0, 0, -p.Size.Z / 2 + 0.4)
	weldTo(anchor, p)
	return p
end

-- Primaries not in hand, slung on the back (third person only; the owner's
-- camera hides them in first person like the held weapon).
local function updateSlung(player: Player, character: Model)
	for _, child in character:GetChildren() do
		if child.Name == "SlungVisual" then
			child:Destroy()
		end
	end
	local state = RaidPlayers.get(player)
	local data = PlayerData.get(player)
	local torso = character:FindFirstChild("UpperTorso") :: BasePart?
	if state == nil or data == nil or torso == nil or not state.alive then
		return
	end
	local index = 0
	for _, slot in { "primary", "primary2" } :: { Types.EquipSlot } do
		local item = Inventory.getSlot(data, slot)
		if item ~= nil and slot ~= state.equipped then
			index += 1
			local at = slingFrame(torso, index)
			local visual: Instance = assetVisual(item, torso, "SlungVisual", at)
				or standInVisual(item, torso, "SlungVisual", at)
			visual.Parent = character
		end
	end
end

-- The weapon on the character's right hand: the art model (with mods) when
-- Assets has it, else a plain stand-in block.
local function updateVisual(player: Player)
	local character = player.Character
	if character == nil then
		return
	end
	local old = character:FindFirstChild("WeaponVisual")
	if old then
		old:Destroy()
	end
	updateSlung(player, character)
	local item = equippedItem(player)
	local hand = character:FindFirstChild("RightHand") :: BasePart?
	if item == nil or hand == nil then
		return
	end
	local art = assetVisual(item, hand, "WeaponVisual", nil)
	if art ~= nil then
		art.Parent = character
		return
	end
	standInVisual(item, hand, "WeaponVisual", hand.CFrame * CFrame.new(0, -0.2, 0)).Parent = character
end

local function cancelFix(player: Player)
	if fixing[player] ~= nil then
		if isFixing(player) then
			ItemUse.cancel(player)
		end
		fixing[player] = nil
	end
end

-- Puts a gun slot, the melee weapon ("melee") or nothing in hand. Like an
-- empty gun slot, drawing an empty melee slot leaves the hands empty.
function Combat.equip(player: Player, slot: (Types.WeaponSlot | "melee")?)
	local state = RaidPlayers.get(player)
	if state == nil then
		return
	end
	local melee = slot == "melee"
	state.meleeDrawn = melee and meleeItem(player) ~= nil
	state.equipped = if melee then nil else slot :: Types.WeaponSlot?
	local item = equippedItem(player)
	equippedUid[player] = if item then item.uid else nil
	state.reloadingUntil = 0
	shellLoads[player] = nil
	cancelFix(player)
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
Combat.hitboxName = hitboxName

-- A random direction within `degrees` of `direction` (uniform over the cone's disk).
local function scatter(direction: Vector3, degrees: number): Vector3
	if degrees <= 0 then
		return direction.Unit
	end
	local radius = math.tan(math.rad(degrees)) * math.sqrt(rng:NextNumber())
	local angle = rng:NextNumber() * math.pi * 2
	local frame = CFrame.lookAt(Vector3.zero, direction.Unit)
	local right = frame.RightVector * (math.cos(angle) * radius)
	local up = frame.UpVector * (math.sin(angle) * radius)
	return (frame.LookVector + right + up).Unit
end

-- Projectiles ----------------------------------------------------------------

export type ShotInfo = {
	shooter: number,
	weaponId: string,
	ammoId: string,
	origin: Vector3,
	velocity: Vector3,
	drag: number,
	suppressed: boolean,
	tracer: boolean,
	id: number,
}

-- One raycast filter shared by the pellets of a round: the caller's excludes
-- plus every player character (players are hit through HitboxHistory only).
type Filter = { params: RaycastParams, base: { Instance }, version: number }

type Flight = {
	id: number,
	shot: any, -- Projectile.Shot, in Projectile's vector representation (see Vec)
	shooter: Player?,
	ammoId: string,
	origin: Vector3,
	filter: Filter,
	attacker: any,
	rewind: number,
	travelled: number,
	maxDistance: number,
	expires: number,
}

local flights: { Flight } = {}
local nextShotId = 0

local function newFilter(params: RaycastParams): Filter
	local base: { Instance } = {}
	if params.FilterType == Enum.RaycastFilterType.Exclude then
		base = table.clone(params.FilterDescendantsInstances)
	end
	local own = RaycastParams.new()
	own.FilterType = Enum.RaycastFilterType.Exclude
	own.IgnoreWater = params.IgnoreWater
	own.CollisionGroup = params.CollisionGroup
	return { params = own, base = base, version = -1 }
end

local function refreshFilter(filter: Filter)
	local version = HitboxHistory.version()
	if filter.version == version then
		return
	end
	filter.version = version
	local list = table.clone(filter.base)
	for _, character in HitboxHistory.characters() do
		table.insert(list, character)
	end
	filter.params.FilterDescendantsInstances = list
end

local function hitPlayer(f: Flight, hit: HitboxHistory.PlayerHit, direction: Vector3)
	RaidHealth.applyBulletHit(hit.player, hit.hitbox, f.ammoId, f.origin, hit.position)
	Net.fireAll("BulletImpact", hit.position, -direction, "Flesh", true)
end

local function hitWorld(f: Flight, result: RaycastResult)
	local part = result.Instance
	local model = part:FindFirstAncestorOfClass("Model")
	local humanoid = model and model:FindFirstChildOfClass("Humanoid")
	local hitCharacter = false
	if model ~= nil and humanoid ~= nil and humanoid.Health > 0 then
		hitCharacter = true
		RaidHealth.applyNpcHit(model, hitboxName(part), f.ammoId, f.origin, result.Position, f.attacker)
	end
	local material = if hitCharacter then "Flesh" else result.Material.Name
	Net.fireAll("BulletImpact", result.Position, result.Normal, material, hitCharacter)
end

-- Advances one round by dt. True when it is finished (hit, out of range or time).
local function stepFlight(f: Flight, dt: number, now: number): boolean
	local rawA, rawB = Projectile.step(f.shot, dt)
	local a = Vec.from(rawA)
	local b = Vec.from(rawB)
	local segment = b - a
	local length = segment.Magnitude
	local remaining = f.maxDistance - f.travelled
	local last = now >= f.expires
	if length > remaining then
		b = a + segment * (remaining / length)
		segment = b - a
		length = remaining
		last = true
	end
	f.travelled += length
	if length <= 1e-4 then
		return last
	end
	refreshFilter(f.filter)
	local world = Workspace:Raycast(a, segment, f.filter.params)
	local worldT = if world then (world.Position - a).Magnitude / length else math.huge
	local playerHit = HitboxHistory.segmentHit(a, b, now - f.rewind, f.shooter)
	if playerHit ~= nil and playerHit.t <= worldT then
		hitPlayer(f, playerHit, segment.Unit)
		return true
	end
	if world ~= nil then
		hitWorld(f, world)
		return true
	end
	return last
end

local function stepAll(dt: number)
	if #flights == 0 then
		return
	end
	local now = os.clock()
	local i = 1
	while i <= #flights do
		local f = flights[i]
		local ok, result = pcall(stepFlight, f, dt, now)
		if not ok then
			warn(`[Combat] projectile {f.id} failed: {result}`)
		end
		if not ok or result then
			flights[i] = flights[#flights]
			flights[#flights] = nil
		else
			i += 1
		end
	end
end

-- Fires one round (every pellet of it) from `origin` along `direction` as
-- projectiles, and tells every client (ShotFired). `shooterId` is the
-- shooter's UserId (0 for AI); `direction` already includes aim error/spread.
-- `handling` (nil for AI) scales muzzle velocity and marks suppressed shots.
-- `params` excludes the shooter (any extra excludes are kept). Hits on players
-- go through RaidHealth.applyBulletHit (targets rewound by the shooter's
-- ping), other humanoids through RaidHealth.applyNpcHit with `attacker`.
-- Returns the ShotFired ids.
function Combat.fireRound(
	shooterId: number,
	origin: Vector3,
	direction: Vector3,
	ammoId: string,
	stats: Weapons.WeaponStats,
	handling: Handling?,
	params: RaycastParams,
	attacker: any
): { number }
	local ids: { number } = {}
	local ammo = Ammo.get(ammoId)
	if ammo == nil or direction.Magnitude < 1e-3 then
		return ids
	end
	local shooter = if shooterId ~= 0 then Players:GetPlayerByUserId(shooterId) else nil
	local rewind = HitboxHistory.rewindFor(shooter)
	local speed = ammo.velocity * (if handling then handling.velocity else 1)
	local drag = ammo.drag or DEFAULT_DRAG
	local suppressed = handling ~= nil and handling.suppressed
	local filter = newFilter(params)
	local pellets = math.min(Ammo.pelletCount(ammo), MAX_PELLETS)
	local cone = if pellets > 1 then stats.pelletSpread or 0 else 0
	local now = os.clock()
	for _ = 1, pellets do
		local dir = scatter(direction, cone)
		local velocity = dir * speed
		nextShotId += 1
		local flight: Flight = {
			id = nextShotId,
			shot = { position = Vec.to(origin), velocity = Vec.to(velocity), time = 0, drag = drag },
			shooter = shooter,
			ammoId = ammoId,
			origin = origin,
			filter = filter,
			attacker = attacker,
			rewind = rewind,
			travelled = 0,
			maxDistance = stats.range,
			expires = now + MAX_FLIGHT,
		}
		table.insert(flights, flight)
		table.insert(ids, flight.id)
		local info: ShotInfo = {
			shooter = shooterId,
			weaponId = stats.itemId,
			ammoId = ammoId,
			origin = origin,
			velocity = velocity,
			drag = drag,
			suppressed = suppressed,
			tracer = ammo.tracer,
			id = flight.id,
		}
		Net.fireAll("ShotFired", info)
	end
	return ids
end

-- Player shooting -------------------------------------------------------------

local function cancelShellLoad(player: Player, state: RaidPlayers.State)
	if shellLoads[player] ~= nil then
		shellLoads[player] = nil
		state.reloadingUntil = 0
	end
end

-- Seconds the trigger must wait between shots in this mode at this heat.
local function shotInterval(stats: Weapons.WeaponStats, mode: Types.FireMode, heat: number): number
	-- secondsPerShot already includes pumpTime (bolt and pump cycle times).
	local interval = Weapons.secondsPerShot(stats)
	if mode == "semi" then
		interval = math.max(interval, SEMI_MIN_INTERVAL)
	end
	return interval / math.max(WeaponCondition.heatFireRateMultiplier(heat), 0.1)
end

local function isMoving(character: Model): boolean
	local root = character:FindFirstChild("HumanoidRootPart")
	if root == nil or not root:IsA("BasePart") then
		return false
	end
	local v = (root :: BasePart).AssemblyLinearVelocity
	return Vector3.new(v.X, 0, v.Z).Magnitude > MOVING_SPEED
end

-- Wear and heat from one shot, then maybe a malfunction.
local function afterShot(item: ItemInstance, stats: Weapons.WeaponStats, ammoId: string)
	local durability, heat = WeaponCondition.afterShot(stats, item.durability or 100, item.heat or 0, ammoId)
	item.durability = math.clamp(roundTo(durability, 0.01), 0, 100)
	item.heat = math.clamp(heat, 0, 1)
	local mag = item.mag
	local chance = WeaponCondition.malfunctionChance(
		item.durability or 100,
		item.heat or 0,
		if mag then Magazine.count(mag) else nil
	)
	local kind = WeaponCondition.rollMalfunction(chance, rng:NextNumber())
	if kind ~= nil then
		item.malfunction = kind
	end
end

-- Fire(origin, direction, aiming?). `aiming` (optional, default true) only
-- picks hip or aimed spread; the client should not add random spread itself.
local function onFire(player: Player, rawOrigin: unknown, rawDirection: unknown, rawAiming: unknown)
	local state = RaidPlayers.get(player)
	if state == nil or not state.alive or state.finished then
		return
	end
	-- Pulling the trigger stops loading shells; the shell in hand is not loaded.
	cancelShellLoad(player, state)
	-- A med, food or drink is in the hands (the gun is lowered): the trigger
	-- pull cancels the use instead of firing.
	if ItemUse.usingItem(player) then
		if UseAnim.cancels("fire") then
			ItemUse.cancel(player)
		end
		return
	end
	local origin = Validate.vector(rawOrigin, 5000)
	local direction = Validate.vector(rawDirection, 1.1)
	if origin == nil or direction == nil or direction.Magnitude < 0.9 then
		return
	end
	local aimingFlag = Validate.boolean(rawAiming)
	local aiming = if aimingFlag == nil then true else aimingFlag
	local item, stats = equippedItem(player)
	if item == nil or stats == nil or item.malfunction ~= nil or isFixing(player) then
		return
	end
	-- A weapon missing a required part (barrel, gas block...) can't fire.
	if not WeaponMods.isComplete(item) then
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
	local heat = item.heat or 0
	local mode = Combat.fireModeOf(item, stats)
	if now - state.lastShot < shotInterval(stats, mode, heat) * RATE_TOLERANCE then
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

	local handling = Combat.handlingOf(item)
	local baseSpread = if aiming then stats.adsSpread else stats.spread
	local spread =
		Recoil.spread(baseSpread, handling, aiming, isMoving(character), Movement.stanceOf(player), heat)
	afterShot(item, stats, ammoId)

	Noise.emit(origin, if handling.suppressed then "suppressed" else "gunshot", character, nil)
	Combat.fireRound(
		player.UserId,
		origin,
		scatter(direction, spread),
		ammoId,
		stats,
		handling,
		params,
		player
	)
	Combat.pushWeaponState(player)
end

local function onSetFireMode(player: Player, rawMode: unknown)
	local state = RaidPlayers.get(player)
	local mode = Validate.oneOf(rawMode, FIRE_MODES)
	local item, stats = equippedItem(player)
	if state == nil or not state.alive or state.finished or mode == nil or item == nil or stats == nil then
		return
	end
	local index = table.find(stats.fireModes, mode :: any)
	if index == nil then
		return
	end
	item.fireMode = stats.fireModes[index]
	Combat.pushWeaponState(player)
end

-- Clears a misfeed or jam: a timed action under the shared ItemUse lock, so
-- CancelAction stops it and nothing else runs meanwhile. Switching weapons cancels it.
local function onFixMalfunction(player: Player)
	local state = RaidPlayers.get(player)
	local item = equippedItem(player)
	if state == nil or not state.alive or state.finished or item == nil then
		return
	end
	local kind = item.malfunction
	if kind == nil or ItemUse.busy(player) or os.clock() < state.reloadingUntil then
		return
	end
	local seconds = WeaponCondition.fixTime(kind, Combat.handlingOf(item).ergonomics)
	local uid = item.uid
	local label = if kind == "jam" then "Clearing jam" else "Clearing misfeed"
	local started = ItemUse.beginAction(player, label, seconds, function()
		fixing[player] = nil
		local s = RaidPlayers.get(player)
		local weapon = equippedItem(player)
		if s == nil or not s.alive or s.finished or weapon == nil or weapon.uid ~= uid then
			return
		end
		weapon.malfunction = nil
		local mag = weapon.mag
		if weapon.chambered == nil and mag ~= nil then
			weapon.chambered = Magazine.pop(mag)
		end
		Combat.pushWeaponState(player)
		onInventoryChanged(player)
	end)
	if started then
		fixing[player] = { uid = uid, endsAt = os.clock() + seconds }
		Combat.pushWeaponState(player)
	end
end

-- Equipped and holstered weapons cool down; push when the rounded heat changes.
local function coolWeapons(dt: number)
	for player, state in RaidPlayers.all() do
		local data = PlayerData.get(player)
		if data == nil or state.finished then
			continue
		end
		for _, slot in WEAPON_SLOTS do
			local item = Inventory.getSlot(data, slot)
			local heat = if item then item.heat else nil
			if item ~= nil and heat ~= nil and heat > 0 then
				local cooled = WeaponCondition.cool(heat, dt)
				item.heat = if cooled > 1e-3 then cooled else nil
			end
		end
		local item = equippedItem(player)
		if item ~= nil and roundTo(item.heat or 0, 0.05) ~= sentHeat[player] then
			Combat.pushWeaponState(player)
		end
	end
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
			reloadInfo[player] = { kind = "shell", seconds = stats.reloadTime }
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
	if now < state.reloadingUntil or item.malfunction ~= nil or isFixing(player) then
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
				reloadInfo[player] = { kind = "rack", seconds = stats.chamberTime }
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
	reloadInfo[player] = {
		kind = if gridId == nil then "rack" elseif needsChamber then "empty" else "tactical",
		seconds = duration,
	}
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
	HitboxHistory.start()
	-- 750 rpm = 12.5 shots/s; allow a little over the fastest weapon.
	Net.listen("Fire", RateLimiter.new(16, 20), onFire)
	Net.listen("Reload", RateLimiter.new(2, 3), onReload)
	Net.listen("SetFireMode", RateLimiter.new(4, 6), onSetFireMode)
	Net.listen("FixMalfunction", RateLimiter.new(2, 3), onFixMalfunction)
	Net.handle("CheckWeapon", RateLimiter.new(1, 3), onCheckWeapon)
	Net.listen("Equip", RateLimiter.new(4, 6), function(player: Player, rawSlot: unknown)
		local slot = Validate.oneOf(rawSlot, { "primary", "primary2", "holster", "melee", "none" })
		if slot == nil then
			return
		end
		Combat.equip(
			player,
			if slot == "primary"
				then "primary"
				elseif slot == "primary2" then "primary2"
				elseif slot == "holster" then "holster"
				elseif slot == "melee" then "melee"
				else nil
		)
	end)
	Players.PlayerRemoving:Connect(function(player)
		shellLoads[player] = nil
		fixing[player] = nil
		equippedUid[player] = nil
		sentHeat[player] = nil
		reloadInfo[player] = nil
	end)
	local coolAccumulated = 0
	RunService.Heartbeat:Connect(function(dt)
		stepAll(dt)
		coolAccumulated += dt
		if coolAccumulated >= COOL_INTERVAL then
			coolWeapons(math.min(coolAccumulated, 1))
			coolAccumulated = 0
		end
	end)
end

-- Whether a weapon is busy right now (firing, reloading, clearing a
-- malfunction), so mods can't be swapped on it (ModOps.weaponBusy).
function Combat.weaponBusy(player: Player, weaponUid: string): boolean
	local state = RaidPlayers.get(player)
	local item = equippedItem(player)
	if state == nil or item == nil or item.uid ~= weaponUid then
		return false
	end
	local now = os.clock()
	return now < state.reloadingUntil
		or shellLoads[player] ~= nil
		or now - state.lastShot < BUSY_AFTER_SHOT
		or isFixing(player)
end

-- Inventory changes can move the equipped weapon away; re-check it.
function Combat.refresh(player: Player)
	local state = RaidPlayers.get(player)
	-- The melee weapon was moved out of its slot: the hands are empty.
	if state ~= nil and state.meleeDrawn and meleeItem(player) == nil then
		state.meleeDrawn = false
	end
	if state ~= nil and state.equipped ~= nil then
		local item = equippedItem(player)
		if item == nil then
			state.equipped = nil
		elseif item.uid ~= equippedUid[player] then
			-- The other primary was swapped into the hand slot: a fresh draw.
			Combat.equip(player, state.equipped)
			return
		end
	end
	updateVisual(player)
	Combat.pushWeaponState(player)
end

return Combat
