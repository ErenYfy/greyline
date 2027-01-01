--!strict
-- Puts on the screen what a blast or a flash does (shared/Effects/Daze), and the
-- thick of a smoke cloud when one stands in it.
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Cloud = require(ReplicatedStorage.Shared.Grenades.Cloud)
local Daze = require(ReplicatedStorage.Shared.Effects.Daze)
local Pictures = require(ReplicatedStorage.Shared.Effects.Pictures)
local Pool = require("../Effects/Pool")
local Recipes = require(ReplicatedStorage.Shared.Effects.Recipes)
local Settings = require("../Settings")

local Senses = {}

local WHITE = Color3.fromRGB(255, 252, 242)
local SOFT = Color3.fromRGB(26, 26, 28) -- for whoever turned bright flashes off
local BURNT = Color3.fromRGB(38, 20, 44) -- what the eye keeps of it
local EDGE = Color3.fromRGB(8, 8, 9)
local SPOT = 0.8 -- of the height of the screen

-- Sheets of smoke in front of the eyes: what is close stays clear, the rest goes.
local FIRST, FURTHER = 1.7, 1.33 -- studs, and times that for each next one
-- How much each hides in the thick of it. Little close by, or nothing of the drifting
-- puffs is left and one looks at a flat wall.
local VEILS = { 0.1, 0.15, 0.2, 0.28, 0.38, 0.48, 0.58, 0.7 }
local NEAR, NEARER = 0.6, 0.35 -- the light comes from outside: less of it close by
local DOWN = 0.82 -- of the light for whoever looks at the ground in there, up it is all there

local daze = Daze.new()
local turned = Vector3.zero
local white: Frame
local spot: ImageLabel
local edges: { Frame } = {}
local grey: ColorCorrectionEffect
local blur: BlurEffect
local veils: { Part } = {}
local covered = 0
-- Where the wisps come from, in front of the eyes: the light ones close, the dark ones behind.
local WISPS = { { at = 3.6, size = Vector3.new(9, 6, 4) }, { at = 5.5, size = Vector3.new(13, 8, 5) } }
local mouths: { Part } = {}
local wisps: { ParticleEmitter } = {}

-- Lighter and darker puffs that drift by between the eyes and the sheets.
local function drift(camera: Camera, thick: number, colour: Color3)
	for i, wisp in wisps do
		local puff = Recipes.smokeWisps.puffs[i]
		wisp.Enabled = thick > 0.05
		wisp.Rate = puff.count * thick
		wisp.Color = Pool.colours(puff, colour)
		-- They thin out towards the edge, and whoever is out takes none along: seen from
		-- there, the dark ones hung in the cloud as a black patch (Studio, copy 42).
		local points = {}
		for k, key in puff.clear do
			points[k] = NumberSequenceKeypoint.new(key[1], 1 - (1 - key[2]) * thick)
		end
		wisp.Transparency = NumberSequence.new(points)
		if thick <= 0 then
			wisp:Clear()
		end
		mouths[i].CFrame = camera.CFrame * CFrame.new(0, 0, -WISPS[i].at)
	end
end

-- From a blast at `position`, `behind` is how much of you something solid shields.
function Senses.blast(position: Vector3, behind: number)
	local camera = workspace.CurrentCamera
	if camera then
		local way = camera.CFrame.Position - position
		Daze.blast(daze, way.Magnitude, camera.CFrame:VectorToObjectSpace(way), behind)
	end
end

function Senses.flash(position: Vector3, seconds: number, worst: number)
	local camera = workspace.CurrentCamera
	if camera == nil or seconds <= 0 then
		return
	end
	Daze.flash(daze, seconds, worst)
	-- It burns in where it was seen, or in the middle when it was only a glare.
	local at, seen = camera:WorldToViewportPoint(position)
	local size = camera.ViewportSize
	spot.Position = if seen then UDim2.fromScale(at.X / size.X, at.Y / size.Y) else UDim2.fromScale(0.5, 0.5)
end

function Senses.reset()
	daze = Daze.new()
end

