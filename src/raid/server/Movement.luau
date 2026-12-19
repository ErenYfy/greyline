--!strict
-- Server-owned movement: walk/sprint speed from health, carried weight and
-- armor, leg stamina, stance, and a basic speed sanity check. The client only
-- says it wants to sprint or change stance; the server decides and sets WalkSpeed.
--
-- Stance (stand / crouch / prone) and lean are posed on the server through the
-- R15 Motor6D C0s and Humanoid.HipHeight, so every client (and the hitboxes the
-- server tests shots against) sees the same body. Originals are restored on
-- stand and on a new character.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Health = require(ReplicatedStorage.Shared.Health)
local Items = require(ReplicatedStorage.Shared.Items)
local Net = require(ReplicatedStorage.Shared.Net)
local Stance = require(ReplicatedStorage.Shared.Stance)
local Types = require(ReplicatedStorage.Shared.Types)
local UseAnim = require(ReplicatedStorage.Shared.UseAnim)
local Validate = require(ReplicatedStorage.Shared.Validate)
local Weight = require(ReplicatedStorage.Shared.Weight)
local Inventory = require(ServerScriptService.Common.Inventory)
local ItemUse = require(ServerScriptService.Common.ItemUse)
local PlayerData = require(ServerScriptService.Common.PlayerData)
local RateLimiter = require(ServerScriptService.Common.RateLimiter)
local RaidHealth = require(script.Parent.RaidHealth)
local Noise = require(script.Parent.AI.Noise)

local BASE_WALK = 12
local BASE_SPRINT = 18
local MED_SPEED_FACTOR = 0.6 -- applying a med: slow walk, no sprint
local TICK_INTERVAL = 0.1
local WEIGHT_INTERVAL = 0.5 -- carried weight is recomputed this often

local SPRINT_SECONDS = 9 -- full stamina lasts this long at normal weight
local REGEN_SECONDS = 12 -- empty to full while not sprinting
local LOW_SURVIVAL = 15 -- energy or hydration below this halves regen
local EXHAUSTED_UNTIL = 0.25 -- after running dry, sprint again only above this

local STEP_INTERVAL = 0.45 -- seconds between footstep noises while moving
local LAND_MIN_AIR = 0.35 -- seconds airborne before a landing makes noise

local CHECK_WINDOW = 1 -- seconds per speed sanity window
local CHECK_SLACK = 1.35 -- tolerated factor over the allowed speed
local CHECK_EXTRA = 4 -- studs of extra slack per window (physics, network)

-- Posing (radians, studs).
local CROUCH_DROP = 1.0 -- HipHeight lowered by this much
local CROUCH_BEND = math.rad(55) -- thighs forward; knees bend twice this back
local CROUCH_TORSO = math.rad(12) -- upper body tips forward
local PRONE_HIP_HEIGHT = 0.35
local PRONE_ROOT_DROP = 0.9 -- lower torso below the root part when lying flat

local STANCES: { string } = { "stand", "crouch", "prone" }

export type MovementState = {
	walkSpeed: number,
	sprintSpeed: number,
	canSprint: boolean,
	stamina: number, -- 0..1
	weight: number,
	weightLimit: number,
	stance: Types.Stance,
	lean: number, -- -1 left, 0, 1 right
}

-- Original joint offsets of one character, captured before the first pose.
type Pose = {
	character: Model,
	hipHeight: number,
	c0: { [Motor6D]: CFrame },
}

type Entry = {
	wantsSprint: boolean,
	stamina: number,
	exhausted: boolean,
	weight: number,
	weightAt: number,
	lastSent: MovementState?,
	-- Speed check window.
	windowStart: number,
	windowPos: Vector3?,
	windowRoot: BasePart?,
	windowMaxSpeed: number,
	-- Noise for the AI.
	stepTimer: number,
	airborneSince: number?,
	sprinting: boolean,
	-- Stance: the applied one, and a change in progress (applies at pendingAt).
	stance: Types.Stance,
	lean: number,
	pending: Types.Stance?,
	pendingAt: number,
	wantedLean: number,
	pose: Pose?,
	posedStance: Types.Stance,
	posedLean: number,
}

local Movement = {}

local entries: { [Player]: Entry } = {}

local function getEntry(player: Player): Entry
	local existing = entries[player]
	if existing ~= nil then
		return existing
	end
	local entry: Entry = {
		wantsSprint = false,
		stamina = 1,
		exhausted = false,
		weight = 0,
		weightAt = -math.huge,
		lastSent = nil,
		windowStart = 0,
		windowPos = nil,
		windowRoot = nil,
		windowMaxSpeed = 0,
		stepTimer = 0,
		airborneSince = nil,
		sprinting = false,
		stance = "stand",
		lean = 0,
		pending = nil,
		pendingAt = 0,
		wantedLean = 0,
		pose = nil,
		posedStance = "stand",
		posedLean = 0,
	}
	entries[player] = entry
	return entry
