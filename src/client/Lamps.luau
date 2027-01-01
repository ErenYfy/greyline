--!strict
-- Gun lights, lasers and helmet lights, your own and everyone else's. The
-- switch is asked of the server; the beams and dots are only drawn here.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local FreeHand = require("./FreeHand")
local Eyes = require("./Vision")
local GunController = require("./GunController")
local GunLamps = require(ReplicatedStorage.Shared.Guns.Lamps)
local GunSounds = require("./GunSounds")
local GunPose = require(ReplicatedStorage.Shared.View.GunPose)
local HeadLight = require(ReplicatedStorage.Shared.Wear.HeadLight)
local Input = require("./Input")
local Net = require(ReplicatedStorage.Shared.Net)
local Nearby = require("./Nearby")
local Own = require("./Own")
local Pictures = require(ReplicatedStorage.Shared.Effects.Pictures)
local Sfx = require("./Sfx")
local Sounds = require(ReplicatedStorage.Shared.Sounds)
local Vision = require(ReplicatedStorage.Shared.Wear.Vision)
local Trying = require("./Trying")
local Worn = require(ReplicatedStorage.Shared.Wear.Worn)

local Lamps = {}

local player = Players.LocalPlayer
local SEEN = 350 -- studs, further away nobody's lamp is drawn
local MANY = 12 -- lamps of others at once
local LASER_REACH = 900
local WARM = Color3.fromRGB(255, 244, 226)
local USUAL = 5.6 -- how bright a light on a gun is, wide and narrow together
-- How far a light reaches in studs. Only the bright middle of the own one goes further:
-- what has no shadow would shine on behind the next wall.
local REACH, HEAD_REACH = 60, 90
local HOT_SPOT = 22 -- degrees, the bright middle of the ones on a head
local BEZEL = 0.05 -- studs in front of the own lens, or the rim around it shades the light
local SHADED = 60 -- studs to somebody else's light that still throws shadows
-- Laser: the dot itself, the glow around it, and the line night vision shows.
local DOT, GLOW = 0.0032, 0.03 -- of the distance to the eye
local LINE, LINE_CLEAR = 0.0016, 0.72
local PALE = Color3.fromRGB(235, 245, 235) -- infrared in a tube; the glass gives it its colour
local FLOOD, FLOOD_ANGLE = 1.8, 34 -- the soft light an infrared laser comes with

-- A miner's lamp: the light it leaves in the mist, and the lens itself.
local LAMP = Color3.fromRGB(255, 226, 168)
type Shaft = { long: number, wide: number, clear: number, colour: ColorSequence }
local OF_CAP: Shaft = { long = 18, wide = 7, clear = 0.45, colour = ColorSequence.new(LAMP) }
local OF_GUN: Shaft = { long = 24, wide = 4, clear = 0.55, colour = ColorSequence.new(WARM) }
local LENS, HOT = 0.24, 0.09 -- the glass, and the small bright middle of it
local GLASS = Color3.fromRGB(196, 166, 112)
local NEAR, FAR = 3, 18 -- studs between which the glare grows; closer one sees the lamp itself
local OUT = 0.15 -- studs the glare hangs in front of the glass, or the rim cuts it in half
local SOFT, CLOSE = 6, 1.5 -- studs between which it fades: up close a small one is just a white ball
local FAINT = 0.3 -- of it is left there
local LAMP_GLASS = 0.13 -- across, the lit glass of a light on a gun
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
-- The same light on the own gun and hands, or they'd be a black paper cutout. The
-- ground and the haze throw some of it back even where there is no wall to shine at.
-- Strong, because the night draws nothing below `black` (Sky/Town) and guns are dark:
-- in Studio a fifteenth of this left the gun at 0 of 255. Short, so walls stay out of it.
local GLIMMER, GLIMMER_RANGE = 8.8, 4
local OPEN = 0.8 -- of that, in the open
local BORROWED = 0.7 -- of it, under somebody else's lamp: without, it was cut out of the picture
local GLIMMER_AT = Vector3.new(0.4, 0.9, 0.5) -- from the eyes: over the shoulder
-- A gun on its sling keeps its light on: from the chest at the ground ahead, weaker.
local SLUNG = CFrame.new(0.35, -1.3, -0.9) * CFrame.Angles(math.rad(-42), 0, 0)
local SLUNG_POWER, SLUNG_RATE = 0.5, 9 -- and how quickly it gets there and back
local STRUCK = 5 -- studs from a hit at which it was theirs
local KEPT = 1.5 -- seconds between the last frame of a raid and the first of its film
local BLINK, DYING = 0.16, 1.1 -- seconds

