--!strict
-- Night vision, thermal sights and visors as seen by the one who wears them
-- (numbers from Wear/Vision), and the keys that swing them down and up.
local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Ease = require(ReplicatedStorage.Shared.Core.Ease)
local FreeHand = require("./FreeHand")
local Input = require("./Input")
local Net = require(ReplicatedStorage.Shared.Net)
local Own = require("./Own")
local Rules = require(ReplicatedStorage.Shared.Wear.Vision)
local Sfx = require("./Sfx")
local Sounds = require(ReplicatedStorage.Shared.Sounds)
local Trying = require("./Trying")
local Worn = require(ReplicatedStorage.Shared.Wear.Worn)

local Vision = {}

local BLACK = Color3.new(0, 0, 0)
local HEAT_EVERY = 0.25 -- seconds between looks at who is near
local SPECK_TIME = 1 / 24
local HINGE = 0.45 -- volume of something swinging on the helmet

type Near = { model: Model, far: number }
type Light = { ambient: Color3, outdoor: Color3, exposure: number, fog: Color3, black: number }

local dice = Random.new()
local colours: ColorCorrectionEffect
local picture: Frame -- the round hole one looks through
local corner: UICorner
local rim: UIStroke
local sides: { Frame } = {}
local specks: { Frame } = {}
local top: Frame
local bottom: Frame
local blink: Frame

local deviceIn, visorIn = 0, 0 -- 0 up, 1 down in front of the eyes
local shown: Rules.Device? = nil
local through: Rules.Device? = nil -- in the sight of the gun, with the eye at it
local usual: Light? = nil -- the light without the device, to put back
local lit: Light? = nil -- the light with it, as set here
local glows: { [Model]: Highlight } = {}
local diedAt: { [Model]: number } = {}
local heatAt, specksAt = 0, 0

local function frame(parent: Instance, name: string): Frame
	local new = Instance.new("Frame")
	new.Name = name
	new.BackgroundColor3 = BLACK
	new.BorderSizePixel = 0
	new.Visible = false
	new.Parent = parent
	return new
end

local function place(what: Frame, x: number, y: number, w: number, h: number)
	what.Position = UDim2.fromOffset(x, y)
	what.Size = UDim2.fromOffset(math.max(0, w), math.max(0, h))
end

local function build(): ScreenGui
	local gui = Own.screen("Vision", -10) -- under everything there is to read
	colours = Instance.new("ColorCorrectionEffect")
	colours.Name = "Vision"
	colours.Enabled = false
	colours.Parent = Lighting
	for i = 1, 90 do
		specks[i] = frame(gui, "Speck")
	end
	top, bottom = frame(gui, "Top"), frame(gui, "Bottom")
	picture = frame(gui, "Picture")
	picture.BackgroundTransparency = 1
	corner = Instance.new("UICorner")
	corner.Parent = picture
	rim = Instance.new("UIStroke")
	rim.Color = BLACK
	rim.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	rim.Parent = picture
	for i = 1, 4 do
		sides[i] = frame(gui, "Side")
	end
	blink = frame(gui, "Blink")
	blink.Size = UDim2.fromScale(1, 1)
	return gui
end

local function brighter(colour: Color3, least: number): Color3
	local low = least / 255
	return Color3.new(math.max(colour.R, low), math.max(colour.G, low), math.max(colour.B, low))
end

-- The server's effect that hides what is too dark to see.
local function grade(): ColorCorrectionEffect?
	local found = Lighting:FindFirstChild("Grade")
	return if found and found:IsA("ColorCorrectionEffect") then found else nil
end

local function readLight(): Light
	local dark = grade()
	return {
		ambient = Lighting.Ambient,
		outdoor = Lighting.OutdoorAmbient,
		exposure = Lighting.ExposureCompensation,
		fog = Lighting.FogColor,
		black = if dark then dark.Brightness else 0,
	}
end

-- The server moves the sun all the time (Weather). Whatever isn't as it was
-- left here is new from there, and counts as the usual light from now on.
local function light(device: Rules.Device)
	if Trying.on() then
		-- The hideout says every frame what the light is (Vision.lift), and it has no mist.
		local look = Rules.look(device, 0, false)
		colours.Brightness, colours.Contrast = look.brightness, look.contrast
		return
	end
	local now = readLight()
	local base, was = usual or now, lit or now
	base = {
		ambient = if now.ambient == was.ambient then base.ambient else now.ambient,
		outdoor = if now.outdoor == was.outdoor then base.outdoor else now.outdoor,
		exposure = if now.exposure == was.exposure then base.exposure else now.exposure,
		fog = if now.fog == was.fog then base.fog else now.fog,
		black = if now.black == was.black then base.black else now.black,
	}
	usual = base
	local look =
		Rules.look(device, Rules.daylight(Lighting.ClockTime), workspace:GetAttribute("Mist") == true)
	Lighting.Ambient = brighter(base.ambient, look.lift)
	Lighting.OutdoorAmbient = brighter(base.outdoor, look.lift)
	Lighting.ExposureCompensation = base.exposure + look.exposure
	Lighting.FogColor = brighter(base.fog, look.mist)
	local dark = grade()
	if dark then
		dark.Brightness = 0 -- a tube shows what eyes can't see
	end
	lit = readLight()
	colours.Brightness = look.brightness
	colours.Contrast = look.contrast
