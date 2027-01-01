--!strict
-- The hideout standing in the world, on the player's own screen only: rooms as
-- they are built (Hideout/Place), lamps that go out with the generator, and the
-- three ways to look at it: from above, into a room, or walking through it.
-- HideoutScreen says which.
local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Air = require("./Air")
local Builder = require(ReplicatedStorage.Shared.Map.Builder)
local Cellar = require(ReplicatedStorage.Shared.Hideout.Cellar)
local Ease = require(ReplicatedStorage.Shared.Core.Ease)
local Glow = require(ReplicatedStorage.Shared.Hideout.Glow)
local Hideout = require(ReplicatedStorage.Shared.Hideout)
local HideoutAlive = require("./HideoutAlive")
local HideoutRange = require("./HideoutRange")
local HideoutShow = require("./HideoutShow")
local Homecoming = require(ReplicatedStorage.Shared.Hideout.Homecoming)
local Input = require("./Input")
local InventoryClient = require("./InventoryClient")
local Lying = require("./Lying")
local Models = require("./Models")
local Mover = require("./Mover")
local Papers = require(ReplicatedStorage.Shared.Hideout.Papers)
local Place = require(ReplicatedStorage.Shared.Hideout.Place)
local Pointer = require("./Pointer")
local ProgressClient = require("./ProgressClient")
local Practice = require(ReplicatedStorage.Shared.Hideout.Practice)
local Settings = require("./Settings")
local RangeTargets = require("./RangeTargets")
local Sfx = require("./Sfx")
local Sounds = require(ReplicatedStorage.Shared.Sounds)
local Steps = require("./Steps")
local Speed = require("./Speed")
local View = require(ReplicatedStorage.Shared.Hideout.View)
local Vision = require("./Vision")
local Walk = require(ReplicatedStorage.Shared.Hideout.Walk)
local Warm = require("./Warm")
local WorldSounds = require(ReplicatedStorage.Shared.WorldSounds)

export type Way = "above" | "room" | "walk"

local HideoutPlace = {}

local ABOVE = CFrame.lookAt(View.EYE, View.AT)
local ABOVE_FIELD, FIELD = View.FIELD, 66
local GLOW = 9 -- how fast a pane before a room gets clearer or darker
local BACK: { [string]: number } = { kitchen = 16, still = 14 } -- steps back from those with a bare wall behind
local TURN = 0.22 -- degrees per pixel of the mouse
local STICK = 150 -- degrees per second with a thumbstick
local stride = 5.2 -- studs between footfalls, longer when running
local SHADE = 0.4 -- seconds between looks at which lamps are near
local EARLY = 0.1 -- seconds between two rooms that are built before anybody comes

-- What belongs to the look down here; the rest of the lobby has its own.
local AIR: { [string]: any } = {
	-- Lamps only add to it, and without power some of it goes (View.gloom).
	Ambient = Color3.fromRGB(122, 120, 128),
	OutdoorAmbient = Color3.fromRGB(122, 120, 128),
	Brightness = 0,
	ClockTime = 0,
	EnvironmentDiffuseScale = 0,
	EnvironmentSpecularScale = 0.2,
	ExposureCompensation = 0.4,
	-- From above it is 290 studs away: nothing of it may drown in mist.
	FogStart = 400,
	FogEnd = 4000,
}
local NIGHT = Color3.fromRGB(7, 7, 9) -- on the range with its lamps off: to try lights and night vision
local SHADE_COLOUR = Color3.fromRGB(6, 8, 12)
local GLOOM = Color3.fromRGB(View.GLOOM[1], View.GLOOM[2], View.GLOOM[3])
local DIM = 5 -- how fast it gets dark when the generator stops
local HIGH_UP = -- from above (Hideout/View)
	Color3.fromRGB(View.AMBIENT[1], View.AMBIENT[2], View.AMBIENT[3])

