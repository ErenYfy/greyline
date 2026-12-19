--!strict
-- Shared pieces for The Foreman and his Yard Crew: the squad's shared
-- knowledge, the factory compound they never leave, sight checks, burst fire,
-- movement and healing. Brains (ForemanBrain, GuardBrain) build on these.
--
-- Sight goes through Perception (cone, visibility, awareness) plus a line of
-- sight raycast. Raycasts are budgeted per server frame for the whole squad.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local AimModel = require(ReplicatedStorage.Shared.AimModel)
local Health = require(ReplicatedStorage.Shared.Health)
local Items = require(ReplicatedStorage.Shared.Items)
local Perception = require(ReplicatedStorage.Shared.Perception)
local Grid = require(ReplicatedStorage.Shared.Grid)
local Types = require(ReplicatedStorage.Shared.Types)
local Layout = require(script.Parent.Parent.HalvardLayout)
local RaidPlayers = require(script.Parent.Parent.RaidPlayers)
local Npc = require(script.Parent.Npc)
local NpcCombat = require(script.Parent.NpcCombat)
local Noise = require(script.Parent.Noise)

type Npc = Npc.Npc
type Vec3 = Perception.Vec3

export type Rect = { minX: number, minZ: number, maxX: number, maxZ: number }

export type Target = { player: Player, character: Model, root: BasePart, head: BasePart }

-- What the whole squad knows. Any member that sees or hears something writes it here.
export type Squad = {
	compound: Rect,
	entrances: { Vector3 },
	rally: { Vector3 }, -- fallback spots inside the compound (building centres)
	leader: Npc?,
	members: { Npc },
	lastKnown: Vector3?,
	lastKnownAt: number, -- os.clock() of the last sighting or report
	lastSeenAt: number, -- os.clock() a member last actually saw a target
	alerted: boolean,
}

export type Burst = {
	shotsLeft: number,
	shotsInBurst: number,
	pauseUntil: number,
	acquiredAt: number,
	target: Player?,
}

local HALF = Layout.size / 2
local RAYS_PER_FRAME = 12 -- the squad's share of the AI raycast budget
local COMPOUND_MARGIN = 25

local BossCommon = {}

local raysThisFrame = 0
RunService.Heartbeat:Connect(function()
	raysThisFrame = 0
end)

local function world(x: number, y: number): Vector3
	return Vector3.new(x - HALF, 3, y - HALF)
end

function BossCommon.vec(v: Vector3): Vec3
	return { x = v.X, y = v.Y, z = v.Z }
end

-- The factory compound: every factory building plus a margin, kept inside the perimeter fence.
function BossCommon.compound(): Rect
	local minX: number, minZ: number, maxX: number, maxZ: number =
		math.huge, math.huge, -math.huge, -math.huge
	for _, b in Layout.buildings do
		if string.find(b.name, "Factory", 1, true) ~= nil then
			minX = math.min(minX, b.x0 - COMPOUND_MARGIN)
			minZ = math.min(minZ, b.y0 - COMPOUND_MARGIN)
			maxX = math.max(maxX, b.x1 + COMPOUND_MARGIN)
			maxZ = math.max(maxZ, b.y1 + COMPOUND_MARGIN)
		end
	end
	local fence = Layout.fences[1]
	if fence ~= nil then
		-- Stay a few studs inside the fence.
		minX, minZ = math.max(minX, fence.x0 + 4), math.max(minZ, fence.y0 + 4)
		maxX, maxZ = math.min(maxX, fence.x1 - 4), math.min(maxZ, fence.y1 - 4)
	end
	local x0: number, z0: number, x1: number, z1: number =
		minX :: number, minZ :: number, maxX :: number, maxZ :: number
	return { minX = x0 - HALF, minZ = z0 - HALF, maxX = x1 - HALF, maxZ = z1 - HALF }
end

