--!strict
-- Client-only post effects driven by the HealthState snapshot:
--   pain         slight blur and desaturation
--   heavy bleed  red vignette that pulses
--   low health   desaturation that deepens as total health drops (-0.8 at 20%)
--                plus a soft dark edge vignette when badly hurt
--   suppression  short desaturation pulse with slight blur (suppress())
-- Every effect has a unique name, is tweened in and out and removed by clear().

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local HealthView = require(ReplicatedStorage.Client.HealthView)
local Theme = require(ReplicatedStorage.Client.Theme)

local ScreenEffects = {}

local LOW_HP_FRACTION = 0.45 -- desaturation starts here
local CRITICAL_FRACTION = 0.2 -- full low-health grade from here down
local LOW_HP_SATURATION = -0.8
local DARK_START_FRACTION = 0.35 -- dark vignette fades in below this
local DARK_MIN_TRANSPARENCY = 0.25 -- darkest the edges get
local SUPPRESS_SATURATION = -0.5
local SUPPRESS_BLUR = 2
local SUPPRESS_IN = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local SUPPRESS_OUT = TweenInfo.new(1.38, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
local FADE = TweenInfo.new(0.8, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local PULSE = TweenInfo.new(0.9, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true)

local painBlur: BlurEffect? = nil
local painGrade: ColorCorrectionEffect? = nil
local lowHpGrade: ColorCorrectionEffect? = nil
local suppressGrade: ColorCorrectionEffect? = nil
local suppressBlur: BlurEffect? = nil
local suppressTweens: { Tween } = {}
local suppressSerial = 0
local vignette: Frame? = nil
local edges: { Frame } = {}
local darkVignette: Frame? = nil
local darkEdges: { Frame } = {}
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
	local sGrade = fresh("ColorCorrectionEffect", "GreylineSuppressGrade") :: ColorCorrectionEffect
	sGrade.Saturation = 0
	suppressGrade = sGrade
	local sBlur = fresh("BlurEffect", "GreylineSuppressBlur") :: BlurEffect
	sBlur.Size = 0
	suppressBlur = sBlur

	-- Four edge strips with gradients make a soft border (no image assets).
	local function border(name: string, color: Color3, depth: number, into: { Frame }): Frame
		local old = gui:FindFirstChild(name)
		if old then
			old:Destroy()
		end
		table.clear(into)
		local frame = Theme.make("Frame", {
			Name = name,
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Visible = false,
			Parent = gui,
		}) :: Frame
		local function edge(position: UDim2, size: UDim2, rotation: number)
			local e = Theme.make("Frame", {
				Position = position,
				Size = size,
				BackgroundColor3 = color,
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
			table.insert(into, e)
		end
		local side = depth * 0.72
		edge(UDim2.fromScale(0, 0), UDim2.fromScale(1, depth), 90)
		edge(UDim2.fromScale(0, 1 - depth), UDim2.fromScale(1, depth), 270)
		edge(UDim2.fromScale(0, 0), UDim2.fromScale(side, 1), 0)
		edge(UDim2.fromScale(1 - side, 0), UDim2.fromScale(side, 1), 180)
		return frame
	end
	-- The dark border sits under the red bleed border.
	darkVignette = border("GreylineHurtVignette", Color3.fromRGB(0, 0, 0), 0.3, darkEdges)
	vignette = border("GreylineBleedVignette", Color3.fromRGB(120, 0, 0), 0.22, edges)
end

-- 0 = clean, 1 = full low-health grade (reached at CRITICAL_FRACTION).
local function hurtLevel(fraction: number): number
	if fraction >= LOW_HP_FRACTION then
		return 0
	end
	return math.clamp((LOW_HP_FRACTION - fraction) / (LOW_HP_FRACTION - CRITICAL_FRACTION), 0, 1)
end

local function setDarkVignette(fraction: number, instant: boolean)
	local frame = darkVignette
	if frame == nil then
		return
	end
	local level = if fraction < DARK_START_FRACTION
		then math.clamp((DARK_START_FRACTION - fraction) / (DARK_START_FRACTION - CRITICAL_FRACTION), 0, 1)
		else 0
	local target = 1 - level * (1 - DARK_MIN_TRANSPARENCY)
	if level > 0 then
		frame.Visible = true
	end
	for _, e in darkEdges do
		if instant then
			e.BackgroundTransparency = target
		else
			TweenService:Create(e, FADE, { BackgroundTransparency = target }):Play()
		end
	end
	if level <= 0 then
		if instant then
			frame.Visible = false
		else
			task.delay(0.9, function()
				local v = darkVignette
				if v ~= nil and #darkEdges > 0 and darkEdges[1].BackgroundTransparency >= 0.999 then
					v.Visible = false
				end
			end)
		end
	end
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
		TweenService:Create(low, FADE, { Saturation = LOW_HP_SATURATION * hurtLevel(fraction) }):Play()
		setDarkVignette(fraction, false)
	end
	setBleeding(f.heavyBleed)
end

local function cancelSuppress()
	suppressSerial += 1
	for _, t in suppressTweens do
		t:Cancel()
	end
	table.clear(suppressTweens)
end

-- Near miss: 1.5 s pulse of desaturation with slight blur. Repeated calls
-- restart the pulse instead of stacking.
function ScreenEffects.suppress()
	local grade, blur = suppressGrade, suppressBlur
	if grade == nil or blur == nil then
		return
	end
	cancelSuppress()
	local serial = suppressSerial
	local inGrade = TweenService:Create(grade, SUPPRESS_IN, { Saturation = SUPPRESS_SATURATION })
	local inBlur = TweenService:Create(blur, SUPPRESS_IN, { Size = SUPPRESS_BLUR })
	table.insert(suppressTweens, inGrade)
	table.insert(suppressTweens, inBlur)
	inGrade:Play()
	inBlur:Play()
	task.delay(SUPPRESS_IN.Time, function()
		if serial ~= suppressSerial then
			return
		end
		local g, b = suppressGrade, suppressBlur
		if g == nil or b == nil then
			return
		end
		local outGrade = TweenService:Create(g, SUPPRESS_OUT, { Saturation = 0 })
		local outBlur = TweenService:Create(b, SUPPRESS_OUT, { Size = 0 })
		table.insert(suppressTweens, outGrade)
		table.insert(suppressTweens, outBlur)
		outGrade:Play()
		outBlur:Play()
	end)
end

-- Back to a clean screen without removing the effect objects.
function ScreenEffects.reset()
	setBleeding(false)
	cancelSuppress()
	setDarkVignette(1, true)
	local sGrade, sBlur = suppressGrade, suppressBlur
	if sGrade ~= nil then
		sGrade.Saturation = 0
	end
	if sBlur ~= nil then
		sBlur.Size = 0
	end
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
	cancelSuppress()
	local sGrade, sBlur, dark = suppressGrade, suppressBlur, darkVignette
	if sGrade ~= nil then
		sGrade:Destroy()
	end
	if sBlur ~= nil then
		sBlur:Destroy()
	end
	if dark ~= nil then
		dark:Destroy()
	end
	suppressGrade, suppressBlur, darkVignette = nil, nil, nil
	table.clear(darkEdges)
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
