--!strict
-- Muzzle flash, tracers, brass and bullet impacts. Looks only; the server
-- decides what was really hit.
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Projectile = require(ReplicatedStorage.Shared.Guns.Projectile)
local Sfx = require("./Sfx")
local Sounds = require(ReplicatedStorage.Shared.Sounds)
local WorldSounds = require(ReplicatedStorage.Shared.WorldSounds)

local Effects = {}

local folder = Instance.new("Folder")
folder.Name = "Effects"
folder.Parent = workspace

type Flight = { bullet: Projectile.Projectile, beam: BasePart?, params: RaycastParams }

local flights: { Flight } = {}
local listeners: { (at: Vector3, normal: Vector3) -> () } = {}
local TRACER_LENGTH = 9
local SMOKE_FROM, SMOKE_RATE = 0.3, 30

local function plainPart(size: Vector3, colour: Color3, material: Enum.Material): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Size = size
	part.Color = colour
	part.Material = material
	return part
end

local flashLight: PointLight? = nil
local flashPart: Part? = nil
local flashOff = 0

function Effects.muzzleFlash(at: CFrame)
	local part = flashPart
	if part == nil or part.Parent == nil then
		part = plainPart(Vector3.one * 0.05, Color3.new(1, 1, 1), Enum.Material.SmoothPlastic)
		part.Transparency = 1
		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(255, 196, 120)
		light.Range = 14
		light.Brightness = 3
		light.Parent = part
		local spark = Instance.new("ParticleEmitter")
		spark.Name = "Flash"
		spark.Enabled = false
		spark.LightEmission = 1
		spark.Lifetime = NumberRange.new(0.03, 0.05)
		spark.Speed = NumberRange.new(2, 6)
		spark.SpreadAngle = Vector2.new(18, 18)
		spark.Size = NumberSequence.new(0.28, 0.05)
		spark.Transparency = NumberSequence.new(0.25, 1)
		spark.Color = ColorSequence.new(Color3.fromRGB(255, 214, 150))
		spark.EmissionDirection = Enum.NormalId.Front
		spark.Parent = part
		local smoke = Instance.new("ParticleEmitter")
		smoke.Name = "Smoke"
		smoke.Enabled = false
		smoke.Lifetime = NumberRange.new(0.4, 0.8)
		smoke.Speed = NumberRange.new(1, 3)
		smoke.SpreadAngle = Vector2.new(25, 25)
		smoke.Size = NumberSequence.new(0.1, 0.8)
		smoke.Transparency = NumberSequence.new(0.86, 1)
		smoke.Color = ColorSequence.new(Color3.fromRGB(190, 190, 190))
		smoke.EmissionDirection = Enum.NormalId.Front
		smoke.Parent = part
		part.Parent = folder
		flashPart, flashLight = part, light
	end
	assert(part, "no part to draw with")
	part.CFrame = at;
	(part:FindFirstChild("Flash") :: ParticleEmitter):Emit(6);
	(part:FindFirstChild("Smoke") :: ParticleEmitter):Emit(2)
	if flashLight then
		flashLight.Enabled = true
	end
	flashOff = os.clock() + 0.04
end

local FALL = 0.5 -- seconds until an empty case reaches the ground
local CASE_DROP = 12 -- studs to look for that ground

local function caseLands(from: Vector3)
	local params = RaycastParams.new()
	params.FilterDescendantsInstances =
		{ folder, workspace.CurrentCamera, Players.LocalPlayer.Character :: any }
	local ground = workspace:Raycast(from, Vector3.new(0, -CASE_DROP, 0), params)
	if ground then
		Sfx.at(Sounds.takes(WorldSounds.case(ground.Material.Name)), ground.Position, 0.12, 25)
	end
end

local barrel: Part? = nil

-- Thin smoke off a hot barrel, thicker the hotter it is. Nil when there's no gun.
function Effects.barrelSmoke(at: CFrame?, heat: number)
	local part = barrel
	local rate = math.max(0, heat - SMOKE_FROM) * SMOKE_RATE
	if part == nil or part.Parent == nil then
		if at == nil or rate == 0 then
			return
		end
		part = plainPart(Vector3.one * 0.05, Color3.new(), Enum.Material.SmoothPlastic)
		part.Transparency = 1
		local smoke = Instance.new("ParticleEmitter")
		smoke.Name = "Smoke"
		smoke.Lifetime = NumberRange.new(0.6, 1.3)
		smoke.Speed = NumberRange.new(0.3, 0.7)
		smoke.Acceleration = Vector3.new(0, 1.6, 0)
		smoke.SpreadAngle = Vector2.new(12, 12)
		smoke.Size = NumberSequence.new(0.05, 0.45)
		smoke.Transparency = NumberSequence.new(0.8, 1)
		smoke.Color = ColorSequence.new(Color3.fromRGB(200, 200, 200))
		smoke.EmissionDirection = Enum.NormalId.Top
		smoke.Parent = part
		part.Parent = folder
		barrel = part
	end
	assert(part, "no part to draw with")
	if at then
		part.CFrame = CFrame.new(at.Position)
	end
	(part:FindFirstChild("Smoke") :: ParticleEmitter).Rate = if at then rate else 0
end