-- `clouds` are the ones that hang there now.
function Senses.smoke(clouds: { { position: Vector3, radius: number, colour: Color3 } })
	local camera = workspace.CurrentCamera
	if camera == nil then
		return
	end
	local most, colour = 0, WHITE
	for _, cloud in clouds do
		local thick = Cloud.inside(cloud.position, cloud.radius, camera.CFrame.Position)
		if thick > most then
			most, colour = thick, cloud.colour
		end
	end
	if most <= 0 and covered <= 0 then
		return
	end
	covered = most
	local up = camera.CFrame.LookVector.Y * 0.5 + 0.5
	colour = Color3.new():Lerp(colour, DOWN + (1 - DOWN) * up)
	local near = Color3.new():Lerp(colour, NEAR)
	drift(camera, most, colour)
	local away = FIRST
	local tall = math.tan(math.rad(camera.FieldOfView / 2)) * 2.6
	for i, veil in veils do
		if most <= 0 then
			veil.Parent = nil
			continue
		end
		-- Each a bit askew, so none is seen as a sheet.
		veil.CFrame = camera.CFrame
			* CFrame.new(0, 0, -away)
			* CFrame.Angles(0.12 * (i % 3 - 1), 0.1 * (i % 2), i)
		local side = away * tall * 2
		veil.Size = Vector3.new(side, side, 0.02)
		veil.Color = colour:Lerp(near, NEARER * (1 - (i - 1) / (#VEILS - 1)))
		veil.Transparency = 1 - VEILS[i] * most
		if veil.Parent == nil then
			veil.Parent = camera
		end
		away *= FURTHER
	end
end

local function step(dt: number)
	local look = Daze.step(daze, dt)
	local settings = Settings.get()
	white.BackgroundColor3 = if settings.softFlash then SOFT else WHITE
	white.BackgroundTransparency = 1 - look.white
	white.Visible = look.white > 0.003
	spot.ImageTransparency = 1 - 0.85 * math.min(1, look.spot)
	spot.Visible = look.spot > 0.01
	grey.Saturation = -look.grey
	blur.Size = look.blur
	for _, edge in edges do
		edge.BackgroundTransparency = 1 - look.dark
		edge.Visible = look.dark > 0.01
	end
	-- The camera keeps what's added to it, so only the change goes in; the roll it
	-- forgets by itself.
	local camera = workspace.CurrentCamera
	local turn = look.turn * settings.hits
	local change = turn - turned
	turned = turn
	if camera and (change.Magnitude > 1e-6 or math.abs(turn.Z) > 1e-5) then
		local pitch = math.asin(math.clamp(camera.CFrame.LookVector.Y, -1, 1))
		local up = math.clamp(change.X, math.rad(-79) - pitch, math.rad(79) - pitch)
		camera.CFrame = CFrame.new(camera.CFrame.Position)
			* CFrame.Angles(0, change.Y, 0)
			* camera.CFrame.Rotation
			* CFrame.Angles(up, 0, turn.Z)
	end
end

function Senses.start(gui: ScreenGui)
	for _, side in
		{
			{ at = UDim2.fromScale(0, 0), size = UDim2.fromScale(0.4, 1), turn = 0 },
			{ at = UDim2.fromScale(0.6, 0), size = UDim2.fromScale(0.4, 1), turn = 180 },
			{ at = UDim2.fromScale(0, 0), size = UDim2.fromScale(1, 0.4), turn = 90 },
			{ at = UDim2.fromScale(0, 0.6), size = UDim2.fromScale(1, 0.4), turn = 270 },
		}
	do
		local strip = Instance.new("Frame")
		strip.Name = "Shock"
		strip.Position, strip.Size = side.at, side.size
		strip.BackgroundColor3, strip.BackgroundTransparency = EDGE, 1
		strip.BorderSizePixel = 0
		local fade = Instance.new("UIGradient")
		fade.Rotation, fade.Transparency = side.turn, NumberSequence.new(0, 1)
		fade.Parent = strip
		strip.Parent = gui
		table.insert(edges, strip)
	end
	spot = Instance.new("ImageLabel")
	spot.Name = "Burnt"
	spot.AnchorPoint = Vector2.new(0.5, 0.5)
	spot.Size = UDim2.fromScale(SPOT, SPOT)
	spot.SizeConstraint = Enum.SizeConstraint.RelativeYY
	spot.BackgroundTransparency = 1
	spot.Image = Pictures.puff("glow") or ""
	spot.ImageColor3, spot.ImageTransparency = BURNT, 1
	spot.Visible = false
	spot.Parent = gui
	white = Instance.new("Frame")
	white.Name = "Blind"
	white.Size = UDim2.fromScale(1, 1)
	white.BackgroundColor3, white.BackgroundTransparency = WHITE, 1
	white.BorderSizePixel = 0
	white.ZIndex = 2
	white.Visible = false
	white.Parent = gui
	grey = Instance.new("ColorCorrectionEffect")
	grey.Name = "Daze"
	grey.Parent = Lighting
	blur = Instance.new("BlurEffect")
	blur.Name = "Daze"
	blur.Size = 0
	blur.Parent = Lighting
	for i = 1, #VEILS do
		local veil = Instance.new("Part")
		veil.Name = "Veil"
		veil.Anchored = true
		veil.CanCollide, veil.CanQuery, veil.CanTouch, veil.CastShadow = false, false, false, false
		veil.Material = Enum.Material.SmoothPlastic
		veils[i] = veil
	end
	for i, puff in Recipes.smokeWisps.puffs do
		local mouth = Instance.new("Part")
		mouth.Name = "Wisps"
		mouth.Anchored, mouth.Transparency, mouth.Size = true, 1, WISPS[i].size
		mouth.CanCollide, mouth.CanQuery, mouth.CanTouch = false, false, false
		local wisp = Pool.emitter(puff, 1)
		wisp.Shape = Enum.ParticleEmitterShape.Box
		wisp.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
		wisp.Parent = mouth
		mouth.Parent = workspace
		mouths[i], wisps[i] = mouth, wisp
	end
	RunService:BindToRenderStep("Daze", Enum.RenderPriority.Camera.Value + 1, step)
end

return Senses
