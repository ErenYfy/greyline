--!strict
-- Draws the main menu (Raid/LobbyLayout) over your soldier (client/MenuPlace),
-- opens every other page and sends what is clicked.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Counter = require("./Counter")
local CreateScreen = require("./CreateScreen")
local GunsmithScreen = require("./GunsmithScreen")
local HideoutPlace = require("./HideoutPlace")
local HideoutScreen = require("./HideoutScreen")
local Input = require("./Input")
local Injuries = require(ReplicatedStorage.Shared.Health.Injuries)
local InsuranceScreen = require("./InsuranceScreen")
local IntroScreen = require("./IntroScreen")
local InventoryClient = require("./InventoryClient")
local InventoryScreen = require("./InventoryScreen")
local LobbyLayout = require(ReplicatedStorage.Shared.Raid.LobbyLayout)
local MarketScreen = require("./MarketScreen")
local MenuPlace = require("./MenuPlace")
local Money = require(ReplicatedStorage.Shared.Economy.Money)
local Names = require(ReplicatedStorage.Shared.Raid.Names)
local Net = require(ReplicatedStorage.Shared.Net)
local Own = require("./Own")
local PlayerScreen = require("./PlayerScreen")
local Pointer = require("./Pointer")
local ProgressClient = require("./ProgressClient")
local QuestScreen = require("./QuestScreen")
local Quests = require(ReplicatedStorage.Shared.Progress.Quests)
local SettingsScreen = require("./SettingsScreen")
local Set = require(ReplicatedStorage.Shared.Menu.Set)
local Sheet = require(ReplicatedStorage.Shared.Menu.Sheet)
local SheetView = require("./SheetView")
local TraderScreen = require("./TraderScreen")
local UniformScreen = require("./UniformScreen")
local Zoom = require(ReplicatedStorage.Shared.Menu.Zoom)

local LobbyScreen = {}

local NOTICE = 4 -- seconds

local view: LobbyLayout.View? = nil
local notice: string? = nil
local noticeUntil = 0
local late = false -- which of the two times of day the leader picked
local raid = false -- the second step of the main menu is open
local drifts = false -- as a drifter instead of the soldier
local queued = false -- the squad waited for a raid already

type Page = {
	solve: (width: number, height: number, notes: { [string]: string }) -> Sheet.Sheet?, -- nil closes it
	click: (action: Sheet.Action) -> boolean?, -- false closes it
	open: (() -> string?)?, -- why it can't open now
	close: (() -> ())?,
	grab: (() -> ())?, -- a click on nothing
	back: (() -> boolean)?, -- one step back; false when there is none, then it closes
	soldier: (() -> (Set.Shot?, boolean?))?, -- your soldier stands there behind it, or with true only the place
	turn: ((by: Vector2) -> ())?, -- a swipe; such a page always fits the screen
}

-- The actions "back" and "go" (to another page) are taken care of here.
local PAGES: { [string]: Page } = {
	create = CreateScreen,
	guns = GunsmithScreen,
	hideout = HideoutScreen,
	insurance = InsuranceScreen,
	intro = IntroScreen,
	market = MarketScreen,
	player = PlayerScreen,
	quests = QuestScreen,
	settings = SettingsScreen,
	traders = TraderScreen,
	uniform = UniformScreen,
} :: any
local page: string? = nil
local injuries: { state: Injuries.State, speed: number }? = nil
local pan = Vector2.zero -- how far the page is moved, when it is bigger than the screen
local fresh = true -- another page was opened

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
	page, fresh = nil, true
	if close then
		close()
	end
end

local function step(second: boolean)
	raid, fresh = second, fresh or page == nil
end

local function go(to: string)
	-- The key for the gear asks from anywhere. These two are finished first.
	if page == "create" or page == "intro" then
		return
	end
	local next = PAGES[to]
	local why = if InventoryClient.person() == nil
		then "Loading your gear"
		elseif next and next.open then next.open()
		else nil
	leave() -- the lobby is where the reason is shown
	if to == "raid" then
		step(false) -- the main menu itself
	end
	if why then
		notice, noticeUntil = why, os.clock() + NOTICE
		return
	end
	if next then
		page, fresh = to, true
	elseif to == "stash" then
		InventoryScreen.open()
	end
end

local function press(action: Sheet.Action)
	if action.name == "go" then
		go(action.arg)
	elseif page then
		if action.name == "back" or PAGES[page].click(action) == false then
			leave()
		end
	elseif action.name == "late" then
		late = action.arg
	elseif action.name == "raid" then
		step(action.arg)
	elseif action.name == "way" then
		drifts = action.arg
	elseif action.name == "treat" then
		Net.event("Injuries"):FireServer()
	else
		Net.event("LobbyAsk"):FireServer(action.name, action.arg)
	end
end

