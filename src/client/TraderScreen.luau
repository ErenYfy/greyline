--!strict
-- Draws the traders (Traders/TraderLayout) and sends the deals. Prices shown
-- here come from the same code the server uses; the server still decides.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Deals = require(ReplicatedStorage.Shared.Traders.Deals)
local Input = require("./Input")
local InventoryClient = require("./InventoryClient")
local Items = require(ReplicatedStorage.Shared.Items)
local Net = require(ReplicatedStorage.Shared.Net)
local ProgressClient = require("./ProgressClient")
local Sheet = require(ReplicatedStorage.Shared.Menu.Sheet)
local SheetView = require("./SheetView")
local TraderLayout = require(ReplicatedStorage.Shared.Traders.TraderLayout)
local Traders = require(ReplicatedStorage.Shared.Traders)

local TraderScreen = {}

local NOTICE = 3 -- seconds
local SCROLL_STEP = 90

local gui: ScreenGui
local open = false
local sheet: Sheet.Sheet = {}
local records: { [string]: Deals.Record } = {}
local clock = 0 -- the server's time minus ours
local trader = Traders.list[1].id
local filter: string? = nil
local pick: string? = nil
local count = 1
local onTable: { string } = {}
local scroll = { shelf = 0, stash = 0 }
local areas: TraderLayout.Areas? = nil
local notice: string? = nil
local noticeUntil = 0

local function stash(): Items.Item?
	for _, root in InventoryClient.roots() do
		if string.sub(root.id, 1, 6) == "@stash" then
			return root
		end
	end
	return nil
end

local function clear()
	pick, count, notice = nil, 1, nil
	table.clear(onTable)
end

function TraderScreen.open()
	if open or stash() == nil then
		return
	end
	open = true
	sheet = {} -- the click that opened this must not hit anything here
	clear()
	scroll.shelf, scroll.stash = 0, 0
	gui.Enabled = true
	Input.setMenu(true)
	Net.event("TraderAsk"):FireServer("look")
end

local function hide()
	open = false
	gui.Enabled = false
end

function TraderScreen.close()
	if open then
		hide()
		-- Later, so the same click doesn't also press something in the lobby.
		task.defer(Input.setMenu, false)
	end
end

local actions: { [string]: (arg: any) -> () } = {
	close = function()
		TraderScreen.close()
	end,
	trader = function(id: string)
		trader, filter = id, nil
		clear()
		scroll.shelf = 0
	end,
	filter = function(kind: string?)
		filter = kind
		scroll.shelf = 0
	end,
	pick = function(id: string)
		clear()
		local offer = Traders.offer(trader, id)
		if offer then
			pick = id
			local first = TraderLayout.steps(offer)
			count = math.max(1, math.min(first, Deals.left(records[trader], offer, os.time() + clock)))
		end
	end,
	table = function(uid: string)
		pick, notice = nil, nil
		local at = table.find(onTable, uid)
		if at then
			table.remove(onTable, at)
		elseif #onTable < Deals.MOST_SOLD then
			table.insert(onTable, uid)
		end
	end,
	count = function(new: number)
		count = new
	end,
	buy = function()
		Net.event("TraderAsk"):FireServer("buy", trader, pick, count)
	end,
	sell = function()
		Net.event("TraderAsk"):FireServer("sell", trader, onTable)
	end,
}

-- Forgets things that are no longer in the stash.
local function tidy(root: Items.Item)
	local there: { [string]: boolean } = {}
	local grids: { { { item: Items.Item } } } = (root.grids or {}) :: any
	for _, placed in grids[1] or {} do
		there[placed.item.uid] = true
	end
	for i = #onTable, 1, -1 do
		if not there[onTable[i]] then
			table.remove(onTable, i)
		end
	end
end

function TraderScreen.start()
	gui = Instance.new("ScreenGui")
	gui.Name = "Traders"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 10
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Global
	gui.Enabled = false
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	local screen = SheetView.new(gui)

	Net.event("TraderState").OnClientEvent:Connect(function(new: { [string]: Deals.Record }, now: number)
		records = new
		clock = now - os.time()
	end)
	Net.event("TraderNo").OnClientEvent:Connect(function(why: string)
		notice, noticeUntil = TraderLayout.why(why), os.clock() + NOTICE
	end)
	InventoryClient.onChanged(function()
		local root = stash()
		if root then
			tidy(root)
		end
	end)
	-- That key opens the gear screen, which takes over as the open menu.
	Input.onPressed("inventory", hide)
	UserInputService.InputBegan:Connect(function(input, processed)
		local press = input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		if not open or not press or processed then
			return
		end
		local at = UserInputService:GetMouseLocation()
		local action = Sheet.at(sheet, at.X, at.Y)
		if action then
			actions[action.name](action.arg)
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		local now = areas
		if not open or now == nil or input.UserInputType ~= Enum.UserInputType.MouseWheel then
			return
		end
		local x = UserInputService:GetMouseLocation().X
		local move = -input.Position.Z * SCROLL_STEP
		if x < now.shelf.x + now.shelf.w then
			scroll.shelf = math.clamp(scroll.shelf + move, 0, now.shelf.most)
		elseif x >= now.stash.x then
			scroll.stash = math.clamp(scroll.stash + move, 0, now.stash.most)
		end
	end)
	RunService.RenderStepped:Connect(function()
		if not open then
			return
		end
		local root = stash()
		if root == nil then
			TraderScreen.close()
			return
		end
		local size = gui.AbsoluteSize
		sheet, areas = TraderLayout.solve({
			width = size.X,
			height = size.Y,
			now = os.time() + clock,
			stash = root,
			records = records,
			progress = ProgressClient.get(),
			trader = trader,
			filter = filter,
			pick = pick,
			count = count,
			table = onTable,
			shelfScroll = scroll.shelf,
			stashScroll = scroll.stash,
			notice = if os.clock() < noticeUntil then notice else nil,
		})
		local at = UserInputService:GetMouseLocation()
		local _, hover = Sheet.at(sheet, at.X, at.Y)
		screen:draw(sheet, hover)
	end)
end

return TraderScreen
