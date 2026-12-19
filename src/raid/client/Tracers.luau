--!strict
-- Bullets in flight as seen by this client. Every ShotFired round is simulated
-- with the shared Projectile model (drop and drag), drawn as a short streak
-- (bright for tracer rounds), cracks or whizzes when it passes the listener,
-- and stops at the first wall. Hits, damage and impact effects are decided by
-- the server (BulletImpact); this is visuals and sound only.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Projectile = require(ReplicatedStorage.Shared.Projectile)
local SoundBank = require(ReplicatedStorage.Shared.SoundBank)
local Audio = require(script.Parent.Audio)

local player = Players.LocalPlayer

local Tracers = {}

-- Server payload (one per round; shotguns send one per pellet).
export type ShotInfo = {
	shooter: number, -- UserId, 0 = AI
	weaponId: string,
	ammoId: string,
	origin: any, -- Vector3 (or {x, y, z})
	velocity: any,
	drag: number?,
	suppressed: boolean?,
	tracer: boolean?,
	id: number?,
}

-- Projectile adapter ------------------------------------------------------------
-- Every call into Projectile goes through here. If Projectile works on plain
-- {x, y, z} tables instead of Vector3, flip USE_TABLES.
local USE_TABLES = false

local function toVector(v: any): Vector3
	if typeof(v) == "Vector3" then
		return v
	end
	return Vector3.new(v.x or v.X or 0, v.y or v.Y or 0, v.z or v.Z or 0)
end

local function fromVector(v: Vector3): any
	if USE_TABLES then
		return { x = v.X, y = v.Y, z = v.Z }
	end
	return v
end

local function newShot(origin: Vector3, velocity: Vector3, drag: number): any
	return { position = fromVector(origin), velocity = fromVector(velocity), time = 0, drag = drag }
end

local function stepShot(shot: any, dt: number): (Vector3, Vector3)
	local a, b = Projectile.step(shot, dt)
	return toVector(a), toVector(b)
end

local function shotVelocity(shot: any): Vector3
	return toVector(shot.velocity)
end
---------------------------------------------------------------------------------

type Flight = {
	shot: any,
	age: number,
	travelled: number,
	tracer: boolean,
	local_: boolean,
	cracked: boolean,
	params: RaycastParams,
	streak: BasePart?,
}

local MAX_AGE = 3
local MAX_DISTANCE = 3000
local STREAK_AGE = 0.12 -- non-tracer rounds show a faint streak near the muzzle only
local FLYBY_RADIUS = 6
local SUPERSONIC = SoundBank.SPEED_OF_SOUND

local flights: { Flight } = {}
local recentShots: { [string]: number } = {}

local function streakPart(bright: boolean): BasePart
	local p = Instance.new("Part")
	p.Name = "Tracer"
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.Neon
	p.Color = if bright then Color3.fromRGB(255, 120, 70) else Color3.fromRGB(255, 224, 170)
	p.Transparency = if bright then 0.15 else 0.75
	p.Size = Vector3.new(0.05, 0.05, 1)
	p.Parent = Workspace.CurrentCamera
	return p
end

local function excludeFor(shooter: number): RaycastParams
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local list: { Instance } = {}
	local camera = Workspace.CurrentCamera
	if camera then
		table.insert(list, camera)
	end
	if shooter == 0 then
		local npcs = Workspace:FindFirstChild("NPCs")
		if npcs then
			table.insert(list, npcs)
		end
	else
		local p = Players:GetPlayerByUserId(shooter)
		local c = if p then p.Character else nil
		if c then
			table.insert(list, c)
		end
	end
	params.FilterDescendantsInstances = list
	params.IgnoreWater = true
	return params
end

local function launch(
	origin: Vector3,
	velocity: Vector3,
	drag: number,
	tracer: boolean,
	isLocal: boolean,
	shooter: number
)
	table.insert(flights, {
		shot = newShot(origin, velocity, drag),
		age = 0,
		travelled = 0,
		tracer = tracer,
		local_ = isLocal,
		cracked = isLocal,
		params = excludeFor(shooter),
		streak = nil,
	})
end

local function closestOnSegment(a: Vector3, b: Vector3, p: Vector3): Vector3
	local ab = b - a
	local lengthSq = ab:Dot(ab)
	if lengthSq < 1e-6 then
		return a
	end
	local t = math.clamp((p - a):Dot(ab) / lengthSq, 0, 1)
	return a + ab * t
end

