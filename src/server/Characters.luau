--!strict
-- Puts players in the world as the same plain R15 operator (never their Roblox
-- avatar) and keeps an eye on how fast they move. RaidFlow decides who and when.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Climb = require(ReplicatedStorage.Shared.Climb)
local Guard = require("./Guard")
local Ground = require(ReplicatedStorage.Shared.Map.Ground)
local Here = require(ReplicatedStorage.Shared.Map.Here)
local Movement = require(ReplicatedStorage.Shared.Movement)
local Net = require(ReplicatedStorage.Shared.Net)
local RateLimiter = require(ReplicatedStorage.Shared.Core.RateLimiter)
local Rig = require("./Rig")
local Soldier = require(ReplicatedStorage.Shared.Wear.Soldier)
local SpeedGuard = require(ReplicatedStorage.Shared.SpeedGuard)
local Suspicion = require(ReplicatedStorage.Shared.Suspicion)
local Validate = require(ReplicatedStorage.Shared.Core.Validate)
local Walls = require("./Walls")

local Characters = {}

local CHECK_EVERY = 0.25
local HIP = 3 -- studs from the ground to the middle of a standing body
local FEET = 6 -- studs under that middle where there must be something to stand on
local LADDER = 4 -- studs from its middle

local SHIRT = Color3.fromRGB(86, 90, 66)
local TROUSERS = Color3.fromRGB(74, 70, 58)

local LIMBS = 6 -- studs the head may be from the middle; animations can throw it far away
local LOST = 40 -- studs under the last floor; with none below, they fell out of the map
local DEEPEST = 300 -- studs; no floor is that far below another
local FROZEN = 0.6 -- seconds without a new position: their connection hangs

-- Where they were at the last check, and since when nothing new came.
-- `doubt`: a wall may be in between, and the longer look at it isn't done yet.
type Seen = { position: Vector3, movedAt: number, doubt: boolean? }

local guards: { [Player]: SpeedGuard.Guard } = {}
local seen: { [Player]: Seen } = {}
local stood: { [Player]: Vector3 } = {} -- the last place that was all right
local firm: { [Player]: Vector3 } = {} -- the last place with a floor right under them
local limiter = RateLimiter.new(20, 12)
local spawned: { (player: Player, character: Model) -> () } = {}
local putBack: { (character: Model) -> () } = {}

function Characters.onSpawn(callback: (player: Player, character: Model) -> ())
	table.insert(spawned, callback)
end

-- Someone who was too fast or in the air is somewhere else at once, not by falling.
function Characters.onPutBack(callback: (character: Model) -> ())
	table.insert(putBack, callback)
end

-- Where they really were, whatever their own computer says now. Still there for a
-- moment after they are gone.
function Characters.stood(player: Player): Vector3?
	return stood[player]
end

-- The server itself moved this player, so don't treat it as cheating.
function Characters.moved(player: Player, position: Vector3)
	local guard = guards[player]
	if guard then
		SpeedGuard.reset(guard, position, os.clock())
		seen[player], stood[player], firm[player] = nil, position, nil
	end
end

-- The plain operator everybody is.
function Characters.look(): HumanoidDescription
	local description = Instance.new("HumanoidDescription")
	description.HeadColor = Soldier.SKIN
	description.TorsoColor = SHIRT
	description.LeftArmColor = SHIRT
	description.RightArmColor = SHIRT
	description.LeftLegColor = TROUSERS
	description.RightLegColor = TROUSERS
	-- The plain blocks all gear is made for (Shared/Wear/Soldier).
	description.BodyTypeScale = 0
	description.ProportionScale = 0
	return description
end

