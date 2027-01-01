--!strict
-- The hideout page of the lobby: which room is open, whether you walk. The place
-- itself is client/HideoutPlace, what lies over it Hideout/HideoutLayout.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Deals = require(ReplicatedStorage.Shared.Traders.Deals)
local Errand = require(ReplicatedStorage.Shared.Traders.Errand)
local Extras = require(ReplicatedStorage.Shared.Hideout.Extras)
local Hideout = require(ReplicatedStorage.Shared.Hideout)
local HideoutLayout = require(ReplicatedStorage.Shared.Hideout.HideoutLayout)
local HideoutPlace = require("./HideoutPlace")
local HideoutRange = require("./HideoutRange")
local HomeClient = require("./HomeClient")
local Input = require("./Input")
local InventoryClient = require("./InventoryClient")
local Net = require(ReplicatedStorage.Shared.Net)
local PartShop = require(ReplicatedStorage.Shared.Traders.PartShop)
local Pointer = require("./Pointer")
local ProgressClient = require("./ProgressClient")
local Sheet = require(ReplicatedStorage.Shared.Menu.Sheet)

local HideoutScreen = {}

local records: { [string]: Deals.Record } = {}
local picked: { string } = {} -- for the hatch
local page = 0 -- of the things from the stash
local open = false
local room: string? = nil
local walking = false
local last = 0 -- when it was drawn
local shown: Sheet.Sheet = {} -- what was drawn then

local function who(): Hideout.Who?
	local progress = ProgressClient.get()
	if progress == nil then
		return nil
	end
	return {
		skills = progress.skills,
		trust = function(trader: string): number
			return Deals.level(records[trader], progress, trader)
		end,
	}
end

local function goTo(id: string?)
	room, page = id, 0
	table.clear(picked)
end

local over: string? = nil -- the room under the mouse

-- The room under the mouse: on its tile, on its mark or in the place itself.
local function pointed(): string?
	if room or walking or Input.device() ~= "mouse" then
		return nil
	end
	local at = Pointer.onPage()
	local action = Sheet.at(shown, at.X, at.Y)
	if action then
		return if action.name == "room" then action.arg else nil
	end
	return HideoutPlace.pointed()
end

-- How many rooms have something ready.
function HideoutScreen.waiting(): number
	local now, count = HomeClient.state(), 0
	if now then
		for _, each in Hideout.list do
			count += if Hideout.ready(now, each.id, workspace:GetServerTimeNow()) then 1 else 0
		end
	end
	return count
end

-- Whether the mouse turns your head now.
function HideoutScreen.free(): boolean
	return open and walking and room == nil and not Input.inMenu()
end

local function frame(now: Hideout.State)
	local clock = os.clock()
	local dt = math.min(clock - last, 0.1)
	last = clock
	local how: HideoutPlace.Way = if not open
		then "above"
		elseif walking then "walk"
		elseif room then "room"
		else "above"
	HideoutPlace.frame(dt, now, how, room, HideoutScreen.free(), over)
	Pointer.rest(HideoutScreen.free())
	UserInputService.MouseBehavior = if HideoutScreen.free()
		then Enum.MouseBehavior.LockCenter
		else Enum.MouseBehavior.Default
end

-- While another page is open.
function HideoutScreen.early()
	HideoutPlace.early(HomeClient.state)
end