end

local function clearHeat()
	for _, glow in glows do
		glow:Destroy()
	end
	table.clear(glows)
end

local function switchOff()
	if shown == nil then
		return
	end
	shown = nil
	if usual then
		Lighting.Ambient, Lighting.OutdoorAmbient = usual.ambient, usual.outdoor
		Lighting.ExposureCompensation = usual.exposure
		Lighting.FogColor = usual.fog
		local dark = grade()
		if dark then
			dark.Brightness = usual.black
		end
		usual, lit = nil, nil
	end
	colours.Enabled = false
	picture.Visible = false
	for _, list in { sides, specks } do
		for _, piece in list do
			piece.Visible = false
		end
	end
	clearHeat()
end

local function switchOn(device: Rules.Device)
	shown = device
	colours.Saturation = -1
	colours.TintColor = Color3.fromRGB(device.tint[1], device.tint[2], device.tint[3])
	colours.Enabled = true
	picture.Visible = true
	for _, side in sides do
		side.Visible = true
	end
	heatAt = 0
end

local function frameIt(device: Rules.Device, width: number, height: number)
	local mask = Rules.mask(device, width, height)
	place(picture, mask.x, mask.y, mask.w, mask.h)
	corner.CornerRadius = UDim.new(0, mask.corner)
	rim.Thickness = mask.stroke
	local right, below = mask.x + mask.w, mask.y + mask.h
	place(sides[1], 0, 0, mask.x, height)
	place(sides[2], right, 0, width - right, height)
	place(sides[3], 0, 0, width, mask.y)
	place(sides[4], 0, below, width, height - below)
end

-- Tubes sparkle, most of all in the dark.
local function sparkle(device: Rules.Device, width: number, height: number)
	local bright = Color3.fromRGB(device.tint[1], device.tint[2], device.tint[3])
	for i, speck in specks do
		speck.Visible = i <= device.noise
		if speck.Visible then
			local size = dice:NextInteger(1, 3)
			place(speck, dice:NextInteger(0, width), dice:NextInteger(0, height), size, size)
			speck.BackgroundColor3 = bright
			speck.BackgroundTransparency = dice:NextNumber(0.55, 0.9)
		end
	end
end

