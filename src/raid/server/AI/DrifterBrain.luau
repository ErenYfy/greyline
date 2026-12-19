--!strict
-- Drifter behaviour: a reactive behaviour tree re-evaluated every brain tick.
--
--   1. flee and heal      badly hurt (leg destroyed or HP < 25 %): shout, run to cover away
--                         from the threat, use meds; fights back only when cornered
--   2. take cover         just shot, reloading or dry: reach cover facing the threat, reload,
--                         hold a moment, then peek (back to engage)
--   3. engage             an alert, visible target: stop, face it, wait out the reaction time,
--                         fire a burst, pause, re-evaluate
--   4. flank              target hidden for > 8 s and a groupmate is alive: one swings wide
--                         to the side, the other holds and suppresses the last known position
--   5. investigate        a suspicious glimpse (stop and stare), last known or heard position:
--                         go there, look around
--   6. loot               calm: walk to a nearby body and move a couple of valuable items
--                         into its backpack
--   7. patrol             between door and road points near its spawn; groupmates follow
--                         their leader
--
-- Cover is checked before engage so a hit NPC breaks contact first; it is then
-- blocked by a cooldown so the NPC peeks and fights instead of hiding forever.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local AimModel = require(ReplicatedStorage.Shared.AimModel)
local BT = require(ReplicatedStorage.Shared.BehaviorTree)
local Grid = require(ReplicatedStorage.Shared.Grid)
local Health = require(ReplicatedStorage.Shared.Health)
local Items = require(ReplicatedStorage.Shared.Items)
local NpcLogic = require(ReplicatedStorage.Shared.NpcLogic)
local Perception = require(ReplicatedStorage.Shared.Perception)
local Types = require(ReplicatedStorage.Shared.Types)
local HalvardLayout = require(script.Parent.Parent.HalvardLayout)
local WorldContainers = require(script.Parent.Parent.WorldContainers)
local CoverPoints = require(script.Parent.CoverPoints)
local Navigation = require(script.Parent.Navigation)
local Noise = require(script.Parent.Noise)
local Npc = require(script.Parent.Npc)
local NpcCombat = require(script.Parent.NpcCombat)

type Npc = Npc.Npc
type GridState = Types.GridState
type ItemInstance = Types.ItemInstance

export type Blackboard = {
	npc: Npc,
	nav: Navigation.Nav,
	skill: AimModel.Skill,
	now: number,
	destroyed: boolean,
	state: string, -- mirrored to the model's "AIState" attribute
	-- What it knows about the threat.
	target: Npc.TargetInfo?,
	lastTarget: Npc.TargetInfo?,
	lastKnown: Vector3?,
	lastKnownAt: number,
	threat: Vector3?, -- where danger comes from (last known or where shots came from)
	alerted: boolean,
	alertedAt: number,
	-- Engage.
	acquiredPlayer: Player?,
	reactionUntil: number,
	firstShot: boolean,
	bursting: boolean,
	nextBurstAt: number,
	sidestepUntil: number,
	-- Cover.
	wantCoverUntil: number,
	coverCooldownUntil: number,
	coverPos: Vector3?,
	coverHoldUntil: number,
	-- Flee and heal.
	fleeing: boolean,
	fleePos: Vector3?,
	healItem: ItemInstance?,
	healGrid: GridState?,
	healUntil: number,
	-- Flank.
	flankPos: Vector3?,
	flankRole: ("flank" | "hold")?,
	flankUntil: number,
	flankDoneAt: number,
	nextSuppressAt: number,
	-- Investigate.
	investigate: Vector3?,
	investigateRun: boolean,
	investigateSince: number,
	lookAroundUntil: number,
	nextLookAt: number,
	-- Loot.
	looted: { [string]: boolean },
	lootId: string?,
	lootPart: BasePart?,
	lootUntil: number,
	nextLootScan: number,
	-- Patrol.
	patrol: { Vector3 },
	patrolIndex: number,
	patrolWaitUntil: number,
	followOffset: Vector3,
}

type Node = BT.Node<Blackboard>

local DrifterBrain = {}

local SHOT_COVER_SECONDS = 4
local COVER_COOLDOWN = 7
local COVER_SEARCH = 45
local FLEE_SEARCH = 80
local CORNERED = 30 -- a fleeing NPC fights back at targets this close
local FLANK_AFTER = 8
local FLANK_SECONDS = 25
local FLANK_COOLDOWN = 20
local INVESTIGATE_SECONDS = 45
local LOOK_AROUND = 3.5
local CALM_SECONDS = 30
local LOOT_RADIUS = 60
local LOOT_ITEMS = 2
local LOOT_TIME = 2.5
local PATROL_RADIUS = 260
local PATROL_POINTS = 5
local FOLLOW_DISTANCE = 12
local MAP_LIMIT = 980

