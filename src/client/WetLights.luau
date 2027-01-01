--!strict
-- Lamps are mirrored in a wet street: a long soft streak of their light on the
-- stones, between the eyes and the foot of the lamp.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Downpour = require(ReplicatedStorage.Shared.Effects.Downpour)
local Own = require("./Own")
local Pictures = require(ReplicatedStorage.Shared.Effects.Pictures)

local WetLights = {}

WetLights.wet = 0 -- how soaked the street is, set by TownWet

local MOST = 6 -- at once, the nearest
local FAR = 85 -- studs
local EVERY = 0.2 -- seconds between two looks for them
local CLEAR = 0.45 -- of the streak at its brightest
local WIDE = 0.055 -- of the way to it, so it stays as wide to the eye
local LONG = 0.62 -- of the way to it
local HIGHER = 0.05 -- studs over the stones
local FULL = 1.5 -- brightness of a lamp that gives a whole streak

type Streak =
	{ part: Part, gui: SurfaceGui, image: ImageLabel, lamp: BasePart?, light: Light?, ground: number }

local streaks: { Streak } = {}
export type Near = { lamp: BasePart, light: Light, away: number }
local around: { Near } = {}

-- The burning lamps out in the open around the camera, nearest first.
function WetLights.near(): { Near }
	return around
end

local function newStreak(folder: Instance): Streak
	local part = Instance.new("Part")
	part.Name = "Streak"
	part.Anchored = true
	part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow = false, false, false, false
	part.Transparency = 1
	part.Size = Vector3.new(1, 0.05, 1)
	part.Parent = folder
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Top
	gui.LightInfluence = 0
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = Vector2.new(64, 64)
	gui.Enabled = false
	gui.Parent = part
	local image = Instance.new("ImageLabel")
	image.BackgroundTransparency = 1
	image.Size = UDim2.fromScale(1, 1)
	image.Image = Pictures.puff("glow") or ""
	image.Parent = gui
	return { part = part, gui = gui, image = image, lamp = nil, light = nil, ground = 0 }
end

-- Where on the street the lamp is mirrored, for the ground at height `ground`.
local function spot(eye: Vector3, lamp: Vector3, ground: number): Vector3
	local share = Downpour.mirror(eye.Y - ground, lamp.Y - ground)
	return Vector3.new(eye.X + (lamp.X - eye.X) * share, ground, eye.Z + (lamp.Z - eye.Z) * share)
end

-- The height of the open street there, if the lamp shines on it.
local function mirrored(eye: Vector3, lamp: BasePart): number?
	local params = Own.ray(lamp)
	local under = workspace:Raycast(eye, Vector3.new(0, -12, 0), params)
	if under == nil then
		return nil
	end
	local at = spot(eye, lamp.Position, under.Position.Y)
	local hit = workspace:Raycast(at + Vector3.new(0, 3, 0), Vector3.new(0, -6, 0), params)
	if hit == nil or hit.Normal.Y < 0.97 then
		return nil
	end
	local from = hit.Position + Vector3.new(0, 0.2, 0)
	if workspace:Raycast(from, (lamp.Position - from) * 0.95, params) then
		return nil
	end
	-- Under a roof the ground is dry.
	return if workspace:Raycast(from, Vector3.new(0, 60, 0), params) then nil else hit.Position.Y
end

local function look(eye: Vector3)
	local near: { Near } = {}
	for _, lamp in CollectionService:GetTagged("MapLamp") do
		if lamp:IsA("BasePart") and not lamp:GetAttribute("Inside") then
			local light, away = lamp:FindFirstChildWhichIsA("Light"), (lamp.Position - eye).Magnitude
			if light and light.Enabled and away < FAR then
				table.insert(near, { lamp = lamp, light = light, away = away })
			end
		end
	end
	table.sort(near, function(a: { away: number }, b: { away: number })
		return a.away < b.away
	end)
	around = near
	local used = 0
	for _, one in near do
		local ground = if used < MOST then mirrored(eye, one.lamp) else nil
		if ground then
			used += 1
			local streak = streaks[used]
			streak.lamp, streak.light, streak.ground = one.lamp, one.light, ground
		end
	end
	for i = used + 1, MOST do
		streaks[i].lamp = nil
	end
end

local function show(streak: Streak, eye: Vector3)
	local lamp, light = streak.lamp, streak.light
	if lamp == nil or light == nil or lamp.Parent == nil or not light.Enabled then
		streak.gui.Enabled = false
		return
	end
	local at = spot(eye, lamp.Position, streak.ground)
	local way = (at - eye) * Vector3.new(1, 0, 1)
	local away = way.Magnitude
	if away < 1 then
		streak.gui.Enabled = false
		return
	end
	streak.part.Size = Vector3.new(math.max(0.4, WIDE * away * 2), 0.05, LONG * away * 2)
	streak.part.CFrame = CFrame.lookAlong(at + Vector3.new(0, HIGHER, 0), way)
	streak.image.ImageColor3 = light.Color
	local far = 1 - (lamp.Position - eye).Magnitude / FAR
	local strong = math.min(1, light.Brightness / FULL) * math.min(1, far * 3) * WetLights.wet
	streak.image.ImageTransparency = 1 - (1 - CLEAR) * math.clamp(strong, 0, 1)
	streak.gui.Enabled = true
end

function WetLights.start()
	local folder = Instance.new("Folder")
	folder.Name = "WetLights"
	folder.Parent = workspace
	for i = 1, MOST do
		streaks[i] = newStreak(folder)
	end
	local waited, on = 0, false
	RunService.RenderStepped:Connect(function(dt)
		local camera = workspace.CurrentCamera
		local wet = WetLights.wet > 0.05 and camera ~= nil
		if not wet and not on then
			return
		end
		on = wet
		if not wet or camera == nil then
			for _, streak in streaks do
				streak.gui.Enabled = false
			end
			return
		end
		local eye = camera.CFrame.Position
		waited += dt
		if waited >= EVERY then
			waited = 0
			look(eye)
		end
		for _, streak in streaks do
			show(streak, eye)
		end
	end)
end

return WetLights
