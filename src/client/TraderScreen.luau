--!strict
-- The traders page of the lobby (Traders/TraderLayout). Prices shown here come
-- from the same code the server uses; the server still decides.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Deals = require(ReplicatedStorage.Shared.Traders.Deals)
local HomeClient = require("./HomeClient")
local Input = require("./Input")
local InventoryClient = require("./InventoryClient")
local Items = require(ReplicatedStorage.Shared.Items)
local Net = require(ReplicatedStorage.Shared.Net)
local Pointer = require("./Pointer")
local ProgressClient = require("./ProgressClient")
local Sheet = require(ReplicatedStorage.Shared.Menu.Sheet)
local TraderLayout = require(ReplicatedStorage.Shared.Traders.TraderLayout)
local Traders = require(ReplicatedStorage.Shared.Traders)

local TraderScreen = {}

local NOTICE = 3 -- seconds

local open = false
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

local function clear()
	pick, count, notice = nil, 1, nil
	table.clear(onTable)
end

function TraderScreen.open(): string?
	if InventoryClient.stash() == nil then
		return "Your stash isn't here yet"
	end
	open = true
	clear()
	scroll.shelf, scroll.stash = 0, 0
	Net.event("TraderAsk"):FireServer("look")
	return nil
end

function TraderScreen.close()
	open = false
end

local actions: { [string]: (arg: any) -> () } = {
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
	repair = function()
		Net.event("TraderAsk"):FireServer("repair", trader, onTable)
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

function TraderScreen.click(action: Sheet.Action)
	local run = actions[action.name]
	if run then
		run(action.arg)
	end
end

function TraderScreen.solve(width: number, height: number, notes: { [string]: string }?): Sheet.Sheet?
	local root = InventoryClient.stash()
	if root == nil then
		return nil
	end
	local sheet
	sheet, areas = TraderLayout.solve({
		width = width,
		height = height,
		notes = notes,
		now = os.time() + clock,
		stash = root,
		records = records,
		progress = ProgressClient.get(),
		repairs = { guns = HomeClient.help("fix_guns"), armor = HomeClient.help("fix_armor") },
		trader = trader,
		filter = filter,
		pick = pick,
		count = count,
		table = onTable,
		shelfScroll = scroll.shelf,
		stashScroll = scroll.stash,
		notice = if os.clock() < noticeUntil then notice else nil,
	})
	return sheet
end

function TraderScreen.start()
	Net.event("TraderState").OnClientEvent:Connect(function(new: { [string]: Deals.Record }, now: number)
		records = new
		clock = now - os.time()
	end)
	Net.event("TraderNo").OnClientEvent:Connect(function(why: string)
		notice, noticeUntil = TraderLayout.why(why), os.clock() + NOTICE
	end)
	InventoryClient.onChanged(function()
		local root = InventoryClient.stash()
		if root then
			tidy(root)
		end
	end)
	Pointer.onScrolled(function(pixels)
		local now = areas
		if not open or Input.inMenu() or now == nil then
			return false
		end
		local x = Pointer.onPage().X
		local before = scroll.shelf + scroll.stash
		if x < now.shelf.x + now.shelf.w then
			scroll.shelf = math.clamp(scroll.shelf + pixels, 0, now.shelf.most)
		elseif x >= now.stash.x then
			scroll.stash = math.clamp(scroll.stash + pixels, 0, now.stash.most)
		end
		return scroll.shelf + scroll.stash ~= before
	end)
end

return TraderScreen
