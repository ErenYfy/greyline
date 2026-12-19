--!strict
-- Stance and lean on the client: C crouch (toggle), Z prone (toggle), hold Q /
-- E to lean left / right. Sends the wanted stance and lean to the server
-- ("Stance"), which decides; the camera moves at once (prediction) and follows
-- the server-confirmed state from the Movement payload if the server refuses.
--
-- The eye height is set through Humanoid.CameraOffset so the stock camera's
-- focus and first-person checks stay consistent. The server may lower
-- HipHeight or turn the root flat for crouch / prone; the offset is computed in
-- world space from the root position and compensates for both.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local GunFeel = require(ReplicatedStorage.Shared.GunFeel)
local Net = require(ReplicatedStorage.Shared.Net)
local Stance = require(ReplicatedStorage.Shared.Stance)
local Types = require(ReplicatedStorage.Shared.Types)

local player = Players.LocalPlayer

local StanceController = {}

local LEAN_TIME = 0.22 -- seconds to reach full lean
local SERVER_GRACE = 0.6 -- extra seconds to wait for the server before giving in
local HEAD_OFFSET = Vector3.new(0, 1.5, 0) -- stock camera's R15 head offset above the root

local predicted: Types.Stance = "stand"
local previous: Types.Stance = "stand"
local requestedAt = -math.huge
local serverStance: Types.Stance? = nil
local leanSentAt = -math.huge

local leanLeft = false
local leanRight = false
local wantedLean = 0
local sentLean = 0
local sentStance: Types.Stance = "stand"

local smoothDrop = 0 -- studs the eye is lowered, smoothed
local smoothLean = 0 -- -1..1, smoothed
local standHip: number? = nil
local enabled = true
local sprinting = false
local legsBroken = false

local wallParams = RaycastParams.new()
wallParams.FilterType = Enum.RaycastFilterType.Exclude

local function send()
	if predicted ~= sentStance or wantedLean ~= sentLean then
		sentStance = predicted
		sentLean = wantedLean
		leanSentAt = os.clock()
		Net.send("Stance", predicted, wantedLean)
	end
end

local function updateLean()
	local lean = 0
	if enabled and not sprinting and Stance.canLean(predicted) then
		lean = (if leanRight then 1 else 0) - (if leanLeft then 1 else 0)
	end
	wantedLean = lean
	send()
end

local function request(target: Types.Stance): boolean
	if target == predicted then
		return false
	end
	if not Stance.canChange(predicted, target, sprinting, legsBroken) then
		return false
	end
	previous = predicted
	predicted = target
	requestedAt = os.clock()
	updateLean()
	send()
	return true
end

function StanceController.current(): Types.Stance
	return predicted
end

-- Smoothed lean (-1 left .. 1 right).
function StanceController.lean(): number
	return smoothLean
end

-- From the Movement payload. Missing fields (older server) are ignored.
function StanceController.onServerState(stance: Types.Stance?, lean: number?)
	if stance ~= nil then
		serverStance = stance
		if stance ~= predicted then
			local wait = Stance.transitionTime(previous, predicted) + SERVER_GRACE
			if os.clock() - requestedAt > wait then
				-- The server refused or forced a change (e.g. legs broken).
				previous = predicted
				predicted = stance
				sentStance = stance
				updateLean()
			end
		end
	end
	if lean ~= nil then
		if lean ~= wantedLean and os.clock() - leanSentAt > SERVER_GRACE then
			sentLean = lean
		end
	end
end

function StanceController.setLegsBroken(broken: boolean)
	legsBroken = broken
end

function StanceController.setSprinting(on: boolean)
	sprinting = on
	if on and not Stance.canSprint(predicted) then
		request("stand")
	end
	updateLean()
end

-- Off while the inventory is open: keys do nothing and lean is released.
function StanceController.setEnabled(on: boolean)
	enabled = on
	if not on then
		leanLeft = false
		leanRight = false
	end
	updateLean()
end

