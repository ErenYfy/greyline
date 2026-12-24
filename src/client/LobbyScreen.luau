--!strict
-- Draws the lobby (Raid/LobbyLayout) and sends what is clicked.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")

local GunsmithScreen = require("./GunsmithScreen")
local HideoutScreen = require("./HideoutScreen")
local Input = require("./Input")
local InsuranceScreen = require("./InsuranceScreen")
local InventoryClient = require("./InventoryClient")
local InventoryScreen = require("./InventoryScreen")
local LobbyLayout = require(ReplicatedStorage.Shared.Raid.LobbyLayout)
local MarketScreen = require("./MarketScreen")
local Net = require(ReplicatedStorage.Shared.Net)
local ProgressClient = require("./ProgressClient")
local QuestScreen = require("./QuestScreen")
local Quests = require(ReplicatedStorage.Shared.Progress.Quests)
local Sheet = require(ReplicatedStorage.Shared.Menu.Sheet)
local SheetView = require("./SheetView")
local TraderScreen = require("./TraderScreen")
local UniformScreen = require("./UniformScreen")
local Widgets = require(ReplicatedStorage.Shared.Menu.Widgets)

local LobbyScreen = {}

local NOTICE = 4 -- seconds

local view: LobbyLayout.View? = nil
local notice: string? = nil
local noticeUntil = 0
local late = false -- which of the two times of day the leader picked

type Page = {
	solve: (width: number, height: number) -> Sheet.Sheet?, -- nil closes it
	click: (action: Sheet.Action) -> boolean?, -- false closes it
	open: (() -> string?)?, -- why it can't open now
	close: (() -> ())?,
	grab: (() -> ())?, -- a click on nothing
}

-- A button with the action "back" is taken care of here.
local PAGES: { [string]: Page } = {
	guns = GunsmithScreen,
	hideout = HideoutScreen,
	insurance = InsuranceScreen,
	market = MarketScreen,
	quests = QuestScreen,
	traders = TraderScreen,
	uniform = UniformScreen,
} :: any
local page: string? = nil

local function questsReady(): number
	local progress, ready = ProgressClient.get(), 0
	if progress then
		for _, quest in Quests.running(progress) do
			ready += if Quests.status(progress, quest) == "ready" then 1 else 0
		end
	end
	return ready
end

local function notes(): { [string]: string }
	local done, waiting, rooms = questsReady(), InsuranceScreen.waiting(), HideoutScreen.waiting()
	return {
		quests = if done > 0 then `{done} done` else nil,
		hideout = if rooms > 0 then `{rooms} ready` else nil,
		insurance = if waiting > 0 then `{waiting} here` else nil,
	} :: any
end

local function leave()
	local close = if page then PAGES[page].close else nil
	page = nil
	if close then
		close()
	end
end

local function visit(name: string)
	local open = PAGES[name].open
	local why = if open then open() else nil
	if why then
		notice, noticeUntil = why, os.clock() + NOTICE
	else
		page = name
	end
end

-- The names at the top of the stash. "raid" is the lobby itself.
local TABS: { Widgets.Tab } = {
	{ text = "RAID", action = { name = "tab", arg = "raid" } },
	{ text = "STASH" },
	{ text = "TRADERS", action = { name = "tab", arg = "traders" } },
	{ text = "GUNSMITH", action = { name = "tab", arg = "guns" } },
	{ text = "QUESTS", action = { name = "tab", arg = "quests" } },
	{ text = "HIDEOUT", action = { name = "tab", arg = "hideout" } },
}

function LobbyScreen.start()
	InventoryScreen.pages(TABS, 2, function(name)
		leave()
		if PAGES[name] then
			visit(name)
		end
	end)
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
			local grab = if page then PAGES[page].grab else nil
			if grab then
				grab()
			end
			return
		elseif page then
			if action.name == "back" or PAGES[page].click(action) == false then
				leave()
			end
		elseif PAGES[action.name] then
			visit(action.name)
		elseif action.name == "late" then
			late = action.arg
		elseif action.name == "stash" then
			InventoryScreen.open()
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
			leave()
		end
		local shown = if page then PAGES[page].solve(size.X, size.Y) else nil
		if shown == nil then
			leave()
		end
		local progress = ProgressClient.get()
		sheet = if shown
			then shown
			else LobbyLayout.solve(view, {
				width = size.X,
				height = size.Y,
				now = workspace:GetServerTimeNow(),
				loaded = InventoryClient.person() ~= nil,
				notice = if os.clock() < noticeUntil then notice else nil,
				xp = progress and progress.xp,
				notes = notes(),
				late = late,
			})
		local at = UserInputService:GetMouseLocation()
		local _, hover = Sheet.at(sheet, at.X, at.Y)
		screen:draw(sheet, if Input.inMenu() then nil else hover)
	end)
end

return LobbyScreen
