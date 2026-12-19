--!strict
-- Client-only post effects driven by the HealthState snapshot:
--   pain         slight blur and desaturation
--   heavy bleed  red vignette that pulses
--   low health   desaturation that deepens as total health drops
-- Every effect has a unique name, is tweened in and out and removed by clear().

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local HealthView = require(ReplicatedStorage.Client.HealthView)
local Theme = require(ReplicatedStorage.Client.Theme)

local ScreenEffects = {}

local LOW_HP_FRACTION = 0.45
local FADE = TweenInfo.new(0.8, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local PULSE = TweenInfo.new(0.9, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true)

local painBlur: BlurEffect? = nil
local painGrade: ColorCorrectionEffect? = nil
local lowHpGrade: ColorCorrectionEffect? = nil
local vignette: Frame? = nil
local edges: { Frame } = {}
local pulses: { Tween } = {}
local bleeding = false

local function fresh(className: string, name: string): Instance
	local old = Lighting:FindFirstChild(name)
	if old then
		old:Destroy()
	end
	local inst = Instance.new(className)
	inst.Name = name
	inst.Parent = Lighting
	return inst
end

function ScreenEffects.mount(gui: ScreenGui)
	local blur = fresh("BlurEffect", "GreylinePainBlur") :: BlurEffect
	blur.Size = 0
	painBlur = blur
	local pain = fresh("ColorCorrectionEffect", "GreylinePainGrade") :: ColorCorrectionEffect
	pain.Saturation = 0
	painGrade = pain
	local low = fresh("ColorCorrectionEffect", "GreylineLowHealthGrade") :: ColorCorrectionEffect
	low.Saturation = 0
	lowHpGrade = low

	-- Four edge strips with gradients make a soft border (no image assets).
	local frame = Theme.make("Frame", {
		Name = "GreylineBleedVignette",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Visible = false,
		Parent = gui,
	}) :: Frame
	local function edge(position: UDim2, size: UDim2, rotation: number)
		local e = Theme.make("Frame", {
			Position = position,
			Size = size,
			BackgroundColor3 = Color3.fromRGB(120, 0, 0),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			Parent = frame,
		}) :: Frame
		Theme.make("UIGradient", {
			Rotation = rotation,
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0),
				NumberSequenceKeypoint.new(1, 1),
			}),
			Parent = e,
		})
		table.insert(edges, e)
	end
	edge(UDim2.fromScale(0, 0), UDim2.fromScale(1, 0.22), 90)
	edge(UDim2.fromScale(0, 0.78), UDim2.fromScale(1, 0.22), 270)
	edge(UDim2.fromScale(0, 0), UDim2.fromScale(0.16, 1), 0)
	edge(UDim2.fromScale(0.84, 0), UDim2.fromScale(0.16, 1), 180)
	vignette = frame
end

local function setBleeding(on: boolean)
	if on == bleeding then
		return
	end
	bleeding = on
	for _, t in pulses do
		t:Cancel()
	end
	table.clear(pulses)
	local frame = vignette
	if frame == nil then
		return
	end
	if on then
		frame.Visible = true
		for _, e in edges do
			e.BackgroundTransparency = 0.85
			local t = TweenService:Create(e, PULSE, { BackgroundTransparency = 0.35 })
			t:Play()
			table.insert(pulses, t)
		end
	else
		for _, e in edges do
			local t = TweenService:Create(e, FADE, { BackgroundTransparency = 1 })
			t:Play()
			table.insert(pulses, t)
		end
		task.delay(0.9, function()
			local v = vignette
			if v ~= nil and not bleeding then
				v.Visible = false
			end
		end)
	end
end

function ScreenEffects.setHealth(snap: HealthView.Snapshot)
	if snap.dead then
		ScreenEffects.reset()
		return
	end
	local f = HealthView.flags(snap)
	local blur, pain, low = painBlur, painGrade, lowHpGrade
	if blur ~= nil then
		TweenService:Create(blur, FADE, { Size = if f.pain then 3 else 0 }):Play()
	end
	if pain ~= nil then
		TweenService:Create(pain, FADE, { Saturation = if f.pain then -0.25 else 0 }):Play()
	end
	if low ~= nil then
		local hp, max = HealthView.total(snap)
		local fraction = if max > 0 then hp / max else 1
		local sat = if fraction < LOW_HP_FRACTION then -0.6 * (1 - fraction / LOW_HP_FRACTION) else 0
		TweenService:Create(low, FADE, { Saturation = sat }):Play()
	end
	setBleeding(f.heavyBleed)
end

-- Back to a clean screen without removing the effect objects.
function ScreenEffects.reset()
	setBleeding(false)
	local blur, pain, low = painBlur, painGrade, lowHpGrade
	if blur ~= nil then
		blur.Size = 0
	end
	if pain ~= nil then
		pain.Saturation = 0
	end
	if low ~= nil then
		low.Saturation = 0
	end
end

-- Remove everything this module created.
function ScreenEffects.destroy()
	for _, t in pulses do
		t:Cancel()
	end
	table.clear(pulses)
	bleeding = false
	local blur, pain, low, frame = painBlur, painGrade, lowHpGrade, vignette
	if blur ~= nil then
		blur:Destroy()
	end
	if pain ~= nil then
		pain:Destroy()
	end
	if low ~= nil then
		low:Destroy()
	end
	if frame ~= nil then
		frame:Destroy()
	end
	painBlur, painGrade, lowHpGrade, vignette = nil, nil, nil, nil
	table.clear(edges)
end

return ScreenEffects