local random = Random.new()
local function rng(): number
	return random:NextNumber()
end

local function toVec(v: Vector3): Perception.Vec3
	return { x = v.X, y = v.Y, z = v.Z }
end

-- Flank claims per drifter group: only one member swings wide at a time.
local flankers: { [string]: { npc: Npc, untilTime: number } } = {}

-- Door and road points in world space, built once from the plan.
local patrolPoints: { NpcLogic.Point }? = nil
local function getPatrolPoints(): { NpcLogic.Point }
	local cached = patrolPoints
	if cached ~= nil then
		return cached
	end
	local size = HalvardLayout.size
	local out: { NpcLogic.Point } = {}
	local function add(px: number, py: number)
		local x, z = NpcLogic.planToWorld(px, py, size)
		if math.abs(x) <= MAP_LIMIT and math.abs(z) <= MAP_LIMIT then
			table.insert(out, { x = x, y = z })
		end
	end
	for _, b in HalvardLayout.buildings do
		for _, p in NpcLogic.doorPoints({ x0 = b.x0, y0 = b.y0, x1 = b.x1, y1 = b.y1 }, 6) do
			add(p.x, p.y)
		end
	end
	for _, road in HalvardLayout.roads do
		local pts = road.points
		for i, v in pts do
			add(v.X, v.Y)
			local nextPoint = pts[i + 1]
			if nextPoint ~= nil then
				add((v.X + nextPoint.X) / 2, (v.Y + nextPoint.Y) / 2)
			end
		end
	end
	patrolPoints = out
	return out
end

local function setState(bb: Blackboard, state: string)
	if bb.state ~= state then
		bb.state = state
		bb.npc.model:SetAttribute("AIState", state)
	end
end

local function voice(bb: Blackboard)
	local npc = bb.npc
	Noise.emit(npc.head.Position, "voice", npc.model, npc.faction)
end

local function alert(bb: Blackboard)
	if not bb.alerted then
		bb.alerted = true
		voice(bb) -- announce: gives the player a cue before the first shot
	end
	bb.alertedAt = bb.now
end

local function groupmates(npc: Npc): { Npc }
	local out: { Npc } = {}
	local group = npc.group
	if group == nil then
		return out
	end
	for _, other in Npc.all() do
		if other ~= npc and other.alive and other.group == group then
			table.insert(out, other)
		end
	end
	return out
end

-- The group's leader: the member with the lowest id (ids are "npc_<n>").
local function leaderOf(npc: Npc): Npc
	local best = npc
	local bestN = tonumber(string.sub(npc.id, 5)) or 0
	for _, other in groupmates(npc) do
		local n = tonumber(string.sub(other.id, 5)) or 0
		if n < bestN then
			best, bestN = other, n
		end
	end
	return best
end

local function flat(a: Vector3, b: Vector3): number
	local dx, dz = a.X - b.X, a.Z - b.Z
	return math.sqrt(dx * dx + dz * dz)
end

---------------------------------------------------------------------------
-- Perception → blackboard, once per tick.

local function sense(bb: Blackboard)
	local npc = bb.npc
	local p = npc.perception
	local target = p.target
	bb.target = target
	if target ~= nil then
		bb.lastTarget = target
		bb.lastKnown = target.position
		bb.lastKnownAt = bb.now
		bb.threat = target.position
		bb.investigate = nil
		bb.lookAroundUntil = 0
		alert(bb)
		if bb.acquiredPlayer ~= target.player or bb.now - target.lastVisibleAt > 3 then
			bb.acquiredPlayer = target.player
			bb.reactionUntil = bb.now + bb.skill.reaction * (0.85 + rng() * 0.3)
			bb.firstShot = true
		end
	else
		local suspect = p.suspect
		if suspect ~= nil and bb.investigate == nil then
			bb.investigate = suspect.position
			bb.investigateRun = false
			bb.investigateSince = bb.now
			bb.lookAroundUntil = 0
		end
		if bb.acquiredPlayer ~= nil and bb.now - bb.lastKnownAt > 3 then
			bb.acquiredPlayer = nil
		end
	end
	if bb.alerted and bb.now - bb.alertedAt > 60 and target == nil then
		bb.alerted = false
	end
	-- Keep a round chambered whenever it can.
	if not NpcCombat.ready(npc) then
		NpcCombat.reloadIfNeeded(npc)
	end
