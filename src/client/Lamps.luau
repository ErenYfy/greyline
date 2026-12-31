--!strict
-- Gun lights, lasers and helmet lights, your own and everyone else's. The
-- switch is asked of the server; the beams and dots are only drawn here.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local FreeHand = require("./FreeHand")
local GunController = require("./GunController")
local GunLamps = require(ReplicatedStorage.Shared.Guns.Lamps)
local GunSounds = require("./GunSounds")
local GunPose = require(ReplicatedStorage.Shared.View.GunPose)
local HeadLight = require(ReplicatedStorage.Shared.Wear.HeadLight)
local Input = require("./Input")
local Net = require(ReplicatedStorage.Shared.Net)
local Own = require("./Own")
local Pictures = require(ReplicatedStorage.Shared.Effects.Pictures)
local Sfx = require("./Sfx")
local Sounds = require(ReplicatedStorage.Shared.Sounds)
local Vision = require(ReplicatedStorage.Shared.Wear.Vision)
local Worn = require(ReplicatedStorage.Shared.Wear.Worn)

local Lamps = {}

local player = Players.LocalPlayer
local SEEN = 350 -- studs, further away nobody's lamp is drawn
local MANY = 12 -- lamps of others at once
local LASER_REACH = 900
local WARM = Color3.fromRGB(255, 244, 226)
local RED = Color3.fromRGB(255, 30, 24)
local ON_GUN: HeadLight.Light = { angle = 62, wide = 1.6, narrow = 4, seen = 0.9 }

-- A miner's lamp: the light it leaves in the mist, and the lens itself.
local LAMP = Color3.fromRGB(255, 226, 168)
type Shaft = { long: number, wide: number, clear: number, colour: ColorSequence }
local OF_CAP: Shaft = { long = 18, wide = 7, clear = 0.45, colour = ColorSequence.new(LAMP) }
local OF_GUN: Shaft =
	{ long = 24, wide = 4, clear = 0.55, colour = ColorSequence.new(Color3.fromRGB(240, 243, 246)) }
local LENS, HOT = 0.24, 0.09 -- the glass, and the small bright middle of it
local GLASS = Color3.fromRGB(196, 166, 112)
local NEAR, FAR = 3, 18 -- studs between which the glare grows; closer one sees the lamp itself
local OTHERS = 0.75 -- of its brightness somebody else's light has
local BY_DAY = 0.14 -- of that, under an open sky at noon: a lamp shows, but lights up next to nothing
local UNDER_ROOF = 0.5 -- how much of the day comes in there
local ROOF, LOOKS = 40, 0.5 -- studs up to look for one, and how often in seconds
local AHEAD = 1.5 -- studs in front of the glass, or a lamp lights whoever wears it
local CALM = math.rad(12) -- how far the beam hangs below where a calm head looks
local FOLLOW = 9 -- how quickly it comes round to where they look
-- What your own light hits throws some of it back, or all around the spot is black.
local BACK, BACK_RANGE, BACK_AWAY = 0.55, 16, 1.6 -- brightness right in front of it, studs, studs from the wall
local THROWN = 60 -- studs
-- The same light on the own gun and hands, or they'd be a black paper cutout.
local GLIMMER, GLIMMER_RANGE = 0.5, 5
local GLIMMER_AT = Vector3.new(0.4, 0.9, 0.5) -- from the eyes: over the shoulder
local STRUCK = 5 -- studs from a hit at which it was theirs
local BLINK, DYING = 0.16, 1.1 -- seconds

type Lit = {
	holder: Part,
	source: Part, -- where the light itself starts
	wide: SpotLight,
	narrow: SpotLight,
	dot: Part,
	glass: Part,
	glare: BillboardGui,
	shaft: Beam?,
	far: Attachment,
}
-- What a worn lamp was doing a moment ago.
type Worn = { way: Vector3, light: HeadLight.Light, hitAt: number, goneAt: number? }

local beams: { Lit } = {}
local worn: { [Model]: Worn } = {}
local folder = Instance.new("Folder")
folder.Name = "Lamps"

