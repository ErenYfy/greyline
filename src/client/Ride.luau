--!strict
-- The bus that takes you out. While you stand at a way out that has one, it
-- comes out of the mist and stops down the road. Once you're out it is seen
-- driving away (client/WayOut). Only you see it. View/Ride has the numbers.
--
-- The way out says where: RideWay on the Extract part, the points of its road as
-- text (Ride.write), or only RideFrom and RideTo; all on the ground under the
-- middle of the bus. The model is Props/ride_bus: it stands on its
-- pivot, front to -Z, with parts named wheel_* and lamps_*. Without the model
-- there are only its lights and sounds.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Ease = require(ReplicatedStorage.Shared.Core.Ease)
local MenuSounds = require("./MenuSounds")
local Models = require("./Models")
local Net = require(ReplicatedStorage.Shared.Net)
local Pictures = require(ReplicatedStorage.Shared.Effects.Pictures)
local Pose = require(ReplicatedStorage.Shared.View.Ride)
local Sfx = require("./Sfx")
local Sounds = require(ReplicatedStorage.Shared.Sounds)

local Ride = {}

local MODEL = "Props/ride_bus"
local RADIUS = 1.72 -- studs, of a wheel
local WAITS = 25 -- seconds it stands there after you walked off
local HEARD = 260 -- studs
local WARM, RED = Color3.fromRGB(255, 226, 180), Color3.fromRGB(255, 42, 28)
local FRONT = { Vector3.new(-2.9, 2.5, -15.7), Vector3.new(2.9, 2.5, -15.7) }
local BACK = { Vector3.new(-3.5, 2.8, 15.7), Vector3.new(3.5, 2.8, 15.7) }

type Lamp = { at: Vector3, holder: Part, glow: BillboardGui, size: number, front: boolean, light: Light }
local GLASS = Color3.fromRGB(116, 18, 13) -- of a lamp at the back that isn't braking
local ARCH = { x = 1.05, up = 0.7, tall = 2.9, long = 4.4 } -- the dark behind a wheel, from its middle
local NOSE, TAIL = Pose.NOSE, Pose.TAIL
local TRACK = 3.78 -- studs from the middle to the wheels across
local LEANS = 0.05 -- radians it tips sideways at most, or a kerb would throw it over
local STEP = 1.3 -- how far the road may be from where it's said to be
local INSIDE = { Vector3.new(0, 8.2, -7), Vector3.new(0, 8.2, 7) } -- under its roof

type Wheel = { part: BasePart, at: CFrame }
type Bus = {
	road: Pose.Road,
	to: Vector3, -- where it stands
	eye: Vector3?, -- from where it is seen leaving, if the way out says so
	model: Model?,
	body: { Wheel },
	wheels: { Wheel },
	lamps: { Lamp },
	shade: Part, -- its shadow on the road, or it seems to float
	touches: { Wheel }, -- and the darker one under each wheel
	rise: number, -- the road here, above the straight line
	tip: number, -- nose up
	roll: number, -- right side up
	whole: number, -- seconds it had to come
	stands: number, -- when it has to be there (os.clock)
	begun: number, -- how far it was already
	gone: number, -- how far it is, 0 to 1
	speed: number, -- of the whole way per second
	left: number?, -- when you walked off
	came: boolean, -- heard coming
	braked: boolean,
	hush: () -> (),
}

local bus: Bus? = nil
local filming = false
local pulled = false -- heard driving away
local across = Pose.ACROSS

