--!strict
-- Draws the main menu (Raid/LobbyLayout) and the pages before a raid
-- (Raid/GoLayout) over your soldier (client/MenuPlace), opens every other page
-- and sends what is clicked.
local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SocialService = game:GetService("SocialService")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")

local CreateScreen = require("./CreateScreen")
local Features = require(ReplicatedStorage.Shared.Features)
local Fetch = require("./Fetch")
local Friends = require(ReplicatedStorage.Shared.Raid.Friends)
local Going = require(ReplicatedStorage.Shared.Raid.Going)
local Grounds = require(ReplicatedStorage.Shared.Raid.Grounds)
local GunsmithScreen = require("./GunsmithScreen")
local HandbookScreen = require("./HandbookScreen")
local HideoutPlace = require("./HideoutPlace")
local HideoutScreen = require("./HideoutScreen")
local Input = require("./Input")
local Belongings = require(ReplicatedStorage.Shared.Economy.Belongings)
local Injuries = require(ReplicatedStorage.Shared.Health.Injuries)
local InsuranceScreen = require("./InsuranceScreen")
local IntroScreen = require("./IntroScreen")
local InventoryClient = require("./InventoryClient")
local InventoryScreen = require("./InventoryScreen")
local LobbyLayout = require(ReplicatedStorage.Shared.Raid.LobbyLayout)
local Leaving = require("./Leaving")
local MailScreen = require("./MailScreen")
local Look = require(ReplicatedStorage.Shared.Menu.Look)
local MarketScreen = require("./MarketScreen")
local MenuPlace = require("./MenuPlace")
local MenuSounds = require("./MenuSounds")
local Money = require(ReplicatedStorage.Shared.Economy.Money)
local Names = require(ReplicatedStorage.Shared.Raid.Names)
local Net = require(ReplicatedStorage.Shared.Net)
local Own = require("./Own")
local PlayerScreen = require("./PlayerScreen")
local Pointer = require("./Pointer")
local Card = require(ReplicatedStorage.Shared.Progress.Card)
local Deals = require(ReplicatedStorage.Shared.Traders.Deals)
local HomeClient = require("./HomeClient")
local Online = require("./Friends")
local OutfitShop = require(ReplicatedStorage.Shared.Traders.OutfitShop)
local Outfits = require(ReplicatedStorage.Shared.Inventory.Outfits)
local ProgressClient = require("./ProgressClient")
local QuestScreen = require("./QuestScreen")
local Quests = require(ReplicatedStorage.Shared.Progress.Quests)
local Refill = require(ReplicatedStorage.Shared.Traders.Refill)
local Returning = require("./Returning")
local SetsScreen = require("./SetsScreen")
local SettingsScreen = require("./SettingsScreen")
local Set = require(ReplicatedStorage.Shared.Menu.Set)
local Sheet = require(ReplicatedStorage.Shared.Menu.Sheet)
local SheetView = require("./SheetView")
local TraderScreen = require("./TraderScreen")
local UniformScreen = require("./UniformScreen")
local Zoom = require(ReplicatedStorage.Shared.Menu.Zoom)

local LobbyScreen = {}

local NOTICE = 4 -- seconds
local READ = 6 -- the same for a line that isn't about the squad
local LINES = 4 -- at most that many wait
local FIRST = 8 -- the same for what is said while the loading screen is still up
local JOINS = 3 -- seconds in which the answer to a yes comes
local SLIP = 1 -- seconds: START turns into CANCEL under the mouse, and people click twice
local FRESH = 5 * 60 -- seconds after a raid in which they are asked if they want to be treated

local view: LobbyLayout.View? = nil
local notice: string? = nil
local noticeUntil = 0
local early = false -- nobody can have read it yet
local news = false -- it is nothing that went wrong
local lines: { string } = {} -- what else there is to say, one after the other
local line: string? = nil -- the one that is the notice now
local late = false -- which of the two times of day the leader picked
local step: Going.Step? = nil -- of going into a raid; nil is the main menu
local pin = Grounds.NOW -- the one on the map that was clicked last
local drifts = false -- as a drifter instead of the soldier
local card: Card.Card? = nil -- somebody they look at closer
local stranger: number? = nil -- them, if they aren't a friend on Roblox yet
local queued = false -- the squad waited for a raid already
local turned = -SLIP -- when the button for going in last turned into its opposite
local joining: { to: number, at: number }? = nil -- whose squad you said yes to