local function bare(size: Vector3): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow = false, false, false, false
	part.Size = size
	part.Transparency = 1
	part.Parent = folder
	return part
end

local function spot(holder: Part, angle: number): SpotLight
	local light = Instance.new("SpotLight")
	light.Face = Enum.NormalId.Front
	light.Angle = angle
	light.Range = 60 -- the most Roblox allows
	light.Color = WARM
	light.Parent = holder
	return light
end

local function newBeam(): Lit
	local holder, source = bare(Vector3.one * 0.05), bare(Vector3.one * 0.05)
	local dot = bare(Vector3.one * 0.05)
	dot.Shape = Enum.PartType.Ball
	dot.Material = Enum.Material.Neon
	dot.Color = RED
	local glass = bare(Vector3.new(0.05, LENS, LENS))
	glass.Shape = Enum.PartType.Cylinder
	glass.Material = Enum.Material.SmoothPlastic
	glass.Color = GLASS
	local glare = Instance.new("BillboardGui")
	glare.LightInfluence = 0
	glare.AlwaysOnTop = false
	-- A wide faint glow and a small bright one in the middle of it.
	for _, layer in { { size = 1, clear = 0.35 }, { size = 0.4, clear = 0 } } do
		local glow = Instance.new("ImageLabel")
		glow.AnchorPoint = Vector2.new(0.5, 0.5)
		glow.Position = UDim2.fromScale(0.5, 0.5)
		glow.Size = UDim2.fromScale(layer.size, layer.size)
		glow.BackgroundTransparency = 1
		glow.Image = Pictures.puff("glow") or ""
		glow.ImageColor3 = WARM
		glow.ImageTransparency = layer.clear
		glow.Parent = glare
	end
	glare.Parent = holder
	local far = Instance.new("Attachment")
	far.Parent = holder
	return {
		holder = holder,
		source = source,
		wide = spot(source, ON_GUN.angle),
		narrow = spot(source, 22),
		dot = dot,
		glass = glass,
		glare = glare,
		shaft = nil,
		far = far,
	}
end

-- Light in the mist: a soft round picture, from its bright middle outwards.
local function newShaft(beam: Lit): Beam
	local near = Instance.new("Attachment")
	near.Parent = beam.holder
	local shaft = Instance.new("Beam")
	shaft.Attachment0, shaft.Attachment1 = near, beam.far
	shaft.FaceCamera = true
	shaft.Texture = Pictures.puff("glow") or ""
	shaft.TextureMode = Enum.TextureMode.Stretch
	shaft.TextureLength, shaft.TextureSpeed = 0.5, 0
	shaft:SetTextureOffset(0.5)
	shaft.LightEmission, shaft.LightInfluence = 1, 0
	shaft.Parent = beam.holder
	return shaft
end

type Roof = { at: number, day: number }
local roofs: { [Instance]: Roof } = {}

-- What the daylight leaves of the light of somebody else's lamp.
local function against(owner: Instance, at: Vector3): number
	local now, roof = os.clock(), roofs[owner]
	if roof == nil or now - roof.at > LOOKS then
		local inside = workspace:Raycast(at, Vector3.yAxis * ROOF, Own.ray(owner)) ~= nil
		local day = Vision.daylight(Lighting.ClockTime) * (if inside then UNDER_ROOF else 1)
		roof = { at = now, day = day }
		roofs[owner] = roof
	end
	return 1 - (1 - BY_DAY) * (roof :: Roof).day
end

-- How far ahead of the glass there is room for the light.
local function room(owner: Instance, at: CFrame): number
	local hit = workspace:Raycast(at.Position, at.LookVector * (AHEAD + 0.3), Own.ray(owner))
	return if hit then math.max(0, hit.Distance - 0.3) else AHEAD
end

local back: PointLight -- there is only one
local glimmer: PointLight
local backAt = 0 -- how bright it is this frame

