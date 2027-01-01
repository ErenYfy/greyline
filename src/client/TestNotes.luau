--!strict
-- The tester's half of the notes of the private test place (Shared/Notes): errors
-- on this computer, what didn't load, how fast it runs, how long loading took,
-- and F8 for "something is wrong here". Without the attribute TestNotes on
-- Workspace none of it exists.
local ContentProvider = game:GetService("ContentProvider")
local LogService = game:GetService("LogService")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Stats = game:GetService("Stats")
local UserInputService = game:GetService("UserInputService")

local Compass = require(ReplicatedStorage.Shared.Raid.Compass)
local Input = require("./Input")
local Net = require(ReplicatedStorage.Shared.Net)
local Notes = require(ReplicatedStorage.Shared.Notes)
local Own = require("./Own")

local TestNotes = {}

local KEY = Enum.KeyCode.F8
local SEND = 5 -- seconds between two messages to the server
local MINUTE = 60
local WAITING = 200 -- lines that wait to be sent, at most
local AGAIN = 1 -- seconds until the key counts again
local THANKS = 2.5

local HINT = "TEST   F8: something is wrong here"
local NOTED = "Noted with place and time. Thank you"

local waiting: { { string } } = {}
local seen: { [string]: number } = {}

local function add(kind: string, text: string)
	text = Notes.short(text)
	-- An error in every frame says it ten times, not a thousand.
	local key = `{kind}|{text}`
	seen[key] = (seen[key] or 0) + 1
	if (kind == "wrong" or kind == "speed" or seen[key] <= 10) and #waiting < WAITING then
		table.insert(waiting, { kind, text })
	end
end

local function send()
	if #waiting == 0 then
		return
	end
	local batch = {}
	for _ = 1, math.min(Notes.BATCH, #waiting) do
		table.insert(batch, table.remove(waiting, 1) :: { string })
	end
	Net.event("TestNote"):FireServer(batch)
end

local function label(): TextLabel
	local gui = Own.screen("TestNotes", 90)
	local text = Instance.new("TextLabel")
	text.AnchorPoint = Vector2.new(1, 0)
	text.Position = UDim2.new(1, -12, 0, 8)
	text.Size = UDim2.fromOffset(360, 18)
	text.BackgroundTransparency = 1
	text.TextXAlignment = Enum.TextXAlignment.Right
	text.Font = Enum.Font.Gotham
	text.TextSize = 13
	text.TextColor3 = Color3.fromRGB(220, 220, 210)
	text.TextTransparency = 0.45
	text.TextStrokeTransparency = 0.8
	text.Text = HINT
	text.Parent = gui
	return text
end

function TestNotes.start()
	if workspace:GetAttribute(Notes.SWITCH) ~= true then
		return
	end
	local began = os.clock()
	LogService.MessageOut:Connect(function(text: string, kind: Enum.MessageType)
		if kind == Enum.MessageType.MessageError then
			add("error", text)
		elseif kind == Enum.MessageType.MessageWarning then
			add("warning", text)
		end
	end)
	-- Errors from before this line.
	for _, old in LogService:GetLogHistory() do
		if old.messageType == Enum.MessageType.MessageError then
			add("error", old.message)
		end
	end
	pcall(function()
		(ContentProvider :: any).AssetFetchFailed:Connect(function(id: any)
			add("missing", tostring(id))
		end)
	end)

	local frames: { number } = {}
	local inFront = true
	UserInputService.WindowFocused:Connect(function()
		inFront = true
	end)
	UserInputService.WindowFocusReleased:Connect(function()
		inFront = false
	end)
	RunService.RenderStepped:Connect(function(passed)
		-- In the background Roblox slows down by itself; that isn't ours.
		if inFront then
			table.insert(frames, passed)
		end
	end)
	local function speed(): string
		return Notes.speed(frames) or "no frames"
	end
	task.spawn(function()
		while true do
			task.wait(MINUTE)
			add("speed", `{speed()}, {math.floor(Stats:GetTotalMemoryUsageMb())} MB`)
			table.clear(frames)
		end
	end)

	local text, pressed = label(), 0
	local function note()
		local now = os.clock()
		if now - pressed < AGAIN then
			return
		end
		pressed = now
		local camera = workspace.CurrentCamera
		local ahead = if camera then camera.CFrame.LookVector else Vector3.zAxis
		local way = math.floor(Compass.bearing(ahead) + 0.5) % 360 -- as the compass shows it
		local up = math.floor(math.deg(math.asin(math.clamp(ahead.Y, -1, 1))) + 0.5)
		local page = if Input.inMenu() then ", in a menu" else ""
		add("wrong", `looks {way} degrees, {up} up{page}, {speed()}`)
		send()
		text.Text, text.TextTransparency = NOTED, 0
		task.delay(THANKS, function()
			if pressed == now then
				text.Text, text.TextTransparency = HINT, 0.45
			end
		end)
	end
	UserInputService.InputBegan:Connect(function(input)
		if input.KeyCode == KEY then
			note()
		end
	end)

	task.spawn(function()
		while ReplicatedFirst:GetAttribute("Ready") ~= true do
			ReplicatedFirst:GetAttributeChangedSignal("Ready"):Wait()
		end
		add("waiting", string.format("everything loaded %.1f s after the scripts began", os.clock() - began))
		local camera = workspace.CurrentCamera
		if camera then
			local size = camera.ViewportSize
			add("screen", string.format("%.0f x %.0f, %s", size.X, size.Y, Input.device()))
		end
	end)
	task.spawn(function()
		while true do
			task.wait(SEND)
			send()
		end
	end)
end

return TestNotes
