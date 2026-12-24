--!strict
-- Walking, sprinting, crouching and the camera height that goes with them.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Input = require("./Input")
local Movement = require(ReplicatedStorage.Shared.Movement)
local Net = require(ReplicatedStorage.Shared.Net)
local Spring = require(ReplicatedStorage.Shared.Core.Spring)

local Mover = {}

local player = Players.LocalPlayer
local stance: Movement.Stance = "stand"
local eye = Spring.new(Movement.STAND_EYE, 13, 1)
local sprinting = false

Mover.velocity = Vector3.zero
Mover.grounded = true

local function humanoid(): Humanoid?
	local character = player.Character
	local found = character and character:FindFirstChildOfClass("Humanoid")
	return if found and found.Health > 0 then found else nil
end

local function setStance(new: Movement.Stance)
	if stance ~= new then
		stance = new
		Net.event("Stance"):FireServer(new == "crouch")
	end
end

function Mover.crouched(): boolean
	return stance == "crouch"
end

function Mover.sprinting(): boolean
	return sprinting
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
	Mover.velocity = root.AssemblyLinearVelocity
	Mover.grounded = body.FloorMaterial ~= Enum.Material.Air
	local look = (camera.CFrame.LookVector * Vector3.new(1, 0, 1))
	local forward = if look.Magnitude > 0.01 then body.MoveDirection:Dot(look.Unit) else 0
	local wants = Input.held("sprint")
	if wants and forward > 0.5 and stance == "crouch" then
		setStance("stand")
	end
	local hurt = Movement.hurt(body.Parent :: Instance)
	sprinting = wants and hurt.sprint and Movement.canSprint(stance, forward, Input.held("aim"), busy)
	body.WalkSpeed = Movement.speed(stance, sprinting, aim) * hurt.speed
	eye.target = if stance == "crouch" then Movement.CROUCH_EYE else Movement.STAND_EYE
	body.CameraOffset = Vector3.new(0, eye:step(dt), 0)
end

function Mover.start()
	Input.onPressed("crouch", function()
		setStance(if stance == "crouch" then "stand" else "crouch")
	end)
	local function added(character: Model)
		stance = "stand"
		local body = character:WaitForChild("Humanoid") :: Humanoid
		body.UseJumpPower = true
		body.JumpPower = Movement.JUMP
	end
	player.CharacterAdded:Connect(added)
	if player.Character then
		added(player.Character)
	end
end

return Mover