local function throwBack(owner: Instance?, at: CFrame, strength: number)
	local hit = workspace:Raycast(at.Position, at.LookVector * THROWN, Own.ray(owner))
	local bright = if hit then BACK * math.min(1, strength) * (1 - hit.Distance / THROWN) else 0
	if hit and bright > backAt then
		backAt = bright
		local holder = back.Parent :: Part
		holder.CFrame = CFrame.new(hit.Position + hit.Normal * BACK_AWAY)
	end
end

local used = 0
local shadowed = false -- one of them throws shadows already
local lit, crowd = 0, 1 -- lights of others this frame, and how many there have been lately

local function nextBeam(): Lit
	used += 1
	beams[used] = beams[used] or newBeam()
	return beams[used]
end

local function draw(
	kind: string,
	at: CFrame,
	ignore: Instance?,
	own: boolean,
	eye: Vector3,
	head: HeadLight.Light?,
	power: number?
)
	local beam = nextBeam()
	local light = kind == "light"
	beam.holder.CFrame = at
	beam.wide.Enabled, beam.narrow.Enabled = light, light
	local bright = head or ON_GUN
	local strength = power or 1
	-- Several on one spot would burn it out to plain white.
	local share = if own then strength else strength * OTHERS / math.sqrt(math.max(1, crowd))
	beam.source.CFrame = at
	if light and not own then
		lit += 1
		if ignore then
			share *= against(ignore, at.Position)
			beam.source.CFrame = at * CFrame.new(0, 0, -room(ignore, at))
		end
	end
	if light and own then
		throwBack(ignore, at, strength * (bright.wide + bright.narrow) / (ON_GUN.wide + ON_GUN.narrow))
	end
	beam.wide.Angle = bright.angle
	beam.wide.Brightness, beam.narrow.Brightness = bright.wide * share, bright.narrow * share
	local work = bright.work == true
	beam.wide.Color, beam.narrow.Color = if work then LAMP else WARM, if work then LAMP else WARM
	beam.dot.Color = if work then LAMP else RED
	if beam.shaft then
		beam.shaft.Enabled = false
	end
	-- One light with shadows is all that's cheap.
	beam.narrow.Shadows = own and light and not shadowed
	shadowed = shadowed or beam.narrow.Shadows
	beam.glare.Enabled = false
	beam.dot.Transparency, beam.glass.Transparency = 1, 1
	if light then
		if not own then
			local to = eye - at.Position
			local off = math.deg(math.acos(math.clamp(at.LookVector:Dot(to.Unit), -1, 1)))
			local strong = GunLamps.glare(off, to.Magnitude) * strength
			if strong > 0.01 then
				-- Wider than it looks: the picture fades out long before its edge.
				local near = 0.12 + 0.88 * math.clamp((to.Magnitude - NEAR) / (FAR - NEAR), 0, 1)
				local size = (0.6 + strong * (3.4 + to.Magnitude * 0.09)) * near
				beam.glare.Size = UDim2.fromScale(size, size)
				beam.glare.Enabled = true
			end
			if work then
				beam.dot.Size = Vector3.one * HOT
				beam.dot.CFrame = at * CFrame.new(0, 0, -0.02)
				beam.dot.Transparency = 1 - strength
				beam.glass.CFrame = at * CFrame.Angles(0, math.pi / 2, 0)
				beam.glass.Transparency = 0
			end
			if work or head == nil then
				-- Straight on there is only the glare: the shaft would be a flat sheet.
				local kindOf = if work then OF_CAP else OF_GUN
				local aside = 1 - math.abs(math.cos(math.rad(off))) ^ 6
				local shaft = beam.shaft or newShaft(beam)
				beam.shaft = shaft
				beam.far.Position = Vector3.new(0, 0, -kindOf.long)
				shaft.Width0, shaft.Width1 = 0.5, kindOf.wide
				shaft.Color = kindOf.colour
				shaft.Transparency = NumberSequence.new(1 - (1 - kindOf.clear) * aside * strength, 1)
				shaft.Enabled = true
			end
		end
		return
	end
	local hit = workspace:Raycast(at.Position, at.LookVector * LASER_REACH, Own.ray(ignore))
	if hit then
		-- Grows with distance, so it stays a dot of the same size to the eye.
		local size = math.clamp((hit.Position - eye).Magnitude * 0.0035, 0.03, 0.6)
		beam.dot.Size = Vector3.one * size
		beam.dot.CFrame = CFrame.new(hit.Position)
		beam.dot.Transparency = 0
	end