type Lit = {
	holder: Part,
	source: Part, -- where the light itself starts
	wide: SpotLight,
	narrow: SpotLight,
	dot: Part,
	glass: Part,
	glare: BillboardGui,
	glows: { ImageLabel },
	bloom: BillboardGui, -- around the dot of a laser
	halo: ImageLabel,
	shaft: Beam?,
	line: Beam?,
	near: Attachment,
	far: Attachment,
}
-- What a worn lamp was doing a moment ago.
type Worn = { way: Vector3, light: HeadLight.Light, hitAt: number, goneAt: number? }

local beams: { Lit } = {}
local worn: { [Model]: Worn } = {}
local folder = Instance.new("Folder")
folder.Name = "GunLamps"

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
	light.Range = REACH
	light.Color = WARM
	light.Shadows = false
	light.Parent = holder
	return light
end

local function glowing(on: BillboardGui, size: number, clear: number): ImageLabel
	local glow = Instance.new("ImageLabel")
	glow.AnchorPoint = Vector2.new(0.5, 0.5)
	glow.Position = UDim2.fromScale(0.5, 0.5)
	glow.Size = UDim2.fromScale(size, size)
	glow.BackgroundTransparency = 1
	glow.Image = Pictures.puff("glow") or ""
	glow.ImageColor3 = WARM
	glow.ImageTransparency = clear
	glow.Parent = on
	return glow
end

-- A wide faint glow and a small bright one in the middle of it.
local GLOWS = { { size = 1, clear = 0.35 }, { size = 0.4, clear = 0 } }

local function newBeam(): Lit
	local holder, source = bare(Vector3.one * 0.05), bare(Vector3.one * 0.05)
	local dot = bare(Vector3.one * 0.05)
	dot.Shape = Enum.PartType.Ball
	dot.Material = Enum.Material.Neon
	local glass = bare(Vector3.new(0.05, LENS, LENS))
	glass.Shape = Enum.PartType.Cylinder
	local glare = Instance.new("BillboardGui")
	glare.LightInfluence = 0
	glare.AlwaysOnTop = false
	glare.StudsOffset = Vector3.new(0, 0, OUT)
	local glows: { ImageLabel } = {}
	for _, layer in GLOWS do
		table.insert(glows, glowing(glare, layer.size, layer.clear))
	end
	glare.Parent = holder
	local bloom = Instance.new("BillboardGui")
	bloom.LightInfluence = 0
	bloom.StudsOffset = Vector3.new(0, 0, 0.05) -- out of the wall
	local halo = glowing(bloom, 1, 0.35)
	bloom.Parent = dot
	local near, far = Instance.new("Attachment"), Instance.new("Attachment")
	near.Parent, far.Parent = holder, holder
	return {
		holder = holder,
		source = source,
		wide = spot(source, 60),
		narrow = spot(source, HOT_SPOT),
		dot = dot,
		glass = glass,
		glare = glare,
		glows = glows,
		bloom = bloom,
		halo = halo,
		shaft = nil,
		line = nil,
		near = near,
		far = far,
	}
end

-- Light in the mist: a soft round picture, from its bright middle outwards.
local function newShaft(beam: Lit): Beam
	local shaft = Instance.new("Beam")
	shaft.Attachment0, shaft.Attachment1 = beam.near, beam.far
	shaft.FaceCamera = true
	shaft.Texture = Pictures.puff("glow") or ""
	shaft.TextureMode = Enum.TextureMode.Stretch
	shaft.TextureLength, shaft.TextureSpeed = 0.5, 0
	shaft:SetTextureOffset(0.5)
	shaft.LightEmission, shaft.LightInfluence = 1, 0
	shaft.Parent = beam.holder
	return shaft
end

