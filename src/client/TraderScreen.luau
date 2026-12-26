--!strict
-- The traders page of the lobby (Traders/TraderLayout). Prices shown here come
-- from the same code the server uses; the server still decides.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Counter = require("./Counter")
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
local Types = require(ReplicatedStorage.Shared.Items.Types)
local Written = require(ReplicatedStorage.Shared.Gunsmith.Written)

local TraderScreen = {}

local NOTICE = 3 -- seconds
local SHOWN = 4 -- of something that comes in a pack, more are shown as one

local open = false
local records: { [string]: Deals.Record } = {}
local clock = 0 -- the server's time minus ours
local trader = Traders.list[1].id
local filter: string? = nil
local pick: string? = nil
local count = 1
local onTable: { string } = {}
local mode: TraderLayout.Mode = "buy"
local scroll = 0
local areas: TraderLayout.Areas? = nil
local notice: string? = nil
local noticeUntil = 0

local function clear()
	pick, count, notice = nil, 1, nil
	table.clear(onTable)
end

-- What lies in the stash itself, by uid.
local function stashed(): { [string]: Items.Item }
	local root = InventoryClient.stash()
	local grids: { { Types.Placed } } = root and root.grids or {}
	local items: { [string]: Items.Item } = {}
	for _, placed in grids[1] or {} do
		items[placed.item.uid] = placed.item
	end
	return items
end

function TraderScreen.open(): string?
	if InventoryClient.stash() == nil then
		return "Your stash isn't here yet"
	end
	open = true
	clear()
	mode, filter, scroll = "buy", nil, 0
	Net.event("TraderAsk"):FireServer("look")
	return nil
end

function TraderScreen.close()
	open = false
end

local actions: { [string]: (arg: any) -> () } = {
	trader = function(id: string)
		trader, filter, scroll = id, nil, 0
		clear()
	end,
	mode = function(new: TraderLayout.Mode)
		mode, filter, scroll = new, nil, 0
		clear()
	end,
	filter = function(kind: string?)
		filter, scroll = kind, 0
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
			return
		end
		local items, who = stashed(), Traders.get(trader)
		local item = items[uid]
		if item == nil or who == nil or #onTable >= Deals.MOST_SOLD then
			return
		end
		local there: { Items.Item } = {}
		for _, other in onTable do
			table.insert(there, items[other])
		end
		local problem = Deals.refuses(who, there, item)
		if problem then
			local def = Items.get(item.id)
			notice = `{if def then def.name else item.id}: {TraderLayout.why(problem)}`
			noticeUntil = os.clock() + NOTICE
		else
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
		mode = mode,
		trader = trader,
		filter = filter,
		pick = pick,
		count = count,
		table = onTable,
		scroll = scroll,
		notice = if os.clock() < noticeUntil then notice else nil,
	})
	return sheet
end

-- Who stands behind the table.
function TraderScreen.keeper(): string
	return trader
end

-- What lies on it: what you look at, or what you want to sell.
function TraderScreen.goods(): { Counter.Good }
	local goods: { Counter.Good } = {}
	local offer = if pick then Traders.offer(trader, pick) else nil
	if offer then
		for i = 1, if offer.count > SHOWN then 1 else offer.count do
			table.insert(goods, { key = `{trader} {offer.id} {i}`, id = offer.item })
		end
		return goods
	end
	local items = stashed()
	for _, uid in onTable do
		local item = items[uid]
		local def = item and Items.get(item.id)
		if item and def then
			table.insert(
				goods,
				{ key = uid, id = item.id, look = if def.gun then Written.write(item) else nil }
			)
		end
	end
	return goods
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
		local at, before = Pointer.onPage(), scroll
		if at.X < now.shelf.x or at.X > now.shelf.x + now.shelf.w then
			return false
		end
		scroll = math.clamp(scroll + pixels, 0, now.shelf.most)
		return scroll ~= before
	end)
end

return TraderScreen
