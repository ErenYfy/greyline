--!strict
-- The short list of things to call out: one key opens it, 1 to 8 say it, the
-- same key again shows the next page. Walking and looking go on as usual. What
-- others nearby say is written above it.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local CalloutLayout = require(ReplicatedStorage.Shared.Menu.CalloutLayout)
local Chooser = require("./Chooser")
local Compass = require(ReplicatedStorage.Shared.Raid.Compass)
local Dusk = require("./Dusk")
local Input = require("./Input")
local Names = require(ReplicatedStorage.Shared.Raid.Names)
local Net = require(ReplicatedStorage.Shared.Net)
local Own = require("./Own")
local Rules = require(ReplicatedStorage.Shared.Callouts)
local SheetView = require("./SheetView")

local Callouts = {}

local STAY = 6 -- seconds the list waits
local NUMBERS = { "One", "Two", "Three", "Four", "Five", "Six", "Seven", "Eight" }

local page = 0 -- 0 is closed
local closesAt = 0
local said: { Rules.Said } = {}
local squad: { number } = {}

local function close()
	if page > 0 then
		page = 0
		Input.grab(nil)
	end
end

local function pick(key: string): boolean
	local number = table.find(NUMBERS, key)
	local line = if number and page > 0 then Rules.PAGES[page][number] else nil
	if line == nil then
		return false
	end
	close()
	Net.event("Callout"):FireServer(line.id)
	return true
end

-- A stranger's name stays unknown, but you can tell where it came from.
local function who(userId: number, position: Vector3): string
	local me = Players.LocalPlayer
	if userId == me.UserId then
		return "You"
	end
	local player = Players:GetPlayerByUserId(userId)
	if player and table.find(squad, userId) then
		return Names.of(player)
	end
	local camera = workspace.CurrentCamera
	local way = if camera then position - camera.CFrame.Position else Vector3.zero
	return `Someone, {Compass.wind(Compass.bearing(way))}`
end

function Callouts.start()
	local gui = Own.screen("Callouts")
	local view = SheetView.new(gui)
	Input.onPressed("callout", function()
		if Input.device() == "pad" then
			local lines = {} :: { Rules.Line }
			for _, each in Rules.PAGES do
				table.move(each, 1, #each, #lines + 1, lines)
			end
			local words = {}
			for i, line in lines do
				words[i] = line.text
			end
			Chooser.open(words, function(i)
				Net.event("Callout"):FireServer(lines[i].id)
			end)
			return
		end
		page = if Rules.PAGES[page + 1] then page + 1 else 0
		closesAt = os.clock() + STAY
		Input.grab(if page > 0 then pick else nil)
	end)
	Net.event("HealthDied").OnClientEvent:Connect(close)
	Net.event("RaidState").OnClientEvent:Connect(function(state: any)
		squad = state.squad
	end)
	Net.event("Callout").OnClientEvent:Connect(function(userId: number, id: string, position: Vector3)
		local line = Rules.line(id)
		if line then
			Rules.add(said, { who = who(userId, position), text = line.text, at = os.clock() })
		end
	end)
	RunService.RenderStepped:Connect(function()
		if page > 0 and (os.clock() > closesAt or Input.inMenu()) then
			close()
		end
		Rules.pass(said, os.clock())
		view:draw(Dusk.dim(CalloutLayout.solve(page, gui.AbsoluteSize.Y, said)))
	end)
end

return Callouts
