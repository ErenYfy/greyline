--!strict
-- Shows everything there is to read during a raid, and names above squad mates.
-- Raid/HudLayout decides what it looks like. The other systems only say what
-- there is: Hud the gun, Health the body, Interact what the key does here.
local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Ending = require("./Ending")
local Curtain = require("./Curtain")
local EndLayout = require(ReplicatedStorage.Shared.Raid.EndLayout)
local Extracts = require(ReplicatedStorage.Shared.Raid.Extracts)
local Going = require(ReplicatedStorage.Shared.Raid.Going)
local Grenades = require("./Grenades")
local Grounds = require(ReplicatedStorage.Shared.Raid.Grounds)
local GunController = require("./GunController")
local GunState = require(ReplicatedStorage.Shared.Guns.GunState)
local Health = require("./Health")
local Hud = require("./Hud")
local HudLayout = require(ReplicatedStorage.Shared.Raid.HudLayout)
local Input = require("./Input")
local Interact = require("./Interact")
local InventoryClient = require("./InventoryClient")
local Said = require("./Said")
local InventoryScreen = require("./InventoryScreen")
local MapPage = require("./MapPage")
local Leaving = require("./Leaving")
local Look = require(ReplicatedStorage.Shared.Menu.Look)
local Mover = require("./Mover")
local MenuSounds = require("./MenuSounds")
local Names = require(ReplicatedStorage.Shared.Raid.Names)
local Net = require(ReplicatedStorage.Shared.Net)
local Night = require(ReplicatedStorage.Shared.Raid.Night)
local Own = require("./Own")
local Outlook = require("./Outlook")
local Pointer = require("./Pointer")
local ProgressClient = require("./ProgressClient")
local Quests = require(ReplicatedStorage.Shared.Progress.Quests)
local Reminders = require(ReplicatedStorage.Shared.Raid.Reminders)
local ResultLayout = require(ReplicatedStorage.Shared.Raid.ResultLayout)
local Rules = require(ReplicatedStorage.Shared.Raid.Rules)
local Sheet = require(ReplicatedStorage.Shared.Menu.Sheet)
local Settings = require("./Settings")
local SheetView = require("./SheetView")
local Speed = require("./Speed")
local Sky = require(ReplicatedStorage.Shared.Sky)
local Treating = require("./Health/Treating")
local Tripwires = require("./Tripwires")
local Watching = require("./Watching")
local Spots = require(ReplicatedStorage.Shared.Progress.Spots)
local StatusLayout = require(ReplicatedStorage.Shared.Raid.StatusLayout)
local Story = require(ReplicatedStorage.Shared.Raid.Story)

local RaidHud = {}

local SHOW = 8 -- seconds the clock stays up
local START_SHOW = 15 -- longer when the raid begins
local LAST = 60 -- seconds before the end from which it is there all the time
local HURT_SHOW = 5 -- the body stays this long after the last trouble is over
local FALLING = 0.75 -- seconds you still see yourself go down
local DYING = 0.8 -- seconds until the end is all there

type State = {
	phase: "waiting" | "running" | "over",
	here: number,
	expected: number,
	startsAt: number?,
	at: Vector3?,
	endsAt: number?,
	exits: { { id: string, position: Vector3, open: boolean } },
	squad: { number },
	called: { string }?,
}

local player = Players.LocalPlayer
local state: State = { phase = "waiting", here = 0, expected = 1, endsAt = nil, exits = {}, squad = {} }
local told = false -- the server said how it stands
local waitedSince = os.clock()
local arrivedAt: number? = nil -- when you stood there and could see it
local screen: ScreenGui? = nil
local exit: any = nil
local result: any = nil
local leaving = false -- on the way home
local reminded: Reminders.State = {} -- in this raid
local hint: string? = nil -- the one on the screen
local resultAt = 0
local page, turnedAt = 1, 0 -- of the result (Raid/EndLayout)
local hurtAt = -math.huge
local showUntil = 0
local hidingTill: number? = nil -- while leaving something for a quest
local hidingTakes = Spots.TIME
local tags: { [Player]: BillboardGui } = {}

local function now(): number
	return workspace:GetServerTimeNow()
end

-- The ways out, and for which of them you have what they ask for with you.
local function known(): { HudLayout.Way }
	local person = InventoryClient.person()
	local list: { HudLayout.Way } = {}
	for _, exit in state.exits do
		local def = Extracts.get(exit.id)
		local asks = def and (def.key or def.pay or def.call)
		table.insert(list, {
			id = exit.id,
			position = exit.position,
			open = exit.open,
			has = asks ~= nil and person ~= nil and Extracts.has(def :: Extracts.Def, person),
		})
	end
	return list
end

local function middle(): BasePart?
	local character = player.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function carries(): boolean
	local def = exit and Extracts.get(exit.id)
	local person = InventoryClient.person()
	return def ~= nil and person ~= nil and Extracts.has(def, person)
