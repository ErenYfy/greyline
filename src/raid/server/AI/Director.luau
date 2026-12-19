--!strict
-- Decides where and when AI appears in a raid.
--
--   * Initial wave of Drifters once the first player is in (or after 15 s),
--     then waves at 4, 12 and 20 minutes. Nobody is ever despawned.
--   * Counts scale with players: the first wave is 6 + 2 per player, each
--     later wave 2 + 1 per player, never more than 18 Drifters alive and
--     24 NPCs in total.
--   * Drifters come in groups of 1-3 sharing a group id, in zones built from
--     HalvardLayout's buildings. Zones near the factory get tougher tiers.
--   * Never within 120 studs of a player or where a player could see the spot.
--   * The Foreman spawns in the factory with 3 Yard Crew in 80% of raids.
--   * Studio (Config.Debug.StudioSpawnNpcs): a pair of Drifters 120-160 studs
--     from the first player 8 s after they spawn, so AI can be seen quickly.
--   * When an NPC dies its gear (plus a loot roll) drops as a searchable body.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local AILoadouts = require(ReplicatedStorage.Shared.AILoadouts)
local Config = require(ReplicatedStorage.Shared.Config)
local EquipSlots = require(ReplicatedStorage.Shared.EquipSlots)
local Greybox = require(script.Parent.Parent.Greybox)
local Layout = require(script.Parent.Parent.HalvardLayout)
local RaidPlayers = require(script.Parent.Parent.RaidPlayers)
local BossCommon = require(script.Parent.BossCommon)
local DrifterBrain = require(script.Parent.DrifterBrain)
local ForemanBrain = require(script.Parent.ForemanBrain)
local GuardBrain = require(script.Parent.GuardBrain)
local Npc = require(script.Parent.Npc)
local NpcGear = require(script.Parent.NpcGear)

type Npc = Npc.Npc

export type Zone = {
	name: string,
	danger: number, -- 0 quiet outskirts .. 1 factory surroundings
	buildings: { Layout.Building },
}

local WAVE_TIMES = { 4 * 60, 12 * 60, 20 * 60 }
local MAX_DRIFTERS = 18
local MAX_NPCS = 24
local SAFE_DISTANCE = 120 -- studs from any player
local SIGHT_CHECK_RANGE = 500 -- players further than this can't make out a spawn anyway
local SPAWN_POINT_CLEARANCE = 150 -- first wave: studs from player spawn points
local BOSS_CHANCE = 0.8
local GROUP_SPREAD = 5
local FIRST_WAVE_WAIT = 15 -- seconds to wait for the first player before the first wave
local HALF = Layout.size / 2

-- Which buildings make up each zone (names from HalvardLayout) and how dangerous it is.
local ZONE_DEFS: { { name: string, danger: number, match: { string } } } = {
	{
		name = "Factory grounds",
		danger = 1,
		match = { "Factory stores", "Factory office", "Factory process hall" },
	},
	{
		name = "Warehouse yard",
		danger = 0.65,
		match = { "Warehouse A", "Warehouse B", "Warehouse C", "Warehouse D", "Depot office" },
	},
	{
		name = "Main street",
		danger = 0.4,
		match = { "Pharmacy", "Corner shop", "Town hall", "Garage", "Bar", "Hardware store", "Post office" },
	},
	{ name = "Apartments", danger = 0.3, match = { "Block 1", "Block 2", "Block 3", "Block 4", "Block 5" } },
	{ name = "Docks", danger = 0.3, match = { "Dock warehouse" } },
	{ name = "Gas station", danger = 0.2, match = { "Gas station shop" } },
	{ name = "Sawmill", danger = 0.2, match = { "Sawmill", "Sawmill shed" } },
}

local Director = {}

local rng = Random.new()
local zones: { Zone } = {}
local zoneOf: { [string]: string } = {} -- npc id -> zone name
local lootTableOf: { [string]: string } = {} -- npc id -> extra loot table rolled into its body
local bodyDropped: { [string]: boolean } = {}
local groupCounter = 0
local playerSpawns: { Vector3 } = {}

local function world(x: number, y: number): Vector3
	return Vector3.new(x - HALF, 3, y - HALF)
end

local function rngFn(): number
	return rng:NextNumber()
end