function LobbyScreen.start()
	InventoryScreen.pages(go)
	local gui = Own.screen("Lobby")
	Own.hideRoblox()
	local paper = Instance.new("Frame")
	paper.BackgroundTransparency = 1
	paper.Parent = gui
	local screen = SheetView.new(paper)
	local sheet: Sheet.Sheet = {}
	Pointer.stay()

	Net.event("LobbyState").OnClientEvent:Connect(function(new: LobbyLayout.View)
		view = new
		-- The leader started: everybody sees the clock, wherever they looked before.
		if new.queue and not queued then
			step(true)
		end
		queued = new.queue ~= nil
	end)
	Net.event("Injuries").OnClientEvent:Connect(function(state: Injuries.State, speed: number)
		injuries = { state = state, speed = speed }
		InventoryScreen.hurt(state, speed)
	end)
	Net.event("LobbyNo").OnClientEvent:Connect(function(why: string)
		notice, noticeUntil = why, os.clock() + NOTICE
	end)
	Pointer.onMoved(function(by)
		if Input.inMenu() then
			return
		end
		local turn = if page then PAGES[page].turn else nil
		if turn then
			turn(by)
		else
			pan += by
		end
	end)
	Pointer.onBack(function()
		local back = if page then PAGES[page].back else nil
		if Input.inMenu() or back and back() then
			return
		elseif page then
			leave()
		else
			step(false)
		end
	end)
	Pointer.onPressed(function(more, how, used)
		if more or used or how == "hold" or Input.inMenu() then
			return
		end
		local at = Pointer.onPage()
		local action = Sheet.at(sheet, at.X, at.Y)
		if action == nil then
			local grab = if page then PAGES[page].grab else nil
			-- A finger that turns something sends taps too.
			if grab and (how ~= "tap" or PAGES[page :: string].turn == nil) then
				grab()
			end
			return
		end
		press(action)
	end)
	RunService.RenderStepped:Connect(function(dt)
		-- The gear screen hides the mouse for the raid; here it always stays.
		UserInputService.MouseIconEnabled = Pointer.kind() == "mouse" and not HideoutScreen.free()
		local fits = page ~= nil and PAGES[page].turn ~= nil
		local whole = gui.AbsoluteSize
		local size = if fits then whole else Vector2.new(Zoom.page(whole.X, whole.Y))
		-- Leaving for the raid closes everything else.
		local leaving = view and view.queue and view.queue.going
		if leaving then
			leave()
			InventoryScreen.close()
		end
		-- First of all they make their soldier, then they read how it works.
		if page ~= "create" and not leaving and CreateScreen.needed and InventoryClient.person() then
			leave()
			page = "create"
		end
		if page == nil and not leaving and view and IntroScreen.wanted() then
			page = "intro"
		end
		if page ~= "hideout" then
			HideoutPlace.hide() -- before the page or the menu sets its own camera
		end
		if page and page ~= "traders" and page ~= "quests" and PAGES[page].soldier == nil then
			MenuPlace.hide() -- the same the other way round
		end
		local shown = if page then PAGES[page].solve(size.X, size.Y, notes()) else nil
		if page and shown == nil then
			leave()
		end
		-- The inventory lies over the same soldier.
		local soldier = InventoryScreen.soldier()
		local place: any = if page == "traders"
			then TraderScreen
			elseif page == "quests" then QuestScreen
			else nil
		local keeper: string? = if place then place.keeper() else nil
		local stall = MenuPlace.stall(keeper)
		if stall then
			Counter.set(place.goods(), if page == "traders" then Set.TRADE_ROOM else Set.TALK_ROOM)
			Counter.frame(dt, stall)
		end
		local stands = if page then PAGES[page].soldier else nil
		local beside: Set.Shot?, alone: boolean? = nil, nil
		if stands then
			beside, alone = stands()
		end
		if page == "create" then
			MenuPlace.frame(dt, Set.FACE, false, CreateScreen.turned())
		elseif keeper then
			MenuPlace.frame(dt, if page == "traders" then Set.TRADE else Set.TALK)
		elseif beside then
			MenuPlace.frame(dt, beside, alone)
		elseif page then
			MenuPlace.hide()
		else
			MenuPlace.frame(dt, soldier or Set.MENU)
		end
		local progress, stash = ProgressClient.get(), InventoryClient.stash()
		sheet = if shown
			then shown
			elseif soldier then {}
			else LobbyLayout.solve(view, {
				width = size.X,
				height = size.Y,
				now = workspace:GetServerTimeNow(),
				loaded = InventoryClient.person() ~= nil,
				name = Names.of(Players.LocalPlayer),
				notice = if os.clock() < noticeUntil then notice else nil,
				money = stash and Money.has(stash),
				xp = progress and progress.xp,
				notes = notes(),
				late = late,
				raid = raid,
				drifts = drifts,
				injuries = injuries,
			})
		if fresh then
			-- Every page opens at its top left, only the way into the raid at its start button.
			pan = Vector2.new(0, if raid and page == nil then size.Y - whole.Y else 0)
			fresh = false
		elseif not Input.inMenu() then
			pan += Pointer.pull(dt)
		end
		pan = Vector2.new(
			math.floor(Zoom.keep(pan.X, size.X, whole.X)),
			math.floor(Zoom.keep(pan.Y, size.Y, whole.Y))
		)
		paper.Size = UDim2.fromOffset(size.X, size.Y)
		paper.Position = UDim2.fromOffset(-pan.X, -pan.Y)
		Pointer.setPan(pan)
		local at = Pointer.onPage()
		local _, hover = Sheet.at(sheet, at.X, at.Y)
		screen:draw(sheet, if Input.inMenu() then nil else hover)
	end)
end

return LobbyScreen
