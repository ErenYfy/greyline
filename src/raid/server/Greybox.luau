--!strict
-- Builds the Halvard greybox from HalvardLayout at server start: ground,
-- roads, rail, canal, forests, buildings with doorways, fences, landmarks,
-- and the markers other systems use (spawns, extracts, loot spots, doors).
-- Every doorway gets a hinged door; Locks.luau makes them work. A few interior
-- rooms and stashes are locked (lock ids are defined in Shared/Keys.luau).
-- Plain blocks on purpose; the art pass in Phase 5 replaces the visuals.

local Lighting = game:GetService("Lighting")
local Workspace = game:GetService("Workspace")

local Layout = require(script.Parent.HalvardLayout)

export type LootSpot = {
	cframe: CFrame,
	lootTable: string,
	kind: "crate" | "loose",
	area: string,
	-- Locked stash: needs this lock opened (see Keys.luau) before it can be searched.
	lock: string?,
}
export type ExtractSpot = { name: string, rule: string, position: Vector3, radius: number }

-- A door part standing closed in its doorway. `hinge` sits on the hinge edge
-- (Y up, -Z along the doorway); the door swings around its Y axis.
export type DoorSpot = { part: BasePart, hinge: CFrame, name: string, lock: string? }

export type Built = {
	spawns: { CFrame },
	extracts: { ExtractSpot },
	loot: { LootSpot },
	doors: { DoorSpot },
}