end

---------------------------------------------------------------------------
-- Flee and heal.

local function shouldFlee(bb: Blackboard): boolean
	local npc = bb.npc
	if not NpcLogic.shouldFlee(npc.health) then
		if bb.fleeing then
			bb.fleeing = false
			bb.fleePos = nil
			CoverPoints.release(npc)
		end
		return false
	end
	-- Cornered: fight back instead.
	local target = bb.target
	if target ~= nil and flat(target.position, npc.root.Position) < CORNERED and NpcCombat.hasAmmo(npc) then
		return false
	end
	return true
end

-- The med that helps most right now, and the grid holding it.
local function pickMed(npc: Npc): (ItemInstance?, GridState?, Types.MedDef?, Types.BodyPart?)
	local state = npc.health
	local heavy, light, broken, destroyedLimb = false, false, false, false
	for _, part in Health.PARTS do
		local s = state.parts[part]
		heavy = heavy or s.heavyBleed
		light = light or s.lightBleed
		broken = broken or s.fracture
		destroyedLimb = destroyedLimb or (s.hp <= 0 and part ~= "head" and part ~= "thorax")
	end
	local hp, max = Health.total(state)
	local want: { Types.MedKind } = {}
	if heavy then
		table.insert(want, "tourniquet")
		table.insert(want, "medkit")
	end
	if destroyedLimb then
		table.insert(want, "surgery")
	end
	if light then
		table.insert(want, "bandage")
		table.insert(want, "medkit")
	end
	if hp < max * 0.6 then
		table.insert(want, "medkit")
	end
	if broken then
		table.insert(want, "splint")
	end
	for _, kind in want do
		for _, grid in Npc.grids(npc) do
			for _, entry in grid.entries do
				local def = Items.get(entry.item.defId)
				local med = def and def.med
				if med ~= nil and med.kind == kind and (entry.item.resource or med.resource) > 0 then
					return entry.item, grid, med, nil
				end
			end
		end
	end
	return nil, nil, nil, nil
end

local function finishHeal(bb: Blackboard)
	local npc = bb.npc
	local item, grid = bb.healItem, bb.healGrid
	bb.healItem = nil
	bb.healGrid = nil
	if item == nil or grid == nil or grid.entries[item.uid] == nil then
		return
	end
	local def = Items.get(item.defId)
	local med = def and def.med
	if med == nil then
		return
	end
	local left = item.resource or med.resource
	local used = Health.useMed(npc.health, med, left, bb.now, nil)
	if used > 0 then
		left -= if med.kind == "medkit" then used else 1
		item.resource = left
		if left <= 0 then
			Grid.remove(grid, item.uid)
		end
		Npc.healthChanged(npc)
	end
end

local function flee(bb: Blackboard, _dt: number): BT.Status
	local npc = bb.npc
	local now = bb.now
	setState(bb, "flee")
	if not bb.fleeing then
		bb.fleeing = true
		bb.fleePos = nil
		voice(bb) -- the "don't shoot" shout
	end
	local threat = bb.threat or bb.lastKnown
	if bb.fleePos == nil then
		local root = npc.root.Position
		local spot: Vector3? = nil
		if threat ~= nil then
			spot = CoverPoints.find(root, threat, FLEE_SEARCH, npc)
			if spot == nil then
				local away = root - threat
				away = Vector3.new(away.X, 0, away.Z)
				spot = root
					+ (if away.Magnitude > 0.1 then away.Unit else npc.root.CFrame.LookVector * -1) * 40
			end
		end
		bb.fleePos = spot or root
		Navigation.moveTo(bb.nav, bb.fleePos :: Vector3, Navigation.RUN)
	end
	local status = Navigation.update(bb.nav)
	if status == "arrived" or status == "failed" or status == "idle" then
		if threat ~= nil then
			Npc.face(npc, threat)
		end
		if bb.healItem ~= nil then
			if now >= bb.healUntil then
				finishHeal(bb)
			end
		else
			local item, grid = pickMed(npc)
			if item ~= nil and grid ~= nil then
				local def = Items.get(item.defId)
				bb.healItem = item
				bb.healGrid = grid
				bb.healUntil = now + (if def and def.useTime then def.useTime else 4)
			end
		end
	end
	return "running"
