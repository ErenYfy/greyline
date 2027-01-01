--!strict
-- The place behind the main menu and the inventory in the lobby (Menu/Set), with
-- your soldier in it. On the player's own screen only.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Air = require("./Air")
local Builder = require(ReplicatedStorage.Shared.Map.Builder)
local Ease = require(ReplicatedStorage.Shared.Core.Ease)
local Figure = require("./Figure")
local Going = require(ReplicatedStorage.Shared.Raid.Going)
local Models = require("./Models")
local Set = require(ReplicatedStorage.Shared.Menu.Set)
local Speed = require("./Speed")
local Stand = require(ReplicatedStorage.Shared.Menu.Stand)
local Traders = require(ReplicatedStorage.Shared.Traders)
local Warm = require("./Warm")
local Wear = require("./Wear")

local MenuPlace = {}

-- Somebody down in a room of the hideout is that far from all of it again. So while
-- they are, it hangs below its floor.
local BELOW = Vector3.new(0, -70 - Set.PLACE.Y, -Set.PLACE.Z)
local LAMPS = 1.5 -- seconds until lamps shine on what the camera has just come to
local LATE = 6 -- seconds after which they are shown as they are, whatever is still missing
local GLOW = { 128, 128, 124 } -- the light without any lamp, until they shine
local HOLDS, DIMS = 0.9, 1.1 -- seconds of it, and until it is as it should be
local FADE = 0.4 -- seconds the dark takes to go
local APART = 3 -- seconds after which the squad's clothes may have lost their pictures
local FLY = 0.55 -- seconds from one view to the next

-- In a raid it stands far above the map.
local PLACE = CFrame.new(0, 3000, 0)
-- Lamps need a moment before they shine on what is new or was far away, and all is
-- black until then. So in the lobby your place and the stalls stand near each other
-- and stay there. No nearer than this: the lamps of one shine through its walls.
local STALLS = {
	Set.PLACE * CFrame.new(-50, 0, 0),
	Set.PLACE * CFrame.new(50, 0, 0),
	Set.PLACE * CFrame.new(-50, -50, 0),
	Set.PLACE * CFrame.new(50, -50, 0),
}
local FAR = 110 -- studs from which the camera comes too far for the lamps to be ready
local ROUND = 0.8 -- seconds at each stall while all traders are listed
local EARLY = 1 -- seconds between two stalls that are set up before somebody asks

type Place = {
	at: CFrame,
	root: Folder?,
	asked: boolean,
	figure: Figure.Figure?,
	drifter: Figure.Figure?,
	mates: { [string]: Figure.Figure }, -- by user id
	since: number?, -- when it was put into the world
}

local function empty(at: CFrame): Place
	return { at = at, root = nil, asked = false, figure = nil, drifter = nil, mates = {}, since = nil }
end

