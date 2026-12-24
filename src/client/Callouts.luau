--!strict
-- The short list of things to call out: one key opens it, 1 to 8 say it, the
-- same key again shows the next page. Walking and looking go on as usual.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local CalloutLayout = require(ReplicatedStorage.Shared.Menu.CalloutLayout)
local Input = require("./Input")
local Net = require(ReplicatedStorage.Shared.Net)
local SheetView = require("./SheetView")
local Voices = require(ReplicatedStorage.Shared.Voices)

local Callouts = {}

local STAY = 6 -- seconds the list waits
local NUMBERS = { "One", "Two", "Three", "Four", "Five", "Six", "Seven", "Eight" }

local page = 0 -- 0 is closed
local closesAt = 0

local function close()
	if page > 0 then
		page = 0
		Input.grab(nil)
	end
end

local function pick(key: string): boolean
	local number = table.find(NUMBERS, key)
	local line = if number and page > 0 then Voices.PAGES[page][number] else nil
	if line == nil then
		return false
	end
	close()
	Net.event("Voice"):FireServer(line.id)
	return true
end

function Callouts.start()
	local gui = Instance.new("ScreenGui")
	gui.Name = "Callouts"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	local view = SheetView.new(gui)
	Input.onPressed("voice", function()
		page = if Voices.PAGES[page + 1] then page + 1 else 0
		closesAt = os.clock() + STAY
		Input.grab(if page > 0 then pick else nil)
	end)
	Net.event("HealthDied").OnClientEvent:Connect(close)
	RunService.RenderStepped:Connect(function()
		if page > 0 and (os.clock() > closesAt or Input.inMenu()) then
			close()
		end
		view:draw(CalloutLayout.solve(page, gui.AbsoluteSize.Y))
	end)
end

return Callouts