local function lamp(at: Vector3, front: boolean, parent: Instance): Lamp
	local holder = Instance.new("Part")
	holder.Name = "Lamp"
	holder.Anchored = true
	holder.CanCollide, holder.CanQuery, holder.CanTouch, holder.CastShadow = false, false, false, false
	holder.Size, holder.Transparency = Vector3.one * 0.05, 1
	local glow = Instance.new("BillboardGui")
	glow.LightInfluence, glow.Brightness = 0, if front then 2 else 1
	for _, layer in { { size = 1, clear = 0.45 }, { size = 0.35, clear = 0 } } do
		local picture = Instance.new("ImageLabel")
		picture.AnchorPoint = Vector2.new(0.5, 0.5)
		picture.Position = UDim2.fromScale(0.5, 0.5)
		picture.Size = UDim2.fromScale(layer.size, layer.size)
		picture.BackgroundTransparency = 1
		picture.Image = Pictures.puff("glow") or ""
		picture.ImageColor3 = if front then WARM else RED
		picture.ImageTransparency = layer.clear
		picture.Parent = glow
	end
	glow.Parent = holder
	local light: Light
	if front then
		local spot = Instance.new("SpotLight")
		spot.Face, spot.Angle, spot.Range, spot.Color = Enum.NormalId.Front, 50, 45, WARM
		spot.Shadows = true -- or it shines through everything on the road
		light = spot
	else
		local point = Instance.new("PointLight")
		point.Range, point.Color = 7, RED
		light = point
	end
	light.Parent = holder
	holder.Parent = parent
	return {
		at = at,
		holder = holder,
		glow = glow,
		size = if front then 5 else 2.6,
		front = front,
		light = light,
	}
end

-- No light from above in the mist, so the dark under it is painted.
local function shadow(parent: Instance): Part
	local part = Instance.new("Part")
	part.Name, part.Anchored = "Shade", true
	part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow = false, false, false, false
	part.Size, part.Transparency = Vector3.new(11, 0.05, 32), 1
	local gui = Instance.new("SurfaceGui")
	gui.Face, gui.LightInfluence = Enum.NormalId.Top, 0
	gui.SizingMode, gui.PixelsPerStud = Enum.SurfaceGuiSizingMode.PixelsPerStud, 10
	-- Dark in the middle, nothing at the edges, along and across.
	for _, turn in { 0, 90 } do
		local dark = Instance.new("Frame")
		dark.Size, dark.BorderSizePixel = UDim2.fromScale(1, 1), 0
		dark.BackgroundColor3 = Color3.new(0, 0, 0)
		local fade = Instance.new("UIGradient")
		fade.Rotation = turn
		local edge = if turn == 0 then 0.3 else 0.12
		fade.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(edge, if turn == 0 then 0.35 else 0.75),
			NumberSequenceKeypoint.new(1 - edge, if turn == 0 then 0.35 else 0.75),
			NumberSequenceKeypoint.new(1, 1),
		})
		fade.Parent = dark
		dark.Parent = gui
	end
	gui.Parent = part
	part.Parent = parent
	return part
end

-- Where a wheel stands on the road it is darkest.
local function touch(wheel: CFrame, parent: Instance): Wheel
	local part = Instance.new("Part")
	part.Name, part.Anchored = "Touch", true
	part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow = false, false, false, false
	part.Size, part.Transparency = Vector3.new(2.6, 0.05, 4.6), 1
	local gui = Instance.new("SurfaceGui")
	gui.Face, gui.LightInfluence = Enum.NormalId.Top, 0
	gui.SizingMode, gui.PixelsPerStud = Enum.SurfaceGuiSizingMode.PixelsPerStud, 20
	local dark = Instance.new("ImageLabel")
	dark.Size, dark.BackgroundTransparency = UDim2.fromScale(1, 1), 1
	dark.Image, dark.ImageColor3 = Pictures.puff("glow") or "", Color3.new(0, 0, 0)
	dark.Parent = gui
	gui.Parent = part
	part.Parent = parent
	return { part = part, at = CFrame.new(wheel.X, 0.09, wheel.Z) }
end

-- Behind a wheel one would look right through the bus.
local function liner(wheel: CFrame, parent: Instance): Wheel
	local part = Instance.new("Part")
	part.Name, part.Anchored = "Arch", true
	part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow = false, false, false, false
	part.Material, part.Color = Enum.Material.SmoothPlastic, Color3.fromRGB(12, 12, 12)
	part.Size = Vector3.new(0.1, ARCH.tall, ARCH.long)
	part.Parent = parent
	local at = wheel.Position
	local x = at.X - math.sign(at.X) * ARCH.x
	return { part = part, at = CFrame.new(x, at.Y + ARCH.up, at.Z) }
end