type Page = {
	solve: (width: number, height: number, notes: { [string]: string }) -> Sheet.Sheet?, -- nil closes it
	click: (action: Sheet.Action) -> boolean?, -- false closes it
	open: ((uid: string?) -> string?)?, -- why it can't open now
	close: (() -> ())?,
	grab: (() -> ())?, -- a click on nothing
	back: (() -> boolean)?, -- one step back; false when there is none, then it closes
	soldier: (() -> (Set.Shot?, boolean?))?, -- your soldier stands there behind it, or with true only the place
	-- A swipe. Such a page always fits the screen, unless it `pans`: then it says false
	-- for a swipe that wasn't for it.
	turn: ((by: Vector2) -> boolean?)?,
	pans: boolean?,
}

-- The actions "back" and "go" (to another page) are taken care of here.
local PAGES: { [string]: Page } = {
	create = CreateScreen,
	guns = GunsmithScreen,
	handbook = HandbookScreen,
	hideout = HideoutScreen,
	insurance = InsuranceScreen,
	intro = IntroScreen,
	market = MarketScreen,
	messages = MailScreen,
	player = PlayerScreen,
	quests = QuestScreen,
	sets = SetsScreen,
	settings = SettingsScreen,
	traders = TraderScreen,
	uniform = UniformScreen,
} :: any
local TELLS: { [string]: boolean } =
	{ hideout = true, insurance = true, market = true, messages = true, player = true, quests = true }
local page: string? = nil
local theirs: { Belongings.Theirs }? = nil
local injuries: { state: Injuries.State, speed: number }? = nil
local hurting: boolean? = nil -- just back from a raid and hurt; nil before the server said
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
	local letters = MailScreen.unread()
	local hurt = injuries
		and Injuries.price(Injuries.now(injuries.state, workspace:GetServerTimeNow(), injuries.speed)) > 0
	return {
		messages = if letters > 0 then `{letters} new` else nil,
		quests = if done > 0 then `{done} done` else nil,
		hideout = if rooms > 0 then `{rooms} ready` else nil,
		insurance = if waiting > 0 then `{waiting} here` else nil,
		stash = if hurt then "Injured" else nil,
		raid = if view and view.queue
			then `Leaves in {Sheet.clock(view.queue.leavesAt - workspace:GetServerTimeNow())}`
			elseif step then "Back to the raid"
			else nil,
	} :: any
end

local function leave()
	local close = if page then PAGES[page].close else nil
	page, fresh = nil, true
	if close then
		close()
	end
end

local function forward(to: Going.Step?)
	step, fresh, card = to, fresh or page == nil, nil
end

local function go(to: string, uid: string?)
	-- The key for the gear asks from anywhere. These two are finished first.
	if page == "create" or page == "intro" then
		return
	end
	leave() -- first: it may be the same page again
	if to == "quests" and not Features.quests then
		return
	end
	local next = PAGES[to]
	local why = if InventoryClient.person() == nil
		then "Loading your gear"
		elseif next and next.open then next.open(uid)
		else nil
	-- "raid" is no page: with none open one is back in the main menu, or at the step
	-- before a raid from where one went to look at the gear.
	if why then -- the lobby shows it
		notice, noticeUntil, news = why, os.clock() + NOTICE, false
		return
	end
	if next then
		page, fresh = to, true
	elseif to == "stash" then
		InventoryScreen.open(nil, uid)
	end
end

local function amReady(of: LobbyLayout.View?): boolean
	for _, member in if of then of.squad else {} do
		if of and member.id == of.me then
			return member.ready
		end
	end
	return false
end

local function lobbyAsk(action: Sheet.Action)
	local goes = action.name == "start" or action.name == "stop" or action.name == "ready"
	if goes and os.clock() - turned < SLIP then
		return -- meant for what the button was a moment ago
	end
	if action.name == "accept" then
		joining = { to = action.arg, at = os.clock() }
	end
	if view and (action.name == "accept" or action.name == "decline") then
		-- Gone at once: on a slow line people click again.
		for i = #view.invites, 1, -1 do
			if view.invites[i].id == action.arg then
				table.remove(view.invites, i)
			end
		end
	end
	Net.event("LobbyAsk"):FireServer(action.name, action.arg)
end

-- Off this page; from the range back to the gun they tried there.
local function off()
	local gun = HideoutScreen.tried()
	leave()
	if gun then
		go("guns", gun)
	end