local function buildZones(): { Zone }
	local byName: { [string]: Layout.Building } = {}
	for _, b in Layout.buildings do
		byName[b.name] = b
	end
	local list: { Zone } = {}
	for _, def in ZONE_DEFS do
		local buildings = {}
		for _, name in def.match do
			local b = byName[name]
			if b ~= nil then
				table.insert(buildings, b)
			else
				warn(`[Director] zone {def.name}: no building named {name}`)
			end
		end
		if #buildings > 0 then
			table.insert(list, { name = def.name, danger = def.danger, buildings = buildings })
		end
	end
	return list
end

local function activePlayers(): number
	local n = 0
	for _, state in RaidPlayers.all() do
		if not state.finished then
			n += 1
		end
	end
	return n
end

local function playerHeads(): { Vector3 }
	local list = {}
	for player, state in RaidPlayers.all() do
		local character = player.Character
		local head = character and character:FindFirstChild("Head") :: BasePart?
		if state.alive and not state.finished and head ~= nil then
			table.insert(list, head.Position)
		end
	end
	return list
end

-- Raycasts for spawn sight checks see only the map: no characters or NPCs.
local function mapOnlyParams(): RaycastParams
	local filter: { Instance } = {}
	for player in RaidPlayers.all() do
		if player.Character ~= nil then
			table.insert(filter, player.Character)
		end
	end
	for _, npc in Npc.all() do
		table.insert(filter, npc.model)
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = filter
	return params
end

-- A spot is safe when no player is within SAFE_DISTANCE and none has a clear line to it.
local function isSafe(point: Vector3, heads: { Vector3 }, avoidSpawns: boolean): boolean
	local params: RaycastParams? = nil
	for _, head in heads do
		local offset = point - head
		if offset.Magnitude < SAFE_DISTANCE then
			return false
		end
		if offset.Magnitude < SIGHT_CHECK_RANGE then
			params = params or mapOnlyParams()
			-- Nothing in the way of the spot's head height: the player could see it.
			if
				Workspace:Raycast(head, point + Vector3.new(0, 2, 0) - head, params :: RaycastParams) == nil
			then
				return false
			end
		end
	end
	if avoidSpawns then
		for _, spawn in playerSpawns do
			if BossCommon.flatDistance(spawn, point) < SPAWN_POINT_CLEARANCE then
				return false
			end
		end
	end
	return true
end

-- A random point inside a building, or just outside one of its doorways.
local function pointNear(b: Layout.Building): Vector3
	local w, d = b.x1 - b.x0, b.y1 - b.y0
	if rng:NextNumber() < 0.6 then
		local mx, my = math.min(12, w / 3), math.min(12, d / 3)
		return world(rng:NextNumber(b.x0 + mx, b.x1 - mx), rng:NextNumber(b.y0 + my, b.y1 - my))
	end
	local cx, cy = (b.x0 + b.x1) / 2, (b.y0 + b.y1) / 2
	local side = rng:NextInteger(1, 4)
	if side == 1 then
		return world(cx, b.y0 - 12)
	elseif side == 2 then
		return world(b.x1 + 12, cy)
	elseif side == 3 then
		return world(cx, b.y1 + 12)
	end
	return world(b.x0 - 12, cy)
end

local function aliveInZone(name: string): number
	local n = 0
	for _, npc in Npc.all() do
		if npc.alive and zoneOf[npc.id] == name then
			n += 1
		end
	end
	return n
end