local function muzzleFlash(position: Vector3, suppressed: boolean)
	local camera = Workspace.CurrentCamera
	if camera == nil or (camera.CFrame.Position - position).Magnitude > 500 then
		return
	end
	local p = Instance.new("Part")
	p.Name = "MuzzleFlash"
	p.Shape = Enum.PartType.Ball
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.Neon
	p.Color = Color3.fromRGB(255, 196, 110)
	p.Transparency = if suppressed then 0.85 else 0.35
	local size = if suppressed then 0.15 else 0.4
	p.Size = Vector3.new(size, size, size)
	p.CFrame = CFrame.new(position)
	if not suppressed then
		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(255, 190, 120)
		light.Range = 14
		light.Brightness = 4
		light.Parent = p
	end
	p.Parent = camera
	task.delay(0.045, function()
		p:Destroy()
	end)
end
Tracers.muzzleFlash = muzzleFlash

-- A round fired by this client (drawn at once from the viewmodel muzzle; the
-- server's ShotFired for it is ignored).
function Tracers.fireLocal(origin: Vector3, velocity: Vector3, drag: number, tracer: boolean)
	launch(origin, velocity, drag, tracer, true, player.UserId)
end

local function handleShot(shot: ShotInfo)
	local isLocal = shot.shooter == player.UserId and shot.shooter ~= 0
	if isLocal then
		return
	end
	local origin = toVector(shot.origin)
	local velocity = toVector(shot.velocity)
	launch(origin, velocity, shot.drag or 0.08, shot.tracer == true, false, shot.shooter)
	-- One report per trigger pull: shotgun pellets arrive together.
	local key = `{shot.shooter}:{shot.weaponId}:{math.floor(origin.X)}:{math.floor(origin.Z)}`
	local now = os.clock()
	local last = recentShots[key]
	if last ~= nil and now - last < 0.06 then
		return
	end
	recentShots[key] = now
	local suppressed = shot.suppressed == true
	Audio.gunshot(shot.weaponId, origin, suppressed, false)
	muzzleFlash(origin, suppressed)
end

-- ShotFired accepts one ShotInfo, a list of them, or (until the server switches)
-- the Phase 3 arguments (shooterId, origin, hitPosition, hitCharacter).
function Tracers.onShotFired(first: any, second: any?, third: any?)
	if type(first) == "number" then
		if first == player.UserId or typeof(second) ~= "Vector3" or typeof(third) ~= "Vector3" then
			return
		end
		local origin = second :: Vector3
		local direction = (third :: Vector3) - origin
		if direction.Magnitude < 1e-3 then
			return
		end
		handleShot({
			shooter = first,
			weaponId = "generic",
			ammoId = "",
			origin = origin,
			velocity = direction.Unit * 2500,
			drag = 0,
			suppressed = false,
			tracer = false,
		})
		return
	end
	if type(first) ~= "table" then
		return
	end
	if first.origin ~= nil then
		handleShot(first :: ShotInfo)
	else
		for _, shot in first :: { ShotInfo } do
			if type(shot) == "table" and shot.origin ~= nil then
				handleShot(shot)
			end
		end
	end
end

-- Impact effects ------------------------------------------------------------------

local DUST: { [string]: Color3 } = {
	concrete = Color3.fromRGB(170, 166, 156),
	wood = Color3.fromRGB(128, 98, 66),
	metal = Color3.fromRGB(255, 200, 120),
	grass = Color3.fromRGB(96, 104, 70),
	dirt = Color3.fromRGB(112, 92, 70),
	gravel = Color3.fromRGB(140, 134, 124),
	sand = Color3.fromRGB(196, 178, 140),
	snow = Color3.fromRGB(235, 238, 240),
	water = Color3.fromRGB(190, 210, 220),
	glass = Color3.fromRGB(210, 225, 230),
	fabric = Color3.fromRGB(120, 116, 106),
	plastic = Color3.fromRGB(150, 150, 150),
}

local holes: { BasePart } = {}
local MAX_HOLES = 80

local function burst(position: Vector3, normal: Vector3, color: Color3, sparks: boolean, count: number)
	local att = Instance.new("Attachment")
	att.WorldCFrame = CFrame.lookAt(position, position + normal) * CFrame.Angles(-math.pi / 2, 0, 0)
	local emitter = Instance.new("ParticleEmitter")
	emitter.Enabled = false
	emitter.Color = ColorSequence.new(color)
	emitter.LightEmission = if sparks then 1 else 0
	emitter.Texture = if sparks
		then "rbxasset://textures/particles/sparkles_main.dds"
		else "rbxasset://textures/particles/smoke_main.dds"
	emitter.Size = if sparks
		then NumberSequence.new(0.08, 0)
		else NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.25),
			NumberSequenceKeypoint.new(1, 1.1),
		})
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, if sparks then 0 else 0.35),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.Lifetime = if sparks then NumberRange.new(0.15, 0.3) else NumberRange.new(0.5, 1.1)
	emitter.Speed = if sparks then NumberRange.new(14, 26) else NumberRange.new(3, 7)
	emitter.SpreadAngle = Vector2.new(35, 35)
	emitter.Acceleration = Vector3.new(0, if sparks then -60 else -4, 0)
	emitter.Drag = if sparks then 2 else 4
	emitter.Parent = att
	att.Parent = Workspace.Terrain
	emitter:Emit(count)
	task.delay(1.6, function()
		att:Destroy()
	end)