end

local function press(action: Sheet.Action)
	if Returning.asked() then
		Returning.press(action)
	elseif action.name == "go" then
		go(action.arg)
	elseif action.name == "lookup" then
		go("handbook", action.arg)
	elseif action.name == "offers" then
		go("market", action.arg)
	elseif action.name == "shop" then
		go("traders", action.arg)
	elseif action.name == "room" and page == nil then
		go("hideout", action.arg)
	elseif action.name == "letter" then
		go("messages", action.arg)
	elseif action.name == "quest" then
		go("quests", action.arg)
	elseif action.name == "try" then
		local why = HideoutScreen.untried(action.arg)
		if why then
			notice, noticeUntil, news = why, os.clock() + NOTICE, false
			GunsmithScreen.say(why)
		else
			go("hideout", action.arg)
		end
	elseif page then
		if action.name == "back" or PAGES[page].click(action) == false then
			off()
		end
	elseif action.name == "practice" then
		if view then
			view.practice = action.arg -- at once; the server's word comes after it
		end
		Net.event("LobbyAsk"):FireServer("practice", action.arg)
	elseif action.name == "look" and card and card.id == action.arg then
		card = nil
	elseif action.name == "late" then
		late = action.arg
		Net.event("LobbyAsk"):FireServer("late", late) -- the squad sees it too
	elseif action.name == "step" then
		forward(action.arg)
	elseif action.name == "place" then
		pin = action.arg
	elseif action.name == "way" then
		drifts = action.arg
	elseif action.name == "first" then
		drifts, step = true, "who"
	elseif action.name == "friend" then
		task.spawn(function()
			local me = Players.LocalPlayer
			local fine, can = pcall(function()
				return SocialService:CanSendGameInviteAsync(me)
			end)
			if fine and can then
				SocialService:PromptGameInvite(me)
			else
				notice, noticeUntil, news = "Roblox can't ask anyone right now", os.clock() + NOTICE, false
			end
		end)
	elseif action.name == "befriend" then
		local them = Players:GetPlayerByUserId(action.arg)
		stranger = nil
		if them then
			pcall(function()
				StarterGui:SetCore("PromptSendFriendRequest", them) -- Roblox asks if they are sure
			end)
		end
	elseif action.name == "treat" then
		Net.event("Injuries"):FireServer()
	elseif action.name == "giveBack" then
		Net.event("InsuranceAsk"):FireServer("giveBack", action.arg)
	elseif action.name == "fill" then
		Net.event("Outfits"):FireServer("fill")
	elseif
		action.name == "mend"
		or action.name == "again"
		or action.name == "care"
		or action.name == "spare"
	then
		Net.event("Outfits"):FireServer(action.name)
	elseif action.name == "insure" then
		Net.event("InsuranceAsk"):FireServer("insure")
	else
		lobbyAsk(action)
	end
end

-- What it takes to fill their magazines. It goes through the whole stash, so only after
-- something in there or on them has changed.
local refillOf: { any } = {}
local refillPlan: Refill.Plan?, fixes = nil, nil :: Refill.Fixes?
local function refill(): (Refill.Plan?, Refill.Fixes?)
	local person, stash = InventoryClient.person(), InventoryClient.stash()
	local records, now = TraderScreen.records()
	if person == nil or stash == nil then
		return nil, nil
	end
	if refillOf[1] ~= person or refillOf[2] ~= stash or refillOf[3] ~= records then
		refillOf = { person, stash, records }
		local account = { stash = stash, traders = records, progress = ProgressClient.get() }
		refillPlan = Refill.plan(person, account :: any, now)
		fixes = Refill.fixes(person, account :: any, now)
	end
	return refillPlan, fixes
end

-- With no gun on them, after dying: what it takes to go as they went the last time.
local againOf: { any } = {}
local againPlan: OutfitShop.Plan? = nil
local function again(): OutfitShop.Plan?
	local person, stash, went = InventoryClient.person(), InventoryClient.stash(), SetsScreen.went()
	local records, now = TraderScreen.records()
	if person == nil or stash == nil or went == nil or Outfits.armed(person) then
		return nil
	end
	if againOf[1] ~= person or againOf[2] ~= stash or againOf[3] ~= records or againOf[4] ~= went then
		againOf = { person, stash, records, went }
		local account = { stash = stash, traders = records, progress = ProgressClient.get() }
		againPlan = OutfitShop.plan(person, account :: any, went, now)
	end
	return againPlan
