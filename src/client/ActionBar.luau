--!strict
-- Progress bar for timed actions the server runs (using meds, eating, loading
-- or unloading a magazine). Driven only by the ActionProgress event.
-- Backspace cancels (sends CancelAction); the place scripts bind the key.

local TweenService = game:GetService("TweenService")

local Theme = require(script.Parent.Theme)

local ActionBar = {}

ActionBar.CANCEL_KEY = Enum.KeyCode.Backspace
local DEFAULT_HINT = "BACKSPACE  cancel"

local frame: Frame? = nil
local fill: Frame? = nil
local label: TextLabel? = nil
local hintLabel: TextLabel? = nil
local tween: Tween? = nil
local active = false

function ActionBar.mount(parent: Instance)
	local f = Theme.make("Frame", {
		Name = "ActionProgress",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.68),
		Size = UDim2.fromOffset(260, 5),
		BackgroundColor3 = Theme.Colors.CellLine,
		BorderSizePixel = 0,
		Visible = false,
		ZIndex = 40,
		Parent = parent,
	}) :: Frame
	fill = Theme.make("Frame", {
		Name = "Fill",
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = Theme.Colors.Accent,
		BorderSizePixel = 0,
		ZIndex = 41,
		Parent = f,
	}) :: Frame
	label = Theme.label("", 14, {
		Position = UDim2.fromOffset(0, -22),
		Size = UDim2.new(1, 0, 0, 18),
		TextXAlignment = Enum.TextXAlignment.Center,
		ZIndex = 41,
		Parent = f,
	})
	local hint = Theme.label(DEFAULT_HINT, 11, {
		Position = UDim2.fromOffset(0, 9),
		Size = UDim2.new(1, 0, 0, 14),
		TextXAlignment = Enum.TextXAlignment.Center,
		TextColor3 = Theme.Colors.TextDim,
		FontFace = Theme.Mono,
		ZIndex = 41,
		Parent = f,
	})
	hint.TextTransparency = 0.2
	hintLabel = hint
	frame = f
end

-- (label, seconds) starts the bar; nil label hides it. `hint` replaces the
-- cancel hint under the bar for this action.
function ActionBar.set(text: string?, seconds: number?, hint: string?)
	local f, fl, lb = frame, fill, label
	if f == nil or fl == nil or lb == nil then
		return
	end
	local running = tween
	if running ~= nil then
		running:Cancel()
		tween = nil
	end
	if text == nil then
		active = false
		f.Visible = false
		return
	end
	active = true
	lb.Text = string.upper(text)
	local h = hintLabel
	if h ~= nil then
		h.Text = hint or DEFAULT_HINT
	end
	fl.Size = UDim2.fromScale(0, 1)
	f.Visible = true
	local t = TweenService:Create(
		fl,
		TweenInfo.new(math.max(0.05, seconds or 1), Enum.EasingStyle.Linear),
		{ Size = UDim2.fromScale(1, 1) }
	)
	t:Play()
	tween = t
end

function ActionBar.isActive(): boolean
	return active
end

return ActionBar