end

local function bulletHole(position: Vector3, normal: Vector3)
	local p = Instance.new("Part")
	p.Name = "BulletHole"
	p.Shape = Enum.PartType.Cylinder
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Color = Color3.fromRGB(24, 22, 20)
	p.Material = Enum.Material.SmoothPlastic
	p.Size = Vector3.new(0.02, 0.13, 0.13)
	-- A cylinder's axis is X: point it along the surface normal.
	p.CFrame = CFrame.lookAt(position + normal * 0.01, position + normal * 2)
		* CFrame.Angles(0, math.pi / 2, 0)
	p.Parent = Workspace.CurrentCamera
	table.insert(holes, p)
	if #holes > MAX_HOLES then
		local old = table.remove(holes, 1)
		if old then
			old:Destroy()
		end
	end
	task.delay(40, function()
		local i = table.find(holes, p)
		if i then
			table.remove(holes, i)
		end
		p:Destroy()
	end)
end

-- BulletImpact: (position, normal, materialName, hitCharacter)
function Tracers.onImpact(position: Vector3, normal: Vector3, materialName: string, hitCharacter: boolean)
	if typeof(position) ~= "Vector3" then
		return
	end
	local n = if typeof(normal) == "Vector3" and normal.Magnitude > 0.1 then normal.Unit else Vector3.yAxis
	local material = if type(materialName) == "string" then materialName else "Concrete"
	local flesh = hitCharacter == true
	local camera = Workspace.CurrentCamera
	local near = camera ~= nil and (camera.CFrame.Position - position).Magnitude < 350
	if near then
		if flesh then
			burst(position, n, Color3.fromRGB(110, 14, 12), false, 6)
		else
			local group = SoundBank.group(material)
			burst(position, n, DUST[group] or DUST.concrete, false, if group == "water" then 10 else 7)
			if group == "metal" then
				burst(position, n, DUST.metal, true, 8)
			end
			if group ~= "water" and group ~= "grass" and group ~= "snow" then
				bulletHole(position, n)
			end
		end
	end
	Audio.impact(position, material, flesh)
end

-- Simulation ----------------------------------------------------------------------

function Tracers.start()
	RunService.RenderStepped:Connect(function(dt: number)
		local camera = Workspace.CurrentCamera
		local ear = if camera then camera.CFrame.Position else Vector3.zero
		for i = #flights, 1, -1 do
			local f = flights[i]
			local a, b = stepShot(f.shot, dt)
			f.age += dt
			local segment = b - a
			local length = segment.Magnitude
			f.travelled += length
			local hit = if length > 1e-3 then Workspace:Raycast(a, segment, f.params) else nil
			local stop = hit ~= nil or f.age > MAX_AGE or f.travelled > MAX_DISTANCE
			local tipEnd = if hit then hit.Position else b

			if not f.cracked then
				local closest = closestOnSegment(a, tipEnd, ear)
				if (closest - ear).Magnitude < FLYBY_RADIUS then
					f.cracked = true
					Audio.flyby(closest, shotVelocity(f.shot).Magnitude > SUPERSONIC)
				end
			end

			local showStreak = f.tracer or f.age < STREAK_AGE
			local streak = f.streak
			if showStreak and not stop then
				if streak == nil then
					streak = streakPart(f.tracer)
					f.streak = streak
				end
				local drawn = (tipEnd - a).Magnitude
				if drawn > 0.05 and streak ~= nil then
					local width = if f.tracer then 0.07 else 0.035
					streak.Size = Vector3.new(width, width, math.min(drawn, 40))
					streak.CFrame = CFrame.lookAt(tipEnd, tipEnd + (tipEnd - a))
						* CFrame.new(0, 0, math.min(drawn, 40) / 2)
				end
			elseif streak ~= nil then
				streak:Destroy()
				f.streak = nil
			end

			if stop then
				local s = f.streak
				if s ~= nil then
					s:Destroy()
				end
				table.remove(flights, i)
			end
		end
		-- Forget old de-duplication keys.
		local now = os.clock()
		for key, t in recentShots do
			if now - t > 1 then
				recentShots[key] = nil
			end
		end
	end)
end

return Tracers