end

-- What has suffered on them, and what the repair costs with their hideout.
local function damage(): Deals.Damage?
	local person = InventoryClient.person()
	return if person
		then Deals.damage(
			person,
			{ guns = HomeClient.help("fix_guns"), armor = HomeClient.help("fix_armor") }
		)
		else nil
end

-- Who of their friends plays, for the main menu and the last page before a raid.
local function friends(): { Friends.Friend }?
	if view == nil or page or not (step == nil or step == "ready") then
		return nil
	end
	local here: { [number]: boolean } = {}
	for _, list in { view.squad, view.others } :: { { { id: number } } } do
		for _, one in list do
			here[one.id] = true
		end
	end
	return Online.list(view.raids, here)
end

-- What the main menu and the pages before a raid have to know.
local function asked(width: number, height: number): Going.Screen
	if early then
		early = ReplicatedFirst:GetAttribute("Ready") ~= true
		noticeUntil = os.clock() + FIRST
	elseif os.clock() >= noticeUntil then
		line = table.remove(lines, 1)
		if line then
			notice, noticeUntil, news = line, os.clock() + READ, true
			early = ReplicatedFirst:GetAttribute("Ready") ~= true
		end
	end
	local progress, stash = ProgressClient.get(), InventoryClient.stash()
	local last = progress and progress.record.last[1]
	local plan, missing = nil :: Refill.Plan?, nil :: Refill.Fixes?
	if step == "ready" then
		plan, missing = refill()
	end
	return {
		width = width,
		height = height,
		now = workspace:GetServerTimeNow(),
		loaded = InventoryClient.person() ~= nil,
		name = Names.of(Players.LocalPlayer),
		notice = if os.clock() < noticeUntil then notice else nil,
		news = news,
		money = stash and Money.has(stash),
		xp = progress and progress.xp,
		person = InventoryClient.person(),
		stash = stash,
		notes = notes(),
		late = late,
		step = step,
		place = pin,
		drifts = drifts,
		brought = InsuranceScreen.brought(),
		knows = last ~= nil,
		fell = last ~= nil and last.outcome ~= "extracted",
		injuries = injuries,
		refill = plan,
		fixes = missing,
		again = if step == "ready" then again() else nil,
		went = SetsScreen.went(),
		card = card,
		stranger = stranger,
		damage = if step == "ready" then damage() else nil,
		touch = Pointer.kind() == "touch",
		friends = friends(),
		early = if page == nil and step == nil then TraderScreen.early() else nil,
		theirs = theirs,
	}
end