-- What makes a noise, by model: the sound system plays `Sound` for everything
-- tagged Hum whose `On` isn't false.
local HUMS: { [string]: string } = {
	genset_small = "generator",
	genset_diesel = "generator",
	genset_silent = "generator",
	filter_columns = "water",
	filter_plant = "water",
	rack_open = "server",
	rack_pair = "server",
	rack_row = "server",
	stove = "heater",
	air_unit = "vent",
	vent_duct = "vent",
	bench_steel = "workbench",
	cellar_workbench_3 = "workbench",
	cellar_generator_1 = "generator",
	cellar_generator_2 = "generator",
	cellar_generator_3 = "generator",
	cellar_server_1 = "server",
	cellar_server_2 = "server",
	cellar_server_3 = "server",
	cellar_water_2 = "water",
	cellar_water_3 = "water",
	fan_shaft = "fan",
	ac_unit = "fan",
	air_scrubber = "scrubber",
	battery_bank = "battery",
	still = "still",
	washing_machines = "washer",
	ice_chest = "fridge",
	wall_clock = "clock",
	fire_drum = "fire",
}
local POWERLESS: { [string]: boolean } = { heater = true, still = true, clock = true, fire = true }

type Layers = { [string]: Folder }
type Built = { look: string, part: Place.Part, layers: Layers, drawn: boolean }

local root: Folder? = nil
local built: { [string]: Built } = {} -- "shell" and every room
local coming: { [string]: { look: string, names: { string } } } = {} -- rooms that wait for models
local home: Homecoming.Shown? = nil -- by the main door
local homeOf: { any } = {} -- the raid and the backpack it was made for
local changed = false -- since the lamps were last counted
local most = math.huge -- rooms that may still be built in this frame
local prepared, preparedAt = false, 0 -- all of them once, before anybody came
local solids: { Walk.Solid } = {}
local levels: { [string]: number } = {} -- of every station
local lit: boolean? = nil
local dim = false -- the range's own switch is off
local dimmed = false -- and its lamps are
local gloom: number? = nil -- how dark it is now, nil before the first look
local lamps: { { light: Light, at: Vector3 } } = {}
local shadedAt = -SHADE
local air = Air.new(table.clone(AIR))
local inside = false

local way: Way = "above"
local target = "" -- which view the camera is at or flying to
local from, fromField, flown = ABOVE, ABOVE_FIELD, 1

-- The dark panes before the rooms, there only from above.
type Over = { id: string?, part: Part, clear: number, now: number }
local over: { Over } = {}
local overLook = ""

local x, z = Walk.START.x, Walk.START.z
local yaw, pitch = Walk.START.turn, 0
local stepped = 0
local feet = Place.floor(x, z) -- follows the floor, so stairs are smooth

local function build(name: string, look: string, make: () -> { Place.Part }, drawn: boolean?)
	local old = built[name]
	if old and old.look == look then
		coming[name] = nil -- it may have been asked to look otherwise in between
		return
	elseif most < 1 then
		coming[name] = coming[name] or { look = look, names = {} } -- its turn comes
		return
	end
	local wait = coming[name]
	if wait and wait.look == look and not Models.here(wait.names) then
		return
	end
	local parts = make()
	local sketches = {}
	for _, part in parts do
		for _, sketch in part :: { [string]: any } do
			table.insert(sketches, sketch)
		end
	end
	local names = Builder.needs(sketches)
	if not Models.here(names) then
		coming[name] = { look = look, names = names }
		Models.with(names, function() end)
		return
	end
	coming[name] = nil
	most -= 1
	if old then
		for _, folder in old.layers do
			folder:Destroy()
		end
	end
	local layers: Layers = {}
	for i, part in parts do
		for layer, sketch in part :: { [string]: any } do
			local folder = Builder.build(`{name}_{layer}`, sketch)
			folder.Parent = root
			layers[`{layer}{i}`] = folder
		end
	end
	built[name] = { look = look, part = parts[1], layers = layers, drawn = drawn == true }
	changed = true
end

-- Whether this room comes as it was drawn in one piece. Nil while it isn't known
-- yet whether the game has the models.
local function drawn(names: { string }?): boolean?
	if names == nil then
		return false
	elseif not Models.here(names) then
		Models.with(names, function() end)
		return nil
	end
	for _, name in names do
		if Models.missing(name) then
			return false
		end
	end
	return true