end

type Spot = { id: string, item: string, photo: boolean, has: boolean, doneAt: number?, takes: number }

-- What a quest wants left where the player stands, things they carry first.
local function questSpot(): Spot?
	local root, progress, person = middle(), ProgressClient.get(), InventoryClient.person()
	if root == nil or progress == nil or person == nil then
		return nil
	end
	local best: Spot? = nil
	for _, part in CollectionService:GetTagged("QuestSpot") do
		local id = part:GetAttribute("Id")
		local close = part:IsA("BasePart") and (part.Position - root.Position).Magnitude <= Spots.REACH
		for _, step in if close and type(id) == "string" then Quests.placing(progress, id) else {} do
			local task = step.quest.tasks[step.task]
			if best == nil or not best.has then
				best = {
					id = id :: string,
					item = if task.kind == "place" then task.item else Quests.CAMERA,
					photo = task.kind == "photo",
					has = Quests.ready(person, task),
					doneAt = hidingTill,
					takes = hidingTakes,
				}
			end
		end
	end
	return best
end

local function questRows(): { { text: string, count: string } }
	local rows = {}
	local progress = ProgressClient.get()
	for _, quest in if progress then Quests.running(progress) else {} do
		local taken = (progress :: Quests.Progress).quests[quest.id]
		for i, task in quest.tasks do
			local count, needed = taken.counts[i] or 0, Quests.needed(task)
			if count < needed then
				local held = task.kind == "fetch" and Quests.holds(progress :: any, quest.id, i)
				table.insert(rows, {
					text = if held and task.kind == "fetch"
						then `Get out with {task.name}`
						else Quests.words(task),
					count = `{count}/{needed}`,
				})
			end
		end
	end
	return rows
end

local function tag(mate: Player, head: BasePart): BillboardGui
	local gui = Instance.new("BillboardGui")
	gui.Name = "SquadTag"
	gui.AlwaysOnTop = true
	gui.Size = UDim2.fromOffset(240, 28)
	gui.StudsOffsetWorldSpace = Vector3.new(0, 1.6, 0)
	gui.Adornee = head
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.FontFace = Font.new(Look.font, Enum.FontWeight.Bold)
	label.TextSize = 23
	label.TextColor3 = Color3.fromRGB(Look.good[1], Look.good[2], Look.good[3])
	label.TextStrokeTransparency = 0.6
	label.Text = Names.of(mate)
	label.Parent = gui
	gui.Parent = player:FindFirstChild("PlayerGui")
	return gui
end

-- Everyone looks alike, so squad mates carry their name.
local function tagSquad()
	for _, mate in Players:GetPlayers() do
		local character = mate.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local head = character and character:FindFirstChild("Head") :: BasePart?
		local wanted = mate ~= player
			and table.find(state.squad, mate.UserId) ~= nil
			and head
			and humanoid
			and humanoid.Health > 0
		local old = tags[mate]
		if old and (not wanted or old.Adornee ~= head) then
			old:Destroy()
			tags[mate] = nil
		end
		if wanted and head and tags[mate] == nil then
			tags[mate] = tag(mate, head)
		end
	end
	for mate, gui in tags do
		if mate.Parent == nil then
			gui:Destroy()
			tags[mate] = nil
		end
	end
end

-- You, then the others of the squad. Who isn't here yet has no name.
local function mates(): { { name: string, here: boolean } }
	local list = { { name = Story.player(player), here = true } }
	local called: { string } = state.called or {}
	for i, id in state.squad do
		if id ~= player.UserId then
			local mate = Players:GetPlayerByUserId(id)
			local name: string = if mate then Story.player(mate) else called[i] or "Squad mate"
			table.insert(list, { name = name, here = mate ~= nil })
		end
	end
	return list
end

-- "Evening, 16:49, rain"
local function when(): string
	local hour = Lighting.ClockTime
	return `{Night.word(hour)}, {Sky.clock(hour)}, {string.lower(
		Going.sky(now(), workspace:GetAttribute("Sky"))
	)}`
end

-- The first words wait until the loading screen (src/first) is gone.
local function arrive(there: boolean)
	local gui = player:FindFirstChildOfClass("PlayerGui")
	if state.phase ~= "running" or result then
		arrivedAt = nil
	elseif there and arrivedAt == nil and gui and gui:FindFirstChild("Loading") == nil then
		arrivedAt = os.clock()
	end
end

local function showFor(seconds: number)
	showUntil = math.max(showUntil, os.clock() + seconds)
end

