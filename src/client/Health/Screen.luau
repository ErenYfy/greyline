--!strict
-- What being hurt looks like: dark edges, washed-out colours, a flinch when a
-- bullet lands, the bar while treating a wound, and the end.
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Body = require(ReplicatedStorage.Shared.Health.Body)
local Spring = require(ReplicatedStorage.Shared.Core.Spring)
local Zones = require(ReplicatedStorage.Shared.Health.Zones)

local Screen = {}

local EDGE = Color3.fromRGB(34, 6, 4)
local FLINCH = math.rad(1.1) -- for a blow of 30 damage

local edges: { Frame } = {}
local colours: ColorCorrectionEffect
local blur: BlurEffect
local bar: Frame
local fill: Frame
local barText: TextLabel
local filling: Tween? = nil
local black: Frame
local title: TextLabel
local reason: TextLabel

local health, pain = 1, false
local edge, washed = 0, 0
local blow = Spring.new(0, 9, 1)
local flinch = Spring.new(Vector3.zero, 16, 0.7)
local flinched = Vector3.zero
local clock = 0

local function label(parent: Instance, at: UDim2, size: number): TextLabel
	local text = Instance.new("TextLabel")
	text.AnchorPoint = Vector2.new(0.5, 0.5)
	text.Position = at
	text.Size = UDim2.new(0.9, 0, 0, size + 10)
	text.BackgroundTransparency = 1
	text.Font = Enum.Font.GothamMedium
	text.TextSize = size
	text.TextColor3 = Color3.fromRGB(226, 224, 214)
	text.Text = ""
	text.Parent = parent
	return text
end

local function build(gui: ScreenGui)
	-- Four strips that fade inwards make a vignette without any image.
	for _, side in
		{
			{ at = UDim2.fromScale(0, 0), size = UDim2.fromScale(0.28, 1), turn = 0 },
			{ at = UDim2.fromScale(0.72, 0), size = UDim2.fromScale(0.28, 1), turn = 180 },
			{ at = UDim2.fromScale(0, 0), size = UDim2.fromScale(1, 0.32), turn = 90 },
			{ at = UDim2.fromScale(0, 0.68), size = UDim2.fromScale(1, 0.32), turn = 270 },
		}
	do
		local strip = Instance.new("Frame")
		strip.Name = "Edge"
		strip.Position, strip.Size = side.at, side.size
		strip.BackgroundColor3 = EDGE
		strip.BackgroundTransparency = 1
		strip.BorderSizePixel = 0
		strip.ZIndex = 0
		local gradient = Instance.new("UIGradient")
		gradient.Rotation = side.turn
		gradient.Transparency = NumberSequence.new(0, 1)
		gradient.Parent = strip
		strip.Parent = gui
		table.insert(edges, strip)
	end
	colours = Instance.new("ColorCorrectionEffect")
	colours.Name = "Hurt"
	colours.Parent = Lighting
	blur = Instance.new("BlurEffect")
	blur.Name = "Hurt"
	blur.Size = 0
	blur.Parent = Lighting

	bar = Instance.new("Frame")
	bar.Name = "Using"
	bar.AnchorPoint = Vector2.new(0.5, 0.5)
	bar.Position = UDim2.fromScale(0.5, 0.78)
	bar.Size = UDim2.fromOffset(220, 4)
	bar.BackgroundColor3 = Color3.new(0, 0, 0)
	bar.BackgroundTransparency = 0.5
	bar.BorderSizePixel = 0
	bar.Visible = false
	bar.Parent = gui
	fill = Instance.new("Frame")
	fill.BackgroundColor3 = Color3.fromRGB(226, 224, 214)
	fill.BorderSizePixel = 0
	fill.Parent = bar
	barText = label(bar, UDim2.new(0.5, 0, 0, -14), 14)
	barText.Size = UDim2.fromOffset(400, 20)

	black = Instance.new("Frame")
	black.Name = "Death"
	black.Size = UDim2.fromScale(1, 1)
	black.BackgroundColor3 = Color3.new(0, 0, 0)
	black.BackgroundTransparency = 1
	black.BorderSizePixel = 0
	black.ZIndex = 10
	black.Visible = false
	black.Parent = gui
	title = label(black, UDim2.fromScale(0.5, 0.46), 34)
	title.Text = "YOU DIED"
	reason = label(black, UDim2.fromScale(0.5, 0.52), 16)
	title.ZIndex, reason.ZIndex = 11, 11
