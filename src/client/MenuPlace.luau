--!strict
-- The place behind the main menu and the inventory in the lobby (Menu/Set), with
-- your soldier in it. On the player's own screen only.
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Builder = require(ReplicatedStorage.Shared.Map.Builder)
local Ease = require(ReplicatedStorage.Shared.Core.Ease)
local Figure = require("./Figure")
local Models = require("./Models")
local Set = require(ReplicatedStorage.Shared.Menu.Set)
local Speed = require("./Speed")
local Stand = require(ReplicatedStorage.Shared.Menu.Stand)

local MenuPlace = {}

local FLY = 0.55 -- seconds from one view to the next

-- In a raid it stands far above the map, with a table for what was brought out.
local PLACE = CFrame.new(0, 3000, 0)

type Place = { root: Folder?, asked: boolean, figure: Figure.Figure? }

local function empty(): Place
	return { root = nil, asked = false, figure = nil }
end

local lobby = empty()
local back = empty() -- the one with the table
local stalls: { [string]: Place } = {} -- by trader
local home = false -- the one with the table is meant now
local trader: string? = nil -- or this trader's
local shown: Folder? = nil
local before: { [string]: any }? = nil -- the Lighting of the rest of the game
local ours: { [string]: any } = {} -- and what it was made
local now: Set.Shot = Set.MENU -- where the camera is, on its way to `goal`
local cut = false -- to the next view without a flight
local from: Set.Shot, goal: Set.Shot, flown = Set.MENU, Set.MENU, 1

local function value(number: any): any
	return if type(number) == "table" then Color3.fromRGB(number[1], number[2], number[3]) else number
end

local function meant(): Place
	if trader == nil then
		return if home then back else lobby
	end
	local stall = stalls[trader] or empty()
	stalls[trader] = stall
	return stall
end

local function build(): Place
	local place = meant()
	if place.root then
		return place
	end
	local sketch = Set.sketch(home or trader ~= nil)
	local names = Builder.needs({ sketch })
	local stall = if trader then Set.stall(trader) else nil
	if stall then
		for _, name in Builder.needs({ stall }) do
			table.insert(names, name)
		end
		table.move(stall.pieces, 1, #stall.pieces, #sketch.pieces + 1, sketch.pieces)
		table.move(stall.lights, 1, #stall.lights, #sketch.lights + 1, sketch.lights)
	end
	if not Models.here(names) then
		if not place.asked then
			place.asked = true
			Models.with(names, function() end)
		end
		return place
	end
	local made = Builder.build("MenuPlace", sketch)
	-- The first lamps of the set are the ones on the soldier.
	local left = Speed.now().shadows
	for _, thing in made:GetDescendants() do
		if thing:IsA("Light") then
			thing.Shadows = left > 0
			left -= 1
		elseif thing:IsA("BasePart") then
			-- In a raid the roof has to keep the rain out (client/Rain).
			thing.CanCollide, thing.CanQuery = false, home
			if home then
				thing.CFrame = PLACE * thing.CFrame
			end
		end
	end
	Builder.report("MenuPlace")
	place.root = made
	place.figure = Figure.new(made, trader)
	return place
end

-- The weather on the server goes on, so this has to be said again and again.
local function light()
	local old = before or {}
	for name, number in Set.AIR do
		local is = (Lighting :: any)[name]
		if is ~= ours[name] then
			old[name] = is;
			(Lighting :: any)[name] = value(number)
			ours[name] = (Lighting :: any)[name] -- rounded the way Lighting does
		end
	end
	before = old
end

local function enter()
	if before == nil then
		ours = {}
		now, from, flown = goal, goal, 1
		if home then
			Stand.place = PLACE
		end
	end
	light()
end

-- For the raid: from now on the place somebody comes back to, until it is hidden.
-- Returns where its middle is.
function MenuPlace.home(): CFrame
	home = true
	return PLACE
end

-- Gets everything that is needed. True once it is all there.
function MenuPlace.ready(): boolean
	return build().root ~= nil
end

-- Whose stall is meant, or nil for your own place. Returns what is there of it,
-- for what lies on the table.
function MenuPlace.stall(id: string?): Folder?
	if (id == nil) ~= (trader == nil) then
		cut = true -- nobody flies from one place to another
	end
	trader = id
	return if id then meant().root else nil
end

-- Something else is shown: the light is as it was.
function MenuPlace.hide()
	local old = before
	if old == nil then
		return
	end
	before = nil
	Stand.place = CFrame.identity
	for name, number in old do
		(Lighting :: any)[name] = number
	end
	if shown then
		shown.Parent = nil
		shown = nil
	end
	home, trader = false, nil
	local camera = workspace.CurrentCamera
	if camera then
		camera.CameraType = Enum.CameraType.Custom
		camera.FieldOfView = 70
	end
end

-- One frame. `shot` says where on the screen the soldier has to be, `turn` how far
-- they are turned on the spot.
function MenuPlace.frame(dt: number, shot: Set.Shot, turn: number?)
	if shot.x ~= goal.x or shot.top ~= goal.top or shot.bottom ~= goal.bottom then
		from, goal, flown = now, shot, 0
	end
	if cut then
		from, flown, cut = goal, 1, false
	end
	enter()
	flown = math.min(1, flown + dt / FLY)
	local share = Ease.smooth(flown)
	local at: { [string]: number } = {}
	for name, to in goal :: any do
		at[name] = Ease.lerp((from :: any)[name], to, share)
	end
	now = at :: any
	local camera = workspace.CurrentCamera
	if camera then
		local size = camera.ViewportSize
		camera.CameraType = Enum.CameraType.Scriptable
		camera.FieldOfView = now.field
		local at = Set.camera(now, size.X / math.max(1, size.Y))
		camera.CFrame = if home then PLACE * at else at
	end
	local place = build()
	if place.root and place.root ~= shown then
		if shown then
			shown.Parent = nil
		end
		shown = place.root
		place.root.Parent = workspace
	end
	if place.figure then
		place.figure:frame(os.clock(), turn)
	end
end

return MenuPlace
