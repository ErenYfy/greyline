--!strict
-- What a grenade going off looks like: fire and dust, a blinding flash, or a
-- growing cloud. The server decides who gets hurt.
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Cloud = require(ReplicatedStorage.Shared.Grenades.Cloud)
local Ears = require("../Ears")
local Flash = require(ReplicatedStorage.Shared.Grenades.Flash)
local Grenades = require(ReplicatedStorage.Shared.Grenades)
local Effects = require("../Effects")
local InventoryClient = require("../InventoryClient")
local HandSounds = require(ReplicatedStorage.Shared.HandSounds)
local Marks = require("../Effects/Marks")
local Own = require("../Own")
local Pool = require("../Effects/Pool")
local Recipes = require(ReplicatedStorage.Shared.Effects.Recipes)
local Senses = require("./Senses")
local Sfx = require("../Sfx")
local Speed = require("../Speed")
local Water = require("../Effects/Water")

local Bangs = {}

local FRAG_DEAF_REACH = 45 -- studs
local FLASH_DEAF_REACH = 70
local FAR = 300
local SPEED_OF_SOUND = 1225 -- studs per second
local FRAGMENTS = 16 -- of the many, the ones that are seen to hit something
local BODY, SHOULDER = { 0, 1.4, 2.8 }, 0.9 -- studs below the eyes and to both sides, for what shields it
local FRAGMENT_REACH = 42 -- studs
local JET = 0.55 -- share of the time in which the can still blows

type Burning = {
	smoke: Grenades.Smoke,
	position: Vector3,
	at: number,
	box: Part,
	puffs: { ParticleEmitter },
	jet: Pool.Spot,
}

local clouds: { Burning } = {}

-- What it lies on: the way up from it, and its colour.
local function ground(position: Vector3): (RaycastResult?, RaycastParams, CFrame, Color3?)
	local params = RaycastParams.new()
	params.CollisionGroup = "Debris"
	params.RespectCanCollide = true
	local hit = workspace:Raycast(position + Vector3.new(0, 0.5, 0), Vector3.new(0, -3, 0), params)
	local up = if hit then hit.Normal else Vector3.yAxis
	local from = position + up * 0.3
	local tint = if hit
			and hit.Instance:IsA("BasePart")
			and not hit.Instance:IsA("Terrain")
		then hit.Instance.Color
		else nil
	return hit, params, CFrame.lookAt(from, from + up, Vector3.new(1, 0, 0.1)), tint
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