end

function Screen.using(name: string?, seconds: number?)
	if filling then
		filling:Cancel()
		filling = nil
	end
	bar.Visible = name ~= nil
	if name and seconds then
		barText.Text = name
		fill.Size = UDim2.fromScale(0, 1)
		filling = TweenService:Create(
			fill,
			TweenInfo.new(seconds, Enum.EasingStyle.Linear),
			{ Size = UDim2.fromScale(1, 1) }
		);
		(filling :: Tween):Play()
	end
end

-- Knocks the view about; 1 is a rifle round in the chest.
function Screen.jolt(strength: number)
	local side = if math.random() < 0.5 then -1 else 1
	flinch:push(Vector3.new(1, side * (0.4 + math.random() * 0.6), 0) * FLINCH * strength * 45)
end

function Screen.show(body: Body.Body, hit: number?)
	local worst = 1
	for zone in Zones.vital do
		worst = math.min(worst, body.parts[zone].hp / Body.MAX[zone])
	end
	local hp, max = Body.total(body)
	health = math.min(worst, hp / max)
	pain = Body.inPain(body)
	if hit and hit > 0 then
		local strength = math.clamp(hit / 30, 0.3, 2)
		blow:push(strength * 12)
		Screen.jolt(strength)
	end
end

local CAUSES: { [string]: string } = {
	bleeding = "Bled out",
	blast = "Killed by a blast",
	fall = "Fell too far",
	thirst = "Died of thirst",
	hunger = "Starved",
	other = "",
}

function Screen.died(cause: string, zone: Zones.Zone?, weapon: string?)
	local text = CAUSES[cause] or ""
	if cause == "shot" and zone then
		text = `Shot in the {string.lower(Zones.name[zone])}`
	elseif cause == "melee" and zone then
		text = `Struck in the {string.lower(Zones.name[zone])}`
	end
	reason.Text = if weapon and text ~= "" then `{text}  ·  {weapon}` else text
	black.Visible = true
	title.TextTransparency, reason.TextTransparency = 1, 1
	TweenService:Create(black, TweenInfo.new(0.9), { BackgroundTransparency = 0.08 }):Play()
	for _, line in { title, reason } do
		TweenService:Create(
			line,
			TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 0, false, 0.6),
			{ TextTransparency = 0 }
		):Play()
	end
end

-- A new life: nothing hurts.
function Screen.reset()
	health, pain = 1, false
	edge, washed = 0, 0
	Screen.using(nil)
	black.Visible = false
	black.BackgroundTransparency = 1
end

local function step(dt: number)
	clock += dt
	local share = 1 - math.exp(-dt * 3)
	local low = math.clamp((0.6 - health) / 0.6, 0, 1)
	edge += (low * 0.6 + (if pain then 0.22 else 0) - edge) * share
	washed += (low * 0.7 + (if pain then 0.12 else 0) - washed) * share
	-- A slow throb, stronger the worse it gets.
	local throb = 1 + 0.18 * math.sin(clock * (2.2 + low * 2.5))
	local dark = math.clamp(edge * throb + math.max(0, blow:step(dt)), 0, 0.9)
	for _, strip in edges do
		strip.BackgroundTransparency = 1 - dark
	end
	colours.Saturation = -washed
	colours.Brightness = -0.06 * washed
	blur.Size = if pain then math.max(0, math.sin(clock * 0.9)) ^ 6 * (3 + 6 * low) else 0

	-- The camera keeps what's added to it, so only the change goes in.
	local camera = workspace.CurrentCamera
	local now = flinch:step(dt)
	local turn = now - flinched
	flinched = now
	if camera and turn.Magnitude > 1e-6 then
		local pitch = math.asin(math.clamp(camera.CFrame.LookVector.Y, -1, 1))
		local up = math.clamp(turn.X, math.rad(-79) - pitch, math.rad(79) - pitch)
		camera.CFrame = CFrame.new(camera.CFrame.Position)
			* CFrame.Angles(0, turn.Y, 0)
			* camera.CFrame.Rotation
			* CFrame.Angles(up, 0, 0)
	end
end

function Screen.start(gui: ScreenGui)
	build(gui)
	RunService:BindToRenderStep("Hurt", Enum.RenderPriority.Camera.Value + 1, step)
end

return Screen
