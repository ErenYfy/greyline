--!strict
-- After dying: the raid through the eyes of a squad mate who is still in it.
-- RaidFlow says whose, this moves the camera there.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Names = require(ReplicatedStorage.Shared.Raid.Names)
local Net = require(ReplicatedStorage.Shared.Net)

local Watching = {}

local FACE = 0.75 -- studs in front of the middle of the head, so none of it is in the way
local SMOOTH = 14 -- others move in small steps; this evens them out

local mate: Player? = nil
local look: CFrame? = nil

local function eyes(player: Player): CFrame?
	local character = player.Character
	local head = character and character:FindFirstChild("Head") :: BasePart?
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if character == nil or head == nil or root == nil then
		return nil
	end
	local pitch = (character:GetAttribute("Pitch") :: number?) or 0
	local _, yaw = root.CFrame:ToOrientation()
	return CFrame.new(head.Position)
		* CFrame.Angles(0, yaw, 0)
		* CFrame.Angles(math.rad(pitch), 0, 0)
		* CFrame.new(0, 0, -FACE)
end

local function step(dt: number)
	local camera, who = workspace.CurrentCamera, mate
	if camera == nil or who == nil then
		return
	end
	-- Without a head to look out of, the view stays where it was.
	local at = eyes(who)
	if at then
		local from = look
		look = if from and (from.Position - at.Position).Magnitude < 12
			then from:Lerp(at, 1 - math.exp(-SMOOTH * dt))
			else at
	end
	camera.CameraType = Enum.CameraType.Scriptable
	if look then
		camera.CFrame = look
	end
end

-- Whose eyes, or nil.
function Watching.name(): string?
	return if mate then Names.of(mate) else nil
end

-- The next one of the squad.
function Watching.next()
	Net.event("RaidWatch"):FireServer()
end

function Watching.stop()
	if mate then
		mate, look = nil, nil
		local camera = workspace.CurrentCamera
		if camera then
			camera.CameraType = Enum.CameraType.Custom
		end
	end
end

function Watching.start()
	Net.event("RaidWatch").OnClientEvent:Connect(function(id: number?)
		local who = if id then Players:GetPlayerByUserId(id) else nil
		if who then
			mate, look = who, nil
		else
			Watching.stop()
		end
	end)
	RunService:BindToRenderStep("Watching", Enum.RenderPriority.Camera.Value + 5, step)
end

return Watching