-- What the first raids are reminded of (Raid/Reminders).
local function remind(): string?
	local progress, person = ProgressClient.get(), InventoryClient.person()
	hint = nil
	if progress == nil or person == nil or not Reminders.wanted(progress.record) then
		return nil
	end
	local gun, held = GunController.current()
	local view, character = GunController.view(), player.Character
	local body = Health.body()
	local free = gun ~= nil and held ~= nil and held.reload == nil
	local found = Reminders.pick(reminded, {
		jammed = free and (held :: GunState.State).wear.jammed ~= nil,
		empty = free and GunState.rounds(held :: any) == 0 and GunState.canReload(gun :: any, held :: any),
		wounds = body ~= nil and not body.dead and Reminders.wounded(body) and Health.remedy() ~= nil,
		lamp = view ~= nil
			and #view.lamps > 0
			and Night.dark(Lighting.ClockTime)
			and character ~= nil
			and character:GetAttribute("Lamps") == nil,
		unknown = arrivedAt ~= nil and os.clock() - arrivedAt > START_SHOW and os.clock() > showUntil,
	})
	hint = found and found.id
	return found and found.text
end

local function status(): StatusLayout.Status
	hint = nil
	-- An open inventory shows the body itself, and this would lie over it.
	if Input.inMenu() then
		return { bodyFade = 1, stance = "stand", legs = 100, arms = 100 }
	end
	local body = Health.body()
	if body and not body.dead and (StatusLayout.hurt(body) or Settings.get().bodyShown) then
		hurtAt = os.clock()
	end
	local breath = Mover.stamina()
	local using = Health.using() or Tripwires.using()
	return {
		body = body,
		bodyFade = math.clamp((os.clock() - hurtAt - HURT_SHOW) / 0.8, 0, 1),
		stance = Mover.stance(),
		pace = Mover.pace(),
		legs = breath.legs,
		arms = breath.arms,
		gun = Hud.gun(),
		grenade = Grenades.label() or Said.get(),
		-- Nothing stands under the sight.
		prompt = if GunController.aimShare() > 0.5 then nil else Interact.text(),
		hint = if using or state.phase ~= "running" then nil else remind(),
		using = using,
	}
end

local function death(): EndLayout.Death?
	local how = Health.death()
	local at = if how then how.at elseif result and result.outcome == "died" then resultAt else nil
	return at
		and {
			reason = if how then how.reason else "",
			zone = if how then how.zone else nil,
			tale = if how then how.tale else nil,
			shown = math.clamp((os.clock() - at - FALLING) / DYING, 0, 1),
		}
end

-- From one page of the result to the next or back. Past the last one it goes home.
local function turn(by: number)
	if not EndLayout.ready(result, os.clock() - resultAt, Ending.ride()) then
		return
	end
	local pages = if Watching.name() then {} else ResultLayout.pages(result, ProgressClient.gained())
	if page + by > #pages or #pages == 0 then
		if by > 0 then
			Net.event("RaidLeave"):FireServer()
			leaving = true
		end
	elseif page + by >= 1 then
		page, turnedAt = page + by, os.clock()
		Ending.turn(pages[page])
		MenuSounds.play(if by > 0 then "menu/tab" else "menu/back")
	end
end

local function watch()
	if result and (Watching.name() or result.mates > 0) then
		Watching.next()
	end
end

-- The result is the only thing here that is clicked.
local function click(sheet: Sheet.Sheet)
	local at = Pointer.at()
	local action = Sheet.at(sheet, at.X, at.Y)
	if action == nil or result == nil then
		return
	elseif action.name == "watch" then
		watch()
	else
		turn(if action.name == "back" then -1 else 1)
	end
end

-- Whether the raid still waits for others to arrive.
function RaidHud.waiting(): boolean
	return state.phase == "waiting"
end

-- And whether the page about it is on the screen.
function RaidHud.outlook(): boolean
	return told and state.phase == "waiting" and screen ~= nil and screen.Enabled
end