-- A laser in the air, for eyes behind a tube.
local function newLine(beam: Lit): Beam
	local line = Instance.new("Beam")
	line.Attachment0, line.Attachment1 = beam.near, beam.far
	line.FaceCamera = true
	line.LightEmission, line.LightInfluence = 1, 0
	line.Transparency = NumberSequence.new(LINE_CLEAR)
	line.Color = ColorSequence.new(PALE)
	line.Parent = beam.holder
	return line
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

-- How far ahead of the glass there is room for the light. Right at a wall it starts
-- beside the arm that holds a lowered gun and would burn a white spot on the glove.
local TIGHT, CLEAR = 0.3, 0.9
local function room(owner: Instance, at: CFrame): number
	local hit = workspace:Raycast(at.Position, at.LookVector * (AHEAD + 0.3), Own.ray(owner))
	return if hit then math.max(0, hit.Distance - 0.3) else AHEAD
end

local back: PointLight -- there is only one
local glimmer: PointLight
local backAt = 0 -- how bright it is this frame
local shining = 0 -- how strong the own light is, 0 to 1
local borrowed = 0 -- and what comes from a lamp of the map

local function throwBack(owner: Instance?, at: CFrame, strength: number, colour: Color3)
	local hit = workspace:Raycast(at.Position, at.LookVector * THROWN, Own.ray(owner))
	shining = math.max(shining, math.min(1, strength))
	glimmer.Color = colour
	local bright = if hit then BACK * math.min(1, strength) * (1 - hit.Distance / THROWN) else 0
	if hit and bright > backAt then
		backAt = bright
		back.Color = colour
		local holder = back.Parent :: Part
		holder.CFrame = CFrame.new(hit.Position + hit.Normal * BACK_AWAY)
	end
end

local used = 0
-- Shadows cost a lot: the own light on the gun has them, and the nearest one of
-- somebody else, or it would shine through the wall between.
local shadowed = false
local nearest: Instance? = nil
local nearestFar = math.huge
local shading: Instance? = nil -- whose, from the last frame
local through: string? = nil -- what the own eyes look through
local lit, crowd = 0, 1 -- lights of others this frame, and how many there have been lately

local function nextBeam(): Lit
	used += 1
	beams[used] = beams[used] or newBeam()
	return beams[used]
end

type Drawn = {
	kind: string,
	at: CFrame,
	of: Instance?, -- who carries it
	own: boolean,
	eye: Vector3,
	head: HeadLight.Light?, -- when it's on a head
	power: number?,
	id: string?, -- the part, when it's on a gun
}

local function rgb(colour: { number }): Color3
	return Color3.fromRGB(colour[1], colour[2], colour[3])
end

local function glare(beam: Lit, size: number, colour: Color3, far: number)
	local left = FAINT + (1 - FAINT) * math.clamp((far - CLOSE) / (SOFT - CLOSE), 0, 1)
	for i, glow in beam.glows do
		glow.ImageColor3 = colour
		glow.ImageTransparency = 1 - (1 - GLOWS[i].clear) * left
	end
	beam.glare.Size = UDim2.fromScale(size, size)
	beam.glare.Enabled = true
end

-- How far from the middle of the beam the eye is, in degrees, and in studs.
local function aside(at: CFrame, eye: Vector3): (number, number)
	local to = eye - at.Position
	return math.deg(math.acos(math.clamp(at.LookVector:Dot(to.Unit), -1, 1))), to.Magnitude
end

