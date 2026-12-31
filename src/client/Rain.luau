--!strict
-- Rain around the camera. Every streak falls down to the first thing below it, so
-- it stays dry under a roof while it pours outside the window. Where it lands it
-- splashes, and off the roofs nearby the water runs in thicker drops.
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Downpour = require(ReplicatedStorage.Shared.Effects.Downpour)
local Net = require(ReplicatedStorage.Shared.Net)
local Own = require("./Own")
local Pool = require("./Effects/Pool")
local Speed = require("./Speed")

local Rain = {}

local COLOUR = Color3.fromRGB(226, 233, 242)
local SKY = 60 -- studs above the camera from where one looks for a roof
local DEEP = 140 -- studs that look goes down
local AHEAD = 0.85 -- share of the streaks that is only in front of the camera
local ASIDE = math.rad(60) -- how far to each side that is
local TRIPS = 3 -- times a streak falls in one place before it looks for another
local HIDDEN = CFrame.new(0, -2000, 0)
local SPLASHES = 240 -- a second, in the heaviest rain on a good device
local SPLASH_NEAR, SPLASH_FAR = 1.5, 24 -- studs

local EDGES, EDGE_FAR = 36, 42 -- of roofs, and studs up to which they are looked for
local LOOKS = 90 -- a second
local DRIPS = 5 -- drops a second from each
local MOST_DRIPS = 110
local DRIP = Vector3.new(0.03, 0.55, 0.03)

type Streak = {
	layer: Downpour.Layer,
	part: BasePart,
	at: Vector3,
	column: Vector3,
	floor: number,
	trips: number,
}
type Drip = { from: Vector3, floor: number, born: number, takes: number }

local streaks: { Streak } = {}
local edges: { Downpour.Edge } = {}
local drips: { Drip } = {}
local dripParts: { BasePart } = {}
local random = Random.new()
local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Exclude

local function streak(size: Vector3, clear: number, folder: Instance): BasePart
	local part = Instance.new("Part")
	part.Name = "Drop"
	part.Anchored = true
	part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow = false, false, false, false
	part.Material = Enum.Material.SmoothPlastic
	part.Color = COLOUR
	part.Transparency = clear
	part.Size = size
	part.CFrame = HIDDEN
	part.Parent = folder
	return part
end

local function under(camera: CFrame, x: number, z: number): RaycastResult?
	return workspace:Raycast(Vector3.new(x, camera.Y + SKY, z), Vector3.new(0, -DEEP, 0), params)
end

-- Somewhere around the camera, more often in front of it.
local function around(camera: CFrame, far: number): Vector3
	local look = camera.LookVector
	local angle = if random:NextNumber() < AHEAD
		then math.atan2(look.Z, look.X) + random:NextNumber(-ASIDE, ASIDE)
		else random:NextNumber(0, 2 * math.pi)
	return camera.Position + Vector3.new(math.cos(angle) * far, 0, math.sin(angle) * far)
end

-- `slant` is how far the wind carries it for each stud it falls.
local function again(one: Streak, camera: CFrame, slant: Vector3, first: boolean)
	local layer = one.layer
	if one.trips <= 0 then
		local column = around(camera, Downpour.away(layer, random:NextNumber()))
		local way = slant - Vector3.yAxis
		local hit = workspace:Raycast(column - way * SKY, way * DEEP, params)
		one.column, one.floor = column, if hit then hit.Position.Y else camera.Y - DEEP
		one.trips = TRIPS
	end
	one.trips -= 1
	local tall = layer.rise + layer.sink
	local up = layer.rise - random:NextNumber(0, if first then tall else tall * 0.3)
	local beside = Vector3.new(random:NextNumber(-0.2, 0.2), 0, random:NextNumber(-0.2, 0.2))
	-- At the height of the eyes it is in its column.
	one.at = Vector3.new(one.column.X, camera.Y + up, one.column.Z) - slant * up + beside
end

