--!strict
-- Minimal raid HUD. Nothing is on screen by default; information appears when
-- asked for (X: time and extracts, T: check magazine) or when it matters
-- (extracting, reloading, hurt).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Theme = require(ReplicatedStorage.Client.Theme)

local player = Players.LocalPlayer

export type ExtractInfo = { name: string, open: boolean, rule: string, position: Vector3 }
export type RaidInfo = { endsAt: number, extracts: { ExtractInfo }, extractSeconds: number }

local Hud = {}

local gui: ScreenGui
local infoPanel: Frame
local infoText: TextLabel
local magText: TextLabel
local extractBar: Frame
local extractFill: Frame
local extractLabel: TextLabel
local vignette: Frame
local resultFrame: Frame
local raidInfo: RaidInfo? = nil
local hideToken = 0

local RULE_TEXT: { [string]: string } = {
	always = "open",
	random = "open this raid",
	key = "needs key (later phase)",
	payment = "needs payment (later phase)",
	radio = "needs field radio (later phase)",
}

function Hud.mount(): ScreenGui
	gui = Theme.make("ScreenGui", {
		Name = "RaidHud",
		IgnoreGuiInset = true,
		ResetOnSpawn = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		Parent = player:WaitForChild("PlayerGui"),
	}) :: ScreenGui

	vignette = Theme.make("Frame", {
		Name = "Hurt",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.fromRGB(90, 0, 0),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Parent = gui,
	}) :: Frame
	Theme.make("UIGradient", {
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.5, 1),
			NumberSequenceKeypoint.new(1, 0),
		}),
		Parent = vignette,
	})

	infoPanel = Theme.make("Frame", {
		Name = "Info",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -28, 0, 28),
		Size = UDim2.fromOffset(320, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = Theme.Colors.Panel,
		BackgroundTransparency = 0.25,
		Visible = false,
		Parent = gui,
	}) :: Frame
	Theme.make("UIPadding", {
		PaddingTop = UDim.new(0, 10),
		PaddingBottom = UDim.new(0, 10),
		PaddingLeft = UDim.new(0, 12),
		PaddingRight = UDim.new(0, 12),
		Parent = infoPanel,
	})
	infoText = Theme.label("", 14, {
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		TextWrapped = true,
		RichText = true,
		TextYAlignment = Enum.TextYAlignment.Top,
		Parent = infoPanel,
	})

	magText = Theme.label("", 15, {
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -32, 1, -32),
		Size = UDim2.fromOffset(300, 20),
		TextXAlignment = Enum.TextXAlignment.Right,
		TextTransparency = 1,
		Parent = gui,
	})

	extractBar = Theme.make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.62),
		Size = UDim2.fromOffset(280, 4),
		BackgroundColor3 = Theme.Colors.CellLine,
		BorderSizePixel = 0,
		Visible = false,
		Parent = gui,
	}) :: Frame
	extractFill = Theme.make("Frame", {
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = Theme.Colors.Good,
		BorderSizePixel = 0,
		Parent = extractBar,
	}) :: Frame
	extractLabel = Theme.label("", 14, {
		Position = UDim2.fromOffset(0, -22),
		Size = UDim2.new(1, 0, 0, 18),
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = extractBar,
	})

	resultFrame = Theme.make("Frame", {
		Name = "Result",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Theme.Colors.Background,
		BackgroundTransparency = 0.05,
		Visible = false,
		ZIndex = 30,
		Parent = gui,
	}) :: Frame
	return gui
end

