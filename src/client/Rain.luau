--!strict
-- Rain around the camera. Every drop falls down to the first thing below it, so
-- it stays dry under a roof while it pours outside the window.
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Level = require("./Effects/Level")
local Net = require(ReplicatedStorage.Shared.Net)
local Pool = require("./Effects/Pool")

local Rain = {}

local MOST = 260 -- drops in the heaviest rain
local WIDE = 48 -- studs around the camera
local HIGH = 34 -- studs above it, where drops start
local LOW = 70 -- studs below it, where they end over nothing
local FALL = 105 -- studs per second
local AHEAD = 0.45 -- share of the drops that is only in front of the camera
local HIDDEN = CFrame.new(0, -2000, 0)
local SPLASHES = 130 -- a second, in the heaviest rain on a good device
local SPLASH_FAR = 26 -- studs

type Drop = { at: Vector3, floor: number, lies: CFrame? }

local parts: { BasePart } = {}
local drops: { Drop } = {}
local frames: { CFrame } = {}
local random = Random.new()

local function streak(): BasePart
	local part = Instance.new("Part")
	part.Name = "Drop"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.SmoothPlastic
	part.Color = Color3.fromRGB(176, 188, 200)
	part.Transparency = 0.72
	part.Size = Vector3.new(0.045, 2.4, 0.045)
	part.CFrame = HIDDEN
	return part
end

local function again(drop: Drop, camera: CFrame, params: RaycastParams, first: boolean)
	local angle, far = random:NextNumber(0, 2 * math.pi), math.sqrt(random:NextNumber()) * WIDE
	local offset = Vector3.new(math.cos(angle) * far, 0, math.sin(angle) * far)
	local look = camera.LookVector * Vector3.new(1, 0, 1)
	if random:NextNumber() < AHEAD and offset:Dot(look) < 0 then
		offset = -offset
	end
	local top = camera.Position + offset + Vector3.new(0, HIGH, 0)
	local hit = workspace:Raycast(top, Vector3.new(0, -HIGH - LOW, 0), params)
	drop.floor = if hit then hit.Position.Y else top.Y - HIGH - LOW
	drop.lies = if hit and hit.Normal.Y > 0.5
		then CFrame.lookAt(hit.Position + hit.Normal * 0.02, hit.Position + hit.Normal, Vector3.xAxis)
		else nil
	drop.at = top - Vector3.new(0, random:NextNumber(0, if first then HIGH else 6), 0)
end

local function setCount(count: number, folder: Instance, camera: CFrame, params: RaycastParams)
	while #parts < count do
		local part = streak()
		part.Parent = folder
		local drop: Drop = { at = Vector3.zero, floor = 0 }
		again(drop, camera, params, true)
		table.insert(parts, part)
		table.insert(drops, drop)
		table.insert(frames, HIDDEN)
	end
	while #parts > count do
		(table.remove(parts) :: BasePart):Destroy()
		table.remove(drops)
		table.remove(frames)
	end
end

-- Lightning far away lights up the clouds twice.
local function flash()
	local light = Instance.new("ColorCorrectionEffect")
	light.Parent = Lighting
	for _, bright in { 0.22, 0.05, 0.3, 0.12, 0 } do
		light.Brightness = bright
		task.wait(0.05)
	end
	light:Destroy()
end

function Rain.start()
	Net.event("Thunder").OnClientEvent:Connect(flash)
	local folder = Instance.new("Folder")
	folder.Name = "Rain"
	folder.Parent = workspace
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local splashes = 0
	RunService.RenderStepped:Connect(function(dt)
		local rain = workspace:GetAttribute("Rain")
		local count = math.floor((if type(rain) == "number" then rain else 0) * MOST * Level.now.rain)
		local view = workspace.CurrentCamera
		if view == nil or (count == 0 and #parts == 0) then
			return
		end
		local camera = view.CFrame
		params.FilterDescendantsInstances = { Players.LocalPlayer.Character :: any, folder }
		setCount(count, folder, camera, params)
		local wind = workspace.GlobalWind
		local fall = Vector3.new(wind.X, -FALL, wind.Z)
		local turn = CFrame.lookAt(Vector3.zero, fall) * CFrame.Angles(math.pi / 2, 0, 0)
		splashes = math.min(4, splashes + SPLASHES * Level.now.rain * dt * count / MOST)
		for i, drop in drops do
			drop.at += fall * dt
			local lies = drop.lies
			if lies and drop.at.Y < drop.floor and splashes >= 1 then
				local far = (lies.Position - camera.Position).Magnitude
				if far < SPLASH_FAR then
					splashes -= 1
					Pool.play("raindrop", lies)
				end
			end
			local offset = drop.at - camera.Position
			if drop.at.Y < drop.floor or math.max(math.abs(offset.X), math.abs(offset.Z)) > WIDE * 1.4 then
				again(drop, camera, params, false)
			end
			frames[i] = turn + drop.at
		end
		workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
	end)
end

return Rain
