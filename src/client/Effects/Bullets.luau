--!strict
-- Follows bullets through the air: a streak behind some, a puff and a mark where
-- they land, and a fright for whoever they pass. Looks only; the server decides
-- what was really hit.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Impacts = require(ReplicatedStorage.Shared.Effects.Impacts)
local Marks = require("./Marks")
local Nerves = require("./Nerves")
local Pierce = require(ReplicatedStorage.Shared.Guns.Pierce)
local Pool = require("./Pool")
local Projectile = require(ReplicatedStorage.Shared.Guns.Projectile)
local Punch = require(ReplicatedStorage.Shared.Guns.Punch)
local Sfx = require("../Sfx")
local Sounds = require(ReplicatedStorage.Shared.Sounds)
local Strain = require(ReplicatedStorage.Shared.Effects.Strain)
local WorldSounds = require(ReplicatedStorage.Shared.WorldSounds)
local Speed = require("../Speed")

export type Shot = {
	caliber: string,
	speed: number, -- studs per second
	penetration: number?, -- of the round; without it nothing is gone through
	drag: number, -- share of it lost each second
	pellets: number?,
	scatter: number?, -- degrees
	trail: "tracer" | "faint" | nil,
	mine: boolean?,
	ignore: { Instance },
}

local Bullets = {}

local METRE = 3.57
local HITS = 3 -- a shotgun's pellets land together, more than this only gets loud
local PASSING = 0.05 -- seconds between two that are heard going by, or a shotgun is a hiss
local MARKS_FAR = 260 -- studs, beyond it nobody sees a hole

type Trail = { beam: Beam, tail: Attachment, head: Attachment }
type Flight = {
	bullet: Projectile.Projectile,
	params: RaycastParams,
	shot: Shot,
	trail: Trail?,
	nearest: number,
	passed: boolean, -- it went by the player's head already
	through: number, -- things it went through so far
}

local TRAILS = {
	-- Burning tracer: a short bright line.
	tracer = {
		long = 10,
		wide = 0.09,
		light = 1,
		bright = 3,
		clear = 0.1,
		colour = Color3.fromRGB(255, 176, 96),
	},
	-- An ordinary bullet: hardly more than the air it stirs.
	faint = {
		long = 16,
		wide = 0.05,
		light = 0.3,
		bright = 1,
		clear = 0.78,
		colour = Color3.fromRGB(226, 222, 212),
	},
}
local AWAY = Vector3.new(0, -4000, 0)

local flights: { Flight } = {}
local spare: { Trail } = {}
local hits, hitsSince = 0, 0
local heardPass = 0

local function takeTrail(kind: "tracer" | "faint"): Trail
	local trail = table.remove(spare)
	if trail == nil then
		local tail, head, beam = Instance.new("Attachment"), Instance.new("Attachment"), Instance.new("Beam")
		tail.Parent, head.Parent = workspace.Terrain, workspace.Terrain
		beam.Attachment0, beam.Attachment1 = tail, head
		beam.FaceCamera = true
		beam.Segments = 1
		beam.Parent = head
		trail = { beam = beam, tail = tail, head = head }
	end
	assert(trail, "no trail to draw")
	local look = TRAILS[kind]
	trail.tail.WorldPosition, trail.head.WorldPosition = AWAY, AWAY
	trail.beam.Color = ColorSequence.new(look.colour)
	trail.beam.LightEmission = look.light
	trail.beam.LightInfluence = 1 - look.light
	trail.beam.Brightness = look.bright
	trail.beam.Transparency = NumberSequence.new(1, look.clear)
	trail.beam.Enabled = true
	return trail
end

local function giveTrail(trail: Trail)
	trail.beam.Enabled = false
	table.insert(spare, trail)
end

local function impactSound(position: Vector3, sound: string)
	local now = os.clock()
	if now - hitsSince > 0.05 then
		hits, hitsSince = 0, now
	end
	hits += 1
	if hits <= HITS then
		Sfx.at(Sounds.takes(sound), position, 0.55, 220)
	end
end

-- A bullet went by: a snap when it is faster than sound, else only its rush.
local function passSound(from: Vector3, path: Vector3, eye: Vector3, away: number, speed: number)
	local now = os.clock()
	if now - heardPass < PASSING then
		return
	end
	local sound, volume = WorldSounds.pass(speed / METRE, away)
	if sound then
		heardPass = now
		Sfx.at(Sounds.takes(sound), Strain.closest(from, path, eye), volume, WorldSounds.PASSES)
	end
end

local function someone(instance: Instance): boolean
	local model = instance:FindFirstAncestorOfClass("Model")
	while model do
		if model:FindFirstChildOfClass("Humanoid") then
			return true
		end
		model = model:FindFirstAncestorOfClass("Model")
	end
	return false
end

-- Puff, hole and sound where something fast hit. `size` 1 is a rifle bullet;
-- `out` is where it comes out on the other side.
function Bullets.impact(hit: RaycastResult, direction: Vector3, size: number, hole: boolean, out: boolean?)
	if someone(hit.Instance) then
		return -- the server says what it did to them, see Blood
	end
	local model = hit.Instance:FindFirstAncestorOfClass("Model")
	impactSound(hit.Position, WorldSounds.impact(hit.Material.Name, model and model.Name, out))
	if Pool.lost(hit.Position) then
		return
	end
	local impact = Impacts.of(hit.Material.Name)
	-- Dust comes back out of the hole, a little towards where the bullet came from.
	local back = (hit.Normal * 1.6 - direction.Unit).Unit
	if hit.Material == Enum.Material.Water then
		back = Vector3.yAxis
	end
	local tint: Color3? = nil
	if hit.Instance:IsA("BasePart") and not hit.Instance:IsA("Terrain") then
		tint = hit.Instance.Color
	end
	local from = hit.Position + hit.Normal * 0.05
	Pool.play(impact.recipe, CFrame.lookAt(from, from + back, Vector3.new(0.1, 1, 0.1)), size, tint)
	local camera = workspace.CurrentCamera
	if hole and impact.mark and (camera.CFrame.Position - hit.Position).Magnitude < MARKS_FAR then
		Marks.add(impact.mark, hit, impact.size * size * (0.85 + 0.3 * math.random()))
	end
