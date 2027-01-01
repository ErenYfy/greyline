--!strict
-- Looking around with the right stick of a controller. Roblox's own way knows
-- nothing of sights, so a scope would turn as fast as the bare eye.
local ContextActionService = game:GetService("ContextActionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Input = require("./Input")
local Pad = require(ReplicatedStorage.Shared.Pad)
local Settings = require("./Settings")

local Stick = {}

local LIMIT = math.rad(79)
local WALKS = 0.3 -- of the left stick; below that nobody runs on

local full = 0 -- seconds it has been all the way

local function read(key: Enum.KeyCode): Vector3
	for _, each in UserInputService:GetGamepadState(Enum.UserInputType.Gamepad1) do
		if each.KeyCode == key then
			return each.Position
		end
	end
	return Vector3.zero
end

-- Turns the camera; before Roblox looks where it points.
function Stick.step(camera: Camera, dt: number)
	if Input.device() ~= "pad" or Input.inMenu() or Input.shut() then
		full = 0
		return
	end
	if read(Enum.KeyCode.Thumbstick1).Magnitude < WALKS then
		Input.rest("sprint")
	end
	local push = read(Enum.KeyCode.Thumbstick2)
	full = if push.Magnitude > 0.95 then full + dt else 0
	local speed, aiming = Settings.turn()
	local side, up = Pad.look(push.X, push.Y, if aiming then 0 else full, speed, dt)
	if side == 0 and up == 0 then
		return
	end
	local look = camera.CFrame
	local pitch = math.asin(math.clamp(look.LookVector.Y, -1, 1))
	camera.CFrame = CFrame.new(look.Position)
		* CFrame.Angles(0, side, 0)
		* look.Rotation
		* CFrame.Angles(math.clamp(up, -LIMIT - pitch, LIMIT - pitch), 0, 0)
end

function Stick.start()
	ContextActionService:BindActionAtPriority("Look", function()
		return Enum.ContextActionResult.Sink
	end, false, Enum.ContextActionPriority.High.Value, Enum.KeyCode.Thumbstick2)
end

return Stick