function RaidHud.start()
	local gui = Own.screen("Raid", 20) -- the result covers an open inventory
	screen = gui
	-- A first-person camera holds the mouse unless a modal button is showing.
	local free = Instance.new("TextButton")
	free.Modal, free.Visible = true, false
	free.Text, free.BackgroundTransparency = "", 1
	free.Size, free.ZIndex = UDim2.fromScale(1, 1), 0
	free.Parent = gui
	local view = SheetView.new(gui)
	local sheet: Sheet.Sheet = {}

	Net.event("RaidState").OnClientEvent:Connect(function(new: State)
		if new.phase == "running" and #new.exits > 0 and (state.phase ~= "running" or result) then
			showFor(START_SHOW)
		end
		if new.phase == "running" and (state.phase ~= "running" or result) then
			ProgressClient.mark()
		end
		if new.phase == "waiting" and (state.phase ~= "waiting" or not told) then
			waitedSince = os.clock()
			table.clear(reminded)
		end
		if new.at and state.at == nil then
			Curtain.prepare(new.at)
		end
		if new.phase == "running" then
			Curtain.expect()
		end
		state, result, told, leaving = new, nil, true, false
		MapPage.exits(if new.phase == "running" then new.exits else {})
		Watching.stop()
	end)
	Net.event("RaidExit").OnClientEvent:Connect(function(new: any)
		exit = new
	end)
	Net.event("QuestPlace").OnClientEvent:Connect(function(till: number?, takes: number?, item: string?)
		hidingTill, hidingTakes = till, takes or Spots.TIME
		if till and item then
			Treating.begin(item, hidingTakes, true)
		else
			Treating.stop()
		end
	end)
	Net.event("RaidResult").OnClientEvent:Connect(function(new: any)
		exit, result, resultAt, leaving = nil, new, os.clock(), false
		page, turnedAt = EndLayout.first(new), resultAt
		InventoryScreen.close()
	end)

	Net.event("RaidSquad").OnClientEvent:Connect(function(new: any)
		if result then
			result.squad, result.mates = new.squad, new.mates
			result.backAt = new.backAt or result.backAt
		end
	end)

	Input.onPressed("raid", function()
		Reminders.saw(reminded, "ways", math.huge) -- they know
		if os.clock() < showUntil then
			showUntil = 0
		else
			showFor(SHOW)
		end
	end)
	Input.onPressed("reload", watch)
	Pointer.onPressed(function(more, how)
		if result and not more and how ~= "hold" then
			click(sheet)
		end
	end)
	Input.onPressed("leanLeft", function()
		if result then
			turn(-1)
		end
	end)
	Input.onPressed("interact", function()
		if result then
			turn(1)
		elseif exit and not Interact.busy() and carries() then
			Net.event("RaidUse"):FireServer()
		elseif hidingTill then
			Net.event("QuestPlace"):FireServer(nil)
		elseif not Interact.busy() then
			local spot = questSpot()
			if spot and spot.has then
				Net.event("QuestPlace"):FireServer(spot.id)
			end
		end
	end)

	local before = math.huge
	local waited = 1
	RunService.RenderStepped:Connect(function(dt)
		local left = if state.endsAt then state.endsAt - now() else math.huge
		for _, warn in Rules.WARN do
			if before > warn and left <= warn then
				showFor(SHOW)
			end
		end
		if left <= LAST then
			showFor(1) -- nobody has to ask any more
		end
		before = left
		local root = middle()
		arrive(root ~= nil)
		-- Who reads for too long is sent home without a click.
		leaving = leaving or (result ~= nil and Watching.name() == nil and now() >= result.backAt)
		Leaving.set(leaving)
		local black, shut = Curtain.now()
		Input.setOver((result ~= nil or Health.death() ~= nil) and Watching.name() == nil)
		local size = gui.AbsoluteSize
		local progress = ProgressClient.get()
		if free.Visible ~= (result ~= nil) then
			free.Visible = result ~= nil
			UserInputService.MouseIconEnabled = free.Visible and Pointer.kind() == "mouse"
		end
		sheet = HudLayout.solve({
			width = size.X,
			height = size.Y,
			now = now(),
			phase = state.phase,
			here = state.here,
			expected = state.expected,
			place = Grounds.called(workspace:GetAttribute("Chart")),
			when = when(),
			waited = os.clock() - waitedSince,
			startsAt = state.startsAt,
			black = black,
			shut = shut,
			mates = if state.phase == "waiting" then mates() else {},
			arrived = if arrivedAt and not Input.inMenu() then os.clock() - arrivedAt else nil,
			outlook = Outlook.share(),
			endsAt = state.endsAt,
			exits = known(),
			showing = os.clock() < showUntil and not Input.inMenu(),
			exit = exit,
			has = exit ~= nil and carries(),
			result = result,
			since = os.clock() - resultAt,
			page = page,
			turned = os.clock() - turnedAt,
			name = Story.player(player),
			watching = Watching.name(),
			quests = if os.clock() < showUntil then questRows() else {},
			news = ProgressClient.news(),
			spot = if Input.inMenu() then nil else questSpot(),
			gained = ProgressClient.gained(),
			grown = if result then ProgressClient.grown() else nil,
			xp = if progress then progress.xp else 0,
			death = death(),
			open = Ending.open(),
			ride = Ending.ride(),
			mark = Ending.mark(),
			status = status(),
			night = Night.depth(Lighting.ClockTime),
			frames = if Settings.get().speedShown then Speed.frames() else nil,
		})
		if hint then
			Reminders.saw(reminded, hint, dt)
		end
		local at = Pointer.at()
		local _, hover = Sheet.at(sheet, at.X, at.Y)
		view:draw(sheet, if result then hover else nil)
		waited += dt
		if waited >= 0.5 then
			waited = 0
			tagSquad()
		end
	end)
end

return RaidHud