end

---------------------------------------------------------------------------
-- Cover.

local function resetCover(bb: Blackboard)
	bb.coverPos = nil
	bb.coverHoldUntil = 0
	CoverPoints.release(bb.npc)
end

local function wantsCover(bb: Blackboard): boolean
	local npc = bb.npc
	local want = bb.threat ~= nil
		and (
			(NpcCombat.isReloading(npc) and bb.target ~= nil)
			or (bb.target ~= nil and not NpcCombat.hasAmmo(npc))
			or bb.now < bb.wantCoverUntil
		)
	if not want and bb.coverPos ~= nil then
		resetCover(bb) -- left the branch: drop the claimed spot
	end
	return want
end

local function takeCover(bb: Blackboard, _dt: number): BT.Status
	local npc = bb.npc
	local now = bb.now
	local threat = bb.threat :: Vector3
	setState(bb, "cover")
	if bb.coverPos == nil then
		local root = npc.root.Position
		local spot = CoverPoints.find(root, threat, COVER_SEARCH, npc)
		if spot == nil then
			-- No cover nearby: break line of fire with a sidestep.
			local toThreat = threat - root
			local side = Vector3.new(-toThreat.Z, 0, toThreat.X)
			side = if side.Magnitude > 0.1 then side.Unit else npc.root.CFrame.RightVector
			spot = root + side * (if rng() < 0.5 then -8 else 8)
			Navigation.moveDirect(bb.nav, spot :: Vector3, Navigation.RUN)
		else
			Navigation.moveTo(bb.nav, spot, Navigation.RUN)
		end
		bb.coverPos = spot
		bb.coverHoldUntil = 0
	end
	local status = Navigation.update(bb.nav)
	if status == "failed" then
		resetCover(bb)
		bb.coverCooldownUntil = now + 3
		bb.wantCoverUntil = 0
		return "failure"
	end
	if status == "arrived" or status == "idle" then
		Npc.face(npc, threat)
		NpcCombat.reloadIfNeeded(npc)
		if bb.coverHoldUntil == 0 then
			bb.coverHoldUntil = now + 2 + rng() * 2
			bb.wantCoverUntil = bb.coverHoldUntil
		end
		if now >= bb.coverHoldUntil and not NpcCombat.isReloading(npc) then
			-- Peek: hand back to engage / investigate.
			bb.wantCoverUntil = 0
			bb.coverCooldownUntil = now + COVER_COOLDOWN
			resetCover(bb)
			if bb.target == nil and bb.lastKnown ~= nil then
				bb.investigate = bb.lastKnown
				bb.investigateRun = false
				bb.investigateSince = now
			end
			return "success"
		end
	end
	return "running"
end

---------------------------------------------------------------------------
-- Engage.

local function canEngage(bb: Blackboard): boolean
	return bb.target ~= nil and NpcCombat.hasAmmo(bb.npc)
end

local function liveAim(target: Npc.TargetInfo, skill: AimModel.Skill): (Vector3?, Vector3)
	local character = target.character
	local head = character:FindFirstChild("Head") :: BasePart?
	local torso = (
		character:FindFirstChild("UpperTorso") or character:FindFirstChild("HumanoidRootPart")
	) :: BasePart?
	if head == nil or torso == nil then
		return nil, Vector3.zero
	end
	local p = AimModel.aimPoint(toVec(torso.Position), toVec(head.Position), skill, rng)
	return Vector3.new(p.x, p.y, p.z), torso.AssemblyLinearVelocity
end

local function startBurst(bb: Blackboard, count: number)
	local npc = bb.npc
	bb.bursting = true
	task.spawn(function()
		for i = 1, count do
			if bb.destroyed or not npc.alive then
				break
			end
			local target = npc.perception.target
			if target == nil or target.player ~= bb.acquiredPlayer then
				break
			end
			local aimPos, velocity = liveAim(target, bb.skill)
			if aimPos == nil then
				break
			end
			Npc.face(npc, aimPos)
			local fired = NpcCombat.fireAt(npc, aimPos, velocity, bb.skill, {
				shotsInBurst = i,
				firstShot = bb.firstShot and i == 1,
			})
			if not fired then
				break
			end
			bb.firstShot = false
			task.wait(NpcCombat.secondsPerShot(npc))
		end
		bb.bursting = false
		bb.nextBurstAt = os.clock() + bb.skill.burstPause * (0.8 + rng() * 0.4)
	end)
end

