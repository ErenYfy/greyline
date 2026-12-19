--!strict
-- Server-owned movement: walk/sprint speed from health, carried weight and
-- armor, leg stamina, and a basic speed sanity check. The client only says it
-- wants to sprint; the server decides whether it can and sets WalkSpeed.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Health = require(ReplicatedStorage.Shared.Health)
local Items = require(ReplicatedStorage.Shared.Items)
local Net = require(ReplicatedStorage.Shared.Net)
local Types = require(ReplicatedStorage.Shared.Types)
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

export type MovementState = {
	walkSpeed: number,
	sprintSpeed: number,
	canSprint: boolean,
	stamina: number, -- 0..1
	weight: number,
	weightLimit: number,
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
			Noise.emit(feet, if sprinting then "sprint" else "walk", character, nil)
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

	local factor = Health.moveSpeedMultiplier(health, now) * Weight.speedFactor(kg) * armorFactor(player)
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
		and not entry.exhausted
		and entry.stamina > 0
		and Health.canSprint(health)
		and Weight.canSprint(kg)
	local moving = humanoid.MoveDirection.Magnitude > 0.1
	local sprinting = canSprint and entry.wantsSprint and moving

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
	end
end

function Movement.start()
	Net.listen("Sprinting", RateLimiter.new(8, 12), function(player: Player, raw: unknown)
		local wants = Validate.boolean(raw)
		if wants ~= nil then
			getEntry(player).wantsSprint = wants
		end
	end)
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