-- A new body for this player, standing at `at` (on the ground). Yields. Returns
-- nil when they left in the meantime or Roblox couldn't make one: try again.
function Characters.spawn(player: Player, at: CFrame): Model?
	if player.Parent == nil then
		return nil
	end
	-- So the ground is there before they are.
	pcall(function()
		player:RequestStreamAroundAsync(at.Position, 5)
	end)
	local made, problem = pcall(function()
		player:LoadCharacterWithHumanoidDescriptionAsync(Characters.look())
	end)
	if not made then
		warn(`[Characters] no body for {player.UserId}: {problem}`)
		return nil
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if player.Parent == nil or character == nil or humanoid == nil then
		return nil
	end
	Rig.prepare(character)
	humanoid.WalkSpeed = Movement.WALK
	humanoid.BreakJointsOnDeath = false
	character:SetAttribute("Crouched", false)
	for _, part in character:GetDescendants() do
		if part:IsA("BasePart") then
			part.CollisionGroup = "Players"
		end
	end
	character:PivotTo(at * CFrame.new(0, HIP, 0))
	character:SetAttribute("Facing", at.LookVector) -- their view starts that way (Client/Look)
	local guard = SpeedGuard.new()
	guards[player], seen[player], firm[player] = guard, nil, nil
	if humanoid.RootPart then
		SpeedGuard.reset(guard, humanoid.RootPart.Position, os.clock())
		stood[player] = humanoid.RootPart.Position
	end
	for _, callback in spawned do
		task.spawn(callback, player, character)
	end
	return character
end

-- Takes a living player out of the world without a body or a death.
function Characters.remove(player: Player)
	guards[player], seen[player], firm[player] = nil, nil, nil
	local character = player.Character
	player.Character = nil
	if character then
		character:Destroy()
	end
end

-- On the edge of a roof there is nothing right below them, and somebody halfway
-- over a thin fence is beside it, so a wide slab is lowered instead of a line.
local SLAB = Vector3.new(3.4, 0.1, 3.4)

local function grounded(position: Vector3): boolean
	if position.Y < Ground.WATER + HIP and Here.has(Here.OLD) then
		return true -- swimming in the canal
	end
	local params = RaycastParams.new()
	params.CollisionGroup = "Debris" -- passes through people
	local down = Vector3.new(0, -FEET, 0)
	-- The slab doesn't see what it starts in, such as the wall next to them.
	if
		workspace:Raycast(position, down, params)
		or workspace:Blockcast(CFrame.new(position), SLAB, down, params)
	then
		return true
	end
	for _, ladder in CollectionService:GetTagged("Ladder") do
		local away = (ladder :: BasePart).Position - position
		if
			(away * Vector3.new(1, 0, 1)).Magnitude < LADDER
			and math.abs(away.Y) < (ladder :: BasePart).Size.Y / 2 + FEET
		then
			return true
		end
	end
	return false
end

local function floor(position: Vector3, deep: number): boolean
	local params = RaycastParams.new()
	params.CollisionGroup = "Debris"
	return workspace:Raycast(position, Vector3.new(0, -deep, 0), params) ~= nil
end

local function lift(character: Model, root: BasePart, to: Vector3)
	character:PivotTo(CFrame.new(to) * root.CFrame.Rotation)
	root.AssemblyLinearVelocity = Vector3.zero
	for _, callback in putBack do
		callback(character)
	end
end

local function undo(player: Player, root: BasePart, back: Vector3, kind: Suspicion.Kind, share: number)
	Guard.note(player, kind, `{math.round((root.Position - back).Magnitude)} studs`, share)
	local character = player.Character
	if character then
		lift(character, root, back)
	end
end

-- A client can send a place that isn't a number; nothing measured from it counts.
local function real(position: Vector3): boolean
	return position.Magnitude < math.huge
end

