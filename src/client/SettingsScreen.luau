--!strict
-- The settings page. In the lobby it is a page like the others, in a raid it
-- opens over the game. Menu/SettingsLayout decides what it looks like.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Dusk = require("./Dusk")
local Input = require("./Input")
local InventoryClient = require("./InventoryClient")
local Keys = require(ReplicatedStorage.Shared.Keys)
local Money = require(ReplicatedStorage.Shared.Economy.Money)
local Net = require(ReplicatedStorage.Shared.Net)
local Own = require("./Own")
local Pointer = require("./Pointer")
local Settings = require("./Settings")
local SettingsLayout = require(ReplicatedStorage.Shared.Menu.SettingsLayout)
local Set = require(ReplicatedStorage.Shared.Menu.Set)
local Sheet = require(ReplicatedStorage.Shared.Menu.Sheet)
local SheetView = require("./SheetView")
local Speed = require("./Speed")
local Zoom = require(ReplicatedStorage.Shared.Menu.Zoom)

local SettingsScreen = {}

local NOTICE = 4 -- seconds
local SURE = 5 -- seconds for the second click

local waiting: string? = nil
local tab: SettingsLayout.Tab = "game"
local notice: string? = nil
local noticeUntil = 0
local drawn: Sheet.Sheet = {} -- the page as it was last shown
local mouse = Vector2.zero -- and where the mouse was on it
local quit: { practice: boolean?, sure: boolean? }? = nil -- while one can give up
local sureUntil = 0
local dragged: string? = nil -- the bar the mouse holds

local function stopWaiting()
	waiting = nil
	Input.grab(nil)
end

local function say(why: string)
	notice, noticeUntil = why, os.clock() + NOTICE
end

local function ask(id: string)
	if Input.device() ~= "mouse" then
		say("Only a keyboard can change this")
		return
	end
	waiting = id
	Input.grab(function(key)
		if key == "Escape" then
			stopWaiting()
			return true
		elseif Input.device() ~= "mouse" then
			stopWaiting() -- a finger or a controller took over
			return false
		end
		if key == "MouseButton1" or key == "Touch" then
			-- The left button is a key too, but only on the box that waits for one.
			-- Anywhere else it's a click like any other.
			local on = Sheet.at(drawn, mouse.X, mouse.Y)
			if on == nil or on.name ~= "key" or on.arg ~= id then
				stopWaiting()
				return false
			end
		end
		local new, moved = Keys.set(Settings.get().keys, id, key)
		if new then
			if moved then
				say(
					`{(string.gsub(moved, " %(.*$", ""))} is on {Keys.name(Keys.of(Settings.get().keys, id))} now`
				)
			end
			Settings.change("keys", new)
			-- Let go a moment later, or the same click also counts for the page.
			task.defer(stopWaiting)
		elseif key ~= "MouseMovement" and key ~= "MouseWheel" then
			say(`{Keys.name(key)} can't be used for this`)
		end
		return true
	end)
end

local function solve(
	width: number,
	height: number,
	at: Vector2,
	raid: boolean,
	notes: { [string]: string }?
): Sheet.Sheet
	if dragged and not UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton1) then
		dragged = nil
	elseif dragged and at.X ~= mouse.X then
		local value = SettingsLayout.slide(drawn, dragged, at.X)
		if value and value ~= (Settings.get() :: any)[dragged] then
			Settings.change(dragged, value)
		end
	end
	local stash = InventoryClient.stash()
	mouse = at
	if quit then
		quit.sure = os.clock() < sureUntil
	end
	drawn = SettingsLayout.solve({
		width = width,
		height = height,
		settings = Settings.get(),
		tab = tab,
		level = Speed.level(),
		frames = Speed.frames(),
		pad = Input.device() == "pad",
		waiting = waiting,
		notice = if os.clock() < noticeUntil then notice else nil,
		raid = raid,
		quit = if raid then quit else nil,
		marks = if stash then Money.has(stash) else nil,
		notes = notes,
	})
	return drawn
end

function SettingsScreen.solve(width: number, height: number, notes: { [string]: string }?): Sheet.Sheet
	return solve(width, height, Pointer.onPage(), false, notes)
