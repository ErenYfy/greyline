--!strict
-- The traders page of the lobby (Traders/TraderLayout). Prices shown here come
-- from the same code the server uses; the server still decides.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Early = require(ReplicatedStorage.Shared.Progress.Early)
local Deals = require(ReplicatedStorage.Shared.Traders.Deals)
local HomeClient = require("./HomeClient")
local Input = require("./Input")
local InventoryClient = require("./InventoryClient")
local Items = require(ReplicatedStorage.Shared.Items)
local Kinds = require(ReplicatedStorage.Shared.Traders.Kinds)
local Net = require(ReplicatedStorage.Shared.Net)
local PeopleLayout = require(ReplicatedStorage.Shared.Traders.PeopleLayout)
local Pointer = require("./Pointer")
local ProgressClient = require("./ProgressClient")
local Set = require(ReplicatedStorage.Shared.Menu.Set)
local Sheet = require(ReplicatedStorage.Shared.Menu.Sheet)
local TraderLayout = require(ReplicatedStorage.Shared.Traders.TraderLayout)
local Traders = require(ReplicatedStorage.Shared.Traders)
local Types = require(ReplicatedStorage.Shared.Items.Types)
local Wanted = require(ReplicatedStorage.Shared.Progress.Wanted)

local TraderScreen = {}

local NOTICE = 3 -- seconds
local SELDOM = 1 -- seconds until it is worked out again what comes next

local open = false
local all = false -- nobody is picked yet: all of them are shown
local came = false -- from the page with all of them
local told = false -- the server said what they know of you
local records: { [string]: Deals.Record } = {}
local looked: Early.Step?, lookedAt = nil, 0
local clock = 0 -- the server's time minus ours
local trader = Traders.list[1].id
local filter: string? = nil -- of their goods
local pick: string? = nil
local count = 1
local given: { string } = {}
local mode: TraderLayout.Mode = "buy"
local carried = false -- what they carry is shown instead of the stash
local LISTS: { TraderLayout.Name } = { "goods", "given", "stash" }
local scroll: TraderLayout.Scroll = { goods = 0, given = 0, stash = 0 }
local areas: TraderLayout.Areas? = nil
local portrait: any = nil -- where it was last
local notice: string? = nil
local noticeUntil = 0

local function clear()
	pick, count, notice = nil, 1, nil
	table.clear(given)
	scroll.given = 0
end

-- What can be laid on the table, by uid: what lies in the stash itself, and what they carry.
local function offered(): { [string]: Items.Item }
	local root, person = InventoryClient.stash(), InventoryClient.person()
	local grids: { { Types.Placed } } = root and root.grids or {}
	local items: { [string]: Items.Item } = {}
	for _, placed in grids[1] or {} do
		items[placed.item.uid] = placed.item
	end
	for _, item in if person then Deals.carried(person) else {} do
		items[item.uid] = item
	end
	return items
end

-- Lays something of yours on the table, or takes it back.
local function give(uid: string)
	mode, pick, notice = "sell", nil, nil
	local at = table.find(given, uid)
	if at then
		table.remove(given, at)
		return
	end
	local items, who = offered(), Traders.get(trader)
	local item = items[uid]
	if item == nil or who == nil or #given >= Deals.MOST_SOLD then
		return
	end
	local there: { Items.Item } = {}
	for _, other in given do
		table.insert(there, items[other])
	end
	local problem = Deals.refuses(who, there, item)
	if problem then
		local def = Items.get(item.id)
		notice = `{if def then def.name else item.id}: {TraderLayout.why(problem)}`
		noticeUntil = os.clock() + NOTICE
	else
		table.insert(given, uid)
	end
end

-- What somebody new does best next, once all it takes is known.
function TraderScreen.early(): Early.Step?
	local home, root, progress = HomeClient.state(), InventoryClient.stash(), ProgressClient.get()
	if not told or home == nil or root == nil or progress == nil then
		return nil
	end
	if looked ~= nil and os.clock() - lookedAt < SELDOM then
		return looked
	end
	looked, lookedAt =
		Early.step(home, root, records, {
			skills = progress.skills,
			trust = function(id: string): number
				return Deals.level(records[id], progress, id)
			end,
		}), os.clock()
	return looked
end

-- How well the traders know you, and their time.
function TraderScreen.records(): ({ [string]: Deals.Record }, number)
	return records, os.time() + clock
end

-- With "trader/offer" it opens with that picked, with "sell/trader/uid,uid" those things
-- of yours already lie on the table. Without either all of them are shown.
function TraderScreen.open(at: string?): string?
	if InventoryClient.stash() == nil then
		return "Your stash isn't here yet"
	end
	open, all, came = true, at == nil, false
	clear()
	mode, filter = "buy", nil
	scroll.goods, scroll.stash, carried = 0, 0, false
	local buyer, thing = string.match(at or "", "^sell/(.-)/(.+)$")
	if buyer and thing and Traders.get(buyer) then
		trader = buyer
		for uid in string.gmatch(thing, "[^,]+") do
			give(uid)
		end
		local person = InventoryClient.person()
		for _, item in if person then Deals.carried(person) else {} do
			carried = carried or table.find(given, item.uid) ~= nil
		end
		at = nil
	end
	local who, id = string.match(at or "", "^(.-)/(.*)$")
	local offer = if who and id then Traders.offer(who, id) else nil
	if who and Traders.get(who) then
		trader = who
	end
	if who and offer then
		trader, pick, count = who, offer.id, (TraderLayout.steps(offer))
		filter = if offer.wants then "swap" else Kinds.of(offer.item)
	end
	Net.event("TraderAsk"):FireServer("look")
	return nil
