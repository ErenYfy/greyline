--!strict
-- What NPCs see and hear. Vision: Perception view cone, then a line-of-sight
-- raycast from the NPC's head to the target's head (then torso); awareness
-- builds up per target at Perception.noticeRate. Hearing: every Noise event
-- is checked against each NPC in range, with an occlusion raycast that counts
-- up to 3 distinct solid parts between source and listener.
--
-- All AI raycasts share one per-frame budget (Senses.spend). When the budget
-- runs out, vision keeps its last result for that target until the next tick.

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local NpcLogic = require(ReplicatedStorage.Shared.NpcLogic)
local Perception = require(ReplicatedStorage.Shared.Perception)
local RaidPlayers = require(script.Parent.Parent.RaidPlayers)
local Noise = require(script.Parent.Noise)
local Npc = require(script.Parent.Npc)

type Npc = Npc.Npc
type TargetInfo = Npc.TargetInfo

local Senses = {}

Senses.RAYCASTS_PER_FRAME = 60
local MAX_OCCLUDERS = 3
local MAX_HOPS = 5
local SEE_THROUGH = 0.2 -- parts more transparent than this (fences, glass, invisible barriers) don't block sight

local budget = NpcLogic.newBudget(Senses.RAYCASTS_PER_FRAME)
local frame = 0
local random = Random.new()
local function rng(): number
	return random:NextNumber()
end

-- NPC bodies never block an NPC's view (keeps LOS checks cheap and stable).
local losParams = RaycastParams.new()
losParams.FilterType = Enum.RaycastFilterType.Exclude
losParams.FilterDescendantsInstances = { Npc.folder }
losParams.IgnoreWater = true

-- Scratch vectors for Perception (no allocation per check).
local eyeV: Perception.Vec3 = { x = 0, y = 0, z = 0 }
local lookV: Perception.Vec3 = { x = 0, y = 0, z = 1 }
local targetV: Perception.Vec3 = { x = 0, y = 0, z = 0 }

local function setVec(t: Perception.Vec3, v: Vector3)
	t.x = v.X
	t.y = v.Y
	t.z = v.Z
end

local function toVec(v: Vector3): Perception.Vec3
	return { x = v.X, y = v.Y, z = v.Z }
end

-- Spend `n` raycasts from this frame's shared budget.
function Senses.spend(n: number): boolean
	return NpcLogic.spend(budget, frame, n)
end

function Senses.remaining(): number
	return NpcLogic.remaining(budget, frame)
end

-- 1 in daylight, down to 0.25 at night.
function Senses.light(): number
	local t = Lighting.ClockTime
	if t >= 7 and t <= 18 then
		return 1
	elseif t <= 5 or t >= 20 then
		return 0.25
	elseif t < 7 then
		return 0.25 + 0.75 * (t - 5) / 2
	end
	return 1 - 0.75 * (t - 18) / 2
end

-- Raycasts from `from` to `to`; true when nothing solid is in the way (hitting
-- something inside `target` counts as clear). Nil when out of budget.
-- Transparent parts are stepped through, each step costing one more raycast.
function Senses.lineOfSight(from: Vector3, to: Vector3, target: Instance?): boolean?
	local params = losParams
	local copied = false
	for _ = 1, 3 do
		if not Senses.spend(1) then
			return nil
		end
		local delta = to - from
		local result = Workspace:Raycast(from, delta, params)
		if result == nil then
			return true
		end
		local hit = result.Instance
		if target ~= nil and hit:IsDescendantOf(target) then
			return true
		end
		if hit.Transparency <= SEE_THROUGH then
			return false -- opaque (walls, crates, trunks, foliage)
		end
		if not copied then
			params = RaycastParams.new()
			params.FilterType = Enum.RaycastFilterType.Exclude
			params.FilterDescendantsInstances = { Npc.folder, hit }
			params.IgnoreWater = true
			copied = true
		else
			params:AddToFilter(hit)
		end
	end
	return false
end

local function playerTargets(): { [Player]: Model }
	local out: { [Player]: Model } = {}
	for player, state in RaidPlayers.all() do
		if state.alive and not state.finished then
			local character = player.Character
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")
			if character ~= nil and humanoid ~= nil and humanoid.Health > 0 then
				out[player] = character
			end
		end
	end
	return out
end

-- Refreshed at most once per frame and shared by every NPC ticking in it.
local cachedTargets: { [Player]: Model } = {}
local cachedFrame = -1
local function targetsThisFrame(): { [Player]: Model }
	if cachedFrame ~= frame then
		cachedTargets = playerTargets()
		cachedFrame = frame
	end
	return cachedTargets
end

local function newInfo(player: Player, character: Model): TargetInfo
	return {
		player = player,
		character = character,
		awareness = Perception.newAwareness(),
		visible = false,
		lastVisibleAt = 0,
		position = Vector3.zero,
		head = Vector3.zero,
		velocity = Vector3.zero,
	}
end