local function setCount(count: number, folder: Instance, camera: CFrame, slant: Vector3)
	while #streaks < count do
		local layer = Downpour.LAYERS[Downpour.layer(#streaks + 1)]
		local size = Vector3.new(layer.thick, layer.long, layer.thick)
		local one: Streak = {
			layer = layer,
			part = streak(size, layer.clear, folder),
			at = Vector3.zero,
			column = Vector3.zero,
			floor = 0,
			trips = 0,
		}
		again(one, camera, slant, true)
		table.insert(streaks, one)
	end
	while #streaks > count do
		(table.remove(streaks) :: Streak).part:Destroy()
	end
end

local function splash(at: Vector3, normal: Vector3, name: string)
	local side = if math.abs(normal.X) > 0.9 then Vector3.zAxis else Vector3.xAxis
	Pool.play(name, CFrame.lookAt(at + normal * 0.03, at + normal, side))
end

-- One place on the ground near the camera, unless there is a roof over it.
local function splashNear(camera: CFrame)
	-- Evenly by distance, not by ground: far ones are small.
	local at = around(camera, random:NextNumber(SPLASH_NEAR, SPLASH_FAR))
	local hit = under(camera, at.X, at.Z)
	if hit and hit.Normal.Y > 0.5 and math.abs(hit.Position.Y - camera.Y) < SPLASH_FAR then
		splash(hit.Position, hit.Normal, "raindrop")
	end
end

local function lookForEdge(camera: CFrame)
	local at = around(camera, EDGE_FAR * math.sqrt(random:NextNumber()))
	local angle = random:NextInteger(0, 7) * math.pi / 4
	local found = Downpour.edge(function(x, z)
		local hit = under(camera, x, z)
		return if hit then { y = hit.Position.Y, normal = hit.Normal } else nil
	end, at.X, at.Z, Vector3.new(math.cos(angle), 0, math.sin(angle)))
	if found == nil then
		return
	end
	for _, edge in edges do
		if (edge.a - found.a).Magnitude < 1.2 then
			return
		end
	end
	table.insert(edges, found)
	if #edges > EDGES then
		table.remove(edges, 1)
	end
end

local function drop(edge: Downpour.Edge, now: number)
	local from = edge.a:Lerp(edge.b, random:NextNumber())
	table.insert(drips, {
		from = from,
		floor = edge.floor,
		born = now,
		takes = Downpour.takes(math.max(0.1, from.Y - edge.floor)),
	})
end

-- Lightning far away lights up the clouds twice.
local function flash()
	local light = Instance.new("ColorCorrectionEffect")
	light.Parent = Lighting
	for _, bright in { 0.22, 0.05, 0.3, 0.12, 0 } do
		light.Brightness = bright
		task.wait(0.05)
	end
	light:Destroy()
end

-- Whole ones of `rate` a second, the rest is kept for the next frame.
local function due(kept: number, rate: number, dt: number): (number, number)
	local all = math.min(8, kept + rate * dt)
	return math.floor(all), all % 1
end

function Rain.start()
	Net.event("Thunder").OnClientEvent:Connect(flash)
	local folder = Instance.new("Folder")
	folder.Name = "Rain"
	folder.Parent = workspace
	local toSplash, toLook, toDrip = 0, 0, 0
	RunService.RenderStepped:Connect(function(dt)
		local rain = workspace:GetAttribute("Rain")
		local share = (if type(rain) == "number" then rain else 0) * Speed.now().rain
		local view = workspace.CurrentCamera
		if view == nil or (share == 0 and #streaks == 0) then
			return
		end
		local camera, now = view.CFrame, os.clock()
		params.FilterDescendantsInstances = Own.ignored(folder)
		local wind = workspace.GlobalWind
		local slant = Vector3.new(wind.X, 0, wind.Z) / Downpour.FALL
		setCount(math.floor(Downpour.MOST * share), folder, camera, slant)
		local fall = Vector3.new(wind.X, -Downpour.FALL, wind.Z)
		local turn = CFrame.lookAt(Vector3.zero, fall) * CFrame.Angles(math.pi / 2, 0, 0)
		local parts: { BasePart }, frames: { CFrame } = {}, {}
		for i, one in streaks do
			one.at += fall * dt
			local layer, away = one.layer, one.at - camera.Position
			if math.max(math.abs(away.X), math.abs(away.Z)) > layer.to * 1.3 then
				one.trips = 0
				again(one, camera, slant, true)
			elseif
				away.Y < -layer.sink
				-- Under a roof it goes on falling unseen, or all of them would start again every frame.
				or one.at.Y < one.floor and one.floor < camera.Y + layer.rise * 0.3
			then
				again(one, camera, slant, false)
			end
			parts[i] = one.part
			frames[i] = if one.at.Y - layer.long / 2 > one.floor then turn + one.at else HIDDEN
		end

		local count
		count, toSplash = due(toSplash, SPLASHES * share, dt)
		for _ = 1, count do
			splashNear(camera)
		end
		count, toLook = due(toLook, LOOKS * share, dt)
		for _ = 1, count do
			lookForEdge(camera)
		end
		for i = #edges, 1, -1 do
			if (edges[i].a - camera.Position).Magnitude > EDGE_FAR * 1.4 then
				table.remove(edges, i)
			end
		end
		count, toDrip = due(toDrip, DRIPS * #edges * share, dt)
		for _ = 1, count do
			if #edges > 0 and #drips < MOST_DRIPS then
				drop(edges[random:NextInteger(1, #edges)], now)
			end
		end
		for i = #drips, 1, -1 do
			local one = drips[i]
			if now - one.born >= one.takes then
				splash(Vector3.new(one.from.X, one.floor, one.from.Z), Vector3.yAxis, "drip")
				table.remove(drips, i)
			end
		end
		while #dripParts < #drips do
			table.insert(dripParts, streak(DRIP, 0.35, folder))
		end
		for i, part in dripParts do
			local one = drips[i]
			table.insert(parts, part)
			table.insert(
				frames,
				if one
					then CFrame.new(one.from - Vector3.new(0, Downpour.fallen(now - one.born), 0))
					else HIDDEN
			)
		end
		workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
	end)
end

return Rain
