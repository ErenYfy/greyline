--!strict
-- Draws the lobby (Raid/LobbyLayout) and sends what is clicked.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")

local Input = require("./Input")
local InventoryClient = require("./InventoryClient")
local InventoryScreen = require("./InventoryScreen")
local LobbyLayout = require(ReplicatedStorage.Shared.Raid.LobbyLayout)
local Net = require(ReplicatedStorage.Shared.Net)
local Sheet = require(ReplicatedStorage.Shared.Menu.Sheet)
local SheetView = require("./SheetView")
local TraderScreen = require("./TraderScreen")

local LobbyScreen = {}

local NOTICE = 4 -- seconds

local view: LobbyLayout.View? = nil
local notice: string? = nil
local noticeUntil = 0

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
			return
		elseif action.name == "stash" then
			InventoryScreen.open()
		elseif action.name == "traders" then
			TraderScreen.open()
		else
			Net.event("LobbyAsk"):FireServer(action.name, action.arg)
		end
	end)
	RunService.RenderStepped:Connect(function()
		-- The gear screen hides the mouse for the raid; here it always stays.
		UserInputService.MouseIconEnabled = true
		local size = gui.AbsoluteSize
		sheet = LobbyLayout.solve(view, {
			width = size.X,
			height = size.Y,
			now = workspace:GetServerTimeNow(),
			loaded = InventoryClient.person() ~= nil,
			notice = if os.clock() < noticeUntil then notice else nil,
		})
		local at = UserInputService:GetMouseLocation()
		local _, hover = Sheet.at(sheet, at.X, at.Y)
		screen:draw(sheet, if Input.inMenu() then nil else hover)
	end)
end

return LobbyScreen