end

-- What lies about in a drawn room.
local function scatter(id: string, items: { Homecoming.Lies })
	local folder = Instance.new("Folder")
	folder.Name = `{id}_items`
	folder.Parent = root
	built[id].layers.items = folder
	for _, item in items do
		Lying.model(item.id, item.look, function(model: Model, size: Vector3)
			if folder.Parent == nil then
				model:Destroy() -- the room looks otherwise by now
				return
			end
			local across = item.along and size.Z > size.X
			model:PivotTo(item.at * CFrame.Angles(0, if across then math.pi / 2 else 0, 0))
			model.Parent = folder
		end, item.upright)
	end
end

-- Hangs the panes before the rooms, when what they tell has changed.
local function hang(state: Hideout.State, parent: Folder)
	local rooms: { [string]: View.Room }, look = {}, ""
	for _, spot in Place.spots do
		local room = {
			built = levels[spot.id] or 0,
			busy = state.work[spot.id] ~= nil,
			known = Place.known(spot.id, levels),
		}
		rooms[spot.id] = room
		look ..= `{room.built > 0} {room.busy} {room.known} `
	end
	if look == overLook then
		return
	end
	overLook = look
	table.clear(over)
	local old = parent:FindFirstChild("over")
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "over"
	folder.Parent = parent
	for _, pane in View.shade(rooms) do
		local part = Instance.new("Part")
		part.Name = pane.id or "floor"
		part.Anchored, part.CanCollide, part.CanTouch, part.CanQuery = true, false, false, false
		part.CastShadow = false
		part.Material = Enum.Material.SmoothPlastic
		part.Color = SHADE_COLOUR
		part.Transparency = 1
		part.Size = Vector3.new(pane.size[1], 0.05, pane.size[2])
		part.CFrame = CFrame.new(pane.at[1], pane.at[2], pane.at[3])
		part.Parent = folder
		table.insert(over, { id = pane.id, part = part, clear = pane.clear, now = pane.clear })
	end
	-- Nothing but black round it all, whatever the sky does.
	local under = Instance.new("Part")
	under.Name = "under"
	under.Anchored, under.CanCollide, under.CanTouch, under.CanQuery = true, false, false, false
	under.Color = Color3.new()
	under.Material = Enum.Material.SmoothPlastic
	under.Size = Vector3.new(2000, 1, 2000)
	under.CFrame = CFrame.new(View.AT.X, -12, View.AT.Z)
	under.Parent = folder
end

-- The hall and what belongs to all rooms is in the middle.
local function roomAt(id: string): Vector3
	local spot = Hideout.room(id) and Place.spot(id)
	return if spot then Vector3.new(spot.x, spot.y, spot.z) else Vector3.zero
end

