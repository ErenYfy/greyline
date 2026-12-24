--!strict
-- The lamps of the map: only the nearest ones are lit and fewer still throw
-- shadows, a few flicker, and dust floats in the air of rooms.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Echo = require("../Echo")
local Flicker = require(ReplicatedStorage.Shared.Effects.Flicker)
local Level = require("./Level")
local Pool = require("./Pool")
local Quality = require(ReplicatedStorage.Shared.Effects.Quality)
local Recipes = require(ReplicatedStorage.Shared.Effects.Recipes)

type Lamp = { part: BasePart, light: Light, bright: number, bad: boolean, seed: number, far: number }

local Lights = {}

local EVERY = 0.4 -- seconds between looks at which are near
local FAR = 420 -- studs, no lamp's light can be seen from further
local MOTES_WIDE = 26

local lamps: { [Instance]: Lamp } = {}
local near: { Lamp } = {}

local function add(thing: Instance)
	local light = thing:FindFirstChildWhichIsA("Light")
	if not thing:IsA("BasePart") or light == nil then
		return
	end
	local at = thing.Position
	local seed = Flicker.seed(at.X, at.Y, at.Z)
	lamps[thing] = {
		part = thing,
		light = light,
		bright = light.Brightness,
		bad = Flicker.bad(seed),
		seed = seed,
		far = math.huge,
	}
	light.Enabled = false
end

local function choose(eye: Vector3)
	local list = {}
	for _, lamp in lamps do
		lamp.far = (lamp.part.Position - eye).Magnitude
		if lamp.far < FAR then
			table.insert(list, lamp)
		else
			lamp.light.Enabled = false
		end
	end
	table.sort(list, function(a: Lamp, b: Lamp)
		return a.far < b.far
	end)
	for i, lamp in list do
		lamp.light.Enabled = i <= Level.now.lamps
		lamp.light.Shadows = i <= Level.now.shadows
	end
	near = list
end

function Lights.start()
	CollectionService:GetInstanceAddedSignal("MapLamp"):Connect(add)
	CollectionService:GetInstanceRemovedSignal("MapLamp"):Connect(function(thing)
		lamps[thing] = nil
	end)
	for _, thing in CollectionService:GetTagged("MapLamp") do
		add(thing)
	end

	local box = Instance.new("Part")
	box.Name = "Motes"
	box.Anchored = true
	box.CanCollide, box.CanQuery, box.CanTouch, box.CastShadow = false, false, false, false
	box.Transparency = 1
	box.Size = Vector3.new(MOTES_WIDE, 10, MOTES_WIDE)
	box.Parent = workspace:WaitForChild("Effects")
	local puff = Recipes.motes.puffs[1]
	local motes = Pool.emitter(puff, 1, nil)
	motes.Shape = Enum.ParticleEmitterShape.Box
	motes.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	motes.Parent = box

	local since = EVERY
	RunService.Heartbeat:Connect(function(dt)
		local camera = workspace.CurrentCamera
		if camera == nil then
			return
		end
		since += dt
		if since >= EVERY then
			since = 0
			choose(camera.CFrame.Position)
			box.CFrame = CFrame.new(camera.CFrame * Vector3.new(0, 0, -MOTES_WIDE * 0.4))
			motes.Enabled = Echo.place ~= "open"
			motes.Rate = Quality.count(puff.count, Level.now.puffs)
		end
		local now = workspace:GetServerTimeNow() -- the same for everyone
		for i, lamp in near do
			if i > Level.now.lamps then
				break
			elseif lamp.bad then
				lamp.light.Brightness = lamp.bright * Flicker.lamp(now, lamp.seed)
			end
		end
	end)
end

return Lights