end

-- One that's worn, on the helmet of whoever switched it on.
local function drawHead(character: Model, from: CFrame, own: boolean, eye: Vector3, dt: number)
	local on = character:GetAttribute("HeadLight")
	local light = if type(on) == "string" then HeadLight.kinds[on] else nil
	if light and not light.work then
		draw("light", from * (light.at or HeadLight.AT), character, own, eye, light)
		return
	end
	local w = worn[character]
	local now = os.clock()
	if light == nil then
		-- It goes out by itself only when its owner has died.
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		if w == nil or humanoid == nil or humanoid.Health > 0 then
			worn[character] = nil
			return
		end
		w.goneAt = w.goneAt or now
	elseif w == nil then
		local new: Worn = { way = from.LookVector, light = light, hitAt = -1, goneAt = nil }
		w = new
		worn[character] = new
	end
	local at = from * (w.light.at or HeadLight.AT)
	local gone = w.goneAt
	local power = 1
	if gone then
		local left = 1 - (now - gone) / DYING
		if left <= 0 then
			return
		end
		power = if math.noise(now * 14, 3) > -0.1 then left else 0
	elseif now - w.hitAt < BLINK then
		power = 0.15
	end
	-- Whoever has seen someone keeps it on them, however the head sways.
	local root = character.PrimaryPart
	local pitch = character:GetAttribute("Pitch")
	local mood = character:GetAttribute("Mood")
	local way = if mood == "calm" then (at * CFrame.Angles(-CALM, 0, 0)).LookVector else at.LookVector
	if root and mood == "on" then
		way = (root.CFrame * CFrame.Angles(math.rad(if type(pitch) == "number" then pitch else 0), 0, 0)).LookVector
	end
	if own or gone then
		w.way = way
	else
		w.way = w.way:Lerp(way, 1 - math.exp(-dt * FOLLOW))
	end
	local up = if math.abs(w.way.Y) > 0.99 * w.way.Magnitude then Vector3.zAxis else Vector3.yAxis
	draw("light", CFrame.lookAlong(at.Position, w.way, up), character, own, eye, w.light, power)
end

-- A hit makes the lamp of whoever was struck blink and jump.
local function struck(_: string, position: Vector3, way: Vector3?)
	for character, w in worn do
		local root = character.PrimaryPart
		if root and (root.Position - position).Magnitude < STRUCK then
			w.hitAt = os.clock()
			local push = if way then way else Vector3.yAxis
			w.way = (w.way + push * 0.3 + Vector3.new(math.random() - 0.5, 0.6, math.random() - 0.5)).Unit
		end
	end
end

-- The own gun is drawn by GunController, so its lamps sit there.
local function drawOwn(camera: CFrame)
	local character = player.Character
	local mode = character and character:GetAttribute("Lamps")
	local held = GunController.view()
	if mode == nil or held == nil then
		return
	end
	for _, lamp in held.lamps do
		if not GunLamps.on(lamp.kind, mode) then
			continue
		end
		local at = camera * held.frame * lamp.frame
		if lamp.kind == "laser" then
			-- On the spot the shot goes, at the hip as well.
			local muzzle, way = GunPose.shot(held.gun, held.frame, held.aimed)
			at = CFrame.lookAt(at.Position, camera * (muzzle + way * GunPose.ZERO))
		end
		draw(lamp.kind, at, character, true, camera.Position)
	end
end