-- Interior rooms in plan coordinates. `walls` lists which sides get a wall
-- (sides along the building's outer walls are left out); the side named by
-- `door` has a doorway with a door, locked by `lock`.
type Room = {
	name: string,
	x0: number,
	y0: number,
	x1: number,
	y1: number,
	height: number,
	walls: { Side },
	door: Side,
	lock: string?,
	loot: { { x: number, y: number, lootTable: string, kind: "crate" | "loose" } },
}

type Side = "north" | "east" | "south" | "west"

local ROOMS: { Room } = {
	{
		-- A walled lab room standing in the middle of the factory main hall.
		name = "Factory lab room",
		x0 = 950,
		y0 = 280,
		x1 = 1010,
		y1 = 340,
		height = 34,
		walls = { "north", "east", "south", "west" },
		door = "west",
		lock = "factory_lab",
		loot = {
			{ x = 980, y = 292, lootTable = "lab", kind = "crate" },
			{ x = 980, y = 328, lootTable = "lab", kind = "crate" },
		},
	},
	{
		-- Office in the north-east corner of Warehouse A.
		name = "Yard office",
		x0 = 1606,
		y0 = 560,
		x1 = 1650,
		y1 = 604,
		height = 22,
		walls = { "west", "south" },
		door = "west",
		lock = "yard_office",
		loot = {
			{ x = 1628, y = 568, lootTable = "crate", kind = "crate" },
			{ x = 1642, y = 590, lootTable = "lab", kind = "crate" },
			{ x = 1622, y = 590, lootTable = "loose", kind = "loose" },
		},
	},
	{
		-- Flat 3B: the north-east corner unit of Block 3.
		name = "Apartment 3B",
		x0 = 584,
		y0 = 1410,
		x1 = 620,
		y1 = 1432,
		height = 28,
		walls = { "west", "south" },
		door = "south",
		lock = "apartment_3b",
		loot = {
			{ x = 612, y = 1416, lootTable = "crate", kind = "crate" },
			{ x = 596, y = 1420, lootTable = "loose", kind = "loose" },
		},
	},
}

-- Small locked stashes tucked into building corners (5 studs in from the
-- walls, clear of the mid-wall doorways and the crate rows).
local STASHES: { { x: number, y: number, lock: string, area: string, lootTable: string } } = {
	{ x = 786, y = 565, lock = "stash_factory_stores", area = "Factory stores", lootTable = "lab" },
	{ x = 1895, y = 805, lock = "stash_warehouse_c", area = "Warehouse C", lootTable = "lab" },
	{ x = 475, y = 1585, lock = "stash_block_5", area = "Block 5", lootTable = "lab" },
	{ x = 965, y = 965, lock = "stash_pharmacy", area = "Pharmacy", lootTable = "med_cabinet" },
	{ x = 1455, y = 985, lock = "stash_depot_desk", area = "Depot office", lootTable = "office_safe" },
	{ x = 1145, y = 1045, lock = "stash_town_archive", area = "Town hall", lootTable = "office_safe" },
	{ x = 1035, y = 1195, lock = "stash_garage_locker", area = "Garage", lootTable = "tool_cabinet" },
	{ x = 575, y = 445, lock = "stash_sawmill_shed", area = "Sawmill shed", lootTable = "tool_cabinet" },
	{ x = 775, y = 1605, lock = "stash_dock_cage", area = "Dock warehouse", lootTable = "tool_cabinet" },
}

local Greybox = {}

local HALF = Layout.size / 2
local DOOR_WIDTH = 8
local DOOR_HEIGHT = 10
local WALL = 1
local DOOR_THICKNESS = 0.6

local COLORS = {
	ground = Color3.fromRGB(98, 104, 82),
	road = Color3.fromRGB(70, 70, 68),
	wall = Color3.fromRGB(150, 146, 138),
	factory = Color3.fromRGB(140, 122, 104),
	roof = Color3.fromRGB(96, 94, 90),
	floor = Color3.fromRGB(110, 106, 100),
	trunk = Color3.fromRGB(78, 62, 48),
	canopy = Color3.fromRGB(46, 62, 40),
	water = Color3.fromRGB(44, 66, 78),
	rail = Color3.fromRGB(90, 84, 78),
	fence = Color3.fromRGB(120, 120, 116),
	door = Color3.fromRGB(92, 74, 56),
	lockedDoor = Color3.fromRGB(78, 82, 86),
	extract = Color3.fromRGB(90, 200, 120),
}

local function world(x: number, y: number): Vector3
	return Vector3.new(x - HALF, 0, y - HALF)
end

local function part(
	parent: Instance,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cframe
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

-- A flat strip between two plan points (roads, rails, canal).
local function strip(
	parent: Instance,
	name: string,
	a: Vector2,
	b: Vector2,
	width: number,
	height: number,
	y: number,
	color: Color3,
	material: Enum.Material?
): Part
	local pa, pb = world(a.X, a.Y), world(b.X, b.Y)
	local length = (pb - pa).Magnitude
	local mid = (pa + pb) / 2
	local cf = CFrame.lookAt(mid, pb) + Vector3.new(0, y, 0)
	return part(parent, name, Vector3.new(width, height, length + width * 0.5), cf, color, material)
end

-- A closed door filling a doorway; `hingePos` is the doorway's bottom corner on
-- the hinge side and `look` faces along the wall.
local function addDoor(
	parent: Instance,
	doors: { DoorSpot },
	look: CFrame,
	hingePos: Vector3,
	name: string,
	lock: string?
)
	local hinge = look.Rotation + (hingePos + Vector3.new(0, DOOR_HEIGHT / 2, 0))
	local p = part(
		parent,
		"Door",
		Vector3.new(DOOR_THICKNESS, DOOR_HEIGHT - 0.2, DOOR_WIDTH - 0.2),
		hinge * CFrame.new(0, 0, -DOOR_WIDTH / 2),
		if lock then COLORS.lockedDoor else COLORS.door,
		if lock then Enum.Material.DiamondPlate else Enum.Material.WoodPlanks
	)
	if lock then
		p:SetAttribute("Lock", lock)
	end
	local spot: DoorSpot = { part = p, hinge = hinge, name = name, lock = lock }
	table.insert(doors, spot)
end

type DoorOptions = { doors: { DoorSpot }, name: string, lock: string? }

-- One wall side with a doorway in the middle (or solid when `door` is nil).
local function wallSide(
	parent: Instance,
	from: Vector3,
	to: Vector3,
	height: number,
	color: Color3,
	door: DoorOptions?
)
	local length = (to - from).Magnitude
	local dir = (to - from).Unit
	local look = CFrame.lookAt(from, to)
	local function segment(startDist: number, endDist: number, bottom: number, top: number)
		local len = endDist - startDist
		if len <= 0.1 or top - bottom <= 0.1 then
			return
		end
		local centre = from + dir * (startDist + len / 2) + Vector3.new(0, (bottom + top) / 2, 0)
		part(
			parent,
			"Wall",
			Vector3.new(WALL, top - bottom, len),
			look.Rotation + centre,
			color,
			Enum.Material.Concrete
		)
	end
	if door == nil or length < DOOR_WIDTH + 4 then
		segment(0, length, 0, height)
		return
	end
	local d0 = length / 2 - DOOR_WIDTH / 2
	local d1 = length / 2 + DOOR_WIDTH / 2
	segment(0, d0, 0, height)
	segment(d1, length, 0, height)
	segment(d0, d1, DOOR_HEIGHT, height) -- lintel
	addDoor(parent, door.doors, look, from + dir * d0, door.name, door.lock)
end

local function building(parent: Instance, b: Layout.Building, loot: { LootSpot }, doors: { DoorSpot })
	local model = Instance.new("Model")
	model.Name = b.name
	local isFactory = string.find(b.name, "Factory") ~= nil
	local color = if isFactory then COLORS.factory else COLORS.wall
	local a = world(b.x0, b.y0)
	local c = world(b.x1, b.y1)
	local nw = Vector3.new(a.X, 0, a.Z)
	local ne = Vector3.new(c.X, 0, a.Z)
	local se = Vector3.new(c.X, 0, c.Z)
	local sw = Vector3.new(a.X, 0, c.Z)
	local door: DoorOptions = { doors = doors, name = "Door" }
	wallSide(model, nw, ne, b.height, color, door)
	wallSide(model, ne, se, b.height, color, door)
	wallSide(model, se, sw, b.height, color, door)
	wallSide(model, sw, nw, b.height, color, if (b.x1 - b.x0) > 40 then door else nil)

	local centre = (a + c) / 2
	local w, d = c.X - a.X, c.Z - a.Z
	part(
		model,
		"Floor",
		Vector3.new(w, 0.4, d),
		CFrame.new(centre + Vector3.new(0, 0.2, 0)),
		COLORS.floor,
		Enum.Material.Concrete
	)
	part(
		model,
		"Roof",
		Vector3.new(w + 2, 1, d + 2),
		CFrame.new(centre + Vector3.new(0, b.height + 0.5, 0)),
		COLORS.roof,
		Enum.Material.Slate
	)

	-- Loot: crates along the walls, loose items scattered inside.
	local margin = 6
	for i = 1, b.crates do
		local t = i / (b.crates + 1)
		local onNorth = i % 2 == 1
		local x = a.X + margin + (w - margin * 2) * t
		local z = if onNorth then a.Z + margin else c.Z - margin
		local tableName = if b.loot == "lab" and i % 2 == 0 then "lab" else "crate"
		local spot: LootSpot =
			{ cframe = CFrame.new(x, 1.9, z), lootTable = tableName, kind = "crate", area = b.name }
		table.insert(loot, spot)
	end
	local looseCount = math.clamp(math.floor(w * d / 3000), 1, 4)
	for i = 1, looseCount do
		local t = i / (looseCount + 1)
		local x = a.X + w * t
		local z = centre.Z + (if i % 2 == 0 then d * 0.2 else -d * 0.2)
		local spot: LootSpot =
			{ cframe = CFrame.new(x, 0.9, z), lootTable = "loose", kind = "loose", area = b.name }
		table.insert(loot, spot)
	end
	model.Parent = parent
end

-- An interior room: walls on the listed sides, one doorway with a door (usually locked).
local function room(parent: Instance, r: Room, loot: { LootSpot }, doors: { DoorSpot })
	local model = Instance.new("Model")
	model.Name = r.name
	local a = world(r.x0, r.y0)
	local c = world(r.x1, r.y1)
	local corners: { [Side]: { Vector3 } } = {
		north = { Vector3.new(a.X, 0, a.Z), Vector3.new(c.X, 0, a.Z) },
		east = { Vector3.new(c.X, 0, a.Z), Vector3.new(c.X, 0, c.Z) },
		south = { Vector3.new(c.X, 0, c.Z), Vector3.new(a.X, 0, c.Z) },
		west = { Vector3.new(a.X, 0, c.Z), Vector3.new(a.X, 0, a.Z) },
	}
	for _, side in r.walls do
		local ends = corners[side]
		local door: DoorOptions? = if side == r.door
			then { doors = doors, name = r.name, lock = r.lock }
			else nil
		wallSide(model, ends[1], ends[2], r.height, COLORS.wall, door)
	end
	for _, spot in r.loot do
		local y = if spot.kind == "crate" then 1.9 else 0.9
		local pos = world(spot.x, spot.y)
		table.insert(loot, {
			cframe = CFrame.new(pos.X, y, pos.Z),
			lootTable = spot.lootTable,
			kind = spot.kind,
			area = r.name,
		})
	end
	model.Parent = parent
end

local function pointInPolygon(p: Vector2, poly: { Vector2 }): boolean
	local inside = false
	local j = #poly
	for i = 1, #poly do
		local a, b = poly[i], poly[j]
		if (a.Y > p.Y) ~= (b.Y > p.Y) and p.X < (b.X - a.X) * (p.Y - a.Y) / (b.Y - a.Y) + a.X then
			inside = not inside
		end
		j = i
	end
	return inside
end

local function forest(parent: Instance, poly: { Vector2 }, rng: Random)
	local xs: { number } = {}
	local ys: { number } = {}
	for _, v in poly do
		table.insert(xs, v.X)
		table.insert(ys, v.Y)
	end
	local minX: number = math.min(table.unpack(xs))
	local maxX: number = math.max(table.unpack(xs))
	local minY: number = math.min(table.unpack(ys))
	local maxY: number = math.max(table.unpack(ys))
	-- About one tree per 45x45 studs, jittered on a grid so cover is even.
	local step = 45
	for gx = minX, maxX, step do
		for gy = minY, maxY, step do
			local p = Vector2.new(gx + rng:NextNumber(-18, 18), gy + rng:NextNumber(-18, 18))
			if pointInPolygon(p, poly) then
				local base = world(p.X, p.Y)
				local h = rng:NextNumber(26, 44)
				local trunk = part(
					parent,
					"Trunk",
					Vector3.new(h, 2.2, 2.2),
					CFrame.new(base + Vector3.new(0, h / 2, 0)) * CFrame.Angles(0, 0, math.rad(90)),
					COLORS.trunk,
					Enum.Material.Wood
				)
				trunk.Shape = Enum.PartType.Cylinder
				local r = rng:NextNumber(14, 22)
				local canopy = part(
					parent,
					"Canopy",
					Vector3.new(r, r * 1.3, r),
					CFrame.new(base + Vector3.new(0, h, 0)),
					COLORS.canopy,
					Enum.Material.Grass
				)
				canopy.Shape = Enum.PartType.Ball
				canopy.CanCollide = false
			end
		end
	end
end

local function fence(parent: Instance, r: Layout.Rect)
	local a, c = world(r.x0, r.y0), world(r.x1, r.y1)
	local gateHalf = 20
	local function run(from: Vector3, to: Vector3, gapAt: number?)
		local dir = (to - from).Unit
		local length = (to - from).Magnitude
		local look = CFrame.lookAt(from, to).Rotation
		local function seg(s: number, e: number)
			if e - s < 0.5 then
				return
			end
			local mid = from + dir * ((s + e) / 2) + Vector3.new(0, 5, 0)
			local p = part(
				parent,
				"Fence",
				Vector3.new(0.4, 10, e - s),
				look + mid,
				COLORS.fence,
				Enum.Material.DiamondPlate
			)
			p.Transparency = 0.35
		end
		if gapAt == nil then
			seg(0, length)
		else
			seg(0, gapAt - gateHalf)
			seg(gapAt + gateHalf, length)
		end
	end
	local midX = (c.X - a.X) / 2
	run(Vector3.new(a.X, 0, a.Z), Vector3.new(c.X, 0, a.Z), nil) -- north: freight gate stays shut in Phase 1
	run(Vector3.new(c.X, 0, a.Z), Vector3.new(c.X, 0, c.Z), (c.Z - a.Z) / 2)
	run(Vector3.new(a.X, 0, c.Z), Vector3.new(c.X, 0, c.Z), midX) -- south main gate
	run(Vector3.new(a.X, 0, a.Z), Vector3.new(a.X, 0, c.Z), (c.Z - a.Z) * 0.75)
end

-- Replace any earlier copy so a rebuild never stacks effects.
local function fresh(className: string, name: string, parent: Instance): Instance
	local old = parent:FindFirstChild(name)
	if old then
		old:Destroy()
	end
	local inst = Instance.new(className)
	inst.Name = name
	inst.Parent = parent
	return inst
end

-- Clean, realistic morning: warm low sun with long hard shadows, light haze,
-- cloud cover and a slightly muted grade. Lighting.Technology is not
-- scriptable at runtime; it is set to Future in raid.project.json.
local function atmosphere()
	Lighting.ClockTime = 7.6
	Lighting.GeographicLatitude = 41
	Lighting.Brightness = 2.6
	Lighting.GlobalShadows = true
	Lighting.ShadowSoftness = 0.15
	Lighting.EnvironmentDiffuseScale = 1
	Lighting.EnvironmentSpecularScale = 1
	-- Interiors stay readable without flattening the sunlit side.
	Lighting.Ambient = Color3.fromRGB(64, 62, 60)
	Lighting.OutdoorAmbient = Color3.fromRGB(128, 124, 118)
	Lighting.ColorShift_Top = Color3.fromRGB(255, 226, 190)
	Lighting.ColorShift_Bottom = Color3.fromRGB(0, 0, 0)
	Lighting.ExposureCompensation = 0
	Lighting.FogColor = Color3.fromRGB(199, 193, 182)

	local atmo = fresh("Atmosphere", "GreylineAtmosphere", Lighting) :: Atmosphere
	atmo.Density = 0.3
	atmo.Offset = 0.1
	atmo.Haze = 1.5
	atmo.Color = Color3.fromRGB(199, 193, 182) -- #C7C1B6
	atmo.Decay = Color3.fromRGB(106, 106, 106) -- #6A6A6A
	atmo.Glare = 0.2

	local grade = fresh("ColorCorrectionEffect", "GreylineWorldGrade", Lighting) :: ColorCorrectionEffect
	grade.Saturation = -0.1
	grade.Contrast = 0.08
	grade.Brightness = 0
	grade.TintColor = Color3.fromRGB(255, 246, 234) -- #FFF6EA

	local bloom = fresh("BloomEffect", "GreylineBloom", Lighting) :: BloomEffect
	bloom.Intensity = 0.3
	bloom.Threshold = 1.5
	bloom.Size = 24

	local rays = fresh("SunRaysEffect", "GreylineSunRays", Lighting) :: SunRaysEffect
	rays.Intensity = 0.05
	rays.Spread = 0.6

	-- Default Roblox sky textures; only add one if the place has none.
	if Lighting:FindFirstChildOfClass("Sky") == nil then
		local sky = fresh("Sky", "GreylineSky", Lighting) :: Sky
		sky.CelestialBodiesShown = true
	end

	local clouds = fresh("Clouds", "GreylineClouds", Workspace.Terrain) :: Clouds
	clouds.Cover = 0.6
	clouds.Density = 0.6
	clouds.Color = Color3.fromRGB(236, 232, 226)
end

function Greybox.build(): Built
	local rng = Random.new(1729)
	local map = Instance.new("Folder")
	map.Name = "Map"

	part(
		map,
		"Ground",
		Vector3.new(Layout.size, 4, Layout.size),
		CFrame.new(0, -2, 0),
		COLORS.ground,
		Enum.Material.Grass
	)

	local roads = Instance.new("Folder")
	roads.Name = "Roads"
	for _, road in Layout.roads do
		for i = 1, #road.points - 1 do
			strip(
				roads,
				"Road",
				road.points[i],
				road.points[i + 1],
				road.width,
				0.3,
				0.15,
				COLORS.road,
				Enum.Material.Asphalt
			)
		end
	end
	roads.Parent = map

	local rail = Instance.new("Folder")
	rail.Name = "Rail"
	for i = 1, #Layout.rail - 1 do
		strip(
			rail,
			"Ballast",
			Layout.rail[i],
			Layout.rail[i + 1],
			10,
			0.6,
			0.3,
			COLORS.rail,
			Enum.Material.Pebble
		)
	end
	rail.Parent = map

	-- Canal: water surface plus an invisible barrier with crossings at the bridge and the docks.
	local canal = Instance.new("Folder")
	canal.Name = "Canal"
	local pts = Layout.canal.points
	for i = 1, #pts - 1 do
		local water = strip(
			canal,
			"Water",
			pts[i],
			pts[i + 1],
			Layout.canal.width,
			0.4,
			0.2,
			COLORS.water,
			Enum.Material.Glass
		)
		water.CanCollide = false
		water.Transparency = 0.15
	end
	local crossings = { { 975, 1025 }, { 630, 670 } }
	for x = 0, Layout.size - 20, 20 do
		local blocked = true
		for _, c in crossings do
			if x + 20 > c[1] and x < c[2] then
				blocked = false
			end
		end
		if blocked then
			-- Sample the canal centre line height (plan y) at this x.
			local y = 1710
			for i = 1, #pts - 1 do
				if x >= pts[i].X and x <= pts[i + 1].X then
					local t = (x + 10 - pts[i].X) / (pts[i + 1].X - pts[i].X)
					y = pts[i].Y + (pts[i + 1].Y - pts[i].Y) * t
				end
			end
			local barrier = part(
				canal,
				"Barrier",
				Vector3.new(20, 14, 30),
				CFrame.new(world(x + 10, y) + Vector3.new(0, 7, 0)),
				COLORS.water
			)
			barrier.Transparency = 1
		end
	end
	part(
		canal,
		"Bridge",
		Vector3.new(50, 1, 90),
		CFrame.new(world(1000, 1720) + Vector3.new(0, 1, 0)),
		COLORS.road,
		Enum.Material.Concrete
	)
	part(
		canal,
		"Pier",
		Vector3.new(8, 0.8, 80),
		CFrame.new(world(650, 1712) + Vector3.new(0, 0.8, 0)),
		COLORS.trunk,
		Enum.Material.WoodPlanks
	)
	canal.Parent = map

	local trees = Instance.new("Folder")
	trees.Name = "Forest"
	for _, poly in Layout.forests do
		forest(trees, poly, rng)
	end
	trees.Parent = map

	local loot: { LootSpot } = {}
	local buildings = Instance.new("Folder")
	buildings.Name = "Buildings"
	local doors: { DoorSpot } = {}
	for _, b in Layout.buildings do
		building(buildings, b, loot, doors)
	end
	for _, r in ROOMS do
		room(buildings, r, loot, doors)
	end
	for _, s in STASHES do
		local pos = world(s.x, s.y)
		local spot: LootSpot = {
			cframe = CFrame.new(pos.X, 1.2, pos.Z),
			lootTable = s.lootTable,
			kind = "crate",
			area = s.area,
			lock = s.lock,
		}
		table.insert(loot, spot)
	end
	buildings.Parent = map

	local fences = Instance.new("Folder")
	fences.Name = "Fences"
	for _, r in Layout.fences do
		fence(fences, r)
	end
	fences.Parent = map

	local landmarks = Instance.new("Folder")
	landmarks.Name = "Landmarks"
	for _, l in Layout.landmarks do
		local p = part(
			landmarks,
			l.name,
			Vector3.new(l.height, l.radius * 2, l.radius * 2),
			CFrame.new(world(l.x, l.y) + Vector3.new(0, l.height / 2, 0)) * CFrame.Angles(0, 0, math.rad(90)),
			COLORS.fence,
			Enum.Material.Concrete
		)
		p.Shape = Enum.PartType.Cylinder
	end
	landmarks.Parent = map

	-- Map edge.
	for _, side in { { 0, -1 }, { 0, 1 }, { -1, 0 }, { 1, 0 } } do
		local size = if side[1] == 0
			then Vector3.new(Layout.size, 200, 4)
			else Vector3.new(4, 200, Layout.size)
		local edge = part(
			map,
			"Edge",
			size,
			CFrame.new(side[1] * (HALF + 2), 100, side[2] * (HALF + 2)),
			COLORS.ground
		)
		edge.Transparency = 1
	end

	local spawns: { CFrame } = {}
	for _, s in Layout.spawns do
		local pos = world(s.X, s.Y) + Vector3.new(0, 3, 0)
		table.insert(spawns, CFrame.lookAt(pos, Vector3.new(0, 3, 0)))
	end

	local extracts: { ExtractSpot } = {}
	local markers = Instance.new("Folder")
	markers.Name = "ExtractMarkers"
	for _, e in Layout.extracts do
		local pos = world(e.x, e.y)
		table.insert(extracts, { name = e.name, rule = e.rule, position = pos, radius = e.radius })
		local pole = part(
			markers,
			e.name,
			Vector3.new(1, 12, 1),
			CFrame.new(pos + Vector3.new(0, 6, 0)),
			COLORS.extract,
			Enum.Material.Neon
		)
		pole.CanCollide = false
		pole:SetAttribute("Extract", e.name)
	end
	markers.Parent = map

	map.Parent = Workspace
	atmosphere()
	return { spawns = spawns, extracts = extracts, loot = loot, doors = doors }
end

return Greybox
