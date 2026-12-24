--!strict
-- A few lamps of the map flicker, and dust floats in the air of rooms.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Echo = require("../Echo")
local Flicker = require(ReplicatedStorage.Shared.Effects.Flicker)
local Pool = require("./Pool")
local Recipes = require(ReplicatedStorage.Shared.Effects.Recipes)
local Sfx = require("../Sfx")
local Sounds = require(ReplicatedStorage.Shared.Sounds)
local Rules = require(ReplicatedStorage.Shared.Speed)
local Speed = require("../Speed")

type Lamp = { light: Light, bright: number, seed: number }

local Lights = {}

local EVERY = 0.4 -- seconds between looks at the room
local MOTES_WIDE = 26

local bad: { [Instance]: Lamp } = {}

local function add(thing: Instance)
	local light = thing:FindFirstChildWhichIsA("Light")
	if not thing:IsA("BasePart") or light == nil or bad[thing] then
		return
	end
	local at = thing.Position
	local seed = Flicker.seed(at.X, at.Y, at.Z)
	if Flicker.bad(seed) then
		bad[thing] = { light = light, bright = light.Brightness, seed = seed }
	end
end

function Lights.start()
	CollectionService:GetInstanceAddedSignal("MapLamp"):Connect(function(thing)
		-- The light may arrive after its part.
		task.delay(1, function()
			if thing:IsDescendantOf(workspace) then
				add(thing)
			end
		end)
	end)
	CollectionService:GetInstanceRemovedSignal("MapLamp"):Connect(function(thing)
		if thing:GetAttribute("Broken") and thing:IsA("BasePart") then
			Pool.play("hit_metal", CFrame.new(thing.Position))
			Sfx.at(Sounds.takes("impacts/glass"), thing.Position, 0.8, 160)
		end
		-- The same lamp may come back when the player does.
		local lamp = bad[thing]
		if lamp then
			lamp.light.Brightness = lamp.bright
			bad[thing] = nil
		end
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
			box.CFrame = CFrame.new(camera.CFrame * Vector3.new(0, 0, -MOTES_WIDE * 0.4))
			motes.Enabled = Echo.place ~= "open"
			motes.Rate = Rules.count(puff.count, Speed.now().puffs)
		end
		local now = workspace:GetServerTimeNow() -- the same for everyone
		for _, lamp in bad do
			if lamp.light.Enabled then -- Client/Nearby says which are
				lamp.light.Brightness = lamp.bright * Flicker.lamp(now, lamp.seed)
			end
		end
	end)
end

return Lights
