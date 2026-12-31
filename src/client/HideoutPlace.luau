--!strict
-- The hideout standing in the world, on the player's own screen only: rooms as
-- they are built (Hideout/Place), lamps that go out with the generator, and the
-- three ways to look at it: from above, into a room, or walking through it.
-- HideoutScreen says which.
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Builder = require(ReplicatedStorage.Shared.Map.Builder)
local Cellar = require(ReplicatedStorage.Shared.Hideout.Cellar)
local Ease = require(ReplicatedStorage.Shared.Core.Ease)
local Hideout = require(ReplicatedStorage.Shared.Hideout)
local HideoutRange = require("./HideoutRange")
local HideoutShow = require("./HideoutShow")
local Input = require("./Input")
local Lying = require("./Lying")
local Models = require("./Models")
local Mover = require("./Mover")
local Place = require(ReplicatedStorage.Shared.Hideout.Place)
local Pointer = require("./Pointer")
local Practice = require(ReplicatedStorage.Shared.Hideout.Practice)
local Sfx = require("./Sfx")
local Steps = require("./Steps")
local Speed = require("./Speed")
local Walk = require(ReplicatedStorage.Shared.Hideout.Walk)
local WorldSounds = require(ReplicatedStorage.Shared.WorldSounds)

export type Way = "above" | "room" | "walk"

local HideoutPlace = {}

local ABOVE = CFrame.lookAt(Place.above.eye, Place.above.at)
local ABOVE_FIELD, FIELD = Place.above.field, 66
local BACK: { [string]: number } = { kitchen = 16, still = 14 } -- steps back from those with a bare wall behind
local FLY = 0.7 -- seconds from one view to the next
local TURN = 0.22 -- degrees per pixel of the mouse
local STICK = 150 -- degrees per second with a thumbstick
local stride = 5.2 -- studs between footfalls, longer when running
local SHADE = 0.4 -- seconds between looks at which lamps are near

-- What belongs to the look down here; the rest of the lobby has its own.
local AIR: { [string]: any } = {
	Ambient = Color3.fromRGB(88, 88, 94),
	OutdoorAmbient = Color3.fromRGB(88, 88, 94),
	Brightness = 0,
	ClockTime = 0,
	EnvironmentDiffuseScale = 0,
	EnvironmentSpecularScale = 0.2,
	ExposureCompensation = 0.4,
	-- From above it is 160 studs away: nothing of it may drown in mist.
	FogStart = 400,
	FogEnd = 4000,
}
local DARK = Color3.fromRGB(122, 120, 128) -- Ambient without power: gloomy, but one finds the way
-- From above everything has to be told apart, even with a single lamp. With all
-- of them on, white rooms would be nothing but white.
local HIGH_UP = {
	on = { ambient = Color3.fromRGB(110, 108, 104), exposure = -0.1 },
	off = { ambient = Color3.fromRGB(215, 206, 190), exposure = 0.4 },
}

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
local changed = false -- since the lamps were last counted
local solids: { Walk.Solid } = {}
local levels: { [string]: number } = {} -- of every station
local lit: boolean? = nil
local glows: { { part: BasePart, material: Enum.Material, colour: Color3 } } = {}
local lamps: { { light: Light, at: Vector3 } } = {}
local shadedAt = -SHADE
local before: { [string]: any }? = nil -- the Lighting from outside

local way: Way = "above"
local target = "" -- which view the camera is at or flying to
local from, fromField, flown = ABOVE, ABOVE_FIELD, 1

local x, z = Walk.START.x, Walk.START.z
local yaw, pitch = Walk.START.turn, 0
local stepped = 0
local feet = Place.floor(x, z) -- follows the floor, so stairs are smooth

local function build(name: string, look: string, make: () -> { Place.Part }, drawn: boolean?)
	local old = built[name]
	if old and old.look == look then
		coming[name] = nil -- it may have been asked to look otherwise in between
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
local function drawn(id: string, level: number): boolean?
	local names = Cellar.needs(id, level)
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
local function scatter(id: string, level: number)
	local folder = Instance.new("Folder")
	folder.Name = `{id}_items`
	folder.Parent = root
	built[id].layers.items = folder
	for _, item in Cellar.items(id, level) do
		Lying.model(item.id, nil, function(model: Model)
			if folder.Parent == nil then
				model:Destroy() -- the room looks otherwise by now
				return
			end
			model:PivotTo(item.at)
			model.Parent = folder
		end)
	end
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
	build("shell", tostring(stage), function()
		return { Place.shell(stage) }
	end)
	for _, room in Hideout.list do
		local level, work = levels[room.id], state.work[room.id] ~= nil
		local worn: { [number]: boolean }, look = {}, `{level} {work}`
		if room.id == "gear" then
			for i, set in state.stands do
				worn[i] = next(set) ~= nil
				look ..= ` {worn[i]}`
			end
		end
		local whole = drawn(room.id, level)
		if whole == nil then
			coming[room.id] = { look = "", names = Cellar.needs(room.id, level) :: { string } }
			continue
		end
		look ..= if whole then " drawn" else ""
		local old = built[room.id]
		build(room.id, look, function()
			local parts = { Place.room(room.id, level, worn, whole) }
			if work then
				table.insert(parts, Place.site(room.id))
			end
			return parts
		end, whole)
		if whole and built[room.id] ~= old then
			scatter(room.id, level)
		end
	end
	if not changed or next(coming) then
		return
	end
	changed = false
	local parts = { built.shell.part }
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
	glows, lamps, shadedAt = {}, {}, -SHADE
	for _, each in built do
		for _, layer in each.layers do -- the ceiling's may be put away
			for _, part in layer:GetDescendants() do
				if part:IsA("Light") and part.Parent and part.Parent:IsA("BasePart") then
					table.insert(lamps, { light = part, at = part.Parent.Position })
				end
				-- A lamp's own light, a screen, a dial. `flame` needs no power.
				if not part:IsA("BasePart") or part.Material ~= Enum.Material.Neon then
					continue
				end
				if string.sub(part.Name, 1, 5) ~= "flame" then
					table.insert(glows, { part = part, material = part.Material, colour = part.Color })
				end
			end
		end
	end
	Builder.report("Hideout")
