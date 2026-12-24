--!strict
-- The hideout page of the lobby: which room is open, whether you walk. The place
-- itself is client/HideoutPlace, what lies over it Hideout/HideoutLayout.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Hideout = require(ReplicatedStorage.Shared.Hideout)
local HideoutLayout = require(ReplicatedStorage.Shared.Hideout.HideoutLayout)
local HideoutPlace = require("./HideoutPlace")
local HideoutRange = require("./HideoutRange")
local Input = require("./Input")
local InventoryClient = require("./InventoryClient")
local Net = require(ReplicatedStorage.Shared.Net)
local Pointer = require("./Pointer")
local ProgressClient = require("./ProgressClient")
local Sheet = require(ReplicatedStorage.Shared.Menu.Sheet)

local HideoutScreen = {}

local state: Hideout.State? = nil
local open = false
local room: string? = nil
local walking = false
local last = 0 -- when it was drawn

-- The state as it is now.
local function current(): Hideout.State?
	return if state then Hideout.at(state, workspace:GetServerTimeNow()) else nil
end

-- How many rooms have something ready.
function HideoutScreen.waiting(): number
	local now, count = current(), 0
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
	HideoutPlace.frame(dt, now, how, room, HideoutScreen.free())
	Pointer.rest(HideoutScreen.free())
	UserInputService.MouseBehavior = if HideoutScreen.free()
		then Enum.MouseBehavior.LockCenter
		else Enum.MouseBehavior.Default
end

-- The hideout behind the lobby's first page.
function HideoutScreen.behind(): boolean
	local now = current()
	if now then
		frame(now)
	end
	return now ~= nil
end

function HideoutScreen.solve(width: number, height: number, notes: { [string]: string }?): Sheet.Sheet
	local now = current()
	if now then
		frame(now)
	end
	local near = if walking then HideoutPlace.near() else nil
	return HideoutLayout.solve({
		width = width,
		height = height,
		notes = notes,
		now = workspace:GetServerTimeNow(),
		state = now,
		stash = InventoryClient.stash(),
		room = room,
		walking = walking,
		near = near,
		device = Input.device(),
		use = Input.show("[F]"),
		offer = if near == "range" then HideoutRange.offer() else nil,
		armed = HideoutRange.holding(),
		spots = if now and not walking and room == nil then HideoutPlace.spots() else nil,
		news = ProgressClient.news(),
	})
end

function HideoutScreen.open(): string?
	open, room, walking = true, nil, false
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
		room = action.arg
	elseif action.name == "above" then
		room, walking = nil, false
	elseif action.name == "walk" then
		room, walking = nil, true
	else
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
	Net.event("HideoutState").OnClientEvent:Connect(function(new: Hideout.State)
		state = new
	end)
	Input.onPressed("interact", function()
		if not (open and walking) then
			return
		end
		local near = HideoutPlace.near()
		if near == "range" then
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