-- What is missing for the open room and its recipes, and sold. It asks every trader,
-- so only once until something changes.
local errandsOf: { any } = {}
local plans: { [string]: Errand.Plan } = {}
local function errands(state: Hideout.State?): { [string]: Errand.Plan }?
	local stash, progress = InventoryClient.stash(), ProgressClient.get()
	local at = room
	if state == nil or stash == nil or progress == nil or at == nil then
		return nil
	end
	local level = state.rooms[at]
	local person = InventoryClient.person()
	local of = { stash, progress, records, at, level, person or false }
	local same = true
	for i = 1, 6 do
		same = same and errandsOf[i] == of[i]
	end
	if same then
		return plans
	end
	errandsOf, plans = of, {}
	local now = math.floor(workspace:GetServerTimeNow())
	local account: Deals.Account = { stash = stash, traders = records, progress = progress }
	local shop = PartShop.list(stash, records, progress, now, true)
	local step = Hideout.next(state, at)
	if step then
		account.person = person -- what is in the bags is used for a room
		plans[`room/{at}`] = Errand.plan(account, step.goods, now, shop)
		account.person = nil
	end
	for _, recipe in Hideout.makes(at) do
		plans[`make/{recipe.id}`] = Errand.plan(account, recipe.needs, now, shop)
	end
	return plans
end

function HideoutScreen.solve(width: number, height: number, notes: { [string]: string }?): Sheet.Sheet
	local now = HomeClient.state()
	if now then
		frame(now)
	end
	local near = if walking then HideoutPlace.near() else nil
	over = if now then pointed() else nil
	shown = HideoutLayout.solve({
		width = width,
		height = height,
		notes = notes,
		now = workspace:GetServerTimeNow(),
		state = now,
		stash = InventoryClient.stash(),
		person = InventoryClient.person(),
		who = who(),
		picked = picked,
		errands = errands(now),
		page = page,
		room = room,
		walking = walking,
		near = near,
		device = Input.device(),
		offer = if near == "bench" then HideoutRange.offer() else nil,
		armed = HideoutRange.holding(),
		spots = if now and not walking and room == nil then HideoutPlace.spots() else nil,
		pointed = over,
		news = ProgressClient.news(),
	})
	return shown
end

-- With a room's id its panel is open too.
function HideoutScreen.open(at: string?): string?
	open, walking = true, false
	goTo(if at and Hideout.room(at) then at else nil)
	Net.event("TraderAsk"):FireServer("look") -- some upgrades ask for trust
	return nil
end

function HideoutScreen.close()
	open = false
	Pointer.rest(false)
	UserInputService.MouseBehavior = Enum.MouseBehavior.Default
end

-- From a room to where you came from, from walking to the look from above.
function HideoutScreen.back(): boolean
	local deep = room ~= nil or walking
	if room == nil then
		walking = false
	end
	room = nil
	return deep
end

function HideoutScreen.click(action: Sheet.Action)
	if action.name == "room" then
		goTo(action.arg)
	elseif action.name == "above" then
		room, walking = nil, false
	elseif action.name == "walk" then
		room, walking = nil, true
	elseif action.name == "more" then
		page += 1
	elseif action.name == "pick" then
		local at = table.find(picked, action.arg)
		if at then
			table.remove(picked, at)
		elseif #picked < Extras.MOST_LEFT then
			table.insert(picked, action.arg)
		end
	else
		if action.name == "leave" then
			table.clear(picked)
		end
		Net.event("HideoutAsk"):FireServer(action.name, action.arg)
	end
end

-- A click on the place itself.
function HideoutScreen.grab()
	if room == nil and not walking then
		room = HideoutPlace.pointed()
	end
end

function HideoutScreen.start()
	HideoutRange.start()
	Net.event("TraderState").OnClientEvent:Connect(function(new: { [string]: Deals.Record })
		records = new
	end)
	Input.onPressed("interact", function()
		if not (open and walking) then
			return
		end
		local near = HideoutPlace.near()
		if near == "bench" then
			HideoutRange.next()
		else
			room = if room then nil else near
		end
	end)
	Input.onPressed("holster", HideoutRange.putDown)
	Input.onPressed("leave", function()
		if open then
			room, walking = nil, false
		end
	end)
	-- B on a controller. With a cursor the lobby asks for `back` itself.
	Input.onPressed("crouch", function()
		if Input.device() ~= "pad" or not HideoutScreen.free() then
			return
		elseif HideoutRange.holding() then
			HideoutRange.putDown()
		else
			HideoutScreen.back()
		end
	end)
end

return HideoutScreen
