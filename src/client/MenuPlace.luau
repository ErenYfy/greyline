--!strict
-- The place behind the main menu and the inventory in the lobby (Menu/Set), with
-- your soldier in it. On the player's own screen only.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Air = require("./Air")
local Builder = require(ReplicatedStorage.Shared.Map.Builder)
local Ease = require(ReplicatedStorage.Shared.Core.Ease)
local Figure = require("./Figure")
local Models = require("./Models")
local Set = require(ReplicatedStorage.Shared.Menu.Set)
local Speed = require("./Speed")
local Stand = require(ReplicatedStorage.Shared.Menu.Stand)

local MenuPlace = {}

local LAMPS = 1.5 -- seconds until lamps shine on what the camera has just come to
local FLY = 0.55 -- seconds from one view to the next

-- In a raid it stands far above the map.
local PLACE = CFrame.new(0, 3000, 0)

type Place = { root: Folder?, asked: boolean, figure: Figure.Figure?, drifter: Figure.Figure? }

local function empty(): Place
	return { root = nil, asked = false, figure = nil, drifter = nil }
end

local lobby = empty()
local back = empty() -- the same after a raid
local stalls: { [string]: Place } = {} -- by trader
local home = false -- that one is meant now
local trader: string? = nil -- or this trader's
local shown: Folder? = nil
local air = Air.new(Set.AIR)
local now: Set.Shot = Set.MENU -- where the camera is, on its way to `goal`
local since: number? = nil -- when the camera came to it
local cut = false -- to the next view without a flight
local from: Set.Shot, goal: Set.Shot, flown = Set.MENU, Set.MENU, 1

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
	local sketch = Set.sketch(trader ~= nil)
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

local function enter()
	if air.before == nil then
		now, from, flown = goal, goal, 1
		if home then
			Stand.place = PLACE
		end
	end
	air:put()
end

-- For the raid: from now on the place somebody comes back to, until it is hidden.
function MenuPlace.home()
	home = true
end

-- Gets everything that is needed. True once it is all there.
function MenuPlace.ready(): boolean
	return build().root ~= nil
end

-- True once the lamps in there shine too. Before that somebody stands in the dark.
function MenuPlace.lit(): boolean
	return since ~= nil and shown ~= nil and os.clock() - since > LAMPS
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

-- The next view is there at once.
function MenuPlace.cut()
	cut = true
end

-- Something else is shown: the light is as it was.
function MenuPlace.hide()
	if air.before == nil then
		return
	end
	air:away()
	Stand.place = CFrame.identity
	if shown then
		shown.Parent = nil
		shown, since = nil, nil
	end
	home, trader = false, nil
	local camera = workspace.CurrentCamera
	if camera then
		camera.CameraType = Enum.CameraType.Custom
		camera.FieldOfView = 70
	end
end

-- One frame. `shot` says where on the screen the soldier has to be; `alone` is
-- the place without them. `side` moves them that many studs, `turn` turns them on
-- the spot, and with `drifter` one of those stands there too, beside the middle by as much.
function MenuPlace.frame(
	dt: number,
	shot: Set.Shot,
	alone: boolean?,
	side: number?,
	drifter: number?,
	turn: number?
)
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
		since = os.clock()
		place.root.Parent = workspace
	end
	if place.figure then
		place.figure.side = side or 0
		place.figure:frame(os.clock(), turn)
		place.figure:show(not alone)
	end
	-- The drifter gets dressed behind your back, so that nobody sees them half done.
	local early = trader == nil and not home and not alone and MenuPlace.lit()
	if (drifter or early) and place.root and place.drifter == nil then
		place.drifter = Figure.new(place.root, "drifter", true)
	end
	if place.drifter then
		local waits = drifter == nil and early and not place.drifter:whole()
		if drifter or waits then
			place.drifter.side = drifter or side or 0
			place.drifter:frame(os.clock() + 1.3) -- they don't breathe as one
		end
		place.drifter:show(drifter ~= nil or waits)
	end
end

return MenuPlace