-- Builds what changed since the last time.
local function refresh(state: Hideout.State)
	local folder = root
	if folder == nil then
		folder = Instance.new("Folder")
		folder.Name = "Hideout"
		root = folder
	end
	HideoutShow.refresh(state, folder :: Folder)
	for _, room in Hideout.list do
		levels[room.id] = Hideout.level(state, room.id)
	end
	local stage = Place.stage(levels)
	local renewed = drawn(Cellar.things())
	if renewed == nil then
		coming.things = { look = "", names = Cellar.things() }
		return
	end
	local camp = drawn(Cellar.camp())
	if camp == nil then
		coming.things = { look = "", names = Cellar.camp() }
		return
	end
	coming.things = nil
	local function furnish(part: Place.Part, id: string?): Place.Part
		part = Cellar.settle(part, camp and renewed)
		return if renewed then Cellar.renew(part, id, id and levels[id]) else part
	end
	local hall = drawn(Cellar.shell(stage))
	if hall == nil then
		coming.shell = { look = "", names = Cellar.shell(stage) }
	else
		build("shell", `{stage} {hall}`, function()
			return { furnish(Place.shell(stage, hall)) }
		end, hall)
	end
	if built.shell then
		local north = Place.known("gym", levels)
		build("above", tostring(north), function()
			return { { cut = View.cut(north) } :: any }
		end)
		hang(state, folder :: Folder)
	end
	for _, room in Hideout.list do
		local level, work = levels[room.id], state.work[room.id] ~= nil
		local worn: { [number]: boolean }, look = {}, `{level} {work}`
		if room.id == "gear" then
			for i, set in state.stands do
				worn[i] = next(set) ~= nil
				look ..= ` {worn[i]}`
			end
		end
		local whole = drawn(Cellar.needs(room.id, level))
		if whole == nil then
			coming[room.id] = { look = "", names = Cellar.needs(room.id, level) :: { string } }
			continue
		end
		look ..= if whole then " drawn" else ""
		local old = built[room.id]
		build(room.id, look, function()
			local parts = { furnish(Place.room(room.id, level, worn, whole), room.id) }
			if work then
				table.insert(parts, furnish(Place.site(room.id)))
			end
			return parts
		end, whole)
		if whole and built[room.id] ~= old then
			scatter(room.id, Cellar.items(room.id, level))
		end
	end
	local progress, person = ProgressClient.get(), InventoryClient.person()
	if progress then
		local last, bag = progress.record.last[1], person and person.parts and person.parts.backpack
		local bagId = bag and bag.id
		if not home or homeOf[1] ~= last or homeOf[2] ~= bagId then
			home, homeOf = Homecoming.of(last, bagId), { last :: any, bagId }
		end
		local shown, old = home :: Homecoming.Shown, built.home
		build("home", shown.look, function()
			return { furnish(Homecoming.of(last, bagId).part) } -- furnishing changes it
		end)
		if built.home ~= old then
			scatter("home", shown.items)
		end
	end
	if not changed or next(coming) then
		return
	end
	changed = false
	dimmed = false -- new lamps burn
	local parts = { built.shell.part }
	if built.home then
		table.insert(parts, built.home.part)
	end
	for _, room in Hideout.list do
		table.insert(parts, built[room.id].part)
		if state.work[room.id] then
			table.insert(parts, Place.site(room.id))
		end
	end
	solids = Walk.solids(parts)
	x, z = Walk.step(solids, x, z, 0, 0) -- out of whatever was just put there
	if not Walk.free(solids, x, z) then
		x, z = Walk.START.x, Walk.START.z
	end
	lit = nil
	lamps, shadedAt = {}, -SHADE
	local bright: { Glow.Lamp } = {}
	local rooms: { Vector3 } = {} -- where the room of each lamp is
	local source = roomAt("generator")
	HideoutAlive.clear(source)
	for id, each in built do
		local room = roomAt(id)
		local far = (room - source).Magnitude
		for name, layer in each.layers do -- the ceiling's may be put away
			for _, part in layer:GetDescendants() do
				if part:IsA("BasePart") then
					HideoutAlive.part(part, room, far)
				elseif part:IsA("Light") and part.Parent and part.Parent:IsA("BasePart") then
					table.insert(lamps, { light = part, at = part.Parent.Position })
					table.insert(rooms, room)
					local own = (part:GetAttribute("Bright") or part.Brightness) :: number
					part:SetAttribute("Bright", own)
					local at = part.Parent.Position
					table.insert(bright, {
						at = { at.X, at.Y, at.Z },
						range = (part :: any).Range,
						bright = own,
						fire = string.sub(name, 1, 4) == "fire",
					})
				end
			end
		end
	end
	for i, share in Glow.shares(bright) do
		local lamp = bright[i]
		HideoutAlive.lamp(
			lamps[i].light,
			lamp.bright * share,
			lamp.fire,
			rooms[i],
			(rooms[i] - source).Magnitude
		)
	end
	Builder.report("Hideout")
end

-- Machines run on the generator; fires and the clock go by themselves.
local function hum(on: boolean)
	for _, each in built do
		for _, layer in each.layers do
			for _, model in layer:GetChildren() do
				local sound = HUMS[(string.gsub(model.Name, "^cellar_thing_", ""))]
				if sound then
					model:SetAttribute("Sound", sound)
					model:SetAttribute("On", on or POWERLESS[sound] == true)
					model:AddTag("Hum")
				end
			end
		end
	end