end

-- Everything on the player's body, including the secure container's contents.
local function carriedWeight(player: Player): number
	local data = PlayerData.get(player)
	if data == nil then
		return 0
	end
	return Weight.ofItems(Inventory.carried(data)) + Weight.ofGrid(data.secure)
end

local function penaltyFactor(item: Types.ItemInstance?): number
	local def = item and Items.get(item.defId)
	local penalty = def and def.armor and def.armor.speedPenalty
	if penalty == nil then
		return 1
	end
	return 1 - math.clamp(penalty, 0, 0.9)
end

local function armorFactor(player: Player): number
	local data = PlayerData.get(player)
	if data == nil then
		return 1
	end
	return penaltyFactor(data.loadout.armor) * penaltyFactor(data.loadout.helmet)
end

local function round(x: number, step: number): number
	return math.floor(x / step + 0.5) * step
end

local function changed(a: MovementState?, b: MovementState): boolean
	return a == nil
		or a.walkSpeed ~= b.walkSpeed
		or a.sprintSpeed ~= b.sprintSpeed
		or a.canSprint ~= b.canSprint
		or a.stamina ~= b.stamina
		or a.weight ~= b.weight
		or a.stance ~= b.stance
		or a.lean ~= b.lean
end

-- Warns (no kick yet) when a character covers much more ground than its speed allows.
local function speedCheck(player: Player, entry: Entry, root: BasePart, humanoid: Humanoid, now: number)
	entry.windowMaxSpeed = math.max(entry.windowMaxSpeed, humanoid.WalkSpeed)
	local start = entry.windowPos
	if start == nil or entry.windowRoot ~= root then
		entry.windowRoot = root
		entry.windowPos = root.Position
		entry.windowStart = now
		entry.windowMaxSpeed = humanoid.WalkSpeed
		return
	end
	local elapsed = now - entry.windowStart
	if elapsed < CHECK_WINDOW then
		return
	end
	local delta = root.Position - start
	local horizontal = Vector3.new(delta.X, 0, delta.Z).Magnitude
	local allowed = entry.windowMaxSpeed * elapsed * CHECK_SLACK + CHECK_EXTRA
	if horizontal > allowed then
		warn(
			`[Movement] {player.Name} ({player.UserId}) moved {math.floor(horizontal)} studs in {string.format(
				"%.2f",
				elapsed
			)} s (allowed {math.floor(allowed)})`
		)
	end
	entry.windowPos = root.Position
	entry.windowStart = now
	entry.windowMaxSpeed = humanoid.WalkSpeed
end

-- Posing ------------------------------------------------------------------

-- R15 joints the poses touch: { part holding the Motor6D, Motor6D name }.
local JOINTS: { { string } } = {
	{ "LowerTorso", "Root" },
	{ "UpperTorso", "Waist" },
	{ "LeftUpperLeg", "LeftHip" },
	{ "RightUpperLeg", "RightHip" },
	{ "LeftLowerLeg", "LeftKnee" },
	{ "RightLowerLeg", "RightKnee" },
}

local function motor(character: Model, partName: string, jointName: string): Motor6D?
	local part = character:FindFirstChild(partName)
	local joint = if part then part:FindFirstChild(jointName) else nil
	return if joint ~= nil and joint:IsA("Motor6D") then joint :: Motor6D else nil
end

local function capturePose(character: Model, humanoid: Humanoid): Pose
	local c0: { [Motor6D]: CFrame } = {}
	for _, joint in JOINTS do
		local m = motor(character, joint[1], joint[2])
		if m ~= nil then
			c0[m] = m.C0
		end
	end
	return { character = character, hipHeight = humanoid.HipHeight, c0 = c0 }
end

local function setC0(pose: Pose, partName: string, jointName: string, offset: CFrame)
	local m = motor(pose.character, partName, jointName)
	local original = if m then pose.c0[m] else nil
	if m ~= nil and original ~= nil then
		m.C0 = original * offset
	end
end

