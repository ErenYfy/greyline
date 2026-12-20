--!strict
-- Studio-only: a small line in the top-left corner saying which hold tuning
-- text is live (HoldTune), so screenshots show what they were taken with.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HoldTune = require(ReplicatedStorage.Shared.HoldTune)

local HoldTuneLabel = {}

function HoldTuneLabel.start()
	if not HoldTune.enabled then
		return
	end
	local gui = Instance.new("ScreenGui")
	gui.Name = "HoldTune"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 1000
	local label = Instance.new("TextLabel")
	label.Position = UDim2.fromOffset(110, 4)
	label.Size = UDim2.new(1, -120, 0, 30)
	label.BackgroundTransparency = 1
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextStrokeTransparency = 0
	label.Font = Enum.Font.Code
	label.TextSize = 11
	label.TextWrapped = true
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextYAlignment = Enum.TextYAlignment.Top
	label.Parent = gui
	local function show()
		local status = ReplicatedStorage:GetAttribute("HoldTuneStatus")
		local text = ReplicatedStorage:GetAttribute(HoldTune.ATTRIBUTE)
		label.Text =
			`tune v{HoldTune.version} [{if typeof(status) == "string" then status else "-"}] {if typeof(text)
					== "string"
				then text
				else ""}`
	end
	ReplicatedStorage:GetAttributeChangedSignal("HoldTuneStatus"):Connect(show)
	ReplicatedStorage:GetAttributeChangedSignal(HoldTune.ATTRIBUTE):Connect(function()
		task.defer(show)
	end)
	show()
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
end

return HoldTuneLabel