end

function Bullets.fire(origin: Vector3, direction: Vector3, shot: Shot)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = shot.ignore
	local eye = workspace.CurrentCamera.CFrame.Position
	for i = 1, shot.pellets or 1 do
		local way = direction
		if shot.scatter and shot.scatter > 0 then
			way = (
				CFrame.lookAt(Vector3.zero, direction)
				* CFrame.Angles(0, 0, math.random() * 2 * math.pi)
				* CFrame.Angles(math.rad(shot.scatter) * math.sqrt(math.random()), 0, 0)
			).LookVector
		end
		table.insert(flights, {
			bullet = Projectile.new(origin, way, shot.speed, shot.drag),
			params = params,
			shot = shot,
			trail = if shot.trail and i <= 3 and Speed.now().puffs > 0.5 then takeTrail(shot.trail) else nil,
			nearest = math.huge,
			passed = way:Dot(eye - origin) <= 0, -- fired away from them
			through = 0,
		})
	end
end

local function drawTrail(flight: Flight, trail: Trail, eye: Vector3)
	local look = TRAILS[flight.shot.trail :: "tracer" | "faint"]
	local bullet = flight.bullet
	-- Never closer to the gun than its own length, or it shows inside it.
	local long = math.min(look.long, bullet.travelled - 5)
	if long <= 0 then
		return
	end
	trail.head.WorldPosition = bullet.position
	trail.tail.WorldPosition = bullet.position - bullet.velocity.Unit * long
	-- Never thinner than about a pixel.
	local wide = math.max(look.wide, (bullet.position - eye).Magnitude * 0.0011)
	trail.beam.Width0, trail.beam.Width1 = wide * 0.4, wide
end

-- Somebody who wants to know where the own bullets land, and true when they draw the
-- hole themselves.
local landed: ((RaycastResult) -> boolean)? = nil

function Bullets.onLanded(listener: (RaycastResult) -> boolean)
	landed = listener
end

local function taken(hit: RaycastResult): boolean
	return landed ~= nil and landed(hit)
end

local function fly(flight: Flight, dt: number, eye: Vector3): boolean
	local left = dt
	local bullet, shot = flight.bullet, flight.shot
	while left > 0 do
		local step = math.min(left, Projectile.STEP)
		left -= step
		local from, move = Projectile.step(bullet, step)
		local hit = workspace:Raycast(from, move, flight.params)
		local power = Impacts.scale(shot.caliber, bullet.velocity.Magnitude / METRE, shot.pellets or 1)
		if not shot.mine and not flight.passed then
			local path = if hit then hit.Position - from else move
			flight.nearest = math.min(flight.nearest, Strain.miss(from, path, eye))
			-- It's past, or it landed: this was as close as it came.
			local past = hit == nil and move:Dot(eye - bullet.position) < 0
			if past then
				passSound(from, path, eye, flight.nearest, bullet.velocity.Magnitude)
			end
			if hit or past then
				if flight.nearest < Strain.CLOSE then
					Nerves.pass(flight.nearest, power)
				end
				flight.passed, flight.nearest = past, math.huge
			end
		end
		if hit then
			Bullets.impact(hit, move, power, not (shot.mine and taken(hit)))
			if not shot.mine and not someone(hit.Instance) then
				local struck = hit.Instance
				local tint = if struck:IsA("BasePart") and not struck:IsA("Terrain")
					then struck.Color
					else nil
				Nerves.beside(hit.Position, power, tint)
			end
			local way = if shot.penetration
					and flight.through < Pierce.MOST
					and not someone(hit.Instance)
				then Punch.through(
					hit,
					move.Unit,
					shot.penetration,
					math.clamp(bullet.velocity.Magnitude / shot.speed, 0, 1)
				)
				else nil
			if way == nil then
				if
					WorldSounds.glances(hit.Material.Name, math.abs(move.Unit:Dot(hit.Normal)), math.random())
				then
					Sfx.at(Sounds.takes("impacts/ricochet"), hit.Position, 0.5, 260)
				end
				return false
			end
			-- Out on the other side, with splinters and a hole of its own.
			flight.through += 1
			Bullets.impact(way.out, -move, power * 0.8, true, true)
			Projectile.leave(bullet, way.out.Position + move.Unit * 0.02, way.share)
		end
	end
	if flight.trail then
		drawTrail(flight, flight.trail, eye)
	end
	return not Projectile.spent(bullet)
end

function Bullets.start()
	RunService.Heartbeat:Connect(function(dt)
		local camera = workspace.CurrentCamera
		if camera == nil then
			return
		end
		local eye = camera.CFrame.Position
		for i = #flights, 1, -1 do
			local flight = flights[i]
			if not fly(flight, dt, eye) then
				if flight.trail then
					giveTrail(flight.trail)
				end
				table.remove(flights, i)
			end
		end
	end)
end

return Bullets
