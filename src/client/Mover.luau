--!strict
-- Walking, sprinting, crouching, lying down, leaning and the camera height that goes with them.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Climb = require(ReplicatedStorage.Shared.Climb)
local Ease = require(ReplicatedStorage.Shared.Core.Ease)
local Input = require("./Input")
local Movement = require(ReplicatedStorage.Shared.Movement)
local Net = require(ReplicatedStorage.Shared.Net)
local Spring = require(ReplicatedStorage.Shared.Core.Spring)
local Stamina = require(ReplicatedStorage.Shared.Stamina)

local Mover = {}

local player = Players.LocalPlayer
local stance: Movement.Stance = "stand"
local eye = Spring.new(Movement.STAND_EYE, 13, 1)
local depth = 1 -- how far down a crouch goes
local aside = 0 -- a step to the side with the feet left where they are, -1 to 1
local stepping = 0 -- what the keys ask for
local leaning = 0 -- -1 left, 1 right: what the keys ask for
local lean = 0 -- how far over they are
local sprinting = false
local stamina = Stamina.new()
local jumped = false
local upAt = -1 -- when a jump key press got them up
local climb: { way: Climb.Way, done: number, hip: number }? = nil

Mover.velocity = Vector3.zero
Mover.grounded = true
Mover.handsFull = false -- treating, eating: no hand to climb with

local function humanoid(): Humanoid?
	local character = player.Character
	local found = character and character:FindFirstChildOfClass("Humanoid")
	return if found and found.Health > 0 then found else nil
end

local function setStance(new: Movement.Stance, side: number, step: number?, deep: number?)
	local to, down = step or 0, deep or depth
	if stance ~= new or leaning ~= side or stepping ~= to or (new == "crouch" and depth ~= down) then
		stance, leaning, stepping, depth = new, side, to, down
		Net.event("Stance"):FireServer(new, side, down, to)
	end
end

function Mover.stance(): Movement.Stance
	return stance
end

-- How far over to the side, -1 to 1.
function Mover.lean(): number
	return Ease.smooth(math.abs(lean)) * math.sign(lean)
end

-- Is there room from the body in this direction?
local function room(root: BasePart, from: Vector3, way: Vector3): number
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { root.Parent :: Instance, workspace.CurrentCamera :: Instance }
	local hit = workspace:Raycast(root.CFrame * from, root.CFrame:VectorToWorldSpace(way), params)
	return if hit then hit.Distance / way.Magnitude else 1
end

local FEET = 5 -- studs under the body's middle where the ground is looked for

local function startClimb(root: BasePart)
	local params = RaycastParams.new()
	params.CollisionGroup = "Players" -- what a body can't go through, and nothing else
	params.RespectCanCollide = true
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { root.Parent :: Instance, workspace.CurrentCamera :: Instance }
	local function cast(from: Vector3, move: Vector3): Climb.Hit?
		local hit = workspace:Raycast(from, move, params)
		return if hit then { at = hit.Position, normal = hit.Normal } else nil
	end
	local ground = cast(root.Position, Vector3.new(0, -FEET, 0))
	local look = root.CFrame.LookVector * Vector3.new(1, 0, 1)
	if ground and look.Magnitude > 0.01 then
		-- A little above it, or the lines run along the floor.
		local feet = ground.at + Vector3.new(0, 0.05, 0)
		local way = Climb.find(cast, feet, look.Unit)
		if way then
			climb = { way = way, done = 0, hip = root.Position.Y - feet.Y }
			jumped = true -- costs as much breath
		end
	end
end

-- Carries the body over. Gravity and the walking keys do nothing meanwhile.
local function stepClimb(root: BasePart, dt: number)
	local now = climb
	if now == nil then
		return
	end
	now.done = math.min(1, now.done + dt / now.way.time)
	local at = Climb.at(now.way, now.done) + Vector3.new(0, now.hip, 0)
	root.CFrame = CFrame.new(at) * root.CFrame.Rotation
	root.AssemblyLinearVelocity = Vector3.zero
	if now.done == 1 then
		climb = nil
	end
end

function Mover.climbing(): boolean
	return climb ~= nil
end

function Mover.sprinting(): boolean
	return sprinting
end

function Mover.stamina(): Stamina.Stamina
	return stamina
end

local function number(character: Instance, name: string, without: number): number
	return (character:GetAttribute(name) :: number?) or without
end