-- Warm bodies glow, also dead ones for a while. Walls still hide them.
local function warm()
	local now, camera = os.clock(), workspace.CurrentCamera
	local own = Players.LocalPlayer.Character
	local near: { Near } = {}
	for _, thing in CollectionService:GetTagged("Soldier") do
		local root = thing:FindFirstChild("HumanoidRootPart")
		if thing:IsA("Model") and thing ~= own and root and root:IsA("BasePart") then
			local far = (root.Position - camera.CFrame.Position).Magnitude
			if far < Rules.HEAT.far then
				table.insert(near, { model = thing, far = far })
			end
		end
	end
	table.sort(near, function(a: Near, b: Near)
		return a.far < b.far
	end)
	local keep: { [Model]: boolean } = {}
	for i = 1, math.min(#near, Rules.HEAT.most) do
		local model = near[i].model
		keep[model] = true
		local died = diedAt[model]
		local heat = Rules.heat(if died then now - died else nil)
		local glow = glows[model]
		if glow == nil then
			glow = Instance.new("Highlight")
			glow.Name = "Heat"
			glow.FillColor = Color3.new(1, 1, 1)
			glow.OutlineTransparency = 1
			glow.DepthMode = Enum.HighlightDepthMode.Occluded
			glow.Adornee = model
			glow.Parent = model
			glows[model] = glow
		end
		glow.FillTransparency = 1 - 0.92 * heat
	end
	for model, glow in glows do
		if not keep[model] then
			glow:Destroy()
			glows[model] = nil
		end
	end
end

-- Bodies cool down from the moment they die, whoever is looking.
local function watchLife(thing: Instance)
	if not thing:IsA("Model") then
		return
	end
	local model: Model = thing
	local humanoid = model:WaitForChild("Humanoid", 10)
	if humanoid and humanoid:IsA("Humanoid") then
		local function dead()
			diedAt[model] = diedAt[model] or os.clock()
		end
		if humanoid.Health <= 0 then
			dead()
		else
			humanoid.Died:Once(dead)
		end
	end
	model.Destroying:Once(function()
		diedAt[model], glows[model] = nil, nil
	end)
end

local function step(gui: ScreenGui, dt: number)
	local character = Trying.body()
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local text = character and character:GetAttribute("Worn")
	local worn = if humanoid and humanoid.Health > 0 and type(text) == "string" then Worn.read(text) else {}
	local _, device = Rules.device(worn)
	local visor = Rules.visor(worn)
	if device and character and character:GetAttribute("NightVisionDown") == true then
		deviceIn = Ease.approach(deviceIn, 1, dt / Rules.SWING)
	else
		deviceIn = if #worn == 0 then 0 else Ease.approach(deviceIn, 0, dt / Rules.SWING)
	end
	local down = visor ~= nil and character ~= nil and character:GetAttribute("VisorDown") == true
	visorIn = Ease.approach(visorIn, if down then 1 else 0, dt / Rules.SWING)

	local size = gui.AbsoluteSize
	-- The picture changes in the dark moment while it swings past the eyes.
	local on = deviceIn >= 0.5 and device ~= nil
	if through then
		on, device = true, through
	end
	if shown and (not on or shown ~= device) then
		switchOff()
	end
	if on and device then
		if shown == nil then
			switchOn(device)
		end
		light(device)
		if through then
			picture.Visible = false -- client/ScopeView draws what is around it
			for _, side in sides do
				side.Visible = false
			end
		else
			frameIt(device, size.X, size.Y)
		end
		local now = os.clock()
		if now >= specksAt then
			specksAt = now + SPECK_TIME
			sparkle(device, size.X, size.Y)
		end
		if device.kind == "thermal" and now >= heatAt then
			heatAt = now + HEAT_EVERY
			warm()
		end
	end
	local dark = 1 - math.abs(deviceIn - 0.5) * 2
	blink.Visible = dark > 0.01
	blink.BackgroundTransparency = 1 - dark

	local hidden = if visor then Rules.hidden(visor) else 0
	local bar = math.floor(size.Y * hidden)
	top.Visible = bar > 0 and visorIn > 0
	bottom.Visible = top.Visible
	if top.Visible then
		-- It comes down from above, the lower edge first.
		local up = math.floor(size.Y * (1 - visorIn))
		place(top, 0, -up, size.X, bar)
		place(bottom, 0, size.Y - bar - up, size.X, bar)
	end
end

-- The hideout's light as the tubes show it: Ambient and ExposureCompensation.
function Vision.lift(ambient: Color3, exposure: number): (Color3, number)
	local device = shown
	if device == nil then
		return ambient, exposure
	end
	local look = Rules.look(device, 0, false)
	return brighter(ambient, look.lift), exposure + look.exposure
end

-- What the eyes look through right now, if anything.
function Vision.through(): string?
	return if shown then shown.kind else nil
end

-- The hand goes to the helmet, and once it has hold of it the server swings it.
local function swing(what: "nightVision" | "visor", attribute: string, sound: string)
	local character = Trying.body()
	local text = character and character:GetAttribute("Worn")
	local worn = if type(text) == "string" then Worn.read(text) else {}
	local has = if what == "visor" then Rules.visor(worn) else Rules.device(worn)
	if character == nil or has == nil then
		return
	end
	local way: "down" | "up" = if character:GetAttribute(attribute) then "up" else "down"
	FreeHand.own(way, function()
		return Vector3.zero
	end, function()
		if not Trying.swing(what) then
			Net.event("WearSwing"):FireServer(what)
		end
		Sfx.at(Sounds.takes(`gear/{sound}_{way}`), workspace.CurrentCamera.CFrame.Position, HINGE, 20)
	end)
end

-- Nil with the eye not at a sight that shows heat or the night.
function Vision.look(device: Rules.Device?)
	through = device
end

function Vision.start()
	local gui = build()
	Input.onPressed("nightVision", function()
		swing("nightVision", "NightVisionDown", "optic")
	end)
	Input.onPressed("visor", function()
		swing("visor", "VisorDown", "visor")
	end)
	CollectionService:GetInstanceAddedSignal("Soldier"):Connect(watchLife)
	for _, thing in CollectionService:GetTagged("Soldier") do
		task.spawn(watchLife, thing)
	end
	RunService.RenderStepped:Connect(function(dt)
		step(gui, dt)
	end)
end

return Vision