end

local function burn(dt: number, on: boolean)
	if lit ~= on then
		lit = on
		hum(on)
	end
	HideoutAlive.frame(dt, os.clock(), on)
end

-- The lamps of the range alone, by the switch on its wall.
local function dusk(off: boolean)
	if dimmed == off then
		return
	end
	dimmed = off
	RangeTargets.light(not off)
	local range = built.range
	HideoutAlive.dim(off, function(part: BasePart)
		if range == nil then
			return false
		end
		for _, layer in range.layers do
			if part:IsDescendantOf(layer) then
				return true
			end
		end
		-- Of the hall's own piece what stands in there.
		local at = part.Position
		return at.X > Place.RANGE.from and math.abs(at.Z) < Place.RANGE.z
	end)
end

local function enter()
	air:put()
	if not inside then
		inside = true
		lit, gloom = nil, nil
		HideoutAlive.enter()
		target = ""
	end
	if root and root.Parent == nil then
		root.Parent = workspace
	end
end

-- Before anybody comes: one room after the other, so that the first look down here
-- doesn't have to wait for all of them. Called every frame while something else is shown.
function HideoutPlace.early(ask: () -> Hideout.State?)
	if prepared or inside or os.clock() - preparedAt < EARLY then
		return
	end
	preparedAt = os.clock()
	local state = ask()
	if state == nil then
		return
	end
	most = 1
	refresh(state)
	most = math.huge
	prepared = not changed and next(coming) == nil
	if prepared and root then
		Warm.surfaces(root)
		local parts = root:GetDescendants()
		task.spawn(function()
			ContentProvider:PreloadAsync(parts)
		end)
	end
end

-- Another page is open: the place rests, and the light is as it was.
function HideoutPlace.hide()
	if not inside then
		return
	end
	inside, dim = false, false
	HideoutRange.putDown()
	HideoutRange.stand(false)
	air:away()
	if root then
		root.Parent = nil
	end
	local camera = workspace.CurrentCamera
	if camera then
		camera.CameraType = Enum.CameraType.Custom
		camera.FieldOfView = 70
	end
end

-- Into a room from its opening, with the room left of the panel.
local function into(id: string): (CFrame, number)
	if built[id] and built[id].drawn then
		return Cellar.view(id)
	end
	local spot = Place.spot(id)
	local wide, deep = Place.size(spot)
	-- A small one is seen from a few steps back.
	local eye, to = -2.4, 12
	if spot.wide then
		eye, to = deep * 0.7 - (BACK[id] or math.max(11, wide * 1.15)), deep * 0.7
	end
	local ex, ez = Place.at(spot, wide / 4, eye)
	local tx, tz = Place.at(spot, 0, to)
	local at = Vector3.new(ex, spot.y + 6.4, ez)
	local side = CFrame.lookAt(at, Vector3.new(tx, spot.y + 4.4, tz)) * CFrame.Angles(0, math.rad(-20), 0)
	return CFrame.lookAt(at, at + side.LookVector), FIELD -- level again
end

local function stick(key: Enum.KeyCode): Vector2
	for _, each in UserInputService:GetGamepadState(Enum.UserInputType.Gamepad1) do
		if each.KeyCode == key and each.Position.Magnitude > 0.15 then
			return Vector2.new(each.Position.X, each.Position.Y)
		end
	end
	return Vector2.zero
end

local function key(code: Enum.KeyCode): number
	return if UserInputService:IsKeyDown(code) then 1 else 0
end