local function drawLaser(beam: Lit, d: Drawn)
	local infrared, night = d.kind == "infrared", through == "night"
	beam.wide.Enabled, beam.narrow.Enabled = infrared and night, false
	-- Heat has no colour: a thermal sight shows neither of them.
	if through == "thermal" or (infrared and not night) then
		return
	end
	local at = d.at
	local colour = if night then PALE else rgb(GunLamps.laser(d.id).colour)
	if infrared then
		beam.source.CFrame = at * CFrame.new(0, 0, if d.own then -BEZEL else -AHEAD)
		beam.wide.Angle, beam.wide.Brightness, beam.wide.Color = FLOOD_ANGLE, FLOOD, PALE
	end
	local hit = workspace:Raycast(at.Position, at.LookVector * LASER_REACH, Own.ray(d.of))
	if hit then
		-- Grows with distance, so it stays a dot of the same size to the eye.
		local far = (hit.Position - d.eye).Magnitude
		beam.dot.Size = Vector3.one * math.clamp(far * DOT, 0.03, 0.6)
		beam.dot.CFrame = CFrame.new(hit.Position)
		beam.dot.Color, beam.halo.ImageColor3 = colour, colour
		beam.dot.Transparency = 0
		local glow = math.clamp(far * GLOW, 0.12, 4)
		beam.bloom.Size = UDim2.fromScale(glow, glow)
		beam.bloom.Enabled = true
	end
	if night then
		local long = if hit then hit.Distance else LASER_REACH
		local line = beam.line or newLine(beam)
		beam.line = line
		beam.far.Position = Vector3.new(0, 0, -long)
		line.Width0 = math.max(0.005, (at.Position - d.eye).Magnitude * LINE)
		line.Width1 = math.max(0.005, (at.Position + at.LookVector * long - d.eye).Magnitude * LINE)
		line.Enabled = true
	end
	if not d.own then
		local off, far = aside(at, d.eye)
		local strong = GunLamps.glint(off, far)
		if strong > 0.01 then
			glare(beam, strong * (0.3 + far * 0.035), colour, far)
		end
	end
end

-- The last light of one's own: whoever walks out of the raid keeps it on.
local lastLight: { at: CFrame, head: HeadLight.Light?, id: string?, seen: number }? = nil

local function draw(d: Drawn)
	local beam = nextBeam()
	local at, own, head = d.at, d.own, d.head
	beam.holder.CFrame = at
	beam.glare.Enabled, beam.bloom.Enabled = false, false
	beam.dot.Transparency, beam.glass.Transparency = 1, 1
	if beam.shaft then
		beam.shaft.Enabled = false
	end
	if beam.line then
		beam.line.Enabled = false
	end
	beam.wide.Shadows, beam.narrow.Shadows = false, false
	if d.kind ~= "light" then
		drawLaser(beam, d)
		return
	end
	beam.wide.Enabled, beam.narrow.Enabled = true, true
	local look = GunLamps.look(d.id)
	local bright: { angle: number, wide: number, narrow: number } = head or look
	local work = head ~= nil and head.work == true
	local colour = if work then LAMP elseif head then WARM else rgb(look.colour)
	local strength = d.power or 1
	-- Several on one spot would burn it out to plain white.
	local day = if own or d.of == nil then 1 else against(d.of, at.Position)
	local share = if own then strength else strength * day * OTHERS / math.sqrt(math.max(1, crowd))
	beam.source.CFrame = at * CFrame.new(0, 0, if own and not head then -BEZEL else 0)
	if own then
		lastLight = {
			at = (workspace.CurrentCamera :: Camera).CFrame:ToObjectSpace(at),
			head = head,
			id = d.id,
			seen = os.clock(),
		}
		throwBack(d.of, at, strength * (bright.wide + bright.narrow) / USUAL, colour)
		-- The barrel in front of the lens throws its shadow into the light.
		if not shadowed then
			beam.wide.Shadows, beam.narrow.Shadows = head == nil, true
			shadowed = true
		end
	else
		lit += 1
		local far = (at.Position - d.eye).Magnitude
		if d.of then
			local ahead = room(d.of, at)
			beam.source.CFrame = at * CFrame.new(0, 0, -ahead)
			if head == nil then
				share *= math.clamp((ahead - TIGHT) / (CLEAR - TIGHT), 0, 1)
			end
			if far < math.min(SHADED, nearestFar) then
				nearest, nearestFar = d.of, far
			end
			local shades = d.of == shading
			beam.wide.Shadows, beam.narrow.Shadows = shades, shades
		end
	end
	beam.wide.Angle, beam.narrow.Angle = bright.angle, if head then HOT_SPOT else look.hot
	beam.wide.Brightness, beam.narrow.Brightness = bright.wide * share, bright.narrow * share
	beam.wide.Color, beam.narrow.Color = colour, colour
	beam.narrow.Range = if not own or work then REACH elseif head then HEAD_REACH else GunLamps.reach(look)
	if own then
		return
	end
	local off, far = aside(at, d.eye)
	-- By day the light in the air is as good as gone; looking into it, it still shows.
	local strong = GunLamps.glare(off, far) * strength * math.sqrt(day)
	if strong > 0.01 then
		-- Wider than it looks: the picture fades out long before its edge.
		local near = 0.12 + 0.88 * math.clamp((far - NEAR) / (FAR - NEAR), 0, 1)
		glare(beam, (0.6 + strong * (3.4 + far * 0.09)) * near, colour, far)
	end
	if work then
		beam.dot.Color = LAMP
		beam.dot.Size = Vector3.one * HOT
		beam.dot.CFrame = at * CFrame.new(0, 0, -0.02)
		beam.dot.Transparency = 1 - strength
		beam.glass.Material, beam.glass.Color = Enum.Material.SmoothPlastic, GLASS
		beam.glass.Size = Vector3.new(0.05, LENS, LENS)
		beam.glass.CFrame = at * CFrame.Angles(0, math.pi / 2, 0)
		beam.glass.Transparency = 0
	elseif head == nil then
		beam.glass.Material, beam.glass.Color = Enum.Material.Neon, colour
		beam.glass.Size = Vector3.new(0.02, LAMP_GLASS, LAMP_GLASS)
		beam.glass.CFrame = at * CFrame.Angles(0, math.pi / 2, 0)
		beam.glass.Transparency = 0
	end
	if work or head == nil then
		-- Straight on there is only the glare: the shaft would be a flat sheet.
		local kindOf = if work then OF_CAP else OF_GUN
		local fromSide = 1 - math.abs(math.cos(math.rad(off))) ^ 6
		local shaft = beam.shaft or newShaft(beam)
		beam.shaft = shaft
		beam.far.Position = Vector3.new(0, 0, -kindOf.long)
		shaft.Width0, shaft.Width1 =
			0.5, if work then kindOf.wide else kindOf.long * math.tan(math.rad(look.hot / 2))
		shaft.Color = if work then kindOf.colour else ColorSequence.new(colour)
		shaft.Transparency = NumberSequence.new(1 - (1 - kindOf.clear) * fromSide * strength * day, 1)
		shaft.Enabled = true
	end