local function formatTime(seconds: number): string
	seconds = math.max(0, math.floor(seconds))
	return string.format("%02d:%02d", seconds // 60, seconds % 60)
end

function Hud.setRaidInfo(info: RaidInfo)
	raidInfo = info
end

-- X: time left and extract list, shown for a few seconds.
function Hud.showInfo()
	local info = raidInfo
	if info == nil then
		return
	end
	local lines = { `<b>TIME LEFT  {formatTime(info.endsAt - Workspace:GetServerTimeNow())}</b>`, "" }
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	for _, e in info.extracts do
		local distance = if root then ` · {math.floor((root.Position - e.position).Magnitude)} m` else ""
		local color = if e.open then "#8fbf8f" else "#8a887e"
		local status = if e.open
			then RULE_TEXT[e.rule] or "open"
			else (if e.rule == "random" then "closed this raid" else RULE_TEXT[e.rule] or "closed")
		table.insert(
			lines,
			`<font color="{color}">{string.upper(e.name)}</font>  <font color="#8a887e">{status}{if e.open
				then distance
				else ""}</font>`
		)
	end
	infoText.Text = table.concat(lines, "\n")
	infoPanel.Visible = true
	hideToken += 1
	local token = hideToken
	task.delay(6, function()
		if hideToken == token then
			infoPanel.Visible = false
		end
	end)
end

-- T or reload: describe the magazine instead of showing an exact count.
function Hud.showMag(loaded: number, magSize: number, reserve: number?, reloading: boolean?)
	local text: string
	if reloading then
		text = "Reloading..."
	elseif magSize <= 0 then
		text = "No weapon"
	else
		local f = loaded / magSize
		text = if loaded == 0
			then "Empty"
			elseif f >= 0.95 then "Full"
			elseif f >= 0.6 then "Nearly full"
			elseif f >= 0.35 then "About half"
			else "Nearly empty"
		if reserve ~= nil then
			text ..= if reserve > 0 then "  ·  spare rounds on you" else "  ·  no spare rounds"
		end
	end
	magText.Text = text
	magText.TextTransparency = 0
	TweenService:Create(
		magText,
		TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, 1.8),
		{ TextTransparency = 1 }
	):Play()
end

function Hud.setExtract(name: string?, fraction: number?)
	if name == nil or fraction == nil then
		extractBar.Visible = false
		return
	end
	extractBar.Visible = true
	extractLabel.Text = `EXTRACTING · {string.upper(name)}`
	extractFill.Size = UDim2.fromScale(fraction, 1)
end

function Hud.hurt(healthFraction: number)
	vignette.BackgroundTransparency = 0.35 + 0.65 * healthFraction
	TweenService:Create(
		vignette,
		TweenInfo.new(1.2),
		{ BackgroundTransparency = math.max(0.75, 0.45 + 0.55 * healthFraction) }
	):Play()
end

function Hud.showResult(result: string, detail: string?, onReturn: () -> ())
	for _, c in resultFrame:GetChildren() do
		c:Destroy()
	end
	local title = if result == "extracted"
		then "EXTRACTED"
		elseif result == "killed" then "KILLED IN ACTION"
		else "MISSING IN ACTION"
	local sub = if result == "extracted"
		then `You made it out at {detail or "the extract"}. Everything you carried is yours.`
		elseif result == "killed" then "Everything you carried is lost. Your secure container is safe."
		else "Time ran out. Everything you carried is lost. Your secure container is safe."
	Theme.label(title, 44, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.42),
		Size = UDim2.fromOffset(800, 56),
		FontFace = Theme.FontBold,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextColor3 = if result == "extracted" then Theme.Colors.Good else Theme.Colors.Bad,
		ZIndex = 31,
		Parent = resultFrame,
	})
	Theme.label(sub, 16, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(800, 24),
		TextXAlignment = Enum.TextXAlignment.Center,
		TextColor3 = Theme.Colors.TextDim,
		ZIndex = 31,
		Parent = resultFrame,
	})
	local button = Theme.make("TextButton", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.58),
		Size = UDim2.fromOffset(240, 46),
		BackgroundColor3 = Theme.Colors.Accent,
		Text = "RETURN TO HIDEOUT",
		TextSize = 16,
		FontFace = Theme.FontBold,
		TextColor3 = Theme.Colors.Background,
		Modal = true,
		ZIndex = 31,
		Parent = resultFrame,
	}) :: TextButton
	button.Activated:Connect(function()
		onReturn()
	end)
	resultFrame.Visible = true
	extractBar.Visible = false
end

return Hud