-- Runs before the camera each frame. `aim` is how far the sights are up, `busy`
-- is true while the hands can't sprint (reloading, shooting).
function Mover.step(dt: number, aim: number, busy: boolean)
	local body = humanoid()
	if body == nil then
		return
	end
	local root = body.RootPart
	local camera = workspace.CurrentCamera
	if root == nil or camera == nil then
		return
	end
	stepClimb(root, dt)
	Mover.velocity = root.AssemblyLinearVelocity
	Mover.grounded = body.FloorMaterial ~= Enum.Material.Air
	local look = (camera.CFrame.LookVector * Vector3.new(1, 0, 1))
	local forward = if look.Magnitude > 0.01 then body.MoveDirection:Dot(look.Unit) else 0
	local wants = Input.held("sprint")
	if wants and forward > 0.5 and stance ~= "stand" then
		setStance("stand", leaning)
	end
	local hurt = Movement.hurt(body.Parent :: Instance)
	sprinting = wants
		and climb == nil
		and hurt.sprint
		and Stamina.canSprint(stamina)
		and Movement.canSprint(stance, forward, Input.held("aim"), busy)
	local character = body.Parent :: Instance
	Stamina.step(stamina, dt, {
		sprinting = sprinting,
		jumped = jumped,
		aiming = aim > 0.5,
		load = number(character, "LoadShare", 0),
		legs = number(character, "SkillLegs", 1),
		slow = character:GetAttribute("HurtSlow") == true,
	})
	jumped = false
	body.JumpPower = if Stamina.canJump(stamina)
			and stance == "stand"
			and climb == nil
			and os.clock() - upAt > 0.4
		then Movement.JUMP
		else 0
	body.WalkSpeed = Movement.speed(stance, sprinting, aim, depth) * hurt.speed
	local side = (if Input.held("leanRight") then 1 else 0) - (if Input.held("leanLeft") then 1 else 0)
	if sprinting or stance == "prone" then
		side = 0
	end
	-- With Alt it's a step instead, and only while standing still.
	local steps = Input.held("aside")
	local still = body.MoveDirection.Magnitude < 0.1
	setStance(stance, if steps then 0 else side, if steps and still then side else 0)
	eye.target = Movement.eye(stance, depth)
	local height = eye:step(dt) + (if climb then Climb.duck(climb.done) else 0)
	-- Not further than the wall next to the head.
	local space = 1
	if leaning ~= 0 then
		local reach = Vector3.new(leaning * (Movement.LEAN_SIDE + 0.4), 0, 0)
		space = math.max(0, room(root, Vector3.new(0, 1.5 + height, 0), reach) - 0.3) / 0.7
	end
	lean = Ease.approach(lean, leaning * space, dt / Movement.LEAN_TIME)
	local free = 1
	if stepping ~= 0 then
		local reach = Vector3.new(stepping * (Movement.ASIDE + 0.6), 0, 0)
		free = math.max(0, room(root, Vector3.new(0, 0.5, 0), reach) - 0.33) / 0.67
	end
	aside = Ease.approach(aside, stepping * free, dt / Movement.LEAN_TIME)
	local stepped = Ease.smooth(math.abs(aside)) * math.sign(aside) * Movement.ASIDE
	local over = Mover.lean()
	body.CameraOffset =
		Vector3.new(over * Movement.LEAN_SIDE + stepped, height - math.abs(over) * Movement.LEAN_DOWN, 0)
end

function Mover.start()
	Input.onPressed("crouch", function()
		setStance(if stance == "crouch" then "stand" else "crouch", leaning, 0, 1)
	end)
	-- The wheel, while the crouch key is held, sets how far down.
	UserInputService.InputChanged:Connect(function(input)
		if
			input.UserInputType == Enum.UserInputType.MouseWheel
			and stance == "crouch"
			and Input.held("crouch")
			and not Input.inMenu()
		then
			setStance("crouch", leaning, stepping, Movement.deeper(depth, -math.sign(input.Position.Z)))
		end
	end)
	Input.onPressed("prone", function()
		local body = humanoid()
		local root = body and body.RootPart
		if stance == "prone" then
			setStance("crouch", 0)
		elseif
			root
			and Mover.grounded
			and room(root, Vector3.new(0, -2, 0), Vector3.new(0, 0, Movement.PRONE_LENGTH)) == 1
		then
			setStance("prone", 0)
		end
	end)
	-- Jumping gets you up first, or over what is in front of you.
	UserInputService.JumpRequest:Connect(function()
		if stance ~= "stand" and not Input.inMenu() then
			setStance("stand", leaning)
			upAt = os.clock()
			return
		end
		local body = humanoid()
		local root = body and body.RootPart
		if
			root
			and climb == nil
			and Mover.grounded
			and not Mover.handsFull
			and os.clock() - upAt > 0.4
			and not Input.inMenu()
			and Stamina.canJump(stamina)
			and Movement.hurt(root.Parent :: Instance).sprint
		then
			startClimb(root)
		end
	end)
	local function added(character: Model)
		stance, leaning, lean, climb = "stand", 0, 0, nil
		depth, stepping, aside = 1, 0, 0
		stamina = Stamina.new()
		local body = character:WaitForChild("Humanoid") :: Humanoid
		body.UseJumpPower = true
		body.JumpPower = Movement.JUMP
		body.Jumping:Connect(function(active)
			jumped = jumped or active
		end)
	end
	player.CharacterAdded:Connect(added)
	if player.Character then
		added(player.Character)
	end
end

return Mover