end

-- Machines run on the generator; fires and the clock go by themselves.
local function hum(on: boolean)
	for _, each in built do
		for _, layer in each.layers do
			for _, model in layer:GetChildren() do
				local sound = HUMS[model.Name]
				if sound then
					model:SetAttribute("Sound", sound)
					model:SetAttribute("On", on or POWERLESS[sound] == true)
					model:AddTag("Hum")
				end
			end
		end
	end
end

local function burn(on: boolean)
	if lit == on then
		return
	end
	lit = on
	hum(on)
	for _, each in built do
		for name, folder in each.layers do
			if string.sub(name, 1, 4) ~= "fire" then
				for _, light in folder:GetDescendants() do
					if light:IsA("Light") then
						light.Enabled = on
					end
				end
			end
		end
	end
	for _, glow in glows do
		glow.part.Material = if on then glow.material else Enum.Material.SmoothPlastic
		glow.part.Color = if on then glow.colour else glow.colour:Lerp(Color3.new(0.1, 0.1, 0.1), 0.75)
	end
end

local function enter()
	if before == nil then
		local old = {}
		for name, value in AIR do
			old[name] = (Lighting :: any)[name];
			(Lighting :: any)[name] = value
		end
		before = old
		lit = nil
		target = ""
	end
	if root and root.Parent == nil then
		root.Parent = workspace
	end
end

-- Another page is open: the place rests, and the light is as it was.
function HideoutPlace.hide()
	local old = before
	if old == nil then
		return
	end
	before = nil
	HideoutRange.putDown()
	for name, value in old do
		(Lighting :: any)[name] = value
	end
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
	return CFrame.lookAt(Vector3.new(ex, spot.y + 6.4, ez), Vector3.new(tx, spot.y + 4.4, tz))
		* CFrame.Angles(0, math.rad(-20), 0),
		FIELD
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
	yaw -= mouse.X * TURN + turn.X * STICK * dt
	pitch = math.clamp(pitch - mouse.Y * TURN + turn.Y * STICK * dt, -80, 80)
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
		Sfx.at((Steps.take("concrete", speed)), Vector3.new(x, feet, z), if runs then 0.36 else 0.22, 60)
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
function HideoutPlace.frame(dt: number, state: Hideout.State, how: Way, room: string?, free: boolean)
	refresh(state)
	enter()
	burn(state.power.on)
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
	flown = math.min(1, flown + dt / FLY)
	local at, field = goal(room)
	local share = Ease.smooth(flown)
	camera.CameraType = Enum.CameraType.Scriptable
	camera.CFrame = from:Lerp(at, share)
	camera.FieldOfView = Ease.lerp(fromField, field, share)
	shade(camera.CFrame.Position)
	if how ~= "walk" or not shooting() then
		HideoutRange.putDown()
	elseif free and flown >= 1 and HideoutRange.holding() then
		HideoutRange.frame(dt)
		-- The kick stays in the eyes.
		pitch, yaw = camera.CFrame:ToOrientation()
		pitch, yaw = math.deg(pitch), math.deg(yaw)
	end
	-- Ceiling and south wall are in the way from above.
	local open = how == "above" or flown < 0.6 and from.Position.Y > Place.TOP
	local high = if lit then HIGH_UP.on else HIGH_UP.off
	local ambient = if open then high.ambient elseif lit then AIR.Ambient else DARK
	if Lighting.Ambient ~= ambient then
		Lighting.Ambient, Lighting.OutdoorAmbient = ambient, ambient
		Lighting.ExposureCompensation = if open then high.exposure else AIR.ExposureCompensation
	end
	for _, each in built do
		for name, folder in each.layers do
			if string.sub(name, 1, 3) == "lid" or string.sub(name, 1, 4) == "near" then
				folder.Parent = if open then nil else root
			end
		end
	end
end

-- The room you can use from where you stand, or "bench" for the range's own.
function HideoutPlace.near(): string?
	return if shooting() then "bench" else Walk.near(x, z)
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
