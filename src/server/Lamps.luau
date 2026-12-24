--!strict
-- The lamps of the map can be shot out. Everybody nearby hears it, and enemies
-- see less where it used to be bright.
local CollectionService = game:GetService("CollectionService")

type Lamp = { part: BasePart, at: Vector3, range: number, night: boolean }

local Lamps = {}

local HIT = 1.3 -- studs a bullet may pass from the bulb
local REACH = 500 -- studs from which one can be hit
local BRIGHT = 0.85 -- how well someone is seen right under one
local LIT = 0.75 -- share of the light's range in which it shows anybody
local STOREY = 26 -- studs: lamps higher or lower than this don't reach
local CELL = 64

local cells: { [number]: { Lamp } } = {}
local count = 0
local listeners: { (position: Vector3, by: Model) -> () } = {}

local function key(x: number, z: number): number
	return x * 4096 + z
end

local function add(part: Instance)
	local light = part:FindFirstChildWhichIsA("Light")
	if not part:IsA("BasePart") or light == nil then
		return
	end
	local at = part.Position
	local range = if light:IsA("PointLight") or light:IsA("SpotLight") then light.Range else 20
	local cell = key(at.X // CELL, at.Z // CELL)
	cells[cell] = cells[cell] or {}
	table.insert(
		cells[cell],
		{ part = part, at = at, range = range, night = part:GetAttribute("Night") == true }
	)
	count += 1
end

local function around(at: Vector3): { Lamp }
	local list: { Lamp } = {}
	for x = at.X // CELL - 1, at.X // CELL + 1 do
		for z = at.Z // CELL - 1, at.Z // CELL + 1 do
			for _, lamp in cells[key(x, z)] or {} do
				table.insert(list, lamp)
			end
		end
	end
	return list
end

local function off(lamp: Lamp, by: Model)
	local cell = cells[key(lamp.at.X // CELL, lamp.at.Z // CELL)]
	table.remove(cell, table.find(cell, lamp))
	count -= 1
	-- Screens switch off every light without the tag, and show the glass break.
	lamp.part:SetAttribute("Broken", true)
	lamp.part:RemoveTag("MapLamp")
	for _, listener in listeners do
		task.spawn(listener, lamp.at, by)
	end
end

-- A bullet flies from here to `stop`. The first lamp on its way goes out.
function Lamps.pass(origin: Vector3, stop: Vector3, by: Model)
	local way = stop - origin
	local long = math.min(way.Magnitude, REACH)
	if count == 0 or long < 0.1 then
		return
	end
	way = way.Unit
	local seen: { [Lamp]: boolean } = {}
	local best: Lamp?, first = nil, math.huge
	for step = 0, math.ceil(long / CELL) do
		for _, lamp in around(origin + way * math.min(step * CELL, long)) do
			if seen[lamp] then
				continue
			end
			seen[lamp] = true
			local along = (lamp.at - origin):Dot(way)
			-- The lamp itself is what stops the bullet, just before the bulb.
			if along > 0 and along < long + HIT * 2 and along < first then
				if (origin + way * along - lamp.at).Magnitude < HIT then
					best, first = lamp, along
				end
			end
		end
	end
	if best then
		off(best, by)
	end
end

-- 0 to 1: how well the lamps show someone standing here.
function Lamps.light(at: Vector3): number
	local dark = workspace:GetAttribute("Dark") == true
	local most = 0
	for _, lamp in cells[key(at.X // CELL, at.Z // CELL)] or {} do
		if (lamp.night and not dark) or math.abs(lamp.at.Y - at.Y) > STOREY then
			continue
		end
		local away = ((lamp.at - at) * Vector3.new(1, 0, 1)).Magnitude
		most = math.max(most, BRIGHT * math.clamp(1.5 * (1 - away / (lamp.range * LIT)), 0, 1))
	end
	return most
end

-- `by` is who shot it.
function Lamps.onOut(listener: (position: Vector3, by: Model) -> ())
	table.insert(listeners, listener)
end

function Lamps.start()
	for _, part in CollectionService:GetTagged("MapLamp") do
		add(part)
	end
end

return Lamps