local lobby = empty(Set.PLACE)
local back = empty(PLACE) -- the same after a raid
local stalls: { [string]: Place } = {} -- by trader
for i, one in Traders.list do
	stalls[one.id] = empty(STALLS[(i - 1) % #STALLS + 1])
end
local squad: { Going.Mate } = {} -- who stands around you
local together = false -- and is seen
local parted = 0 -- since when they aren't
local setUp = 0 -- when the last stall was
local dark, darkAt = 1, 0 -- how dark it still is, and since when
local home = false -- that one is meant now
local trader: string? = nil -- or this trader's
local shown: Place? = nil
local air = Air.new(table.clone(Set.AIR))
local cold = -math.huge -- since when the lamps may still be out, because the camera came from a room
local inside = false
local rested = 0 -- since when
local low, movedAt = false, 0 -- it hangs below the hideout, and since when it is where it is
local resting = false -- all still in the world, but another part of it is looked at
local now: Set.Shot = Set.MENU -- where the camera is, on its way to `goal`
local visited, visitedAt = 0, 0 -- the stall that is looked at behind the list
local cut = false -- to the next view without a flight
local from: Set.Shot, goal: Set.Shot, flown = Set.MENU, Set.MENU, 1

local function meant(): Place
	if trader == nil then
		return if home then back else lobby
	end
	return stalls[trader] or lobby
end

local function build(place: Place, trader: string?): Place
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
			thing.CFrame = place.at * thing.CFrame
		end
	end
	Builder.report("MenuPlace")
	place.root = made
	place.figure = Figure.new(made, trader, not home)
	return place
end

local function all(): { Place }
	local list = { lobby, back }
	for _, stall in stalls do
		table.insert(list, stall)
	end
	return list
end

-- Their clothes are asked for again: out of sight they lose their pictures.
local function undress(place: Place, kept: boolean?)
	if place.figure then
		place.figure:away(kept)
	end
	if place.drifter then
		place.drifter:away()
	end
	for _, figure in place.mates do
		figure:away()
	end
end

-- The set hangs over the hideout, and there is a sun there.
local function shadows(on: boolean)
	for _, place in all() do
		if place.root and place.since then
			for _, part in place.root:GetDescendants() do
				if part:IsA("BasePart") and part:GetAttribute("Casts") ~= false then
					if not on and not part.CastShadow then
						part:SetAttribute("Casts", false)
					end
					part.CastShadow = on
				end
			end
		end
	end
end

local function enter()
	if not inside then
		if resting then
			resting = false
			cold = if low then os.clock() else cold
			shadows(true)
			local camera = workspace.CurrentCamera
			local eye = if camera then camera.CFrame.Position else Vector3.zero
			for _, place in all() do
				-- Lit without any lamp there is nothing to wait for.
				if place.since and not low then
					local far = (place.at.Position - eye).Magnitude > FAR
					place.since = if far then os.clock() else math.max(place.since, movedAt)
				end
				if os.clock() - rested > APART then
					undress(place, place == lobby)
				end
			end
			task.delay(1, function()
				if not resting then
					Warm.soldier(nil)
				end
			end)
		end
		inside = true
		now, from, flown = goal, goal, 1
	end
	local lacks = 1 - Ease.smooth(math.clamp((os.clock() - cold - HOLDS) / DIMS, 0, 1))
	local light = {}
	for i, usual in Set.AIR.Ambient do
		light[i] = Ease.lerp(usual, GLOW[i], lacks)
	end
	air.wants.Ambient, air.wants.OutdoorAmbient = light, light
	air:put()
end

local function put(place: Place)
	if place.root and place.since == nil then
		place.root.Parent = workspace
		place.since = os.clock()
	end
end

-- For the raid: from now on the place somebody comes back to, until it is hidden.
function MenuPlace.home()
	home = true
end

-- Gets everything that is needed. True once it is all there.
function MenuPlace.ready(): boolean
	return build(meant(), trader).root ~= nil
end

-- True once the lamps in there shine too. Before that somebody stands in the dark.
function MenuPlace.lit(): boolean
	return shown ~= nil and shown.since ~= nil and os.clock() - shown.since > LAMPS
end

-- What lies over the place in the lobby while the lamps are out or somebody isn't
-- dressed yet: 1 is black, 0 nothing.
function MenuPlace.veil(alone: boolean?): number
	local place = shown
	local since = if place then place.since else nil
	local fine = false
	if place and since then
		local figure = place.figure
		local whole = alone or figure == nil or figure:whole() or os.clock() - since > LATE
		fine = MenuPlace.lit() and whole
	end
	local seconds = os.clock() - darkAt
	darkAt = os.clock()
	dark = if fine then math.max(0, dark - seconds / FADE) else 1
	return dark
end

-- Nothing lies over it any more.
function MenuPlace.clear(): boolean
	return dark == 0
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

-- Where your own place in the lobby hangs.
function MenuPlace.where(): CFrame
	return lobby.at
end

-- The next view is there at once.
function MenuPlace.cut()
	cut = true
end

-- All of it up to the camera that looks at the hideout from above, or down to the one
-- that stands in a room.
local function hang(down: boolean)
	if down == low then
		return
	end
	low, movedAt = down, os.clock()
	local by = if down then BELOW else -BELOW
	local parts: { BasePart }, to = {}, {} :: { CFrame }
	for _, place in all() do
		if place == back then
			continue
		end
		place.at += by
		for _, part in if place.root then place.root:GetDescendants() else {} do
			if part:IsA("BasePart") then
				table.insert(parts, part)
				table.insert(to, part.CFrame + by)
			end
		end
	end
	workspace:BulkMoveTo(parts, to, Enum.BulkMoveMode.FireCFrameChanged)
end

-- The hideout is shown, from far above it or from inside. It lies below, near enough that the lamps up here go on
-- shining: so all of it stays, and whoever comes back doesn't wait in the dark.
function MenuPlace.rest(aloft: boolean)
	if resting or inside then
		hang(not aloft)
	end
	if not inside then
		return
	end
	inside, resting, rested = false, true, os.clock()
	air:away()
	shadows(false)
	Warm.soldier(if lobby.figure then lobby.figure.model else nil)
	shown = nil
	home, trader = false, nil
end

-- Another part of the world is shown: all of it goes, and the light is as it was.
function MenuPlace.hide()
	if not inside and not resting then
		return
	end
	if resting then
		shadows(true)
		Warm.soldier(nil)
	end
	inside, resting = false, false
	air:away()
	Stand.place = CFrame.identity
	for _, place in all() do
		if place.root then
			place.root.Parent = nil
		end
		undress(place)
		place.since = nil
	end
	shown = nil
	home, trader = false, nil
	local camera = workspace.CurrentCamera
	if camera then
		camera.CameraType = Enum.CameraType.Custom
		camera.FieldOfView = 70
	end
end

-- Who of the squad stands around you from the next frame on, and whether this view
-- has them in it.
function MenuPlace.squad(mates: { Going.Mate }, seen: boolean)
	squad, together = mates, seen
end

local function around(place: Place, alone: boolean?)
	if place ~= lobby then
		return
	end
	local here: { [string]: boolean } = {}
	local seen = together and not alone
	local long = os.clock() - parted > APART
	parted = if seen then math.huge elseif parted == math.huge then os.clock() else parted
	for i, mate in squad do
		local id = tostring(mate.member.id)
		here[id] = true
		local figure = place.mates[id]
		if figure == nil then
			if place.root == nil then
				continue
			end
			figure = Figure.new(place.root :: Folder, id, true)
			place.mates[id] = figure
		end
		figure.side, figure.back = mate.side, mate.back
		if seen then
			if long then
				figure:away()
			end
			figure:frame(os.clock() + i * 1.7) -- nobody breathes as another
		end
		figure:show(seen)
	end
	Wear.beside(here)
	for id, figure in place.mates do
		if not here[id] then
			figure:destroy()
			place.mates[id] = nil
		end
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
	local place = build(meant(), trader)
	Stand.place = place.at
	local camera = workspace.CurrentCamera
	if camera then
		local size = camera.ViewportSize
		camera.CameraType = Enum.CameraType.Scriptable
		camera.FieldOfView = now.field
		local at = Set.camera(now, size.X / math.max(1, size.Y))
		camera.CFrame = place.at * at
	end
	put(place)
	shown = if place.root then place else nil
	if not home and MenuPlace.lit() and os.clock() - setUp > EARLY then
		setUp = os.clock()
		for id, stall in stalls do
			if stall.since == nil then
				put(build(stall, id))
				break
			end
		end
	end
	-- The traders get their clothes and pictures while nobody looks.
	for _, stall in stalls do
		local figure = stall.figure
		if stall ~= place and stall.since and figure and not figure:whole() then
			Stand.place = stall.at
			figure:frame(os.clock())
			figure:show(true)
		end
	end
	Stand.place = place.at
	if place.figure then
		place.figure.side = side or 0
		place.figure.unarmed = turn ~= nil -- whoever is just being made: it would cover the chin
		place.figure.faint = alone == true and place == lobby
		place.figure:frame(os.clock(), turn)
		place.figure:show(not alone or place.figure.faint)
	end
	around(place, alone)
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

-- While all traders are listed nothing of this place can be seen. The camera uses
-- that to go round their stalls: lamps, clothes and faces are only got ready for
-- what it looks at. `likely` is who will be opened next, it stays with them.
function MenuPlace.visit(dt: number, shot: Set.Shot, likely: string?)
	local time = os.clock()
	local at = visited
	for i, one in Traders.list do
		if one.id == likely then
			at = i
		end
	end
	if likely == nil and time - visitedAt > ROUND then
		at = visited % #Traders.list + 1
	end
	if at ~= visited then
		visited, visitedAt = at, time
	end
	MenuPlace.stall(Traders.list[math.max(1, visited)].id)
	cut = true
	MenuPlace.frame(dt, shot)
end

return MenuPlace