end

-- One that's worn, on the helmet of whoever switched it on.
local function drawHead(character: Model, from: CFrame, own: boolean, eye: Vector3, dt: number)
	local on = character:GetAttribute("HeadLight")
	local light = if type(on) == "string" then HeadLight.kinds[on] else nil
	if light and not light.work then
		draw({
			kind = "light",
			at = from * (light.at or HeadLight.AT),
			of = character,
			own = own,
			eye = eye,
			head = light,
		})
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
	draw({
		kind = "light",
		at = CFrame.lookAlong(at.Position, w.way, up),
		of = character,
		own = own,
		eye = eye,
		head = w.light,
		power = power,
	})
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
local hanging = 0 -- 1 when it hangs on the sling
local lastAt = CFrame.identity -- where its light was in the hands, seen from the camera

-- Where the light of a slung gun is: it turns with the body, not with the eyes.
local function chest(camera: CFrame): CFrame
	local flat = camera.LookVector * Vector3.new(1, 0, 1)
	if flat.Magnitude < 0.05 then
		flat = camera.UpVector * Vector3.new(1, 0, 1) -- looking straight up or down
	end
	return CFrame.lookAlong(camera.Position, flat) * SLUNG
end

local function drawOwn(camera: CFrame, dt: number)
	local character = Trying.body()
	local mode = character and character:GetAttribute("Lamps")
	local held = GunController.view()
	local lamps = if held then held.lamps else GunController.slung()
	hanging += ((if held then 0 else 1) - hanging) * (1 - math.exp(-dt * SLUNG_RATE))
	if character == nil or mode == nil or lamps == nil then
		return
	end
	for _, lamp in lamps do
		if not GunLamps.on(lamp.kind, mode) or (held == nil and lamp.kind ~= "light") then
			continue
		end
		local at = if held then camera * held.frame * lamp.frame else camera * lastAt
		local power = 1
		if lamp.kind == "light" then
			lastAt = camera:ToObjectSpace(at)
			if hanging > 0.01 then
				at = at:Lerp(chest(camera), hanging)
				power = 1 - (1 - SLUNG_POWER) * hanging
			end
		elseif held then
			-- On the spot the shot goes, at the hip as well.
			local muzzle, way = GunPose.shot(held.gun, held.frame, held.aimed)
			at = CFrame.lookAt(at.Position, camera * (muzzle + way * GunPose.ZERO))
		end
		draw({
			kind = lamp.kind,
			at = at,
			of = character,
			own = true,
			eye = camera.Position,
			power = power,
			id = lamp.id,
		})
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
				draw({
					kind = kind,
					at = point.WorldCFrame,
					of = character,
					own = false,
					eye = eye,
					id = point:GetAttribute("Of") :: string?,
				})
			end
		end
	end