end

-- The tunnel without anybody in it.
function SettingsScreen.soldier(): (Set.Shot?, boolean?)
	return Set.MENU, true
end

function SettingsScreen.click(action: Sheet.Action)
	if waiting then
		return -- this click is the new key
	elseif action.name == "set" then
		Settings.change(action.arg.id, action.arg.value)
		dragged = if type(action.arg.value) == "number" then action.arg.id else nil
	elseif action.name == "tab" then
		tab = action.arg
	elseif action.name == "key" then
		ask(action.arg)
	elseif action.name == "quit" then
		if os.clock() < sureUntil then
			sureUntil = 0
			Net.event("RaidLeave"):FireServer("give up")
		else
			sureUntil = os.clock() + SURE
		end
	elseif action.name == "reset" then
		Settings.reset(SettingsLayout.on(tab))
	end
end

SettingsScreen.close = stopWaiting

-- In a raid: the settings key opens and closes it over the game.
function SettingsScreen.start()
	local gui = Own.screen("Settings", 15)
	gui.Enabled = false
	-- A first-person camera holds the mouse unless a modal button is showing.
	local back = Instance.new("TextButton")
	back.Modal = true
	back.Text = ""
	back.BackgroundTransparency = 1
	back.Size = UDim2.fromScale(1, 1)
	back.ZIndex = 0
	back.Parent = gui
	local paper = Instance.new("Frame") -- bigger than the screen on a phone
	paper.BackgroundTransparency = 1
	paper.Parent = gui
	local view = SheetView.new(paper)
	local pan = Vector2.zero
	local sheet: Sheet.Sheet = {}

	local function show(open: boolean)
		if gui.Enabled == open then
			return
		end
		stopWaiting()
		sureUntil = 0
		gui.Enabled = open
		UserInputService.MouseIconEnabled = open and Pointer.kind() == "mouse"
		Input.setMenu(open, "settings")
	end
	Input.onPressed("settings", function()
		if gui.Enabled then
			show(false)
		elseif not Input.inMenu() and not Input.over() then
			show(true)
		end
	end)
	Net.event("RaidState").OnClientEvent:Connect(function(state: any)
		quit = if state.phase == "running" then { practice = state.practice == true, sure = false } else nil
	end)
	for _, over in { "HealthDied", "RaidResult" } :: { Net.Name } do
		Net.event(over).OnClientEvent:Connect(function()
			show(false)
		end)
	end
	Pointer.onBack(function()
		if waiting == nil then
			show(false)
		end
	end)
	Pointer.onFlipped(function(by)
		if gui.Enabled then
			local list, at = SettingsLayout.TABS, 1
			for i, each in list do
				at = if each.id == tab then i else at
			end
			tab = list[(at - 1 + by) % #list + 1].id
		end
	end)
	Pointer.onMoved(function(by)
		pan += by
	end)
	Pointer.onPressed(function(more, how)
		if not gui.Enabled or more or how == "hold" then
			return
		end
		local at = Pointer.at() + pan
		local action = Sheet.at(sheet, at.X, at.Y)
		if action == nil then
			return
		elseif action.name == "back" and waiting == nil then
			show(false)
		else
			SettingsScreen.click(action)
		end
	end)
	RunService.RenderStepped:Connect(function(dt)
		if Input.over() then
			show(false)
		elseif gui.Enabled then
			local whole = gui.AbsoluteSize
			local width, height = Zoom.page(whole.X, whole.Y)
			local roams = Pointer.kind() == "mouse"
			pan = Zoom.follow(pan, Vector2.new(width, height), whole, Pointer.at(), if roams then dt else 0)
			local moved = Vector2.new(math.floor(pan.X), math.floor(pan.Y))
			paper.Size = UDim2.fromOffset(width, height)
			paper.Position = UDim2.fromOffset(-moved.X, -moved.Y)
			local at = Pointer.at() + moved
			sheet = Dusk.dim(solve(width, height, at, true))
			local _, hover = Sheet.at(sheet, at.X, at.Y)
			view:draw(sheet, hover)
		end
	end)
end

return SettingsScreen