local function stroll(dt: number)
	-- Turn first, then walk where you look.
	local mouse, turn = UserInputService:GetMouseDelta(), stick(Enum.KeyCode.Thumbstick2)
	local fast = STICK * Settings.turn() * dt
	yaw -= mouse.X * TURN + turn.X * fast
	pitch = math.clamp(pitch - mouse.Y * TURN + turn.Y * fast, -80, 80)
	local move = stick(Enum.KeyCode.Thumbstick1)
	local side = key(Enum.KeyCode.D) - key(Enum.KeyCode.A) + move.X
	local ahead = key(Enum.KeyCode.W) - key(Enum.KeyCode.S) + move.Y
	local long = math.sqrt(side * side + ahead * ahead)
	if long < 0.05 then
		Mover.velocity = Vector3.zero
		return
	end
	-- Nobody runs with a loaded gun down here.
	local runs = Input.held("sprint") and ahead > 0 and not HideoutRange.holding()
	local speed = if runs then Walk.RUN else Walk.SPEED
	local go = speed * math.min(1, long) / long * dt
	local a = math.rad(yaw)
	local dx = (side * math.cos(a) - ahead * math.sin(a)) * go
	local dz = (-side * math.sin(a) - ahead * math.cos(a)) * go
	local nx, nz = Walk.step(solids, x, z, dx, dz)
	stepped += math.sqrt((nx - x) ^ 2 + (nz - z) ^ 2)
	Mover.velocity = Vector3.new(nx - x, 0, nz - z) / dt -- the gun in the hands swings with it
	x, z = nx, nz
	if stepped > stride then
		stepped = 0
		stride = WorldSounds.stride(speed)
		Sfx.at((Steps.take({ "concrete" }, speed)), Vector3.new(x, feet, z), if runs then 0.36 else 0.22, 60)
	end
end

local function goal(room: string?): (CFrame, number)
	if way == "walk" then
		local bob = math.sin(stepped / stride * math.pi) * 0.07
		return CFrame.new(x, feet + Walk.EYE + bob, z) * CFrame.fromOrientation(
			math.rad(pitch),
			math.rad(yaw),
			0
		),
			FIELD
	elseif room then
		return into(room)
	end
	return ABOVE, ABOVE_FIELD
end

-- Shadows cost the most of all: only the lamps nearest to the eyes throw them, as
-- many as this machine can take.
local function shade(eye: Vector3)
	if os.clock() - shadedAt < SHADE then
		return
	end
	shadedAt = os.clock()
	table.sort(lamps, function(a: { light: Light, at: Vector3 }, b: { light: Light, at: Vector3 })
		return (a.at - eye).Magnitude < (b.at - eye).Magnitude
	end)
	for i, lamp in lamps do
		lamp.light.Shadows = i <= Speed.now().shadows
	end
end

-- Whether you can shoot from where you stand.
local function shooting(): boolean
	return (levels.range or 0) > 0 and Practice.at(x, z)
end