local function drawOthers(eye: Vector3, dt: number)
	local characters: { Model } = {}
	for _, other in Players:GetPlayers() do
		if other ~= player and other.Character then
			table.insert(characters, other.Character)
		end
	end
	for _, soldier in CollectionService:GetTagged("Soldier") do
		local character = soldier :: Model
		if
			(character:GetAttribute("Lamps") or character:GetAttribute("HeadLight") or worn[character])
			and character ~= player.Character
			and not table.find(characters, character)
		then
			table.insert(characters, character)
		end
	end
	for _, character in characters do
		local head = character:FindFirstChild("Head") :: BasePart?
		if head and used < MANY and (head.Position - eye).Magnitude < SEEN then
			drawHead(character, head.CFrame, false, eye, dt)
		end
		local mode = character:GetAttribute("Lamps")
		local mount = character:FindFirstChild("HeldGun") :: BasePart?
		if mode == nil or mount == nil or used >= MANY then
			continue
		end
		if (mount.Position - eye).Magnitude > SEEN then
			continue
		end
		for _, point in mount:GetChildren() do
			local kind = point:GetAttribute("Lamp") :: string?
			if point:IsA("Attachment") and kind and GunLamps.on(kind, mode) then
				draw(kind, point.WorldCFrame, character, false, eye)
			end
		end
	end
end

local function step(dt: number)
	used, shadowed, backAt = 0, false, 0
	crowd += (lit - crowd) * (1 - math.exp(-dt * 4)) -- slowly, or the rest would jump as one goes out
	lit = 0
	local camera = workspace.CurrentCamera
	if camera then
		drawOwn(camera.CFrame)
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		-- After dying the camera may be with somebody else.
		if character and humanoid and humanoid.Health > 0 then
			drawHead(character, camera.CFrame, true, camera.CFrame.Position, dt)
		end
		drawOthers(camera.CFrame.Position, dt)
	end
	back.Enabled, back.Brightness = backAt > 0.01, backAt
	glimmer.Enabled, glimmer.Brightness = backAt > 0.01, backAt / BACK * GLIMMER
	if camera then
		(glimmer.Parent :: Part).CFrame = CFrame.new(camera.CFrame * GLIMMER_AT)
	end
	for i = used + 1, #beams do
		local beam = beams[i]
		beam.wide.Enabled, beam.narrow.Enabled, beam.glare.Enabled = false, false, false
		beam.dot.Transparency, beam.glass.Transparency = 1, 1
		if beam.shaft then
			beam.shaft.Enabled = false
		end
	end
end

function Lamps.start()
	back = Instance.new("PointLight")
	back.Range, back.Color, back.Enabled = BACK_RANGE, WARM, false
	back.Parent = bare(Vector3.one * 0.05)
	glimmer = Instance.new("PointLight")
	glimmer.Range, glimmer.Color, glimmer.Enabled = GLIMMER_RANGE, WARM, false
	glimmer.Parent = bare(Vector3.one * 0.05)
	folder.Parent = workspace
	Input.onPressed("lamps", function()
		local held = GunController.view()
		local character = player.Character
		if held == nil or character == nil or #held.lamps == 0 then
			return
		end
		local lamp = held.lamps[1].frame
		FreeHand.own("switch", function()
			local view = GunController.view() or held
			return view.frame * lamp.Position
		end, function()
			local now = (character:GetAttribute("Lamps") or "off") :: any
			Net.event("GunLamps"):FireServer(GunLamps.next(held.lamps, now))
			GunSounds.handling(held.gun.sounds, "selector")
		end)
	end)
	Input.onPressed("headLight", function()
		local character = player.Character
		local text = character and character:GetAttribute("Worn")
		if type(text) ~= "string" or HeadLight.of(Worn.read(text)) == nil then
			return
		end
		FreeHand.own("cap", function()
			return Vector3.zero
		end, function()
			Net.event("WearSwing"):FireServer("headLight")
			Sfx.at(Sounds.takes("work/switch"), workspace.CurrentCamera.CFrame.Position, 0.3, 12)
		end)
	end)
	Net.event("HitHeard").OnClientEvent:Connect(struck)
	CollectionService:GetInstanceRemovedSignal("Soldier"):Connect(function(soldier)
		worn[soldier :: Model], roofs[soldier] = nil, nil
	end)
	-- After the gun has been put in its place for this frame.
	RunService:BindToRenderStep("Lamps", Enum.RenderPriority.Camera.Value + 2, step)
end

return Lamps