local function engage(bb: Blackboard, _dt: number): BT.Status
	local npc = bb.npc
	local target = bb.target
	if target == nil then
		return "failure"
	end
	setState(bb, "engage")
	local now = bb.now
	if now >= bb.sidestepUntil and (bb.nav.status == "moving" or bb.nav.status == "computing") then
		Navigation.stop(bb.nav)
	end
	Navigation.update(bb.nav)
	Npc.face(npc, target.position)
	if bb.bursting or now < bb.reactionUntil or now < bb.nextBurstAt then
		return "running"
	end
	if not NpcCombat.ready(npc) then
		NpcCombat.reloadIfNeeded(npc)
		return "running"
	end
	if not NpcCombat.clearShot(npc, target.head) then
		-- A friend is in the way: step aside.
		local right = npc.root.CFrame.RightVector
		Navigation.moveDirect(
			bb.nav,
			npc.root.Position + right * (if rng() < 0.5 then -5 else 5),
			Navigation.JOG
		)
		bb.nextBurstAt = now + 0.8
		bb.sidestepUntil = now + 0.8
		return "running"
	end
	local distance = (target.head - npc.head.Position).Magnitude
	startBurst(bb, AimModel.burstLength(bb.skill, distance, rng))
	return "running"
end

---------------------------------------------------------------------------
-- Flank.

local function endFlank(bb: Blackboard)
	local group = bb.npc.group
	if group ~= nil then
		local claim = flankers[group]
		if claim ~= nil and claim.npc == bb.npc then
			flankers[group] = nil
		end
	end
	bb.flankRole = nil
	bb.flankPos = nil
	bb.flankDoneAt = bb.now
end

local function canFlank(bb: Blackboard): boolean
	local now = bb.now
	local last = bb.lastTarget
	if bb.target ~= nil or last == nil or bb.lastKnown == nil or bb.npc.group == nil then
		if bb.flankRole ~= nil then
			endFlank(bb)
		end
		return false
	end
	if bb.flankRole ~= nil then
		if now < bb.flankUntil then
			return true
		end
		endFlank(bb)
		return false
	end
	if now - bb.flankDoneAt < FLANK_COOLDOWN or now - bb.lastKnownAt > 60 then
		return false
	end
	return now - last.lastVisibleAt > FLANK_AFTER and #groupmates(bb.npc) > 0
end

local function flank(bb: Blackboard, _dt: number): BT.Status
	local npc = bb.npc
	local now = bb.now
	local lastKnown = bb.lastKnown :: Vector3
	local group = npc.group :: string
	if bb.flankRole == nil then
		local claim = flankers[group]
		if claim == nil or not claim.npc.alive or now > claim.untilTime then
			flankers[group] = { npc = npc, untilTime = now + FLANK_SECONDS }
			bb.flankRole = "flank"
			local root = npc.root.Position
			local distance = flat(root, lastKnown)
			local radius = math.clamp(distance * 0.8, 20, 50)
			local p = NpcLogic.flankPoint(
				{ x = lastKnown.X, y = lastKnown.Z },
				{ x = root.X, y = root.Z },
				if rng() < 0.5 then -1 else 1,
				radius,
				75
			)
			bb.flankPos = Vector3.new(p.x, lastKnown.Y, p.y)
		else
			bb.flankRole = "hold"
			bb.nextSuppressAt = now + 1 + rng()
		end
		bb.flankUntil = now + FLANK_SECONDS
	end

	if bb.flankRole == "flank" then
		setState(bb, "flank")
		Navigation.moveTo(bb.nav, bb.flankPos :: Vector3, Navigation.JOG)
		local status = Navigation.update(bb.nav)
		if status == "arrived" or status == "failed" then
			-- In position: close in on the last known spot from the side.
			endFlank(bb)
			bb.investigate = lastKnown
			bb.investigateRun = false
			bb.investigateSince = now
			return "success"
		end
		return "running"
	end

	-- Hold: keep the target's head down while the partner moves.
	setState(bb, "suppress")
	if bb.nav.status == "moving" then
		Navigation.stop(bb.nav)
	end
	local aim = lastKnown + Vector3.new(0, 1.5, 0)
	Npc.face(npc, aim)
	local claim = flankers[group]
	if claim == nil or not claim.npc.alive then
		endFlank(bb)
		return "success"
	end
	if
		now >= bb.nextSuppressAt
		and not bb.bursting
		and NpcCombat.ready(npc)
		and NpcCombat.clearShot(npc, aim)
	then
		bb.nextSuppressAt = now + 2.5 + rng() * 1.5
		bb.bursting = true
		task.spawn(function()
			for i = 1, 2 do
				if bb.destroyed or not npc.alive then
					break
				end
				if not NpcCombat.fireAt(npc, aim, nil, bb.skill, { shotsInBurst = i, lead = false }) then
					break
				end
				task.wait(NpcCombat.secondsPerShot(npc))
			end
			bb.bursting = false
		end)
	end
	return "running"