-- One frame. `free` is whether keys and mouse walk now.
-- `pointed` is the room under the pointer, from above.
function HideoutPlace.frame(
	dt: number,
	state: Hideout.State,
	how: Way,
	room: string?,
	free: boolean,
	pointed: string?
)
	refresh(state)
	enter()
	burn(dt, state.power.on)
	local camera = workspace.CurrentCamera
	if camera == nil then
		return
	end
	way = how
	local to = if how == "room" then `room {room}` else how
	if to ~= target then
		from, fromField = camera.CFrame, camera.FieldOfView
		flown = if target == "" then 1 else 0 -- the first look needs no flight
		target = to
	end
	if how == "walk" and free then
		stroll(dt)
	end
	feet += (Place.floor(x, z) - feet) * (1 - math.exp(-dt * 14))
	local at, field = goal(room)
	flown = math.min(1, flown + dt / View.time(from.Position, at.Position))
	local share = Ease.smooth(flown)
	camera.CameraType = Enum.CameraType.Scriptable
	if flown < 1 then
		camera.CFrame = View.way(from, at, share)
		camera.FieldOfView = Ease.lerp(fromField, field, share)
	else
		camera.CFrame, camera.FieldOfView = at, field
	end
	shade(camera.CFrame.Position)
	RangeTargets.build(levels.range or 0, root)
	local there = how == "walk" and shooting()
	if not there then
		dim = false -- nobody leaves it dark
		HideoutRange.putDown()
	end
	HideoutRange.stand(there)
	dusk(dim)
	if there and free and flown >= 1 then
		HideoutRange.frame(dt)
		-- The kick stays in the eyes.
		pitch, yaw = camera.CFrame:ToOrientation()
		pitch, yaw = math.deg(pitch), math.deg(yaw)
	end
	-- Ceiling and south wall are in the way from above, and there is another light.
	local high = camera.CFrame.Position.Y
	local open, aloft = high > View.LOW, View.aloft(high)
	local dark = View.gloom(Place.stage(levels), lit == true)
	local now = gloom or dark
	now += (dark - now) * (1 - math.exp(-dt * DIM))
	gloom = now
	local ambient = (if dim then NIGHT else AIR.Ambient:Lerp(GLOOM, now)):Lerp(HIGH_UP, aloft)
	local exposure =
		Ease.lerp(AIR.ExposureCompensation, View.exposure(Place.stage(levels)) - View.OUTAGE * now, aloft)
	if there then
		ambient, exposure = Vision.lift(ambient, exposure)
	end
	air.wants.Ambient, air.wants.OutdoorAmbient = ambient, ambient
	air.wants.ExposureCompensation = exposure
	air.wants.Brightness = View.SUN * aloft
	air.wants.ClockTime = if aloft > 0 then View.HOUR else AIR.ClockTime
	air:put()
	for _, each in over do
		local clear = if each.id and each.id == pointed then (1 + each.clear) / 2 else each.clear
		each.now += (clear - each.now) * (1 - math.exp(-dt * GLOW))
		each.part.Transparency = 1 - (1 - each.now) * aloft
	end
	local panes = root and root:FindFirstChild("over")
	if panes then
		for _, part in panes:GetChildren() do
			if part.Name == "under" then
				(part :: Part).Transparency = if open then 0 else 1
			end
		end
	end
	for _, each in built do
		for name, folder in each.layers do
			local layer = string.match(name, "^%a+")
			if layer == "lid" or layer == "near" then
				folder.Parent = if open then nil else root
			elseif layer == "cut" then
				folder.Parent = if open then root else nil
			end
		end
	end
end

-- Straight behind the bench of the range, with the targets ahead.
function HideoutPlace.toRange()
	x, z, yaw, pitch = Papers.STAND, Papers.MIDDLE, -90, 0
	feet = Place.floor(x, z)
	target = "" -- no flight through the walls
end

-- At the switch of the range's lamps, and whether they burn.
function HideoutPlace.switch(): (boolean, boolean)
	return shooting() and Papers.atSwitch(x, z, yaw), not dim
end

function HideoutPlace.press()
	dim = not dim
	local at = Papers.SWITCH
	Sfx.at(Sounds.takes("work/switch"), Vector3.new(at.x, at.y, at.z), 0.5, 40)
end

-- The room you can use from where you stand and look, or "bench" for the range's own.
function HideoutPlace.near(): string?
	return if shooting() then "bench" else Walk.near(x, z, math.rad(yaw) + math.pi)
end

-- Whether the camera is far above all of it, or on its way there.
function HideoutPlace.aloft(): boolean
	return way == "above"
end

-- Where every room is on the screen: its open front, so nothing is hidden.
function HideoutPlace.spots(): { [string]: { x: number, y: number } }
	local spots, pan = {}, Pointer.pan() -- the page can be bigger than the screen
	local camera = workspace.CurrentCamera
	for _, spot in Place.spots do
		if not Place.known(spot.id, levels) then
			continue
		end
		local sx, sz = Place.at(spot, 0, 1.5)
		local at = camera:WorldToViewportPoint(Vector3.new(sx, spot.y, sz))
		spots[spot.id] = { x = at.X + pan.X, y = at.Y + pan.Y }
	end
	return spots
end

-- The room under the pointer, seen from above.
function HideoutPlace.pointed(): string?
	local mouse = Pointer.at()
	local ray = workspace.CurrentCamera:ViewportPointToRay(mouse.X, mouse.Y)
	local at, to = ray.Origin, ray.Direction
	return Walk.pointed({ at.X, at.Y, at.Z }, { to.X, to.Y, to.Z }, levels)
end

return HideoutPlace