local function reset()
	predicted = "stand"
	previous = "stand"
	sentStance = "stand"
	serverStance = nil
	wantedLean = 0
	sentLean = 0
	smoothDrop = 0
	smoothLean = 0
	standHip = nil
	leanLeft = false
	leanRight = false
end

-- Called every frame by the weapon render step, after recoil has been applied
-- and before the viewmodel is placed. Sets the eye position (CameraOffset, read
-- by the camera next frame) and applies lean roll to this frame's camera.
function StanceController.applyCamera(camera: Camera, dt: number)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if humanoid == nil or root == nil or character == nil then
		return
	end
	if standHip == nil then
		standHip = humanoid.HipHeight
	end

	-- If the server never confirms, fall back to what it says after the grace time.
	local server = serverStance
	if server ~= nil and server ~= predicted then
		StanceController.onServerState(server, nil)
	end

	local transition = Stance.transitionTime(previous, predicted)
	local drop = Stance.CAMERA_OFFSET[predicted] or 0
	smoothDrop = GunFeel.approach(smoothDrop, drop, dt, math.max(0.08, transition))
	smoothLean = GunFeel.approach(smoothLean, wantedLean, dt, LEAN_TIME)

	-- Where the eye should be, relative to the root, in world space.
	local hipDrop = (standHip :: number) - humanoid.HipHeight
	local flatRight = Vector3.new(camera.CFrame.RightVector.X, 0, camera.CFrame.RightVector.Z)
	if flatRight.Magnitude < 1e-3 then
		flatRight = Vector3.xAxis
	end
	flatRight = flatRight.Unit
	local eyeUp = Vector3.new(0, HEAD_OFFSET.Y + hipDrop - smoothDrop - 0.12 * math.abs(smoothLean), 0)
	local side = flatRight * (Stance.LEAN_OFFSET * smoothLean)
	-- Don't lean the head into a wall.
	if math.abs(smoothLean) > 0.01 then
		wallParams.FilterDescendantsInstances = { character, camera }
		local eye = root.Position + eyeUp
		local hit = Workspace:Raycast(eye, side + side.Unit * 0.4, wallParams)
		if hit ~= nil then
			local room = math.max(0, (hit.Position - eye).Magnitude - 0.4)
			side = side.Unit * math.min(side.Magnitude, room)
		end
	end
	local worldOffset = eyeUp + side
	-- The camera adds RootPart.CFrame:VectorToWorldSpace(HEAD_OFFSET + CameraOffset).
	local wanted = root.CFrame:VectorToObjectSpace(worldOffset) - HEAD_OFFSET
	if (humanoid.CameraOffset - wanted).Magnitude > 1e-3 then
		humanoid.CameraOffset = wanted
	end

	-- Roll the view with the lean (the camera script rebuilds the CFrame each
	-- frame without roll, so this never accumulates).
	if math.abs(smoothLean) > 1e-3 then
		camera.CFrame *= CFrame.Angles(0, 0, -math.rad(Stance.LEAN_DEGREES * 0.6) * smoothLean)
	end
end

function StanceController.start()
	player.CharacterAdded:Connect(reset)
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed or not enabled then
			return
		end
		local key = input.KeyCode
		if key == Enum.KeyCode.C then
			request(if predicted == "crouch" then "stand" else "crouch")
		elseif key == Enum.KeyCode.Z then
			request(if predicted == "prone" then "stand" else "prone")
		elseif key == Enum.KeyCode.Q then
			leanLeft = true
			updateLean()
		elseif key == Enum.KeyCode.E then
			leanRight = true
			updateLean()
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.KeyCode == Enum.KeyCode.Q then
			leanLeft = false
			updateLean()
		elseif input.KeyCode == Enum.KeyCode.E then
			leanRight = false
			updateLean()
		end
	end)
	UserInputService.WindowFocusReleased:Connect(function()
		leanLeft = false
		leanRight = false
		updateLean()
	end)
end

return StanceController
