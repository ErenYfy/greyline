--!strict
-- Small notification line at the top of the screen.

local TweenService = game:GetService("TweenService")

local Theme = require(script.Parent.Theme)

local Toast = {}

local holder: Frame? = nil

function Toast.mount(parent: Instance)
	local frame = Theme.make("Frame", {
		Name = "Toasts",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 24),
		Size = UDim2.fromOffset(520, 200),
		BackgroundTransparency = 1,
		ZIndex = 50,
		Parent = parent,
	}) :: Frame
	Theme.make(
		"UIListLayout",
		{ Padding = UDim.new(0, 6), HorizontalAlignment = Enum.HorizontalAlignment.Center, Parent = frame }
	)
	holder = frame
end

function Toast.show(text: string, seconds: number?)
	local parent = holder
	if parent == nil then
		return
	end
	local label = Theme.label(text, 14, {
		Size = UDim2.fromOffset(0, 30),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 0.1,
		BackgroundColor3 = Theme.Colors.Panel,
		TextXAlignment = Enum.TextXAlignment.Center,
		ZIndex = 51,
		Parent = parent,
	})
	Theme.make("UIPadding", { PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12), Parent = label })
	Theme.stroke(label, Theme.Colors.Accent)
	task.delay(seconds or 4, function()
		local tween = TweenService:Create(
			label,
			TweenInfo.new(0.4),
			{ TextTransparency = 1, BackgroundTransparency = 1 }
		)
		tween:Play()
		tween.Completed:Wait()
		label:Destroy()
	end)
end

return Toast
