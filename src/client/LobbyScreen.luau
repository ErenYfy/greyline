--!strict
-- Draws the lobby (Raid/LobbyLayout) and sends what is clicked.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")

local GunsmithScreen = require("./GunsmithScreen")
local Input = require("./Input")
local InventoryClient = require("./InventoryClient")
local InventoryScreen = require("./InventoryScreen")
local LobbyLayout = require(ReplicatedStorage.Shared.Raid.LobbyLayout)
local Net = require(ReplicatedStorage.Shared.Net)
local ProgressClient = require("./ProgressClient")
local QuestScreen = require("./QuestScreen")
local Quests = require(ReplicatedStorage.Shared.Progress.Quests)
local Sheet = require(ReplicatedStorage.Shared.Menu.Sheet)
local SheetView = require("./SheetView")
local UniformScreen = require("./UniformScreen")

local LobbyScreen = {}

local NOTICE = 4 -- seconds

local view: LobbyLayout.View? = nil
local notice: string? = nil
local noticeUntil = 0
type Page = "lobby" | "quests" | "guns"
local page: Page = "lobby"

local function questsReady(): number
	local progress, ready = ProgressClient.get(), 0
	if progress then
		for _, quest in Quests.running(progress) do
			ready += if Quests.status(progress, quest) == "ready" then 1 else 0
		end
	end
	return ready
end

function LobbyScreen.start()
	local gui = Instance.new("ScreenGui")
	gui.Name = "Lobby"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	for _, kind in { Enum.CoreGuiType.Backpack, Enum.CoreGuiType.Health, Enum.CoreGuiType.EmotesMenu } do
		StarterGui:SetCoreGuiEnabled(kind, false)
	end
	local screen = SheetView.new(gui)
	local sheet: Sheet.Sheet = {}

	Net.event("LobbyState").OnClientEvent:Connect(function(new: LobbyLayout.View)
		view = new
	end)
	Net.event("LobbyNo").OnClientEvent:Connect(function(why: string)
		notice, noticeUntil = why, os.clock() + NOTICE
	end)
	UserInputService.InputBegan:Connect(function(input, processed)
		local press = input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		if not press or processed or Input.inMenu() then
			return
		end
		local at = UserInputService:GetMouseLocation()
		local action = Sheet.at(sheet, at.X, at.Y)
		if action == nil then
			if page == "guns" then
				GunsmithScreen.grab()
			end
			return
		elseif page == "guns" then
			page = if GunsmithScreen.click(action) then "guns" else "lobby"
		elseif page == "quests" then
			page = if QuestScreen.click(action) then "quests" else "lobby"
		elseif action.name == "quests" then
			page = "quests"
		elseif action.name == "guns" then
			page = if GunsmithScreen.open() then "guns" else "lobby"
			if page == "lobby" then
				notice, noticeUntil = "You have no gun to build on", os.clock() + NOTICE
			end
		elseif action.name == "stash" then
			InventoryScreen.open()
		elseif action.name == "uniform" then
			UniformScreen.open()
		else
			Net.event("LobbyAsk"):FireServer(action.name, action.arg)
		end
	end)
	RunService.RenderStepped:Connect(function()
		-- The gear screen hides the mouse for the raid; here it always stays.
		UserInputService.MouseIconEnabled = true
		local size = gui.AbsoluteSize
		-- Leaving for the raid closes everything else.
		local leaving = view and view.queue and view.queue.going
		if leaving then
			page = "lobby"
		end
		local guns = if page == "guns" then GunsmithScreen.solve(size.X, size.Y) else nil
		if guns == nil then
			GunsmithScreen.close()
			if page == "guns" then
				page = "lobby"
			end
		end
		local progress = ProgressClient.get()
		sheet = if guns
			then guns
			elseif page == "quests" then QuestScreen.solve(size.X, size.Y)
			else LobbyLayout.solve(view, {
				width = size.X,
				height = size.Y,
				now = workspace:GetServerTimeNow(),
				loaded = InventoryClient.person() ~= nil,
				notice = if os.clock() < noticeUntil then notice else nil,
				xp = progress and progress.xp,
				questsReady = questsReady(),
			})
		local at = UserInputService:GetMouseLocation()
		local _, hover = Sheet.at(sheet, at.X, at.Y)
		screen:draw(sheet, if Input.inMenu() then nil else hover)
	end)
end

return LobbyScreen
