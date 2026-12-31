--!strict
-- What bullets close by and heavy breathing do to the player's view: darker,
-- greyer and a little out of focus, never so much that they can't fight back.
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Mover = require("../Mover")
local Own = require("../Own")
local Pool = require("./Pool")
local Screen = require("../Health/Screen")
local Settings = require("../Settings")
local Sfx = require("../Sfx")
local Sounds = require(ReplicatedStorage.Shared.Sounds)
local Strain = require(ReplicatedStorage.Shared.Effects.Strain)

local Nerves = {}

local COLD_FOG = 0.3
local HEARD_HEART = 0.3 -- shock from which on they hear their own heart
local CRUMBLES = 0.4 -- seconds between two walls that are heard crumbling
local MOUTH = CFrame.new(0, -0.42, -0.9)

local strain = Strain.new()
local lifted = 0
local crumbled = 0
local beat = 0 -- where in the heartbeat, in turns

-- A bullet passed the head at this distance.
function Nerves.pass(distance: number, size: number)
	local knock = Strain.pass(strain, distance, size)
	if knock > 0.25 then
		Screen.jolt(knock * 0.35)
	end
end

-- A bullet of somebody else hit something here.
function Nerves.beside(position: Vector3, size: number, tint: Color3?)
	local camera = workspace.CurrentCamera
	local eye = camera.CFrame.Position
	local distance = (position - eye).Magnitude
	if distance >= Strain.BESIDE or distance < 0.5 then
		return
	end
	local knock = Strain.beside(strain, distance, size)
	if knock > 0.2 then
		Screen.jolt(knock * 0.3)
	end
	local now = os.clock()
	if now - crumbled > CRUMBLES then
		crumbled = now
		task.delay(0.1, function()
			Sfx.at(Sounds.takes("hurt/debris"), position, 0.6, 40)
		end)
	end
	-- Crumbs of it fly past the eyes.
	Pool.play("grit", CFrame.lookAt(position:Lerp(eye, 0.25), eye), 1, tint)
end

-- How shaken they are by what came their way, 0 to 1.
function Nerves.shock(): number
	return strain.shock
end

-- Cold enough to see the breath: at night, early, and in fog or rain.
function Nerves.cold(): boolean
	local hour = Lighting.ClockTime
	local wet = math.max(
		(workspace:GetAttribute("Fog") :: number?) or 0,
		(workspace:GetAttribute("Rain") :: number?) or 0
	)
	return hour < 7.5 or hour > 18.5 or wet > COLD_FOG
end

local function shades(gui: ScreenGui): { Frame }
	local frames = {}
	for i, side in
		{
			{ at = UDim2.fromScale(0, 0), size = UDim2.fromScale(0.36, 1), turn = 0 },
			{ at = UDim2.fromScale(0.64, 0), size = UDim2.fromScale(0.36, 1), turn = 180 },
			{ at = UDim2.fromScale(0, 0), size = UDim2.fromScale(1, 0.36), turn = 90 },
			{ at = UDim2.fromScale(0, 0.64), size = UDim2.fromScale(1, 0.36), turn = 270 },
		}
	do
		local strip = Instance.new("Frame")
		strip.Position, strip.Size = side.at, side.size
		strip.BackgroundColor3 = Color3.fromRGB(8, 8, 9)
		strip.BackgroundTransparency = 1
		strip.BorderSizePixel = 0
		local fade = Instance.new("UIGradient")
		fade.Rotation = side.turn
		fade.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.45, 0.62),
			NumberSequenceKeypoint.new(1, 1),
		})
		fade.Parent = strip
		strip.Parent = gui
		frames[i] = strip
	end
	return frames
end

function Nerves.start()
	local player = Players.LocalPlayer
	local gui = Own.screen("Nerves", -2) -- behind everything there is to read
	local edges = shades(gui)
	local grey = Instance.new("ColorCorrectionEffect")
	grey.Name = "Nerves"
	grey.Parent = Lighting
	local blur = Instance.new("BlurEffect")
	blur.Name = "Nerves"
	blur.Size = 0
	blur.Parent = Lighting
	player.CharacterAdded:Connect(function()
		strain = Strain.new()
	end)
	Screen.onHit(function(strong)
		Strain.hurt(strain, strong)
	end)
	RunService:BindToRenderStep("Nerves", Enum.RenderPriority.Camera.Value + 1, function(dt)
		local camera = workspace.CurrentCamera
		if camera == nil then
			return
		end
		local before = strain.at
		local look = Strain.step(strain, dt, Mover.stamina().legs)
		local much = Settings.get().fear
		for _, edge in edges do
			edge.BackgroundTransparency = 1 - look.dark * much
		end
		gui.Enabled = look.dark > 0.01
		grey.Saturation = -look.grey * much
		blur.Size = look.blur * much
		-- The camera keeps what's added to it, so only the change goes in.
		local change = math.rad(look.lift - lifted)
		lifted = look.lift
		if math.abs(change) > 1e-7 then
			camera.CFrame *= CFrame.Angles(change, 0, 0)
		end
		beat += dt * Strain.pulse(strain.shock)
		if beat >= 1 then
			beat %= 1
			local loud = (strain.shock - HEARD_HEART) / (1 - HEARD_HEART)
			if loud > 0 and player.Character then
				Sfx.at(Sounds.takes("body/heart"), camera.CFrame.Position, 0.26 * loud, 20)
			end
		end
		if Strain.exhaled(before, strain.at) and player.Character and Nerves.cold() then
			Pool.play("breath", camera.CFrame * MOUTH, 0.6 + 0.6 * strain.breath)
		end
	end)
end

return Nerves