-- Gaps in the factory fence (see Greybox fence()): south main gate, east and west gates.
local function entrances(): { Vector3 }
	local fence = Layout.fences[1]
	if fence == nil then
		return {}
	end
	local midX = (fence.x0 + fence.x1) / 2
	local midY = (fence.y0 + fence.y1) / 2
	return {
		world(midX, fence.y1),
		world(fence.x1, midY),
		world(fence.x0, fence.y0 + (fence.y1 - fence.y0) * 0.75),
	}
end

local function rallyPoints(): { Vector3 }
	local list = {}
	for _, b in Layout.buildings do
		if string.find(b.name, "Factory", 1, true) ~= nil then
			table.insert(list, world((b.x0 + b.x1) / 2, (b.y0 + b.y1) / 2))
		end
	end
	return list
end

function BossCommon.newSquad(): Squad
	return {
		compound = BossCommon.compound(),
		entrances = entrances(),
		rally = rallyPoints(),
		leader = nil,
		members = {},
		lastKnown = nil,
		lastKnownAt = -math.huge,
		lastSeenAt = -math.huge,
		alerted = false,
	}
end

function BossCommon.inside(rect: Rect, p: Vector3): boolean
	return p.X >= rect.minX and p.X <= rect.maxX and p.Z >= rect.minZ and p.Z <= rect.maxZ
end

function BossCommon.clamp(rect: Rect, p: Vector3): Vector3
	return Vector3.new(math.clamp(p.X, rect.minX, rect.maxX), p.Y, math.clamp(p.Z, rect.minZ, rect.maxZ))
end

function BossCommon.hpFraction(npc: Npc): number
	local hp, maximum = Health.total(npc.health)
	return if maximum > 0 then hp / maximum else 0
end

function BossCommon.alive(npc: Npc?): boolean
	return npc ~= nil and npc.alive and npc.humanoid.Health > 0
end

-- Report a position to the squad (seen or heard).
function BossCommon.report(squad: Squad, position: Vector3, seen: boolean)
	local now = os.clock()
	squad.lastKnown = position
	squad.lastKnownAt = now
	if seen then
		squad.lastSeenAt = now
	end
end

-- Shout once when the squad first goes on alert: a readable warning for players.
function BossCommon.alert(squad: Squad, npc: Npc)
	if squad.alerted then
		return
	end
	squad.alerted = true
	Noise.emit(npc.root.Position, "voice", npc.model, npc.faction)
end

local function raycast(origin: Vector3, direction: Vector3, params: RaycastParams): RaycastResult?
	if raysThisFrame >= RAYS_PER_FRAME then
		return nil
	end
	raysThisFrame += 1
	return Workspace:Raycast(origin, direction, params)
end

local function eyeOf(npc: Npc): Vector3
	local head = npc.model:FindFirstChild("Head") :: BasePart?
	return if head then head.Position else npc.root.Position + Vector3.new(0, 1.5, 0)
end
BossCommon.eyeOf = eyeOf

local function targetOf(player: Player): Target?
	local state = RaidPlayers.get(player)
	local character = player.Character
	if state == nil or not state.alive or state.finished or character == nil then
		return nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local head = character:FindFirstChild("Head") :: BasePart?
	if humanoid == nil or humanoid.Health <= 0 or root == nil or head == nil then
		return nil
	end
	return { player = player, character = character, root = root, head = head }
end

-- Line of sight from the npc's eyes to the target's head or chest. Returns false
-- (not seen) when the frame's raycast budget is spent.
function BossCommon.canSee(npc: Npc, target: Target): boolean
	local eye = eyeOf(npc)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { npc.model }
	for _, part in { target.head, target.root } do
		local result = raycast(eye, part.Position - eye, params)
		if result ~= nil and result.Instance:IsDescendantOf(target.character) then
			return true
		end
	end
	return false
end