function LobbyScreen.start()
	InventoryScreen.pages(go, notes)
	SetsScreen.pages(go)
	IntroScreen.start()
	local gui = Own.screen("Lobby")
	Own.hideRoblox()
	-- Over the soldier's place, under everything that is written, until it is lit.
	local veil = Instance.new("Frame")
	veil.BackgroundColor3 = Color3.new(0, 0, 0)
	veil.BorderSizePixel = 0
	veil.Size = UDim2.fromScale(1, 1)
	veil.ZIndex = 0
	veil.Parent = gui
	local paper = Instance.new("Frame")
	paper.BackgroundTransparency = 1
	paper.Parent = gui
	local screen = SheetView.new(paper)
	local sheet: Sheet.Sheet = {}
	Pointer.stay()
	-- Who wants you in their squad, over every page but the ones that show it themselves.
	local above = SheetView.new(Own.screen("Invites", 40))
	local asks: Sheet.Sheet = {}
	Pointer.onCovered(function(at)
		local action = Sheet.at(asks, at.X, at.Y)
		if action then
			lobbyAsk(action)
		end
		return action ~= nil
	end)

	Net.event("LobbyState").OnClientEvent:Connect(function(new: LobbyLayout.View)
		if view and ((view.queue == nil) ~= (new.queue == nil) or amReady(view) ~= amReady(new)) then
			turned = os.clock()
		end
		view, late = new, new.late == true
		-- The leader started: everybody sees the clock, wherever they looked before.
		if new.queue and not queued then
			forward("ready")
		end
		queued = new.queue ~= nil
		-- In a new squad one sees at once who is in it, and what they wait for.
		local yes, with = joining, false
		if yes and os.clock() - yes.at < JOINS then
			for _, member in new.squad do
				with = with or member.id == yes.to
			end
		end
		if with then
			joining = nil
			if page ~= "create" and page ~= "intro" then
				leave()
				InventoryScreen.close()
				forward("ready")
			end
		end
	end)
	Net.event("PersonCard").OnClientEvent:Connect(function(new: Card.Card)
		card, stranger = if step == "ready" then new else nil, nil
		if card and new.id ~= Players.LocalPlayer.UserId and not Online.knows(new.id) and card == new then
			stranger = new.id
		end
	end)
	Net.event("Injuries").OnClientEvent:Connect(function(state: Injuries.State, speed: number)
		injuries = { state = state, speed = speed }
		if hurting == nil then
			local now = workspace:GetServerTimeNow()
			hurting = now - state.at < FRESH and Injuries.price(Injuries.now(state, now, speed)) > 0
		end
		InventoryScreen.hurt(state, speed)
	end)
	Net.event("ParcelState").OnClientEvent:Connect(function(_, new: { Belongings.Theirs }?)
		theirs = new
	end)
	Net.event("LobbyNo").OnClientEvent:Connect(function(why: string, fine: boolean?)
		if line and os.clock() < noticeUntil - READ / 2 then
			table.insert(lines, 1, line) -- nobody can have read that yet
		end
		line = nil
		notice, noticeUntil, news = why, os.clock() + NOTICE, fine == true
		early = ReplicatedFirst:GetAttribute("Ready") ~= true
	end)
	-- Some pages show such lines themselves. Otherwise they wait for the main menu or the
	-- steps into a raid.
	Net.event("ProgressNews").OnClientEvent:Connect(function(text: string)
		if page == nil or not TELLS[page] then
			table.insert(lines, text)
			if #lines > LINES then
				table.remove(lines, 1)
			end
		end
	end)
	Pointer.onMoved(function(by)
		if Input.inMenu() then
			return
		end
		local turn = if page then PAGES[page].turn else nil
		if turn == nil or turn(by) == false then
			pan += by
		end
	end)
	Pointer.onBack(function()
		local back = if page then PAGES[page].back else nil
		if Input.inMenu() or back and back() then
			return
		elseif page then
			off()
		elseif step and view then
			forward(Going.back(view, asked(0, 0)))
		end
	end)
	Pointer.onConfirmed(function()
		local action = if fresh or Input.inMenu() then nil else Sheet.main(sheet)
		if action then
			MenuSounds.play("menu/click")
			press(action)
		end
	end)
	-- The pages along the foot, and the main menu before the first.
	Pointer.onFlipped(function(by)
		local gear = InventoryScreen.isOpen()
		if fresh or Returning.asked() or (Input.inMenu() and not gear) then
			return
		end
		local list, at = { "raid" }, 1
		for _, big in Look.big() do
			table.insert(list, big.page)
			if (if gear then "stash" else page) == big.page then
				at = #list
			end
		end
		MenuSounds.play("menu/tab")
		if gear then
			InventoryScreen.close()
		end
		go(list[(at - 1 + by) % #list + 1])
	end)
	Pointer.onPressed(function(more, how, used)
		-- What is drawn may still be the page before: a click on it isn't for this one.
		if more or used or fresh or how == "hold" or Input.inMenu() then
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
	local greeted = false
	local before: string? = nil -- the page in the last frame
	RunService.RenderStepped:Connect(function(dt)
		-- The gear screen hides the mouse for the raid; here it always stays.
		UserInputService.MouseIconEnabled = Pointer.kind() == "mouse" and not HideoutScreen.free()
		local fits = page ~= nil and PAGES[page].turn ~= nil and not PAGES[page].pans
		local whole = gui.AbsoluteSize
		local size = if fits then whole else Vector2.new(Zoom.page(whole.X, whole.Y))
		-- Leaving for the raid closes everything else.
		local leaving = view and view.queue and view.queue.going
		Leaving.set(leaving == true or Returning.going())
		if leaving or (page and Returning.asked()) then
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
		-- The last page after a raid, once they are home.
		if hurting and page == nil and view and not view.queue and InventoryClient.person() then
			if not Returning.asked() then
				hurting = false
				InventoryScreen.open(nil, "Health")
			end
		end
		if view then
			if not greeted then
				greeted = true
				Net.event("TraderAsk"):FireServer("look") -- for what the main menu says comes next
			end
			Fetch.start()
			Fetch.own({ InventoryClient.person(), InventoryClient.stash() } :: any)
		end
		if page ~= "hideout" then
			HideoutPlace.hide() -- before the page or the menu sets its own camera
		end
		if page == "hideout" then
			MenuPlace.rest(HideoutPlace.aloft()) -- the same the other way round
			GunsmithScreen.hide()
		elseif MenuPlace.lit() then
			GunsmithScreen.early()
			HideoutScreen.early()
		end
		local shown = if page then PAGES[page].solve(size.X, size.Y, notes()) else nil
		if page and shown == nil then
			off()
			shown = if page then PAGES[page].solve(size.X, size.Y, notes()) else nil
		end
		-- The inventory lies over the same soldier.
		local soldier, gear = InventoryScreen.soldier(), InventoryScreen.isOpen()
		local quests = page == "quests"
		local keeper: string? = if page == "traders"
			then TraderScreen.keeper()
			elseif quests then QuestScreen.keeper()
			else nil
		MenuPlace.stall(keeper)
		-- One only flies between the main menu and the steps before a raid. On a page the
		-- soldier would come in from behind its lists.
		local at = if gear then "gear" else page
		if at ~= before then
			before = at
			MenuPlace.cut()
		end
		local stands = if page then PAGES[page].soldier else nil
		local beside: Set.Shot?, alone: boolean? = nil, nil
		if stands then
			beside, alone = stands()
		end
		local know = asked(size.X, size.Y)
		know.whole = size == whole
		MenuPlace.squad(if view then Going.mates(view) else {}, page == nil and not gear)
		local placed = page == nil or page == "create" or keeper ~= nil or beside ~= nil
		if page == "create" then
			MenuPlace.frame(dt, Set.FACE, false, nil, nil, CreateScreen.turned())
		elseif keeper then
			MenuPlace.cut() -- the box they are seen through moves with the page
			local here: any = if quests then QuestScreen else TraderScreen
			MenuPlace.frame(dt, here.shot(whole, pan))
		elseif beside then
			MenuPlace.frame(dt, beside, alone)
		elseif page == "traders" and TraderScreen.lists() then
			local at = Pointer.onPage()
			local over = Sheet.at(shown or {}, at.X, at.Y)
			MenuPlace.visit(
				dt,
				TraderScreen.shot(whole, pan),
				if over and over.name == "trader" then over.arg else nil
			)
		elseif page == nil then
			local stage: Going.Stage = if view and not gear
				then Going.stage(view, know)
				else { shot = soldier or Set.MENU, soldier = 0 }
			if stage.mates == nil then
				MenuPlace.squad(if view then Going.mates(view) else {}, false)
			end
			MenuPlace.frame(dt, stage.shot, stage.soldier == nil, stage.soldier, stage.drifter)
		end
		local cover = if placed then MenuPlace.veil(alone) else 0
		veil.BackgroundTransparency, veil.Visible = 1 - cover, cover > 0
		sheet = if shown
			then shown
			elseif gear then {}
			elseif Returning.asked() then Returning.solve(size.X, size.Y)
			else LobbyLayout.solve(view, know)
		if fresh then
			-- Every page opens at its top left, only the last one before a raid at its start button.
			pan = if step == "ready" and page == nil then size - whole else Vector2.zero
			fresh = false
		end
		local mouse = Pointer.kind() == "mouse" and not Input.inMenu() and not HideoutScreen.free()
		pan = Zoom.follow(pan, size, whole, Pointer.at(), if mouse then dt else 0)
		local moved = Vector2.new(math.floor(pan.X), math.floor(pan.Y))
		paper.Size = UDim2.fromOffset(size.X, size.Y)
		paper.Position = UDim2.fromOffset(-moved.X, -moved.Y)
		Pointer.setPan(moved)
		local at = Pointer.onPage()
		local _, hover = Sheet.at(sheet, at.X, at.Y)
		screen:draw(sheet, if Input.inMenu() then nil else hover)
		local elsewhere = page ~= nil or gear or (step ~= nil and step ~= "ready")
		asks = if view
				and elsewhere
				and not leaving
			then LobbyLayout.invite(
				view,
				whole.X,
				whole.Y,
				step ~= nil and page == nil and not gear,
				know.notice,
				news
			)
			else {}
		local on = Pointer.at()
		local _, lit = Sheet.at(asks, on.X, on.Y)
		above:draw(asks, lit)
	end)
end

return LobbyScreen