local function check(player: Player, guard: SpeedGuard.Guard)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = humanoid and humanoid.RootPart
	if character == nil or humanoid == nil or root == nil or humanoid.Health <= 0 then
		return
	end
	local hurt = Movement.hurt(character)
	local limit = Movement.limit(Movement.stance(character), hurt.sprint, Movement.depth(character))
		* hurt.speed
	local now = os.clock()
	local position = root.Position
	if not real(position) then
		local safe = stood[player] or Vector3.new(0, HIP, 0)
		Guard.note(player, "speed", "nowhere")
		root.CFrame = CFrame.new(safe)
		character:PivotTo(root.CFrame)
		root.AssemblyLinearVelocity = Vector3.zero
		SpeedGuard.reset(guard, safe, os.clock())
		seen[player] = nil
		return
	end
	-- A gap in the map is no reason to lose everything.
	local safe = firm[player]
	if floor(position, FEET) then
		firm[player] = position
	elseif safe and safe.Y - position.Y > LOST and not floor(position, DEEPEST) then
		warn(`[Characters] no floor at {position}, back to {safe}`)
		SpeedGuard.reset(guard, safe, now)
		seen[player], stood[player] = nil, safe
		lift(character, root, safe)
		return
	end
	local last: Seen = seen[player] or { position = position, movedAt = now }
	local moved = (position - last.position).Magnitude > 0.01
	-- After a pause everything comes at once and looks worse than it is.
	local paused = now - last.movedAt > FROZEN
	local share = if paused then 0.2 else 1
	local kind: Suspicion.Kind = "speed"
	local doubt = last.doubt
	local back = SpeedGuard.check(guard, position, now, limit)
	if back == nil then
		kind = "air"
		back = SpeedGuard.air(guard, position, now, grounded(position))
	end
	if back == nil and moved then
		local length = limit * (now - last.movedAt) * SpeedGuard.SLACK + SpeedGuard.JITTER
		if not Walls.passable(last.position, position, length) then
			local from = last.position
			if paused then
				-- Two floors of stairs fit into a pause; that takes a longer look.
				doubt = true
				task.spawn(function()
					local walked = Walls.walkable(from, position, length)
					if walked then
						local later = seen[player]
						if later then
							later.doubt = nil
						end
					elseif player.Character == character then
						SpeedGuard.reset(guard, from, os.clock())
						seen[player] = nil
						undo(player, root, from, "wall", share)
					end
				end)
			else
				kind, back = "wall", from
				SpeedGuard.reset(guard, from, now)
			end
		end
	end
	local head = character:FindFirstChild("Head")
	if head and head:IsA("BasePart") and (head.Position - position).Magnitude > LIMBS then
		Guard.note(player, "body")
	end
	seen[player] = {
		position = back or position,
		movedAt = if moved or back then now else last.movedAt,
		doubt = if back then nil else doubt,
	}
	if back or not doubt then
		stood[player] = back or position
	end
	if back then
		undo(player, root, back, kind, share)
	end
end

function Characters.start()
	Players.CharacterAutoLoads = false
	Net.event("Stance").OnServerEvent
		:Connect(function(player, stance: unknown, lean: unknown, deep: unknown, aside: unknown)
			local character = player.Character
			if character == nil or not limiter:allow(player, os.clock()) then
				return
			end
			if stance ~= "stand" and stance ~= "crouch" and stance ~= "prone" then
				return
			end
			if lean ~= -1 and lean ~= 0 and lean ~= 1 then
				return
			end
			if aside ~= nil and aside ~= -1 and aside ~= 0 and aside ~= 1 then
				return
			end
			if deep ~= nil and not Validate.number(deep, Movement.CROUCH_STEP, 1) then
				return
			end
			local depth = if stance == "stand"
				then 0
				elseif stance == "crouch" then (deep or 1) :: number
				else 1
			-- Lying down counts as crouched for whoever only asks for that.
			character:SetAttribute("Crouched", depth >= Movement.CROUCH_COUNTS)
			character:SetAttribute("CrouchDepth", depth)
			character:SetAttribute("Prone", stance == "prone")
			character:SetAttribute("Lean", if stance == "prone" then 0 else lean)
			character:SetAttribute("Aside", if stance == "prone" then 0 else aside or 0)
		end)
	-- Only for how it looks; where they really go is checked like every step.
	Net.event("Climb").OnServerEvent
		:Connect(function(player, edge: unknown, kind: unknown, up: unknown, time: unknown)
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart")
			if character == nil or root == nil or not limiter:allow(player, os.clock()) then
				return
			end
			local written = Climb.write(edge, kind, up, time, (root :: BasePart).Position)
			if written == nil then
				return
			end
			character:SetAttribute("Climb", written)
			task.delay(time :: number, function()
				if character:GetAttribute("Climb") == written then
					character:SetAttribute("Climb", nil)
				end
			end)
		end)
	Players.PlayerRemoving:Connect(function(player)
		guards[player], seen[player], firm[player] = nil, nil, nil
		limiter:forget(player)
		task.delay(1, function() -- Sleepers may ask only now
			stood[player] = nil
		end)
	end)
	local waited = 0
	RunService.Heartbeat:Connect(function(dt)
		waited += dt
		if waited < CHECK_EVERY then
			return
		end
		waited = 0
		for player, guard in guards do
			check(player, guard)
		end
	end)
end

return Characters