-- Weighted toward big zones with few Drifters in them already.
local function pickZone(): Zone
	local weights: { number } = {}
	local total = 0
	for i, zone in zones do
		local w = (#zone.buildings + 1) / (1 + aliveInZone(zone.name))
		weights[i] = w
		total += w
	end
	local roll = rng:NextNumber() * total
	for i, zone in zones do
		roll -= weights[i]
		if roll <= 0 then
			return zone
		end
	end
	return zones[#zones]
end

local function patrolPoints(zone: Zone): { Vector3 }
	local list = {}
	for _, b in zone.buildings do
		table.insert(list, world((b.x0 + b.x1) / 2, (b.y0 + b.y1) / 2))
	end
	return list
end

local function nextGroupId(prefix: string): string
	groupCounter += 1
	return `{prefix}-{groupCounter}`
end

type SpawnArgs = {
	kind: AILoadouts.Kind,
	faction: Npc.Faction,
	tier: string,
	position: Vector3,
	brain: (Npc) -> any,
	leader: Npc?,
	blackboard: { [string]: any },
	zone: string?,
}

local function spawnOne(args: SpawnArgs): Npc?
	if Npc.count() >= MAX_NPCS then
		return nil
	end
	local spec = AILoadouts.pick(args.kind, args.tier, rngFn)
	local loadout = NpcGear.build(spec, rngFn)
	if args.kind == "drifter" then
		NpcGear.wear(loadout, AILoadouts.drifterWear(rngFn))
	end
	local spawnSpec: Npc.SpawnSpec = {
		kind = args.kind,
		faction = args.faction,
		tier = args.tier,
		position = args.position,
		loadout = loadout,
		brain = args.brain,
		leader = args.leader,
		groupId = args.blackboard.groupId,
		blackboard = args.blackboard,
	}
	local ok, result = pcall(Npc.spawn, spawnSpec)
	if not ok then
		warn(`[Director] spawning a {args.kind} failed: {result}`)
		return nil
	end
	local npc = result :: Npc
	-- Make sure the brain can find its group however the core seeds the blackboard.
	if type(npc.blackboard) == "table" then
		for k, v in args.blackboard do
			if npc.blackboard[k] == nil then
				npc.blackboard[k] = v
			end
		end
	end
	if spec.extraLootTable ~= nil then
		lootTableOf[npc.id] = spec.extraLootTable
	end
	if args.zone ~= nil then
		zoneOf[npc.id] = args.zone
	end
	return npc
end

local function groupSize(room: number): number
	local r = rng:NextNumber()
	local size = if r < 0.3 then 1 elseif r < 0.75 then 2 else 3
	return math.min(size, room)
end

-- Spawns one group of Drifters in a safe spot. Returns how many spawned.
local function spawnGroup(room: number, avoidSpawns: boolean): number
	local heads = playerHeads()
	for _ = 1, 12 do
		local zone = pickZone()
		local building = zone.buildings[rng:NextInteger(1, #zone.buildings)]
		local centre = pointNear(building)
		if not isSafe(centre, heads, avoidSpawns) then
			continue
		end
		local groupId = nextGroupId("drifters")
		local size = groupSize(room)
		local count = 0
		for i = 1, size do
			local angle = (i / size) * math.pi * 2
			local offset = if size > 1
				then Vector3.new(math.cos(angle), 0, math.sin(angle)) * GROUP_SPREAD
				else Vector3.zero
			local npc = spawnOne({
				kind = "drifter",
				faction = "drifter",
				tier = AILoadouts.drifterTier(zone.danger, rngFn),
				position = centre + offset,
				brain = DrifterBrain.new,
				leader = nil,
				blackboard = {
					groupId = groupId,
					groupSize = size,
					zone = zone.name,
					patrolPoints = patrolPoints(zone),
				},
				zone = zone.name,
			})
			if npc ~= nil then
				count += 1
			end
		end
		return count
	end
	warn("[Director] no safe spot found for a Drifter group")
	return 0
end

-- Spawns Drifters in groups until `count` more are out or a cap is hit.
local function spawnDrifters(count: number, avoidSpawns: boolean): number
	local spawned = 0
	local failures = 0
	while spawned < count and failures < 3 do
		local room = math.min(count - spawned, MAX_DRIFTERS - Npc.count("drifter"), MAX_NPCS - Npc.count())
		if room <= 0 then
			break
		end
		local n = spawnGroup(room, avoidSpawns)
		if n == 0 then
			failures += 1
		end
		spawned += n
	end
	return spawned
end

local function spawnBoss()
	local hall: Layout.Building? = nil
	for _, b in Layout.buildings do
		if b.name == "Factory main hall" then
			hall = b
		end
	end
	if hall == nil then
		warn("[Director] no Factory main hall: no Foreman this raid")
		return
	end
	local centre = world((hall.x0 + hall.x1) / 2, (hall.y0 + hall.y1) / 2)
	local squad = BossCommon.newSquad()
	local groupId = nextGroupId("yard")
	local foreman = spawnOne({
		kind = "foreman",
		faction = "yard",
		tier = "boss",
		position = centre,
		brain = function(npc: Npc)
			return ForemanBrain.new(npc, squad)
		end,
		leader = nil,
		blackboard = { groupId = groupId, squad = squad },
		zone = "Factory",
	})
	if foreman == nil then
		return
	end
	for i = 1, 3 do
		local angle = math.rad(50 + (i - 1) * 130)
		local position = centre + Vector3.new(math.cos(angle), 0, math.sin(angle)) * 12
		spawnOne({
			kind = "guard",
			faction = "yard",
			tier = "veteran",
			position = position,
			brain = function(npc: Npc)
				return GuardBrain.new(npc, foreman, { squad = squad, index = i })
			end,
			leader = foreman,
			blackboard = { groupId = groupId, squad = squad, leader = foreman },
			zone = "Factory",
		})
	end
	print("[Director] The Foreman and his Yard Crew hold the factory")
end

-- The NPC's gear and a loot roll become a searchable body.
local function onNpcDied(npc: Npc, _killer: any)
	if bodyDropped[npc.id] then
		return
	end
	bodyDropped[npc.id] = true
	local ok, err = pcall(function()
		NpcGear.dropBody(npc.kind, npc.root.Position, npc.loadout :: any, lootTableOf[npc.id], rng)
	end)
	if not ok then
		warn(`[Director] body drop failed for {npc.id}: {err}`)
	end
	-- The body holds the items now; the corpse must not hand them out twice.
	local loadout = npc.loadout :: any
	EquipSlots.strip(loadout)
	loadout.pockets.entries = {}
	lootTableOf[npc.id] = nil
	zoneOf[npc.id] = nil
end

-- Point on open ground roughly `minDist`-`maxDist` studs from `origin`, within
-- 60 degrees of `facing` when given, else beside it.
local function groundNear(origin: Vector3, minDist: number, maxDist: number, facing: Vector3?): Vector3
	local params = mapOnlyParams()
	local baseAngle = if facing ~= nil then math.atan2(facing.Z, facing.X) else 0
	local arc = if facing ~= nil then math.rad(60) else math.pi
	for _ = 1, 24 do
		local angle = baseAngle + (rng:NextNumber() * 2 - 1) * arc
		local distance = rng:NextNumber(minDist, maxDist)
		local x = origin.X + math.cos(angle) * distance
		local z = origin.Z + math.sin(angle) * distance
		local hit = Workspace:Raycast(Vector3.new(x, 300, z), Vector3.new(0, -400, 0), params)
		if hit ~= nil and (hit.Instance.Name == "Ground" or hit.Instance.Name == "Road") then
			return hit.Position + Vector3.new(0, 3, 0)
		end
	end
	return origin + Vector3.new(40, 0, 0)
end

local function studioSpawn()
	local root: BasePart? = nil
	while root == nil do
		task.wait(1)
		for player, state in RaidPlayers.all() do
			local character = player.Character
			local part = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if state.alive and part ~= nil then
				root = part
				break
			end
		end
	end
	task.wait(8)
	local origin = (root :: BasePart).Position
	-- Far enough out, and in front, that the tester sees them come.
	local centre = groundNear(origin, 120, 160, (root :: BasePart).CFrame.LookVector)
	local groupId = nextGroupId("studio")
	for i = 1, 2 do
		spawnOne({
			kind = "drifter",
			faction = "drifter",
			tier = "regular",
			position = centre + Vector3.new(i * 4, 0, 0),
			brain = DrifterBrain.new,
			leader = nil,
			blackboard = {
				groupId = groupId,
				groupSize = 2,
				zone = "Studio",
				patrolPoints = { centre, origin },
			},
			zone = nil,
		})
	end
	print(
		`[Director] Studio: spawned 2 Drifters {math.floor((centre - origin).Magnitude)} studs from the player`
	)
end

local started = false

function Director.start(built: Greybox.Built)
	assert(not started, "Director.start called twice")
	started = true
	zones = buildZones()
	for _, cf in built.spawns do
		table.insert(playerSpawns, cf.Position)
	end
	Npc.onDied(onNpcDied)

	local startedAt = os.clock()
	task.spawn(function()
		if rng:NextNumber() < BOSS_CHANCE then
			spawnBoss()
		else
			print("[Director] The factory is quiet this raid")
		end
		-- First wave: once a player is in, so the count can scale with them.
		while activePlayers() == 0 and os.clock() - startedAt < FIRST_WAVE_WAIT do
			task.wait(0.5)
		end
		local players = math.max(1, activePlayers())
		local n = spawnDrifters(math.min(MAX_DRIFTERS, 6 + 2 * players), true)
		print(`[Director] first wave: {n} Drifters for {players} player(s)`)
		for _, at in WAVE_TIMES do
			local wait = at - (os.clock() - startedAt)
			if wait > 0 then
				task.wait(wait)
			end
			local count = math.max(1, activePlayers())
			local spawned = spawnDrifters(2 + count, false)
			print(`[Director] wave at {at // 60} min: {spawned} Drifters`)
		end
	end)

	if RunService:IsStudio() and Config.Debug.StudioSpawnNpcs then
		task.spawn(studioSpawn)
	end
end

return Director