local function build(points: { Vector3 }, eye: Vector3?)
	local folder = Instance.new("Model")
	folder.Name = "Ride"
	local new: Bus = {
		road = Pose.road(points),
		to = points[#points],
		eye = eye,
		model = folder,
		body = {},
		wheels = {},
		lamps = {},
		shade = shadow(folder),
		touches = {},
		rise = 0,
		tip = 0,
		roll = 0,
		whole = Pose.TIME,
		stands = 0,
		begun = 0,
		gone = 0,
		speed = 0,
		left = nil,
		came = false,
		braked = false,
		hush = function() end,
	}
	for i, at in INSIDE do
		local holder = Instance.new("Part")
		holder.Name, holder.Anchored = "Inside", true
		holder.CanCollide, holder.CanQuery, holder.CanTouch, holder.CastShadow = false, false, false, false
		holder.Size, holder.Transparency = Vector3.one * 0.05, 1
		local light = Instance.new("PointLight")
		light.Range, light.Brightness, light.Color = 10, 0.6, WARM
		light.Parent = holder
		holder.Parent = folder
		new.body[i] = { part = holder, at = CFrame.new(at) }
	end
	for i = 1, 2 do
		table.insert(new.lamps, lamp(FRONT[i], true, folder))
		table.insert(new.lamps, lamp(BACK[i], false, folder))
	end
	bus = new
	Models.with({ MODEL }, function()
		local way = string.split(MODEL, "/")
		local found = Models.find(way[1], way[2])
		if bus ~= new or found == nil or not found:IsA("Model") then
			return
		end
		local copy = found:Clone()
		local home = copy:GetPivot()
		for _, part in copy:GetDescendants() do
			if part:IsA("BasePart") then
				part.Anchored = true
				part.CanCollide, part.CanQuery, part.CanTouch = false, false, false
				if string.find(part.Name, "^lamps_") then
					local front = string.find(part.Name, "front") ~= nil
					part.Material = if front then Enum.Material.Neon else Enum.Material.SmoothPlastic
					part.Color = if front then WARM else GLASS
				end
				local bit = { part = part, at = home:ToObjectSpace(part.CFrame) }
				table.insert(if string.find(part.Name, "^wheel") then new.wheels else new.body, bit)
			end
		end
		for _, wheel in new.wheels do
			table.insert(new.body, liner(wheel.at, copy))
			-- A wheel is several pieces, and one of them is its tyre.
			if string.find(wheel.part.Name, "rubber") then
				table.insert(new.touches, touch(wheel.at, copy))
			end
		end
		copy.Name = "Bus"
		copy.Parent = folder
	end)
	folder.Parent = workspace
end

local function remove()
	local old = bus
	bus = nil
	filming = false
	if old then
		old.hush()
		if old.model then
			old.model:Destroy()
		end
	end
end

-- How high the road really is under the wheels: it isn't one straight slope.
local function road(now: Bus, at: CFrame): CFrame
	local params = RaycastParams.new()
	params.CollisionGroup = "Debris"
	local function under(right: number, ahead: number): number
		local spot = (at * CFrame.new(right, 0, -ahead)).Position
		local hit = workspace:Raycast(spot + Vector3.new(0, 3, 0), Vector3.new(0, -6, 0), params)
		local up = if hit then hit.Position.Y - spot.Y else 0
		return if math.abs(up) < STEP then up else 0
	end
	local a, b = under(-TRACK, NOSE), under(TRACK, NOSE)
	local c, d = under(-TRACK, -TAIL), under(TRACK, -TAIL)
	local tip = math.atan((a + b - c - d) / 2 / (NOSE + TAIL))
	local roll = math.clamp(math.atan((b + d - a - c) / (TRACK * 4)), -LEANS, LEANS)
	local rise = ((a + b) * TAIL + (c + d) * NOSE) / 2 / (NOSE + TAIL)
	now.rise += (rise - now.rise) * 0.2
	now.tip += (tip - now.tip) * 0.2
	now.roll += (roll - now.roll) * 0.2
	return CFrame.new(0, now.rise, 0) * at * CFrame.Angles(now.tip, 0, now.roll)
end

-- Puts it at `at`, `rolled` studs after it began to roll.
local function place(now: Bus, at: CFrame, rolled: number, bright: number, brakes: number)
	local parts: { BasePart }, places: { CFrame } = {}, {}
	at = road(now, at)
	now.shade.CFrame = at * CFrame.new(0, 0.07, 0)
	-- The engine shakes it a little.
	local shake = math.noise(os.clock() * 9, 3) * 0.03
	local body = at * CFrame.new(0, shake, 0) * CFrame.Angles(-brakes * 0.012, 0, shake * 0.12)
	for _, bit in now.body do
		table.insert(parts, bit.part)
		table.insert(places, body * bit.at)
	end
	for _, bit in now.touches do
		table.insert(parts, bit.part)
		table.insert(places, at * bit.at)
	end
	local turn = CFrame.Angles(-rolled / RADIUS, 0, 0)
	for _, bit in now.wheels do
		table.insert(parts, bit.part)
		table.insert(places, at * bit.at * turn)
	end
	workspace:BulkMoveTo(parts, places, Enum.BulkMoveMode.FireCFrameChanged)
	local camera = workspace.CurrentCamera
	local eye = if camera then camera.CFrame.Position else at.Position
	for _, one in now.lamps do
		local facing = if one.front then CFrame.Angles(math.rad(-3), 0, 0) else CFrame.Angles(0, math.pi, 0)
		one.holder.CFrame = body * CFrame.new(one.at) * facing
		local to = eye - one.holder.Position
		local ahead = math.max(0, one.holder.CFrame.LookVector:Dot(to.Unit))
		local power = if one.front then bright else bright * (0.3 + 0.7 * brakes)
		one.light.Brightness = power * (if one.front then 1.1 else 0.35)
		-- Mist makes the glow of a lamp bigger the further it is away.
		local size = one.size * (0.6 + 0.4 * power) * (1 + math.min(to.Magnitude, 220) * 0.012)
		one.glow.Size = UDim2.fromScale(size, size)
		one.glow.Enabled = ahead > 0.05 and power > 0.02
		for _, picture in one.glow:GetChildren() do
			if picture:IsA("ImageLabel") then
				local clear = if picture.Size.X.Scale == 1 then 0.45 else 0
				picture.ImageTransparency = 1 - (1 - clear) * math.min(1, ahead ^ 1.5 * power)
			end
		end
	end
end

-- Shows as much of the body as the mist would; the lamps come first.
local function appear(now: Bus, seen: number)
	local under = now.shade:FindFirstChildOfClass("SurfaceGui")
	if under then
		under.Enabled = seen > 0.7
	end
	for _, bit in now.touches do
		local gui = bit.part:FindFirstChildOfClass("SurfaceGui")
		if gui then
			gui.Enabled = seen > 0.7
		end
	end
	for _, list in { now.body, now.wheels } do
		for _, bit in list do
			bit.part.LocalTransparencyModifier = 1 - seen
		end
	end
end

local function coming(now: Bus, dt: number)
	local time = os.clock()
	local before = now.speed
	if now.left == nil then
		local share, speed = Pose.come(now.whole - (now.stands - time), now.whole)
		now.gone, now.speed = now.begun + (1 - now.begun) * share, (1 - now.begun) * speed
		if not now.came then
			now.came = true
			now.hush = Sfx.at(Sounds.takes("ways/bus_comes"), now.to, 1, HEARD)
		end
		if not now.braked and time >= now.stands - Pose.SQUEAL then
			now.braked = true
			Sfx.at(Sounds.takes("ways/bus_stops"), now.to, 1, HEARD)
		end
	else
		-- You walked off: it stops where it is, and doesn't wait for long.
		now.speed = math.max(0, now.speed - dt * 0.12)
		now.gone = math.min(1, now.gone + now.speed * dt)
		if time - now.left > WAITS then
			remove()
			return
		end
	end
	local brakes = if now.speed < before - 1e-5 or now.speed == 0 then 1 else 0
	appear(now, Ease.smooth((now.gone - 0.08) / 0.3))
	local far = now.gone * now.road.length
	place(now, Pose.stand(now.road, far, false), far, Ease.smooth(now.gone / 0.12), brakes)
end

-- The way out you stand in, if a bus comes there.
local function stop(id: string): ({ Vector3 }?, Vector3?)
	for _, part in CollectionService:GetTagged("Extract") do
		if part:GetAttribute("Id") ~= id then
			continue
		end
		local way = part:GetAttribute("RideWay")
		local points = if type(way) == "string" then Pose.read(way) else {}
		if #points >= 2 then
			local eye = part:GetAttribute("RideEye")
			return points, if typeof(eye) == "Vector3" then eye else nil
		end
		local from, to = part:GetAttribute("RideFrom"), part:GetAttribute("RideTo")
		if typeof(from) == "Vector3" and typeof(to) == "Vector3" then
			return { from, to }, nil
		end
	end
	return nil, nil
end

-- Flat, away from where it stands, back the way it came.
local function back(now: Bus): Vector3
	local way = Pose.along(now.road, now.road.length - 1) - now.to
	return (way * Vector3.new(1, 0, 1)).Unit
end

-- You're out. Whether there is a bus to be seen leaving.
function Ride.leave(): boolean
	local now = bus
	if now == nil or now.left or #now.body <= #INSIDE then
		remove()
		return false
	end
	filming, pulled = true, false
	now.hush()
	if now.eye then
		return true
	end
	-- On the side of the road where there's room for the camera, the left first:
	-- that's where the door is not, so nobody sees it's shut.
	local way = back(now)
	local params = RaycastParams.new()
	params.CollisionGroup = "Debris" -- passes through people
	local most = 0
	for _, side in { -1, 1 } do
		local middle, eye = Pose.eye(now.to, way, 0), Pose.eye(now.to, way, Pose.ACROSS * side)
		local hit = workspace:Raycast(middle, eye - middle, params)
		local free = if hit then hit.Distance - 1 else Pose.ACROSS
		if free > most + 1 then
			most, across = free, free * side
		end
	end
	return most >= Pose.LEAST
end

-- The picture of it driving away, `since` seconds after you're out.
function Ride.film(since: number, camera: Camera)
	local now = bus
	if now == nil or since < Pose.DOWN then
		return
	end
	if not pulled then
		pulled = true
		MenuSounds.play("ways/bus_leaves", 0.7)
	end
	local away = Pose.away(since)
	local at = Pose.stand(now.road, now.road.length - away, true)
	appear(now, 1)
	place(now, at, away, 1, 0)
	camera.CameraType = Enum.CameraType.Scriptable
	camera.FieldOfView = Pose.FIELD
	camera.CFrame = if now.eye
		then Pose.watch(now.road, now.eye, away)
		else Pose.camera(now.to, back(now), across, at.Position)
end

function Ride.clear()
	if filming then
		remove()
	end
end

function Ride.start()
	-- Early, so it is there when somebody wants to leave.
	local function fetch(part: Instance)
		if part:GetAttribute("RideFrom") or part:GetAttribute("RideWay") then
			Models.with({ MODEL }, function() end)
		end
	end
	for _, part in CollectionService:GetTagged("Extract") do
		fetch(part)
	end
	CollectionService:GetInstanceAddedSignal("Extract"):Connect(fetch)

	Net.event("RaidExit").OnClientEvent:Connect(function(exit: any)
		local leaveAt = exit and exit.leaveAt
		if filming then
			return
		elseif leaveAt == nil then
			if bus and bus.left == nil then
				bus.left = os.clock()
				bus.hush()
			end
			return
		end
		local points, eye = stop(exit.id)
		if points == nil then
			return
		end
		local now = bus
		if now == nil or now.to ~= points[#points] then
			remove()
			build(points, eye)
			now = bus
		elseif now.left == nil then
			return
		end
		local new = now :: Bus
		local stands = os.clock() + leaveAt - workspace:GetServerTimeNow() - Pose.STAND
		new.whole = math.clamp(stands - os.clock(), 1.5, Pose.TIME)
		new.stands = math.max(stands, os.clock() + 1.5)
		new.begun, new.left, new.came, new.braked = new.gone, nil, new.gone > 0.5, new.gone >= 0.98
	end)
	Net.event("RaidState").OnClientEvent:Connect(remove)
	Net.event("HealthDied").OnClientEvent:Connect(remove)
	-- Before Ending, whose picture comes last.
	RunService:BindToRenderStep("Ride", Enum.RenderPriority.Camera.Value + 5, function(dt)
		if bus and not filming then
			coming(bus, dt)
		end
	end)
end

return Ride