-- Poses the character for the entry's stance and lean (no-op when unchanged).
-- Standing with no lean puts every joint back to its original C0.
local function applyPose(entry: Entry, character: Model, humanoid: Humanoid)
	local pose = entry.pose
	if
		pose ~= nil
		and pose.character == character
		and entry.posedStance == entry.stance
		and entry.posedLean == entry.lean
	then
		return
	end
	if pose == nil or pose.character ~= character then
		-- A fresh character is unposed: its current joints are the originals.
		pose = capturePose(character, humanoid)
		entry.pose = pose
	end
	local p = pose :: Pose
	local root = CFrame.identity
	local hip = CFrame.identity
	local knee = CFrame.identity
	local hipHeight = p.hipHeight
	if entry.stance == "crouch" then
		hipHeight = math.max(p.hipHeight - CROUCH_DROP, 0.1)
		root = CFrame.Angles(-CROUCH_TORSO, 0, 0)
		hip = CFrame.Angles(CROUCH_BEND + CROUCH_TORSO, 0, 0)
		knee = CFrame.Angles(-2 * CROUCH_BEND, 0, 0)
	elseif entry.stance == "prone" then
		hipHeight = math.min(PRONE_HIP_HEIGHT, p.hipHeight)
		root = CFrame.new(0, -PRONE_ROOT_DROP, 0) * CFrame.Angles(-math.pi / 2, 0, 0)
	end
	humanoid.HipHeight = hipHeight
	setC0(p, "LowerTorso", "Root", root)
	setC0(p, "LeftUpperLeg", "LeftHip", hip)
	setC0(p, "RightUpperLeg", "RightHip", hip)
	setC0(p, "LeftLowerLeg", "LeftKnee", knee)
	setC0(p, "RightLowerLeg", "RightKnee", knee)
	setC0(p, "UpperTorso", "Waist", CFrame.Angles(0, 0, -entry.lean * math.rad(Stance.LEAN_DEGREES)))
	entry.posedStance = entry.stance
	entry.posedLean = entry.lean
	-- Other clients read this for footstep sounds.
	local character = humanoid.Parent
	if character ~= nil then
		character:SetAttribute("Stance", entry.stance)
	end
end

local function legsBroken(health: Health.HealthState): boolean
	local left = health.parts.leftLeg
	local right = health.parts.rightLeg
	return left.fracture or right.fracture or left.hp <= 0 or right.hp <= 0
end

-- Finishes a stance change whose transition time is up; works out the lean.
local function settleStance(entry: Entry, now: number)
	local pending = entry.pending
	if pending ~= nil and now >= entry.pendingAt then
		entry.stance = pending
		entry.pending = nil
	end
	entry.lean = if entry.pending == nil and Stance.canLean(entry.stance) then entry.wantedLean else 0
end

-- Footsteps every STEP_INTERVAL while moving on the ground, and a thud on landing.
local function emitNoise(
	entry: Entry,
	character: Model,
	root: BasePart,
	humanoid: Humanoid,
	moving: boolean,
	sprinting: boolean,
	dt: number,
	now: number
)
	if humanoid.FloorMaterial == Enum.Material.Air then
		if entry.airborneSince == nil then
			entry.airborneSince = now
		end
		return
	end
	local feet = root.Position - Vector3.new(0, 3, 0)
	local since = entry.airborneSince
	if since ~= nil then
		entry.airborneSince = nil
		if now - since >= LAND_MIN_AIR then
			Noise.emit(feet, "land", character, nil)
		end
	end
	local velocity = root.AssemblyLinearVelocity
	if moving and Vector3.new(velocity.X, 0, velocity.Z).Magnitude > 1 then
		entry.stepTimer += dt
		if entry.stepTimer >= STEP_INTERVAL then
			entry.stepTimer -= STEP_INTERVAL
			local kind = Stance.noiseKind(entry.stance, sprinting)
			if kind ~= nil then
				Noise.emit(feet, kind, character, nil)
			end
		end
	else
		entry.stepTimer = 0
	end
end