end

local function step(dt: number)
	used, shadowed, backAt, shining = 0, false, 0, 0
	shading, nearest, nearestFar = nearest, nil, math.huge
	through = Eyes.through()
	crowd += (lit - crowd) * (1 - math.exp(-dt * 4)) -- slowly, or the rest would jump as one goes out
	lit = 0
	local camera = workspace.CurrentCamera
	if camera then
		drawOwn(camera.CFrame, dt)
		local character = Trying.body()
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		-- After dying the camera may be with somebody else.
		if character and humanoid and humanoid.Health > 0 then
			drawHead(character, camera.CFrame, true, camera.CFrame.Position, dt)
		end
		drawOthers(camera.CFrame.Position, dt)
	end
	back.Enabled, back.Brightness = backAt > 0.01, backAt
	local glow, tone = Nearby.glow()
	if workspace:GetAttribute("Dark") ~= true then
		glow = 0
	end
	borrowed += (glow * BORROWED - borrowed) * (1 - math.exp(-dt * 5))
	local own = shining * OPEN + backAt / BACK * (1 - OPEN)
	glimmer.Enabled = math.max(own, borrowed) > 0.01
	glimmer.Brightness = math.max(own, borrowed) * GLIMMER
	if borrowed > own then
		glimmer.Color = tone
	end
	if camera then
		(glimmer.Parent :: Part).CFrame = CFrame.new(camera.CFrame * GLIMMER_AT)
	end
	for i = used + 1, #beams do
		local beam = beams[i]
		beam.wide.Enabled, beam.narrow.Enabled, beam.glare.Enabled = false, false, false
		beam.bloom.Enabled = false
		beam.dot.Transparency, beam.glass.Transparency = 1, 1
		if beam.shaft then
			beam.shaft.Enabled = false
		end
		if beam.line then
			beam.line.Enabled = false
		end
	end
end

-- The way out on foot is a film: the body and its gun are home already, but the
-- light that was on shines until the end. To be called in every frame of it.
function Lamps.film(camera: CFrame)
	local light = lastLight
	if light and os.clock() - light.seen < KEPT then
		draw({
			kind = "light",
			at = camera * light.at,
			of = nil,
			own = true,
			eye = camera.Position,
			head = light.head,
			id = light.id,
		})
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
		local character = Trying.body()
		if held == nil or character == nil or #held.lamps == 0 then
			return
		end
		local lamp = held.lamps[1].frame
		FreeHand.own("switch", function()
			local view = GunController.view() or held
			return view.frame * lamp.Position
		end, function()
			local now = (character:GetAttribute("Lamps") or "off") :: any
			local mode = GunLamps.next(held.lamps, now, Eyes.through() == "night")
			if not Trying.lamps(mode) then
				Net.event("GunLamps"):FireServer(mode)
			end
			GunSounds.handling(held.gun, "selector")
		end)
	end)
	Input.onPressed("headLight", function()
		local character = Trying.body()
		local text = character and character:GetAttribute("Worn")
		if type(text) ~= "string" or HeadLight.of(Worn.read(text)) == nil then
			return
		end
		FreeHand.own("cap", function()
			return Vector3.zero
		end, function()
			if not Trying.swing("headLight") then
				Net.event("WearSwing"):FireServer("headLight")
			end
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
