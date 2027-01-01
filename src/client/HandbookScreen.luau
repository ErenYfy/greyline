--!strict
-- The handbook page of the lobby. Menu/HandbookLayout decides what it looks
-- like, Menu/Handbook what stands in it.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Deals = require(ReplicatedStorage.Shared.Traders.Deals)
local Habits = require("./Habits")
local Handbook = require(ReplicatedStorage.Shared.Menu.Handbook)
local HandbookLayout = require(ReplicatedStorage.Shared.Menu.HandbookLayout)
local HomeClient = require("./HomeClient")
local Input = require("./Input")
local InventoryClient = require("./InventoryClient")
local Items = require(ReplicatedStorage.Shared.Items)
local Lately = require(ReplicatedStorage.Shared.Economy.Lately)
local Market = require(ReplicatedStorage.Shared.Economy.Market)
local Money = require(ReplicatedStorage.Shared.Economy.Money)
local Needs = require(ReplicatedStorage.Shared.Progress.Needs)
local Net = require(ReplicatedStorage.Shared.Net)
local Own = require("./Own")
local Pointer = require("./Pointer")
local ProgressClient = require("./ProgressClient")
local Sheet = require(ReplicatedStorage.Shared.Menu.Sheet)
local There = require(ReplicatedStorage.Shared.Items.There)
local Traders = require(ReplicatedStorage.Shared.Traders)
local Turntable = require("./Turntable")

local HandbookScreen = {}

local GONE = 0.2 -- seconds without a picture of the page: another one is open

local shelf, group = 1, nil :: number?
local picked: Items.Item? = nil
local scroll = 0
local layout: HandbookLayout.Out? = nil
local seek = false -- the list goes to where the picked one is
local seenAt = -math.huge
local grabbed: Vector2? = nil
local solid: Turntable.Turntable
local lately: Lately.Seen? = nil -- of the picked one
local asked: string? = nil

local function pick(id: string)
	picked = Traders.make(id, function()
		return "book"
	end)
	solid:show(picked)
	solid:face()
	if id ~= asked then
		asked, lately = id, nil
		if Market.shelf(id) then
			Net.event("MarketAsk"):FireServer("lately", id)
		end
	end
end

-- The first thing of what is open now.
local function first()
	local all = Handbook.shelves()[shelf].groups
	pick(all[group or 1].items[1].id)
	scroll = 0
end

local function inside(box: HandbookLayout.Box, at: Vector2): boolean
	return at.X >= box.x and at.X < box.x + box.w and at.Y >= box.y and at.Y < box.y + box.h
end

local function here(): boolean
	return layout ~= nil and os.clock() - seenAt < GONE and not Input.inMenu()
end

-- With an item's id it opens there. From what goes with one, one gets to another shelf.
local function turnTo(id: string)
	local at, part = Handbook.find(id)
	if at ~= shelf or group and part ~= group then
		shelf, group = at, part
	end
	seek = true
	pick(id)
end

function HandbookScreen.open(id: string?): string?
	local def = id and Items.get(id)
	-- An old key to a door that isn't there any more stands nowhere in it.
	if def and There.is(def) then
		turnTo(def.id)
	end
	return nil
end

function HandbookScreen.close()
	layout, grabbed = nil, nil
	solid:show(nil)
end

HandbookScreen.pans = true
function HandbookScreen.turn(by: Vector2): boolean?
	local now = layout
	if now and inside(now.stage, Pointer.onPage()) then
		solid:turn(-by)
		return true
	end
	return false
end

function HandbookScreen.grab()
	local now = layout
	if now and inside(now.stage, Pointer.onPage()) then
		grabbed = Pointer.at()
	end
end

function HandbookScreen.solve(width: number, height: number, notes: { [string]: string }): Sheet.Sheet
	if picked == nil then
		first()
	end
	local item = picked :: Items.Item
	solid:show(item)
	local progress, stash = ProgressClient.get(), InventoryClient.stash()
	local quest, home = Needs.marker(progress), Habits.marker()
	local function solve(): HandbookLayout.Out
		return HandbookLayout.solve({
			width = width,
			height = height,
			shelf = shelf,
			group = group,
			item = item,
			scroll = scroll,
			solid = solid:ready(),
			wanted = Habits.wants(item.id),
			marked = function(one)
				return quest(one), home(one)
			end,
			have = if stash then Deals.has(stash, item.id) else 0,
			brought = Habits.brought(),
			progress = progress,
			home = HomeClient.state(),
			lately = lately,
			money = stash and Money.has(stash),
			notes = notes,
			keys = Pointer.kind() == "mouse",
		})
	end
	local now = solve()
	local to = if seek and now.at then math.floor(now.at - now.list.h * 0.3) else scroll
	seek = false
	to = math.clamp(to, 0, now.most) -- the window may be bigger now
	if to ~= scroll then
		scroll = to
		now = solve()
	end
	layout, seenAt = now, os.clock()
	local moved = Pointer.onPage() - Pointer.at() -- the page is bigger than a small screen
	solid:place(now.stage.x - moved.X, now.stage.y - moved.Y, now.stage.w, now.stage.h)
	return now.sheet
end

function HandbookScreen.click(action: Sheet.Action)
	if action.name == "shelf" then
		shelf, group = action.arg, nil
		first()
	elseif action.name == "group" then
		group = action.arg
		first()
	elseif action.name == "item" then
		local at, part = Handbook.find(action.arg)
		if at == shelf and (group == nil or part == group) then
			pick(action.arg) -- it was clicked in the list or stands there
		else
			turnTo(action.arg)
		end
	elseif action.name == "want" then
		Habits.want(action.arg)
	end
end

function HandbookScreen.start()
	solid = Turntable.new(Own.screen("Handbook", 5))
	Net.event("MarketLately").OnClientEvent:Connect(function(id: string, new: Lately.Seen?)
		if id == asked then
			lately = new
		end
	end)
	Pointer.onReleased(function()
		grabbed = nil
	end)
	Pointer.onScrolled(function(pixels)
		local now = layout
		if now == nil or not here() then
			return false
		end
		local at = Pointer.onPage()
		if inside(now.stage, at) and Pointer.kind() == "mouse" then
			solid:near(pixels)
			return true
		elseif not inside(now.list, at) then
			return false
		end
		scroll = math.clamp(scroll + pixels, 0, now.most)
		return true
	end)
	RunService.RenderStepped:Connect(function(dt)
		if layout == nil then
			return
		elseif os.clock() - seenAt > 1 then
			HandbookScreen.close() -- something else lies over the lobby
			return
		end
		local from, at = grabbed, Pointer.at()
		if from then
			solid:turn(at - from)
			grabbed = at
		end
		solid:follow(dt)
	end)
end

return HandbookScreen