local function update(player: Player, entry: Entry, dt: number, now: number)
	local health = RaidHealth.get(player)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if health == nil or health.dead or humanoid == nil or root == nil or humanoid.Health <= 0 then
		entry.windowPos = nil
		return
	end

	if now - entry.weightAt >= WEIGHT_INTERVAL then
		entry.weight = carriedWeight(player)
		entry.weightAt = now
	end
	local kg = entry.weight

	settleStance(entry, now)
	applyPose(entry, character :: Model, humanoid)

	local factor = Health.moveSpeedMultiplier(health, now)
		* Weight.speedFactor(kg)
		* armorFactor(player)
		* (Stance.SPEED[entry.stance] or 1)
	local walk = BASE_WALK * factor
	local sprint = BASE_SPRINT * factor
	local usingMed = ItemUse.usingMed(player)
	if usingMed then
		walk *= MED_SPEED_FACTOR
	end

	if entry.exhausted and entry.stamina >= EXHAUSTED_UNTIL then
		entry.exhausted = false
	end
	local canSprint = not usingMed
		and entry.pending == nil
		and Stance.canSprint(entry.stance)
		and not entry.exhausted
		and entry.stamina > 0
		and Health.canSprint(health)
		and Weight.canSprint(kg)
	local moving = humanoid.MoveDirection.Magnitude > 0.1
	local sprinting = canSprint and entry.wantsSprint and moving
	entry.sprinting = sprinting

	if sprinting then
		entry.stamina -= dt / SPRINT_SECONDS * Weight.staminaDrain(kg)
		if entry.stamina <= 0 then
			entry.stamina = 0
			entry.exhausted = true
		end
	else
		local regen = dt / REGEN_SECONDS
		if health.energy < LOW_SURVIVAL or health.hydration < LOW_SURVIVAL then
			regen *= 0.5
		end
		entry.stamina = math.min(1, entry.stamina + regen)
	end

	humanoid.WalkSpeed = if sprinting then sprint else walk
	emitNoise(entry, character :: Model, root, humanoid, moving, sprinting, dt, now)
	speedCheck(player, entry, root, humanoid, now)

	local state: MovementState = {
		walkSpeed = round(walk, 0.1),
		sprintSpeed = round(if canSprint then sprint else walk, 0.1),
		canSprint = canSprint,
		stamina = round(entry.stamina, 0.05),
		weight = round(kg, 0.1),
		weightLimit = Weight.SOFT_LIMIT,
		stance = entry.stance,
		lean = entry.lean,
	}
	if changed(entry.lastSent, state) then
		entry.lastSent = state
		Net.fireClient("Movement", player, state)
	end
end

-- Forget the speed-check window (call after teleporting a character).
function Movement.reset(player: Player)
	local entry = entries[player]
	if entry ~= nil then
		entry.windowPos = nil
		entry.stamina = 1
		entry.exhausted = false
		entry.lastSent = nil
		entry.weightAt = -math.huge
		entry.stance = "stand"
		entry.lean = 0
		entry.wantedLean = 0
		entry.pending = nil
		entry.pose = nil
		entry.posedStance = "stand"
		entry.posedLean = 0
		entry.sprinting = false
	end
end

-- The player's current (applied) stance.
function Movement.stanceOf(player: Player): Types.Stance
	local entry = entries[player]
	return if entry then entry.stance else "stand"
end

-- Stance(stance, lean): the wanted stance and lean (-1 left, 0, 1 right).
-- A stance change applies after Stance.transitionTime; lean applies at once
-- where the stance allows it.
local function onStance(player: Player, rawStance: unknown, rawLean: unknown)
	local wanted = Validate.oneOf(rawStance, STANCES)
	local lean = Validate.integer(rawLean, -1, 1)
	local health = RaidHealth.get(player)
	if wanted == nil or lean == nil or health == nil or health.dead then
		return
	end
	local entry = getEntry(player)
	local target = wanted :: Types.Stance
	local now = os.clock()
	if target == entry.stance then
		entry.pending = nil
	elseif target ~= entry.pending then
		if Stance.canChange(entry.stance, target, entry.sprinting, legsBroken(health)) then
			entry.pending = target
			entry.pendingAt = now + Stance.transitionTime(entry.stance, target)
		end
	end
	entry.wantedLean = lean
	settleStance(entry, now)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if character ~= nil and humanoid ~= nil and humanoid.Health > 0 then
		applyPose(entry, character, humanoid)
	end
end

function Movement.start()
	Net.listen("Sprinting", RateLimiter.new(8, 12), function(player: Player, raw: unknown)
		local wants = Validate.boolean(raw)
		if wants ~= nil then
			local entry = getEntry(player)
			-- Starting to sprint puts away the med, food or drink in hand.
			if
				wants
				and not entry.wantsSprint
				and ItemUse.usingItem(player)
				and UseAnim.cancels("sprint")
			then
				ItemUse.cancel(player)
			end
			entry.wantsSprint = wants
		end
	end)
	-- Lean is held on a key: allow quick taps.
	Net.listen("Stance", RateLimiter.new(10, 16), onStance)
	Players.PlayerRemoving:Connect(function(player)
		entries[player] = nil
	end)
	local accumulated = 0
	RunService.Heartbeat:Connect(function(dt)
		accumulated += dt
		if accumulated < TICK_INTERVAL then
			return
		end
		local step = math.min(accumulated, 1)
		accumulated = 0
		local now = os.clock()
		for _, player in Players:GetPlayers() do
			if RaidHealth.get(player) ~= nil then
				update(player, getEntry(player), step, now)
			end
		end
	end)
end

return Movement