-- Every living player in the npc's view cone and in line of sight, nearest first.
function BossCommon.visibleTargets(npc: Npc, senses: Perception.Senses): { Target }
	local eye = eyeOf(npc)
	local look = npc.root.CFrame.LookVector
	local list: { Target } = {}
	for player in RaidPlayers.all() do
		local target = targetOf(player)
		if target == nil then
			continue
		end
		if
			not Perception.inViewCone(
				BossCommon.vec(eye),
				BossCommon.vec(look),
				BossCommon.vec(target.root.Position),
				senses
			)
		then
			continue
		end
		table.insert(list, target)
	end
	table.sort(list, function(a: Target, b: Target): boolean
		return (a.root.Position - eye).Magnitude < (b.root.Position - eye).Magnitude
	end)
	local seen: { Target } = {}
	for _, target in list do
		if BossCommon.canSee(npc, target) then
			table.insert(seen, target)
		end
	end
	return seen
end

-- One sight tick: raise awareness toward the nearest visible target, report it
-- to the squad, and return it once awareness reaches the alert threshold.
function BossCommon.look(
	npc: Npc,
	squad: Squad,
	awareness: any,
	senses: Perception.Senses,
	dt: number
): Target?
	local seen = BossCommon.visibleTargets(npc, senses)
	local target = seen[1]
	if target == nil then
		Perception.updateAwareness(awareness, dt, nil, nil)
		return nil
	end
	local distance = (target.root.Position - npc.root.Position).Magnitude
	local moving = target.root.AssemblyLinearVelocity.Magnitude > 2
	local visibility = Perception.visibility(distance, senses, 1, "stand", moving)
	-- An alerted squad reacts faster: they're already looking for someone.
	local rate = Perception.noticeRate(visibility) * (if squad.alerted then 2 else 1)
	Perception.updateAwareness(awareness, dt, rate, BossCommon.vec(target.root.Position))
	if awareness.level >= Perception.SUSPICIOUS then
		BossCommon.report(squad, target.root.Position, awareness.level >= Perception.ALERT)
	end
	if awareness.level >= Perception.ALERT then
		BossCommon.alert(squad, npc)
		return target
	end
	return nil
end

-- Brain onNoise: anything the npc hears loudly enough becomes the squad's last known position.
function BossCommon.hear(npc: Npc, squad: Squad, senses: Perception.Senses, event: any, rng: Random)
	local source = event.source
	if
		source ~= nil
		and source:IsA("Model")
		and (source == npc.model or Npc.fromModel(source :: Model) ~= nil)
	then
		return -- other AI and our own noise
	end
	local position: Vector3 = event.position
	local ok, strength =
		pcall(Perception.heardStrength, event.kind, (position - npc.root.Position).Magnitude, 0, senses)
	if not ok or strength <= 0 then
		return
	end
	local err = Perception.heardPositionError(strength)
	local angle = rng:NextNumber() * math.pi * 2
	local offset = Vector3.new(math.cos(angle), 0, math.sin(angle)) * err * math.sqrt(rng:NextNumber())
	BossCommon.report(squad, position + offset, false)
	if strength > 0.4 and event.kind ~= "walk" and event.kind ~= "crouchWalk" then
		BossCommon.alert(squad, npc)
	end
end

-- Brain onShot: being shot always alerts the squad toward the shooter.
function BossCommon.shotFrom(npc: Npc, squad: Squad, from: Vector3)
	BossCommon.report(squad, from, false)
	BossCommon.alert(squad, npc)
end

-- Movement without the core's Navigation: straight MoveTo, re-issued before
-- the Humanoid's 8 s MoveTo timeout and only when the goal changes.
local moveGoals: { [Npc]: { goal: Vector3, at: number } } = {}

function BossCommon.moveTo(npc: Npc, goal: Vector3)
	local now = os.clock()
	local last = moveGoals[npc]
	if last ~= nil and (last.goal - goal).Magnitude < 2 and now - last.at < 4 then
		return
	end
	moveGoals[npc] = { goal = goal, at = now }
	npc.humanoid.AutoRotate = true
	npc.humanoid:MoveTo(goal)
