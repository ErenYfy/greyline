--!strict
-- The page with gear sets, a tab of your gear in the lobby. Menu/SetsLayout decides
-- what it looks like, server/Outfits changes things.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local InventoryClient = require("./InventoryClient")
local MapPage = require("./MapPage")
local MenuSounds = require("./MenuSounds")
local Money = require(ReplicatedStorage.Shared.Economy.Money)
local Net = require(ReplicatedStorage.Shared.Net)
local OutfitShop = require(ReplicatedStorage.Shared.Traders.OutfitShop)
local Outfits = require(ReplicatedStorage.Shared.Inventory.Outfits)
local ProgressClient = require("./ProgressClient")
local Set = require(ReplicatedStorage.Shared.Menu.Set)
local SetsLayout = require(ReplicatedStorage.Shared.Menu.SetsLayout)
local Sheet = require(ReplicatedStorage.Shared.Menu.Sheet)
local TraderLayout = require(ReplicatedStorage.Shared.Traders.TraderLayout)
local TraderScreen = require("./TraderScreen")

local SetsScreen = {}

local SAID = 4 -- seconds a word about what went wrong stays
local WHY: { [string]: string } = {
	nothing = "You wear nothing",
	space = "No room in the stash for what you wear now",
	full = `{Outfits.MOST} sets are the most`,
	gone = "Something for it is gone",
}

local sets: { Outfits.Thing } = {}
local went: Outfits.Thing? = nil -- what they had on going into the last raid
local plans: { [number]: OutfitShop.Plan } = {} -- one a frame, they take a moment
local chosen = 1
local asked: ("over" | "forget")? = nil
local said: string? = nil
local saidUntil = 0
local saving = false -- the new one is looked at as soon as it is there
local open = false
local shot: Set.Shot? = nil
local shows = false
local goTo: ((page: string, tab: string?) -> ())? = nil

local function again()
	table.clear(plans)
end

-- Works out the picked one first, then the others.
local function think()
	local person, stash = InventoryClient.person(), InventoryClient.stash()
	if person == nil or stash == nil then
		return
	end
	local next = if sets[chosen] and plans[chosen] == nil then chosen else nil
	for i = 1, #sets do
		next = next or if plans[i] == nil then i else nil
	end
	if next then
		local records, now = TraderScreen.records()
		plans[next] = OutfitShop.plan(
			person,
			{ stash = stash, traders = records, progress = ProgressClient.get() } :: any,
			sets[next],
			now
		)
	end
end

function SetsScreen.open(): string?
	open, asked, said, shot = true, nil, nil, nil
	again()
	Net.event("TraderAsk"):FireServer("look")
	return nil
end

function SetsScreen.went(): Outfits.Thing?
	return went
end

function SetsScreen.close()
	open, shot = false, nil
end

function SetsScreen.solve(width: number, height: number, notes: { [string]: string }?): Sheet.Sheet?
	local person, stash = InventoryClient.person(), InventoryClient.stash()
	if person == nil or stash == nil then
		return nil
	end
	chosen = math.clamp(chosen, 1, math.max(1, #sets))
	think()
	local out = SetsLayout.solve({
		width = width,
		height = height,
		scale = math.min(width / 1920, height / 1080),
		person = person,
		money = Money.has(stash),
		chart = MapPage.chart() ~= nil,
		sets = sets,
		plans = plans,
		chosen = chosen,
		notes = notes,
		asked = asked,
		notice = if os.clock() < saidUntil then said else nil,
	})
	local at = out.soldier
	shows = out.shows
	-- As on the page with your gear.
	shot = {
		x = (at.x + at.w / 2) / width,
		top = (at.y + at.h * 0.14) / height,
		bottom = (at.y + at.h * 0.95) / height,
		field = 32,
		turn = -8,
		tip = -11,
	}
	return out.sheet
end

function SetsScreen.soldier(): (Set.Shot?, boolean?)
	return shot, not shows
end

function SetsScreen.click(action: Sheet.Action)
	local name, arg = action.name, action.arg
	if name == "tab" then
		if goTo then
			goTo("stash", arg)
		end
		return
	end
	local sure = asked == name
	asked = nil
	if name == "set" then
		chosen = arg
	elseif name == "save" then
		saving = true
		Net.event("Outfits"):FireServer("save")
	elseif name == "over" or name == "forget" then
		if sure then
			Net.event("Outfits"):FireServer(name, arg)
		else
			asked = name :: any
		end
	elseif name == "wear" or name == "buy" then
		Net.event("Outfits"):FireServer("wear", arg, name == "buy")
	end
end

function SetsScreen.pages(go: (page: string, tab: string?) -> ())
	goTo = go
end

function SetsScreen.start()
	Net.event("Outfits").OnClientEvent
		:Connect(function(new: { Outfits.Thing }, why: string?, last: Outfits.Thing?)
			sets, went = new, last
			if saving and why == nil then
				chosen = #sets
			end
			saving = false
			again()
			if open and why then
				said, saidUntil = WHY[why] or TraderLayout.why(why :: any), os.clock() + SAID
			elseif open then
				MenuSounds.play("loot/bag_open", 0.3)
			end
		end)
	InventoryClient.onChanged(again)
	Net.event("TraderState").OnClientEvent:Connect(function()
		if open then
			task.defer(again) -- after the traders page has taken it in
		end
	end)
end

return SetsScreen