-- An empty case thrown out of the ejection port.
function Effects.brass(port: CFrame, carrier: Vector3)
	local case = plainPart(Vector3.new(0.035, 0.035, 0.16), Color3.fromRGB(196, 156, 84), Enum.Material.Metal)
	case.Shape = Enum.PartType.Block
	case.Anchored = false
	case.CanCollide = true
	case.CollisionGroup = "Debris"
	case.CFrame = port
	case.AssemblyLinearVelocity = carrier
		+ port.RightVector * (9 + math.random() * 3)
		+ port.UpVector * (5 + math.random() * 3)
		+ port.LookVector * -(1 + math.random() * 2)
	case.AssemblyAngularVelocity = Vector3.new(math.random() * 30, math.random() * 40, math.random() * 30)
	case.Parent = folder
	Debris:AddItem(case, 4)
	task.delay(FALL, caseLands, port.Position + port.RightVector * 3)
end

local DUST: { [Enum.Material]: Color3 } = {
	[Enum.Material.Metal] = Color3.fromRGB(255, 200, 120),
	[Enum.Material.DiamondPlate] = Color3.fromRGB(255, 200, 120),
	[Enum.Material.CorrodedMetal] = Color3.fromRGB(255, 190, 110),
	[Enum.Material.Wood] = Color3.fromRGB(150, 115, 75),
	[Enum.Material.WoodPlanks] = Color3.fromRGB(150, 115, 75),
	[Enum.Material.Grass] = Color3.fromRGB(95, 80, 55),
	[Enum.Material.Ground] = Color3.fromRGB(110, 90, 65),
	[Enum.Material.Mud] = Color3.fromRGB(85, 68, 50),
}
local SPARKS = {
	[Enum.Material.Metal] = true,
	[Enum.Material.DiamondPlate] = true,
	[Enum.Material.CorrodedMetal] = true,
}

local HITS = 3 -- a shotgun's pellets land together, more than this only gets loud
local hits, hitsSince = 0, 0

local function impactSound(position: Vector3, material: Enum.Material)
	local now = os.clock()
	if now - hitsSince > 0.05 then
		hits, hitsSince = 0, now
	end
	hits += 1
	if hits <= HITS then
		Sfx.at(Sounds.takes(WorldSounds.impact(material.Name)), position, 0.55, 220)
	end
end

function Effects.impact(position: Vector3, normal: Vector3, material: Enum.Material)
	impactSound(position, material)
	local spot = Instance.new("Attachment")
	spot.CFrame = CFrame.lookAt(position, position + normal)
	spot.Parent = workspace.Terrain
	local sparks = SPARKS[material] == true
	local puff = Instance.new("ParticleEmitter")
	puff.Enabled = false
	puff.EmissionDirection = Enum.NormalId.Front
	puff.Color = ColorSequence.new(DUST[material] or Color3.fromRGB(150, 145, 138))
	puff.LightEmission = if sparks then 1 else 0
	puff.Lifetime = if sparks then NumberRange.new(0.08, 0.2) else NumberRange.new(0.3, 0.7)
	puff.Speed = if sparks then NumberRange.new(12, 28) else NumberRange.new(3, 8)
	puff.SpreadAngle = Vector2.new(40, 40)
	puff.Acceleration = Vector3.new(0, -20, 0)
	puff.Size = if sparks then NumberSequence.new(0.08, 0) else NumberSequence.new(0.15, 1)
	puff.Transparency = NumberSequence.new(if sparks then 0 else 0.45, 1)
	puff.Parent = spot
	puff:Emit(if sparks then 10 else 7)
	Debris:AddItem(spot, 1.5)
end

-- Calls back where bullets land, for whoever wants to leave a mark.
function Effects.onImpact(listener: (at: Vector3, normal: Vector3) -> ())
	table.insert(listeners, listener)
end

-- Follows a bullet through the air and shows where it lands.
function Effects.bullet(
	origin: Vector3,
	direction: Vector3,
	speed: number,
	ignore: { Instance },
	tracer: boolean
)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	local beam: BasePart? = nil
	if tracer then
		local part = plainPart(
			Vector3.new(0.05, 0.05, TRACER_LENGTH),
			Color3.fromRGB(255, 190, 110),
			Enum.Material.Neon
		)
		part.Transparency = 0.35
		part.CFrame = CFrame.new(0, -5000, 0)
		part.Parent = folder
		beam = part
	end
	table.insert(flights, {
		bullet = Projectile.new(origin, direction, speed),
		beam = beam,
		params = params,
	})
end

local function fly(flight: Flight, dt: number): boolean
	local left = dt
	while left > 0 do
		local step = math.min(left, Projectile.STEP)
		left -= step
		local from, move = Projectile.step(flight.bullet, step)
		local hit = workspace:Raycast(from, move, flight.params)
		if hit then
			Effects.impact(hit.Position, hit.Normal, hit.Material)
			for _, listener in listeners do
				listener(hit.Position, hit.Normal)
			end
			return false
		end
	end
	if flight.beam and flight.bullet.travelled > TRACER_LENGTH * 2 then
		local p = flight.bullet
		flight.beam.CFrame = CFrame.lookAt(p.position, p.position + p.velocity)
			* CFrame.new(0, 0, TRACER_LENGTH / 2)
	end
	return not Projectile.spent(flight.bullet)
end

function Effects.start()
	RunService.Heartbeat:Connect(function(dt)
		if flashLight and flashLight.Enabled and os.clock() > flashOff then
			flashLight.Enabled = false
		end
		for i = #flights, 1, -1 do
			local flight = flights[i]
			if not fly(flight, dt) then
				if flight.beam then
					flight.beam:Destroy()
				end
				table.remove(flights, i)
			end
		end
	end)
end

return Effects