end

---------------------------------------------------------------------------
-- Investigate.

local function canInvestigate(bb: Blackboard): boolean
	if bb.investigate == nil then
		return false
	end
	if bb.now - bb.investigateSince > INVESTIGATE_SECONDS then
		bb.investigate = nil
		return false
	end
	return true
end

local function investigate(bb: Blackboard, _dt: number): BT.Status
	local npc = bb.npc
	local now = bb.now
	local suspect = npc.perception.suspect
	if suspect ~= nil then
		-- Something caught its eye: stop and stare while awareness builds.
		setState(bb, "suspicious")
		if bb.nav.status == "moving" then
			Navigation.stop(bb.nav)
		end
		Npc.face(npc, suspect.position)
		bb.investigate = suspect.position
		bb.investigateSince = now
		return "running"
	end
	setState(bb, "investigate")
	local point = bb.investigate :: Vector3
	if bb.lookAroundUntil == 0 then
		Navigation.moveTo(bb.nav, point, if bb.investigateRun then Navigation.JOG else Navigation.WALK)
		local status = Navigation.update(bb.nav)
		if status == "arrived" or status == "failed" then
			bb.lookAroundUntil = now + LOOK_AROUND
			bb.nextLookAt = now
		end
		return "running"
	end
	if now >= bb.nextLookAt then
		local a = rng() * math.pi * 2
		Npc.face(npc, npc.root.Position + Vector3.new(math.cos(a), 0, math.sin(a)) * 10)
		bb.nextLookAt = now + 0.9 + rng() * 0.6
	end
	if now >= bb.lookAroundUntil then
		bb.investigate = nil
		bb.lookAroundUntil = 0
		return "success"
	end
	return "running"
end

---------------------------------------------------------------------------
-- Loot bodies.

-- WorldContainers.get(id) is added by the world agent / lead (see report); without it, looting is off.
local function containerGrid(id: string): GridState?
	local getter = (WorldContainers :: any).get
	if type(getter) ~= "function" then
		return nil
	end
	local c = getter(id)
	if type(c) ~= "table" then
		return nil
	end
	return c.grid :: GridState?
end

local function isCalm(bb: Blackboard): boolean
	local npc = bb.npc
	local now = bb.now
	return bb.target == nil
		and npc.perception.suspect == nil
		and bb.investigate == nil
		and now - npc.lastShotAt > CALM_SECONDS
		and (bb.lastKnownAt == 0 or now - bb.lastKnownAt > CALM_SECONDS)
		and not NpcLogic.shouldFlee(npc.health)
end

local function findBody(bb: Blackboard): (string?, BasePart?)
	local folder = Workspace:FindFirstChild("Containers")
	if folder == nil then
		return nil, nil
	end
	local root = bb.npc.root.Position
	local bestId: string?, bestPart: BasePart?, bestD = nil, nil, LOOT_RADIUS
	for _, child in folder:GetChildren() do
		if not child:IsA("BasePart") then
			continue
		end
		if child.Name ~= "Body" and child:GetAttribute("IsBody") ~= true then
			continue
		end
		local id = child:GetAttribute("ContainerId")
		if type(id) ~= "string" or bb.looted[id] then
			continue
		end
		local d = (child.Position - root).Magnitude
		if d < bestD then
			bestId, bestPart, bestD = id, child, d
		end
	end
	return bestId, bestPart
end