-- How much of somebody whose eyes are at `eye` has something solid in front of it.
-- One look at the eyes isn't enough: through a broken window a wall counted for nothing.
local function shielded(from: Vector3, eye: Vector3, params: RaycastParams): number
	local side = (eye - from):Cross(Vector3.yAxis)
	side = if side.Magnitude > 0.01 then side.Unit * SHOULDER else Vector3.zero
	local stopped = 0
	for _, drop in BODY do
		for _, over in { side, -side } do
			if workspace:Raycast(from, eye - Vector3.yAxis * drop + over - from, params) then
				stopped += 1
			end
		end
	end
	return stopped / (#BODY * 2)
end

-- How strong its light is for somebody that much in cover. Without shadows a lamp
-- shines through every wall, and a room next door would be white.
local function glare(cover: number): number
	return 1 - cover * (if Speed.now().shadows > 0 then 0.8 else 0.96)
end

local function frag(position: Vector3, distance: number)
	local floor, params, at, tint = ground(position)
	local camera = workspace.CurrentCamera
	local cover = if camera then shielded(at.Position, camera.CFrame.Position, params) else 0
	if not Water.blast(position) then
		Pool.play("frag", at, 1, tint, glare(cover))
		Pool.play("haze", at, 1)
	end
	if floor then
		Marks.add("scorch", floor, 5.5, params)
	end
	for _ = 1, FRAGMENTS do
		local way = Vector3.new(math.random() - 0.5, math.random() * 0.55 - 0.12, math.random() - 0.5).Unit
		local hit = workspace:Raycast(at.Position, way * FRAGMENT_REACH, params)
		if hit then
			-- They fly at twice the speed of sound, so this is close enough to at once.
			Effects.impact(hit, way, 0.6, true)
		end
	end
	bang(HandSounds.frag, HandSounds.frag_far, position, distance)
	-- The push comes with the bang, not with the light.
	task.delay(distance / SPEED_OF_SOUND, function()
		local eye = if camera then camera.CFrame.Position else position
		Senses.blast(position, shielded(at.Position, eye, params))
	end)
	local deaf = Flash.deafness(distance, FRAG_DEAF_REACH)
	Ears.deafen(deaf, deaf * 6)
end

local function flash(position: Vector3, distance: number)
	local camera = workspace.CurrentCamera
	local floor, params, at = ground(position)
	local cover = if camera then shielded(at.Position, camera.CFrame.Position, params) else 0
	Pool.play("stun", at, 1, nil, glare(cover))
	if floor then
		Marks.add("scorch", floor, 1.6, params)
	end
	bang(HandSounds.flash, HandSounds.frag_far, position, distance)
	local deaf = Flash.deafness(distance, FLASH_DEAF_REACH)
	Ears.deafen(deaf, deaf * Flash.DEAF)
	if camera == nil then
		return
	end
	local eye = camera.CFrame.Position
	local lamp = position + Vector3.new(0, 0.4, 0)
	if workspace:Raycast(eye, lamp - eye, Own.ray()) then
		return -- something is in between
	end
	local seen = Flash.exposure(eye, camera.CFrame.LookVector, position)
	local seconds = seen * Flash.through(InventoryClient.person()) * Flash.BLIND
	Senses.flash(lamp, seconds, Flash.BLIND)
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
	local puffs = {}
	for i, puff in Recipes.smokeCloud.puffs do
		local emitter = Pool.emitter(puff, 0.1, kind.colour)
		emitter.Shape = Enum.ParticleEmitterShape.Sphere
		-- The first fill it, the others hang around its edge.
		emitter.ShapeStyle = if i == 1
			then Enum.ParticleEmitterShapeStyle.Volume
			else Enum.ParticleEmitterShapeStyle.Surface
		emitter.Enabled = true
		emitter.Parent = box
		puffs[i] = emitter
	end
	-- It lies on its side and blows along the ground, a little upwards.
	local jet = Pool.spot("smokeJet", box)
	local side = CFrame.Angles(0, position.X * 7 + position.Z * 3, 0).LookVector -- the same for everyone
	jet.at.CFrame = CFrame.lookAt(Vector3.zero, side + Vector3.new(0, 0.7, 0))
	Pool.dress(jet, 1, kind.colour)
	jet.emitters[1].Rate = Recipes.smokeJet.puffs[1].count
	jet.emitters[1].Enabled = true
	box.Parent = workspace
	table.insert(
		clouds,
		{ smoke = kind, position = position, at = os.clock(), box = box, puffs = puffs, jet = jet }
	)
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
	Senses.reset()
	Ears.heal()
end

local function step()
	local around = {}
	local now = os.clock()
	for i = #clouds, 1, -1 do
		local cloud = clouds[i]
		local age = now - cloud.at
		local radius = Cloud.radius(cloud.smoke, age)
		if age >= cloud.smoke.seconds then
			for _, emitter in cloud.puffs do
				emitter.Enabled = false
			end
			Debris:AddItem(cloud.box, 7)
			table.remove(clouds, i)
		elseif age >= cloud.smoke.seconds * JET and cloud.jet.emitters[1].Enabled then
			cloud.jet.emitters[1].Enabled = false
		elseif radius > 0.5 then
			table.insert(around, { position = cloud.position, radius = radius, colour = cloud.smoke.colour })
			cloud.box.Size = Vector3.one * radius * 1.5
			cloud.box.Position = Cloud.middle(cloud.position, radius)
			for i, full in Recipes.smokeCloud.puffs do
				local points = {}
				for n, key in full.size do
					points[n] = NumberSequenceKeypoint.new(key[1], math.min(10, key[2] * radius * 0.8))
				end
				cloud.puffs[i].Size = NumberSequence.new(points)
				cloud.puffs[i].Rate = full.count * (0.4 + 0.6 * radius / cloud.smoke.radius)
			end
			-- The jet stays where the can lies while the cloud rises around it.
			cloud.jet.at.WorldPosition = cloud.position + Vector3.new(0, 0.3, 0)
		end
	end
	Senses.smoke(around)
end

function Bangs.start(gui: ScreenGui)
	Senses.start(gui)
	-- After the camera is in its place, or the smoke in front of the eyes lags behind.
	RunService:BindToRenderStep("Bangs", Enum.RenderPriority.Camera.Value + 3, step)
end

return Bangs
