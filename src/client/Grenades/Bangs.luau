--!strict
-- What a grenade going off looks like: fire and dust, a blinding flash, or a
-- growing cloud. The server decides who gets hurt.
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Cloud = require(ReplicatedStorage.Shared.Grenades.Cloud)
local Ears = require("../Ears")
local Flash = require(ReplicatedStorage.Shared.Grenades.Flash)
local Grenades = require(ReplicatedStorage.Shared.Grenades)
local HandSounds = require(ReplicatedStorage.Shared.HandSounds)
local Screen = require("../Health/Screen")
local Sfx = require("../Sfx")

local Bangs = {}

local SMOKE_PICTURE = "rbxasset://textures/particles/smoke_main.dds" -- comes with Roblox
local FIRE_PICTURE = "rbxasset://textures/particles/fire_main.dds"
local FRAG_DEAF_REACH = 45 -- studs
local FLASH_DEAF_REACH = 70
local FAR = 300
local SPEED_OF_SOUND = 1225 -- studs per second
local PUFFS = 26 -- per second at full size

type Burning = { smoke: Grenades.Smoke, position: Vector3, at: number, box: Part, puffs: ParticleEmitter }

local clouds: { Burning } = {}
local white: Frame
local blind, blindFor = 0, 1 -- seconds left, and how many there were

local function spotAt(position: Vector3): Attachment
	local spot = Instance.new("Attachment")
	spot.WorldPosition = position
	spot.Parent = workspace.Terrain
	Debris:AddItem(spot, 8)
	return spot
end

local function light(spot: Attachment, colour: Color3, brightness: number, range: number, seconds: number)
	local lamp = Instance.new("PointLight")
	lamp.Color, lamp.Brightness, lamp.Range = colour, brightness, range
	lamp.Shadows = true
	lamp.Parent = spot
	Debris:AddItem(lamp, seconds)
end

local function burst(spot: Attachment, count: number, set: (emitter: ParticleEmitter) -> ())
	local emitter = Instance.new("ParticleEmitter")
	emitter.Enabled = false
	emitter.SpreadAngle = Vector2.new(180, 180)
	set(emitter)
	emitter.Parent = spot
	emitter:Emit(count)
end

-- Close by the sharp recording, far off the dull one, as late as real sound.
local function bang(near: { string }, far: { string }, position: Vector3, distance: number)
	task.delay(distance / SPEED_OF_SOUND, function()
		if distance < FAR then
			Sfx.at(near, position, 3, 2500)
		else
			Sfx.at(far, position, 3, 4500)
		end
	end)
end

local function frag(position: Vector3, distance: number)
	local spot = spotAt(position + Vector3.new(0, 0.3, 0))
	light(spot, Color3.fromRGB(255, 190, 120), 14, 45, 0.07)
	burst(spot, 14, function(fire)
		fire.Texture = FIRE_PICTURE
		fire.LightEmission = 1
		fire.Color = ColorSequence.new(Color3.fromRGB(255, 200, 130), Color3.fromRGB(120, 60, 30))
		fire.Lifetime = NumberRange.new(0.05, 0.12)
		fire.Speed = NumberRange.new(14, 30)
		fire.Size = NumberSequence.new(1.6, 3.2)
		fire.Transparency = NumberSequence.new(0.1, 1)
	end)
	burst(spot, 34, function(dust)
		dust.Texture = SMOKE_PICTURE
		dust.Color = ColorSequence.new(Color3.fromRGB(92, 84, 74), Color3.fromRGB(140, 134, 124))
		dust.Lifetime = NumberRange.new(1.2, 3)
		dust.Speed = NumberRange.new(6, 32)
		dust.Drag = 5
		dust.Rotation = NumberRange.new(0, 360)
		dust.Size = NumberSequence.new(2, 8)
		dust.Transparency = NumberSequence.new(0.25, 1)
	end)
	burst(spot, 40, function(dirt)
		dirt.Texture = SMOKE_PICTURE
		dirt.Color = ColorSequence.new(Color3.fromRGB(58, 50, 42))
		dirt.Lifetime = NumberRange.new(0.5, 1.1)
		dirt.Speed = NumberRange.new(30, 70)
		dirt.Acceleration = Vector3.new(0, -70, 0)
		dirt.Size = NumberSequence.new(0.16, 0.08)
	end)
	bang(HandSounds.frag, HandSounds.frag_far, position, distance)
	local near = math.clamp(1 - distance / 90, 0, 1)
	if near > 0 then
		Screen.jolt(near * near * 5)
	end
	local deaf = Flash.deafness(distance, FRAG_DEAF_REACH)
	Ears.deafen(deaf, deaf * 6)
end