local function takeLoot(bb: Blackboard, id: string)
	local npc = bb.npc
	local grid = containerGrid(id)
	if grid == nil then
		return
	end
	local candidates: { NpcLogic.LootCandidate } = {}
	for uid, entry in grid.entries do
		local def = Items.get(entry.item.defId)
		if def ~= nil and def.category ~= "Money" then
			table.insert(candidates, {
				uid = uid,
				value = def.basePrice * math.max(1, entry.item.stack),
				cells = def.width * def.height,
			})
		end
	end
	local mine: { GridState } = {}
	local pack = npc.loadout.backpack
	if pack ~= nil and pack.contents ~= nil then
		table.insert(mine, pack.contents)
	end
	table.insert(mine, npc.loadout.pockets)
	local moved = 0
	-- Look a few deep so a big item that doesn't fit doesn't stop the rest.
	for _, uid in NpcLogic.pickLoot(candidates, LOOT_ITEMS + 3) do
		if moved >= LOOT_ITEMS then
			break
		end
		local entry = grid.entries[uid]
		if entry == nil then
			continue
		end
		for _, g in mine do
			if Grid.findSpace(g, entry.item.defId) ~= nil then
				local placement = entry.placement
				local item = Grid.remove(grid, uid)
				if item ~= nil then
					if Grid.autoPlace(g, item) ~= nil then
						moved += 1
					else
						Grid.place(grid, item, placement)
					end
				end
				break
			end
		end
	end
	if moved > 0 then
		WorldContainers.changed(id)
	end
end

local function loot(bb: Blackboard, _dt: number): BT.Status
	local now = bb.now
	if bb.lootId == nil then
		if now < bb.nextLootScan then
			return "failure"
		end
		bb.nextLootScan = now + 5
		local id, part = findBody(bb)
		if id == nil or part == nil or containerGrid(id) == nil then
			return "failure"
		end
		bb.lootId = id
		bb.lootPart = part
		bb.lootUntil = 0
	end
	local part = bb.lootPart :: BasePart
	local id = bb.lootId :: string
	if part.Parent == nil then
		bb.looted[id] = true
		bb.lootId = nil
		return "failure"
	end
	setState(bb, "loot")
	if bb.lootUntil == 0 then
		Navigation.moveTo(bb.nav, part.Position, Navigation.WALK)
		local status = Navigation.update(bb.nav)
		if status == "failed" then
			bb.looted[id] = true
			bb.lootId = nil
			return "failure"
		end
		if status == "arrived" or flat(bb.npc.root.Position, part.Position) < 4 then
			Navigation.stop(bb.nav)
			Npc.face(bb.npc, part.Position)
			bb.lootUntil = now + LOOT_TIME
		end
		return "running"
	end
	if now < bb.lootUntil then
		return "running"
	end
	takeLoot(bb, id)
	bb.looted[id] = true
	bb.lootId = nil
	bb.lootPart = nil
	return "success"
end

---------------------------------------------------------------------------
-- Patrol.

local function buildRoute(bb: Blackboard)
	local npc = bb.npc
	local points = getPatrolPoints()
	local start = npc.spawnPosition
	local route =
		NpcLogic.patrolRoute(points, { x = start.X, y = start.Z }, PATROL_RADIUS, PATROL_POINTS, rng)
	local out: { Vector3 } = {}
	for _, i in route do
		table.insert(out, Vector3.new(points[i].x, 0, points[i].y))
	end
	if #out == 0 then
		table.insert(out, start)
	end
	bb.patrol = out
	bb.patrolIndex = 1
end

local function patrol(bb: Blackboard, _dt: number): BT.Status
	local npc = bb.npc
	local now = bb.now
	setState(bb, "patrol")
	local leader = leaderOf(npc)
	if leader ~= npc then
		-- Follow the group leader at a loose offset.
		local goal = leader.root.Position + bb.followOffset
		if flat(npc.root.Position, goal) > FOLLOW_DISTANCE then
			Navigation.moveTo(
				bb.nav,
				goal,
				if leader.humanoid.WalkSpeed > 10 then Navigation.JOG else Navigation.WALK
			)
		end
		Navigation.update(bb.nav)
		return "running"
	end
	if #bb.patrol == 0 then
		buildRoute(bb)
	end
	if now < bb.patrolWaitUntil then
		return "running"
	end
	local goal = bb.patrol[bb.patrolIndex]
	Navigation.moveTo(bb.nav, goal, Navigation.WALK)
	local status = Navigation.update(bb.nav)
	if status == "arrived" or status == "failed" then
		bb.patrolIndex = bb.patrolIndex % #bb.patrol + 1
		bb.patrolWaitUntil = now + 3 + rng() * 5
		local a = rng() * math.pi * 2
		Npc.face(npc, npc.root.Position + Vector3.new(math.cos(a), 0, math.sin(a)) * 10)
		-- Next order goes out after the wait.
		Navigation.stop(bb.nav)
	end
	return "running"
end

---------------------------------------------------------------------------

