--!strict
-- What being hurt looks like: dark edges, washed-out colours, a flinch when a
-- bullet lands. What there is to read is in Raid/HudLayout.
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Blow = require(ReplicatedStorage.Shared.View.Blow)
local Body = require(ReplicatedStorage.Shared.Health.Body)
local Input = require("../Input")
local Look = require(ReplicatedStorage.Shared.Menu.Look)
local Spring = require(ReplicatedStorage.Shared.Core.Spring)
local Zones = require(ReplicatedStorage.Shared.Health.Zones)

local Screen = {}

local EDGE = Color3.fromRGB(14, 12, 12) -- dark, not red: it must not look like blood
local FLINCH = math.rad(1.1) -- for a blow of 30 damage

local FAINTEST = 0.8 -- even a scratch shows which side it came from

local WARN = 0.07 -- of the screen: thin, a page still has to be read
local WARNED = 0.5 -- at its strongest, which isn't dazzling at night either

local edges: { Frame } = {}
local warns: { Frame } = {} -- the same over an open page, where the dark ones can't be seen
local colours: ColorCorrectionEffect
local blur: BlurEffect

local health, pain = 1, false
local edge, washed = 0, 0
local blow = Spring.new(0, 9, 1)
local from: Blow.Sides = { left = 1, right = 1, top = 1, bottom = 1 } -- where the last blow came from
local flinch = Spring.new(Vector3.zero, 21, 0.5) -- quick, and swings past
local dice = Random.new()
local flinched = Vector3.zero
local clock = 0

-- Four strips that fade inwards make a vignette without any image.
local function frame(gui: ScreenGui, wide: number, high: number, colour: Color3): { Frame }
	local list: { Frame } = {}
	for _, side in
		{
			{ at = UDim2.fromScale(0, 0), size = UDim2.fromScale(wide, 1), turn = 0 },
			{ at = UDim2.fromScale(1 - wide, 0), size = UDim2.fromScale(wide, 1), turn = 180 },
			{ at = UDim2.fromScale(0, 0), size = UDim2.fromScale(1, high), turn = 90 },
			{ at = UDim2.fromScale(0, 1 - high), size = UDim2.fromScale(1, high), turn = 270 },
		}
	do
		local strip = Instance.new("Frame")
		strip.Name = "Edge"
		strip.Position, strip.Size = side.at, side.size
		strip.BackgroundColor3 = colour
		strip.BackgroundTransparency = 1
		strip.BorderSizePixel = 0
		strip.ZIndex = 0
		local gradient = Instance.new("UIGradient")
		gradient.Rotation = side.turn
		gradient.Transparency = NumberSequence.new(0, 1)
		gradient.Parent = strip
		strip.Parent = gui
		table.insert(list, strip)
	end
	return list
end

local function build(gui: ScreenGui, over: ScreenGui)
	edges = frame(gui, 0.28, 0.32, EDGE)
	warns = frame(over, WARN * 0.6, WARN, Color3.fromRGB(Look.bad[1], Look.bad[2], Look.bad[3]))
	colours = Instance.new("ColorCorrectionEffect")
	colours.Name = "Hurt"
	colours.Parent = Lighting
	blur = Instance.new("BlurEffect")
	blur.Name = "Hurt"
	blur.Size = 0
	blur.Parent = Lighting
end

-- Knocks the view about; 1 is a rifle round in the chest. `way` is where it was
-- going, nil when it had no direction.
function Screen.jolt(strength: number, way: Vector3?)
	local camera = workspace.CurrentCamera
	local up, left = Blow.knock(if camera then camera.CFrame else CFrame.identity, way, function()
		return dice:NextNumber()
	end)
	flinch:push(Vector3.new(up, left, 0) * FLINCH * strength * 80)
end

function Screen.show(body: Body.Body, hit: number?, way: Vector3?)
	local worst = 1
	for zone in Zones.vital do
		worst = math.min(worst, body.parts[zone].hp / Body.MAX[zone])
	end
	local hp, max = Body.total(body)
	health = math.min(worst, hp / max)
	pain = Body.inPain(body)
	if hit and hit > 0 then
		local strength = math.clamp(hit / 30, 0.3, 2)
		blow:push(math.max(strength, FAINTEST) * 12)
		local camera = workspace.CurrentCamera
		if camera then
			from = Blow.sides(camera.CFrame, way)
		end
		Screen.jolt(strength, way)
	end
end

-- A new life: nothing hurts.
function Screen.reset()
	health, pain = 1, false
	edge, washed = 0, 0
end

local function step(dt: number)
	clock += dt
	local share = 1 - math.exp(-dt * 3)
	local low = math.clamp((0.6 - health) / 0.6, 0, 1)
	edge += (low * 0.6 + (if pain then 0.22 else 0) - edge) * share
	washed += (low * 0.7 + (if pain then 0.12 else 0) - washed) * share
	-- A slow throb, stronger the worse it gets.
	local throb = 1 + 0.18 * math.sin(clock * (2.2 + low * 2.5))
	local steady, now = edge * throb, math.max(0, blow:step(dt))
	for i, share in { from.left, from.right, from.top, from.bottom } do
		edges[i].BackgroundTransparency = 1 - math.clamp(steady + now * share, 0, 0.92)
		warns[i].BackgroundTransparency = 1 - (if Input.inMenu() then math.min(now * share, WARNED) else 0)
	end
	colours.Saturation = -washed
	colours.Brightness = -0.06 * washed
	blur.Size = if pain then math.max(0, math.sin(clock * 0.9)) ^ 6 * (3 + 6 * low) else 0

	-- The camera keeps what's added to it, so only the change goes in.
	local camera = workspace.CurrentCamera
	local knocked = flinch:step(dt)
	local turn = knocked - flinched
	flinched = knocked
	if camera and turn.Magnitude > 1e-6 then
		local pitch = math.asin(math.clamp(camera.CFrame.LookVector.Y, -1, 1))
		local up = math.clamp(turn.X, math.rad(-79) - pitch, math.rad(79) - pitch)
		camera.CFrame = CFrame.new(camera.CFrame.Position)
			* CFrame.Angles(0, turn.Y, 0)
			* camera.CFrame.Rotation
			* CFrame.Angles(up, 0, 0)
	end
end

function Screen.start(gui: ScreenGui, over: ScreenGui)
	build(gui, over)
	RunService:BindToRenderStep("Hurt", Enum.RenderPriority.Camera.Value + 1, step)
end

return Screen
