--!strict
-- Gun lights, lasers and helmet lights, your own and everyone else's. The
-- switch is asked of the server; the beams and dots are only drawn here.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local GunController = require("./GunController")
local GunLamps = require(ReplicatedStorage.Shared.Guns.Lamps)
local GunSounds = require("./GunSounds")
local GunPose = require(ReplicatedStorage.Shared.View.GunPose)
local HeadLight = require(ReplicatedStorage.Shared.Wear.HeadLight)
local Input = require("./Input")
local Net = require(ReplicatedStorage.Shared.Net)
local Own = require("./Own")

local Lamps = {}

local player = Players.LocalPlayer
local SEEN = 350 -- studs, further away nobody's lamp is drawn
local MANY = 12 -- lamps of others at once
local LASER_REACH = 900
local WARM = Color3.fromRGB(255, 244, 226)
local RED = Color3.fromRGB(255, 30, 24)
local ON_GUN: HeadLight.Light = { angle = 62, wide = 1.6, narrow = 4, seen = 0.9 }

type Beam = { holder: Part, wide: SpotLight, narrow: SpotLight, dot: Part, glare: BillboardGui }

local beams: { Beam } = {}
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

local function newBeam(): Beam
	local holder = bare(Vector3.one * 0.05)
	local dot = bare(Vector3.one * 0.05)
	dot.Shape = Enum.PartType.Ball
	dot.Material = Enum.Material.Neon
	dot.Color = RED
	local glare = Instance.new("BillboardGui")
	glare.LightInfluence = 0
	glare.AlwaysOnTop = false
	for i, share in { 1, 0.55, 0.25 } do
		local ring = Instance.new("Frame")
		ring.AnchorPoint = Vector2.new(0.5, 0.5)
		ring.Position = UDim2.fromScale(0.5, 0.5)
		ring.Size = UDim2.fromScale(share, share)
		ring.BackgroundColor3 = Color3.new(1, 1, 1):Lerp(WARM, 1 - share)
		ring.BackgroundTransparency = 0.85 - i * 0.2
		ring.BorderSizePixel = 0
		local round = Instance.new("UICorner")
		round.CornerRadius = UDim.new(0.5, 0)
		round.Parent = ring
		ring.Parent = glare
	end
	glare.Parent = holder
	return {
		holder = holder,
		wide = spot(holder, ON_GUN.angle),
		narrow = spot(holder, 22),
		dot = dot,
		glare = glare,
	}
end

local used = 0
local shadowed = false -- one of them throws shadows already

local function nextBeam(): Beam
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
	head: HeadLight.Light?
)
	local beam = nextBeam()
	local light = kind == "light"
	beam.holder.CFrame = at
	beam.wide.Enabled, beam.narrow.Enabled = light, light
	local bright = head or ON_GUN
	beam.wide.Angle, beam.wide.Brightness, beam.narrow.Brightness = bright.angle, bright.wide, bright.narrow
	-- One light with shadows is all that's cheap.
	beam.narrow.Shadows = own and light and not shadowed
	shadowed = shadowed or beam.narrow.Shadows
	beam.glare.Enabled = false
	beam.dot.Transparency = 1
	if light then
		if not own then
			local to = eye - at.Position
			local off = math.deg(math.acos(math.clamp(at.LookVector:Dot(to.Unit), -1, 1)))
			local strong = GunLamps.glare(off, to.Magnitude)
			if strong > 0.01 then
				local size = 0.4 + strong * (2 + to.Magnitude * 0.06)
				beam.glare.Size = UDim2.fromScale(size, size)
				beam.glare.Enabled = true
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
local function drawHead(character: Model, from: CFrame, own: boolean, eye: Vector3)
	local on = character:GetAttribute("HeadLight")
	local light = if type(on) == "string" then HeadLight.kinds[on] else nil
	if light then
		draw("light", from * (light.at or HeadLight.AT), character, own, eye, light)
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

local function drawOthers(eye: Vector3)
	local characters: { Model } = {}
	for _, other in Players:GetPlayers() do
		if other ~= player and other.Character then
			table.insert(characters, other.Character)
		end
	end
	for _, soldier in CollectionService:GetTagged("Soldier") do
		local character = soldier :: Model
		if character:GetAttribute("Lamps") and Players:GetPlayerFromCharacter(character) == nil then
			table.insert(characters, character)
		end
	end
	for _, character in characters do
		local head = character:FindFirstChild("Head") :: BasePart?
		if head and used < MANY and (head.Position - eye).Magnitude < SEEN then
			drawHead(character, head.CFrame, false, eye)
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

local function step()
	used, shadowed = 0, false
	local camera = workspace.CurrentCamera
	if camera then
		drawOwn(camera.CFrame)
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		-- After dying the camera may be with somebody else.
		if character and humanoid and humanoid.Health > 0 then
			drawHead(character, camera.CFrame, true, camera.CFrame.Position)
		end
		drawOthers(camera.CFrame.Position)
	end
	for i = used + 1, #beams do
		local beam = beams[i]
		beam.wide.Enabled, beam.narrow.Enabled, beam.glare.Enabled = false, false, false
		beam.dot.Transparency = 1
	end
end

function Lamps.start()
	folder.Parent = workspace
	Input.onPressed("lamps", function()
		local held = GunController.view()
		local character = player.Character
		if held == nil or character == nil or #held.lamps == 0 then
			return
		end
		local now = (character:GetAttribute("Lamps") or "off") :: any
		Net.event("GunLamps"):FireServer(GunLamps.next(held.lamps, now))
		GunSounds.handling(held.gun.sounds, "selector")
	end)
	Input.onPressed("headLight", function()
		Net.event("WearSwing"):FireServer("headLight")
	end)
	-- After the gun has been put in its place for this frame.
	RunService:BindToRenderStep("Lamps", Enum.RenderPriority.Camera.Value + 2, step)
end

return Lamps