local function build(bb: Blackboard): Node
	return BT.reactiveSelector({
		BT.sequence({ BT.condition(shouldFlee), BT.action(flee) }),
		BT.sequence({
			BT.condition(wantsCover),
			BT.action(takeCover, function()
				resetCover(bb)
			end),
		}),
		BT.sequence({ BT.condition(canEngage), BT.action(engage) }),
		BT.sequence({
			BT.condition(canFlank),
			BT.action(flank, function()
				if bb.flankRole ~= nil then
					endFlank(bb)
				end
			end),
		}),
		BT.sequence({ BT.condition(canInvestigate), BT.action(investigate) }),
		BT.sequence({
			BT.condition(isCalm),
			BT.action(loot, function()
				bb.lootId = nil
				bb.lootPart = nil
			end),
		}),
		BT.action(patrol),
	})
end

function DrifterBrain.new(npc: Npc): Npc.BrainHandle
	local angle = rng() * math.pi * 2
	local bb: Blackboard = {
		npc = npc,
		nav = Navigation.new(npc),
		skill = AimModel.TIERS[npc.tier] or AimModel.TIERS.regular,
		now = os.clock(),
		destroyed = false,
		state = "",
		target = nil,
		lastTarget = nil,
		lastKnown = nil,
		lastKnownAt = 0,
		threat = nil,
		alerted = false,
		alertedAt = 0,
		acquiredPlayer = nil,
		reactionUntil = 0,
		firstShot = true,
		bursting = false,
		nextBurstAt = 0,
		sidestepUntil = 0,
		wantCoverUntil = 0,
		coverCooldownUntil = 0,
		coverPos = nil,
		coverHoldUntil = 0,
		fleeing = false,
		fleePos = nil,
		healItem = nil,
		healGrid = nil,
		healUntil = 0,
		flankPos = nil,
		flankRole = nil,
		flankUntil = 0,
		flankDoneAt = 0,
		nextSuppressAt = 0,
		investigate = nil,
		investigateRun = false,
		investigateSince = 0,
		lookAroundUntil = 0,
		nextLookAt = 0,
		looted = {},
		lootId = nil,
		lootPart = nil,
		lootUntil = 0,
		nextLootScan = 0,
		patrol = {},
		patrolIndex = 1,
		patrolWaitUntil = 0,
		followOffset = Vector3.new(math.cos(angle), 0, math.sin(angle)) * 6,
	}
	-- Keep any values the spawner seeded (group, zone, ...).
	local seeded = npc.blackboard
	if type(seeded) == "table" then
		for k, v in seeded do
			if (bb :: any)[k] == nil then
				(bb :: any)[k] = v
			end
		end
	end
	npc.blackboard = bb
	local tree = build(bb)

	return {
		tick = function(dt: number)
			if bb.destroyed or not npc.alive then
				return
			end
			bb.now = os.clock()
			sense(bb)
			tree:tick(bb, dt)
		end,
		onShot = function(from: Vector3)
			if bb.destroyed then
				return
			end
			local now = os.clock()
			bb.now = now
			bb.threat = from
			alert(bb)
			if bb.target == nil then
				-- It knows roughly where the shot came from, not exactly.
				local a = rng() * math.pi * 2
				local guess = from + Vector3.new(math.cos(a), 0, math.sin(a)) * (rng() * 8)
				bb.lastKnown = guess
				bb.lastKnownAt = now
				bb.investigate = guess
				bb.investigateRun = true
				bb.investigateSince = now
				bb.lookAroundUntil = 0
			end
			if now >= bb.coverCooldownUntil then
				bb.wantCoverUntil = now + SHOT_COVER_SECONDS
			end
		end,
		onNoise = function(event: Npc.HeardEvent)
			if bb.destroyed or bb.target ~= nil then
				return
			end
			local now = os.clock()
			local loudShot = event.kind == "gunshot" or event.kind == "explosion"
			if not loudShot and event.strength < 0.12 then
				return
			end
			if loudShot and event.team ~= npc.faction then
				bb.threat = event.position
				if event.strength > 0.5 then
					alert(bb)
				end
			end
			bb.investigate = event.position
			bb.investigateRun = loudShot
			bb.investigateSince = now
			bb.lookAroundUntil = 0
		end,
		destroy = function()
			if bb.destroyed then
				return
			end
			bb.destroyed = true
			if bb.flankRole ~= nil then
				endFlank(bb)
			end
			CoverPoints.release(npc)
			Navigation.destroy(bb.nav)
		end,
	}
end

return DrifterBrain