end

function BossCommon.stop(npc: Npc)
	moveGoals[npc] = nil
	npc.humanoid:MoveTo(npc.root.Position)
end

function BossCommon.forget(npc: Npc)
	moveGoals[npc] = nil
end

function BossCommon.flatDistance(a: Vector3, b: Vector3): number
	return Vector2.new(a.X - b.X, a.Z - b.Z).Magnitude
end

-- Turn the npc toward a point (yaw only) while it stands still.
function BossCommon.face(npc: Npc, point: Vector3)
	local root = npc.root
	local flat = Vector3.new(point.X, root.Position.Y, point.Z)
	if (flat - root.Position).Magnitude < 0.5 then
		return
	end
	npc.humanoid.AutoRotate = false
	root.CFrame = CFrame.lookAt(root.Position, flat)
end

function BossCommon.newBurst(): Burst
	return { shotsLeft = 0, shotsInBurst = 0, pauseUntil = 0, acquiredAt = -math.huge, target = nil }
end

-- Fires in bursts at `aimAt`: waits out the reaction time on a new target,
-- then shoots up to AimModel.burstLength rounds and pauses `burstPause`.
-- Returns true if a round was fired this tick.
function BossCommon.shoot(
	npc: Npc,
	burst: Burst,
	target: Player?,
	aimAt: Vector3,
	velocity: Vector3?,
	skill: AimModel.Skill,
	rng: Random,
	suppressing: boolean
): boolean
	local now = os.clock()
	if target ~= burst.target then
		burst.target = target
		burst.acquiredAt = now
		burst.shotsLeft = 0
	end
	if not suppressing and now - burst.acquiredAt < skill.reaction then
		return false -- the player's reaction window
	end
	if now < burst.pauseUntil then
		return false
	end
	if NpcCombat.reloadIfNeeded(npc) then
		return false
	end
	if burst.shotsLeft <= 0 then
		local distance = (aimAt - npc.root.Position).Magnitude
		burst.shotsLeft = AimModel.burstLength(skill, distance, function()
			return rng:NextNumber()
		end)
		burst.shotsInBurst = 0
	end
	BossCommon.face(npc, aimAt)
	local fired = NpcCombat.fireAt(npc, aimAt, velocity, skill, {
		shotsInBurst = burst.shotsInBurst + 1,
		firstShot = now - burst.acquiredAt < skill.reaction * 1.5,
		suppressing = suppressing,
	})
	if fired then
		burst.shotsInBurst += 1
		burst.shotsLeft -= 1
		if burst.shotsLeft <= 0 then
			burst.pauseUntil = now + skill.burstPause * (0.8 + rng:NextNumber() * 0.5)
		end
	end
	return fired
end

-- Grids an npc carries, in the order meds are taken from.
local function carriedGrids(npc: Npc): { Types.GridState }
	local grids = {}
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

-- Uses one carried medical item of `kind` on the npc. Returns true if it helped.
function BossCommon.useMed(npc: Npc, kind: string): boolean
	for _, grid in carriedGrids(npc) do
		for uid, entry in grid.entries do
			local def = Items.get(entry.item.defId)
			local med = if def then def.med else nil
			if med == nil or med.kind ~= kind then
				continue
			end
			local left = entry.item.resource or med.resource
			local used = Health.useMed(npc.health, med, left, os.clock(), nil)
			if used <= 0 then
				continue
			end
			left -= used
			if left <= 0 then
				Grid.remove(grid, uid)
			else
				entry.item.resource = left
			end
			return true
		end
	end
	return false
end

-- Stops bleeding and heals with whatever the npc carries. Returns true if anything was used.
function BossCommon.patchUp(npc: Npc): boolean
	local any = false
	for _, kind in { "tourniquet", "bandage", "medkit" } do
		while BossCommon.useMed(npc, kind) do
			any = true
			if kind == "medkit" then
				break
			end
		end
	end
	return any
end

return BossCommon