local function flash(position: Vector3, distance: number)
	local camera = workspace.CurrentCamera
	local spot = spotAt(position + Vector3.new(0, 0.3, 0))
	light(spot, Color3.new(1, 1, 1), 40, 60, 0.09)
	burst(spot, 10, function(puff)
		puff.Texture = SMOKE_PICTURE
		puff.Color = ColorSequence.new(Color3.fromRGB(220, 220, 216))
		puff.Lifetime = NumberRange.new(0.8, 1.8)
		puff.Speed = NumberRange.new(2, 8)
		puff.Size = NumberSequence.new(1, 4)
		puff.Transparency = NumberSequence.new(0.5, 1)
	end)
	bang(HandSounds.flash, HandSounds.frag_far, position, distance)
	local deaf = Flash.deafness(distance, FLASH_DEAF_REACH)
	Ears.deafen(deaf, deaf * Flash.DEAF)
	if camera == nil then
		return
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { camera, Players.LocalPlayer.Character :: any }
	local eye = camera.CFrame.Position
	local lamp = position + Vector3.new(0, 0.4, 0)
	if workspace:Raycast(eye, lamp - eye, params) then
		return -- something is in between
	end
	local seconds = Flash.exposure(eye, camera.CFrame.LookVector, position) * Flash.BLIND
	if seconds > blind then
		blind, blindFor = seconds, seconds
	end
end

local function smoke(kind: Grenades.Smoke, position: Vector3)
	local box = Instance.new("Part")
	box.Name = "Smoke"
	box.Shape = Enum.PartType.Ball
	box.Anchored = true
	box.CanCollide, box.CanQuery, box.CanTouch = false, false, false
	box.Transparency = 1
	box.Size = Vector3.one
	box.Position = position
	local puffs = Instance.new("ParticleEmitter")
	puffs.Texture = SMOKE_PICTURE
	puffs.Shape = Enum.ParticleEmitterShape.Sphere
	puffs.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	puffs.Color = ColorSequence.new(kind.colour)
	puffs.LightInfluence = 1
	puffs.Lifetime = NumberRange.new(3.5, 5.5)
	puffs.Speed = NumberRange.new(0.3, 1.2)
	puffs.Rotation = NumberRange.new(0, 360)
	puffs.RotSpeed = NumberRange.new(-8, 8)
	puffs.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.12, 0.12),
		NumberSequenceKeypoint.new(0.7, 0.2),
		NumberSequenceKeypoint.new(1, 1),
	})
	puffs.Parent = box
	box.Parent = workspace
	table.insert(clouds, { smoke = kind, position = position, at = os.clock(), box = box, puffs = puffs })
	Sfx.at(HandSounds.smoke_pop, position, 1, 220)
	if #HandSounds.smoke_hiss > 0 then
		local hiss = Instance.new("Sound")
		hiss.SoundId = HandSounds.smoke_hiss[1]
		hiss.Looped = true
		hiss.Volume = 0.7
		hiss.RollOffMode = Enum.RollOffMode.InverseTapered
		hiss.RollOffMinDistance = 5
		hiss.RollOffMaxDistance = 130
		hiss.SoundGroup = Ears.group
		hiss.Parent = box
		hiss:Play()
		-- The can is empty well before the cloud is gone.
		TweenService:Create(
			hiss,
			TweenInfo.new(6, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, kind.seconds * 0.5),
			{ Volume = 0 }
		):Play()
	end
end

function Bangs.play(kind: Grenades.Grenade, position: Vector3)
	local camera = workspace.CurrentCamera
	local distance = if camera then (camera.CFrame.Position - position).Magnitude else 0
	if kind.kind == "frag" then
		frag(position, distance)
	elseif kind.kind == "flash" then
		flash(position, distance)
	elseif kind.smoke then
		smoke(kind.smoke, position)
	end
end

-- A new life sees and hears again.
function Bangs.reset()
	blind = 0
	Ears.heal()
end

local function step(dt: number)
	blind = math.max(0, blind - dt)
	-- White out for the first third, then it comes back slowly.
	white.BackgroundTransparency = 1 - math.clamp(blind / blindFor * 1.5, 0, 1) ^ 1.3
	white.Visible = blind > 0
	local now = os.clock()
	for i = #clouds, 1, -1 do
		local cloud = clouds[i]
		local age = now - cloud.at
		local radius = Cloud.radius(cloud.smoke, age)
		if age >= cloud.smoke.seconds then
			cloud.puffs.Enabled = false
			Debris:AddItem(cloud.box, 6)
			table.remove(clouds, i)
		elseif radius > 0.5 then
			cloud.box.Size = Vector3.one * radius * 1.5
			cloud.box.Position = Cloud.middle(cloud.position, radius)
			cloud.puffs.Size = NumberSequence.new(math.min(radius * 0.45, 10), math.min(radius * 0.75, 10))
			cloud.puffs.Rate = PUFFS * (0.4 + 0.6 * radius / cloud.smoke.radius)
		end
	end
end

function Bangs.start(gui: ScreenGui)
	white = Instance.new("Frame")
	white.Name = "Blind"
	white.Size = UDim2.fromScale(1, 1)
	white.BackgroundColor3 = Color3.fromRGB(255, 254, 248)
	white.BackgroundTransparency = 1
	white.BorderSizePixel = 0
	white.Visible = false
	white.Parent = gui
	RunService.Heartbeat:Connect(step)
end

return Bangs