-- One vision pass for one NPC. Npc's scheduler calls this before each brain tick.
function Senses.update(npc: Npc, dt: number)
	if not npc.alive or npc.far then
		return
	end
	local state = npc.perception
	local targets = targetsThisFrame()
	-- Forget players who died, left or extracted.
	for player, info in state.targets do
		if targets[player] ~= info.character then
			state.targets[player] = nil
		end
	end
	local now = os.clock()
	local senses = npc.senses
	local eye = npc.head.Position
	setVec(eyeV, eye)
	setVec(lookV, npc.root.CFrame.LookVector)
	local light = Senses.light()
	local best: TargetInfo? = nil
	local suspect: TargetInfo? = nil

	for player, character in targets do
		local info = state.targets[player]
		if info == nil then
			info = newInfo(player, character)
			state.targets[player] = info
		end
		local target = info :: TargetInfo
		local head = character:FindFirstChild("Head") :: BasePart?
		local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if head == nil or root == nil then
			continue
		end
		local headPos = head.Position
		local distance = (headPos - eye).Magnitude
		setVec(targetV, headPos)
		local seen = false
		if distance <= senses.viewDistance and Perception.inViewCone(eyeV, lookV, targetV, senses) then
			local clear = Senses.lineOfSight(eye, headPos, character)
			if clear == false then
				-- Head hidden: try the chest (someone behind a low wall).
				local torso = character:FindFirstChild("UpperTorso") :: BasePart?
				clear = Senses.lineOfSight(eye, if torso then torso.Position else root.Position, character)
			end
			if clear == nil then
				seen = target.visible -- out of budget: keep the last result
			else
				seen = clear
			end
		end
		target.visible = seen
		if seen then
			local velocity = root.AssemblyLinearVelocity
			local moving = Vector3.new(velocity.X, 0, velocity.Z).Magnitude > 2
			local visibility = Perception.visibility(distance, senses, light, "stand", moving)
			local rate = Perception.noticeRate(visibility)
			Perception.updateAwareness(target.awareness, dt, rate, toVec(root.Position))
			target.lastVisibleAt = now
			target.position = root.Position
			target.head = headPos
			target.velocity = velocity
		else
			Perception.updateAwareness(target.awareness, dt, nil, nil)
		end

		if seen then
			local level = target.awareness.level
			if level >= Perception.ALERT then
				if best == nil or level > best.awareness.level or distance < (best.head - eye).Magnitude then
					best = target
				end
			elseif level >= Perception.SUSPICIOUS then
				if suspect == nil or level > suspect.awareness.level then
					suspect = target
				end
			end
		end
	end
	state.target = best
	state.suspect = suspect
end

-- How many distinct solid parts lie between a sound and a listener (0..3).
-- Nil when the raycast budget can't cover it.
local function occluders(from: Vector3, to: Vector3, source: Instance?): number?
	if Senses.remaining() < 2 then
		return nil
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = if source ~= nil then { Npc.folder, source } else { Npc.folder }
	params.IgnoreWater = true
	local count = 0
	for _ = 1, MAX_HOPS do
		if count >= MAX_OCCLUDERS or not Senses.spend(1) then
			break
		end
		local result = Workspace:Raycast(from, to - from, params)
		if result == nil then
			break
		end
		local hit = result.Instance
		if hit.Transparency <= SEE_THROUGH and hit.CanCollide then
			count += 1
		end
		params:AddToFilter(hit)
	end
	return count
end

local function onNoise(event: Noise.Event)
	local loudness = Perception.LOUDNESS[event.kind]
	if loudness == nil then
		return
	end
	local origin = event.position + Vector3.new(0, 1, 0)
	for _, npc in Npc.all() do
		if not npc.alive or npc.far then
			continue
		end
		local source = event.source
		if source ~= nil and (source == npc.model or source:IsDescendantOf(npc.model)) then
			continue
		end
		-- Friends' footsteps and voices aren't news; their gunshots are.
		if event.team ~= nil and event.team == npc.faction and event.kind ~= "gunshot" then
			continue
		end
		local ear = npc.head.Position
		local distance = (ear - origin).Magnitude
		if distance >= loudness * npc.senses.hearingMultiplier then
			continue
		end
		local blocked = occluders(origin, ear, source)
		local strength = Perception.heardStrength(event.kind, distance, blocked or 1, npc.senses)
		if strength <= 0 then
			continue
		end
		local err = Perception.heardPositionError(strength)
		local angle = rng() * math.pi * 2
		local radius = math.sqrt(rng()) * err
		local guess = event.position + Vector3.new(math.cos(angle) * radius, 0, math.sin(angle) * radius)
		local state = npc.perception
		state.lastHeard = guess
		state.lastHeardAt = event.time
		state.lastHeardKind = event.kind
		local brain = npc.brain
		if brain ~= nil then
			local heard: Npc.HeardEvent = {
				position = guess,
				kind = event.kind,
				source = source,
				team = event.team,
				time = event.time,
				strength = strength,
			}
			local ok, err2 = pcall(brain.onNoise, heard)
			if not ok then
				warn(`[Senses] {npc.id} onNoise failed: {err2}`)
			end
		end
	end
end

local started = false
function Senses.start()
	if started then
		return
	end
	started = true
	RunService.Heartbeat:Connect(function()
		frame += 1
	end)
	Npc.setSensesHook(Senses.update)
	Noise.listen(onNoise)
	Players.PlayerRemoving:Connect(function(player)
		for _, npc in Npc.all() do
			npc.perception.targets[player] = nil
		end
	end)
end

return Senses