end

function TraderScreen.close()
	open = false
end

function TraderScreen.back(): boolean
	if all or not came then
		return false
	end
	all = true
	return true
end

local actions: { [string]: (arg: any) -> () } = {
	trader = function(id: string)
		came = came or all
		trader, filter, scroll.goods, all = id, nil, 0, false
		clear()
	end,
	all = function()
		all = true
	end,
	mode = function(new: TraderLayout.Mode)
		mode = new
		clear()
	end,
	filter = function(kind: string?)
		filter, scroll.goods = kind, 0
	end,
	pick = function(id: string)
		clear()
		mode = "buy"
		local offer = Traders.offer(trader, id)
		if offer then
			pick = id
			local first = TraderLayout.steps(offer)
			count = math.max(1, math.min(first, Deals.left(records[trader], offer, os.time() + clock)))
		end
	end,
	give = give,
	carried = function(on: boolean)
		carried, scroll.stash = on, 0
	end,
	count = function(new: number)
		count = new
	end,
	buy = function()
		Net.event("TraderAsk"):FireServer("buy", trader, pick, count)
	end,
	repair = function()
		Net.event("TraderAsk"):FireServer("repair", trader, given)
	end,
	sell = function()
		Net.event("TraderAsk"):FireServer("sell", trader, given)
	end,
}

-- Forgets things that are gone.
local function tidy()
	local there = offered()
	for i = #given, 1, -1 do
		if not there[given[i]] then
			table.remove(given, i)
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
	if all then
		areas = nil
		return PeopleLayout.solve({
			width = width,
			height = height,
			notes = notes,
			now = os.time() + clock,
			money = TraderLayout.money(root),
			records = records,
			progress = ProgressClient.get(),
		})
	end
	local home = HomeClient.state()
	local sheet, now = TraderLayout.solve({
		width = width,
		height = height,
		notes = notes,
		now = os.time() + clock,
		stash = root,
		person = InventoryClient.person(),
		carried = carried,
		records = records,
		progress = ProgressClient.get(),
		repairs = { guns = HomeClient.help("fix_guns"), armor = HomeClient.help("fix_armor") },
		mode = mode,
		trader = trader,
		filter = filter,
		pick = pick,
		count = count,
		given = given,
		takes = if mode == "sell" and home then Wanted.takes(home) else nil,
		scroll = scroll,
		notice = if os.clock() < noticeUntil then notice else nil,
	})
	areas = now
	for _, name in LISTS do
		scroll[name] = math.min(scroll[name], now.lists[name].most) -- a list can get shorter
	end
	return sheet
end

-- Who is seen in the picture on the page, for all of them drawn pictures do.
function TraderScreen.keeper(): string?
	return if all then nil else trader
end

-- Whether all of them are listed.
function TraderScreen.lists(): boolean
	return open and all
end

-- Where they have to stand to be in it. `pan` is how far the page is moved on
-- the screen.
function TraderScreen.shot(screen: Vector2, pan: Vector2): Set.Shot
	portrait = if areas then areas.portrait else portrait
	local box = portrait or { x = pan.X, y = pan.Y, w = screen.X / 3, h = screen.Y / 2 }
	local x, top = box.x - pan.X, box.y - pan.Y
	return Set.portrait(
		(x + box.w / 2) / screen.X,
		top / screen.Y,
		(top + box.h) / screen.Y,
		screen.X / screen.Y
	)
end

function TraderScreen.start()
	Net.event("TraderState").OnClientEvent:Connect(function(new: { [string]: Deals.Record }, now: number)
		records, told = new, true
		clock = now - os.time()
	end)
	Net.event("TraderNo").OnClientEvent:Connect(function(why: string)
		notice, noticeUntil = TraderLayout.why(why), os.clock() + NOTICE
	end)
	InventoryClient.onChanged(function()
		if InventoryClient.stash() then
			tidy()
		end
	end)
	Pointer.onScrolled(function(pixels)
		local now = areas
		if not open or Input.inMenu() or now == nil then
			return false
		end
		local at = Pointer.onPage()
		for _, name in LISTS do
			local list = now.lists[name]
			if at.X >= list.x and at.X <= list.x + list.w and list.most > 0 then
				local before = scroll[name]
				scroll[name] = math.clamp(before + pixels, 0, list.most)
				return scroll[name] ~= before
			end
		end
		return false
	end)
end

return TraderScreen
