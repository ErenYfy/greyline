--!strict
-- Leaves out what nobody can see: the map's lamps that are far away, shadows of
-- all but the nearest ones, and the tiny pieces and the pictures on the gear of
-- distant soldiers.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Own = require("./Own")
local Rules = require(ReplicatedStorage.Shared.Speed)
local Speed = require("./Speed")
local Wear = require("./Wear")

local Nearby = {}

local EVERY = 0.3 -- seconds
local TALL = 5.3 -- studs, a soldier
local CLEARLY = 12 -- pixels more before somebody gets the full gear back
local KEEP = 20 -- seconds the pictures stay on after they're needed, for scopes
local HOLDERS = { "Gear", "HeldGun", "SlungGun1", "SlungGun2", "SlungGun3" }

-- Lamps in rooms shine through walls without a shadow, so they go on late.
local ROOM = 85
local WINDOW = 45

-- The ones with a shadow keep it until another is clearly nearer: between two lamps
-- it would jump back and forth with every step, and flickering light can hurt people.
local HOLD = 6 -- studs

local lit: { [BasePart]: boolean } = {}
local shading: { [BasePart]: boolean } = {}
local wanted: { [Model]: number } = {} -- when somebody was last close enough for pictures

-- What burning lamps do to something at the eyes, 0 to 1, and their colour.
local glow, tone = 0, Color3.new(1, 1, 1)
local GLOW = 1.5 -- a street lamp a few steps away is all of it

-- The gun in front of the eyes is only lit from behind it (client/Lamps).
function Nearby.glow(): (number, Color3)
	return glow, tone
end

-- Only the one that gives most, if nothing is in its way.
local function shine(eye: Vector3, on: { [BasePart]: boolean })
	local most, best: BasePart?, light: Light? = 0, nil, nil
	for part in on do
		local each: any = part:FindFirstChildWhichIsA("Light")
		local left = if each then math.max(0, 1 - (part.Position - eye).Magnitude / each.Range) else 0
		local strong = if each then each.Brightness * left * left else 0
		if strong > most then
			most, best, light = strong, part, each
		end
	end
	glow = 0
	if best and light then
		local way = best.Position - eye
		local hit = workspace:Raycast(eye, way, Own.ray(best))
		-- The glass and the post around the bulb don't count.
		if hit == nil or (hit.Position - best.Position).Magnitude < 2.5 then
			glow, tone = math.min(1, most * GLOW), light.Color
		end
	end
end

local function lamps(eye: Vector3, level: Rules.Level)
	local near: { { part: BasePart, away: number } } = {}
	local dark = workspace:GetAttribute("Dark") == true
	for _, part in CollectionService:GetTagged("MapLamp") do
		if part:IsA("BasePart") and (dark or not part:GetAttribute("Night")) then
			local away = (part.Position - eye).Magnitude
			if away < (if part:GetAttribute("Inside") then math.min(ROOM, level.lamps) else level.lamps) then
				table.insert(near, { part = part, away = away - (if shading[part] then HOLD else 0) })
			end
		end
	end
	table.sort(near, function(a: { part: BasePart, away: number }, b: { part: BasePart, away: number })
		return a.away < b.away
	end)
	local on: { [BasePart]: boolean } = {}
	local shadows = math.max(1, level.shadows)
	table.clear(shading)
	for _, lamp in near do
		local light = lamp.part:FindFirstChildWhichIsA("Light")
		if light then
			-- The nearest one always: it would shine through the wall, and whoever turned the
			-- shadows down would see who stands in the dark behind it.
			local shades = shadows > 0 and not lamp.part:GetAttribute("Plain")
			shadows -= if shades then 1 else 0
			light.Shadows = shades
			shading[lamp.part] = shades or nil
			light.Enabled = true
			on[lamp.part] = true
		end
	end
	for part in lit do
		local light = if on[part] then nil else part:FindFirstChildWhichIsA("Light")
		if light then
			light.Enabled = false
		end
	end
	lit = on
	shine(eye, on)
end

-- Daylight that falls into the town's rooms, less towards the evening.
local function windows(eye: Vector3)
	local day = (workspace:GetAttribute("Windows") :: number?) or 1
	for _, part in CollectionService:GetTagged("MapWindow") do
		local light = part:FindFirstChildWhichIsA("Light")
		if light and part:IsA("BasePart") then
			local on = day > 0.03 and (part.Position - eye).Magnitude < WINDOW
			if light.Enabled ~= on then
				light.Enabled = on
			end
			if on then
				light.Brightness = ((part:GetAttribute("Bright") :: number?) or 1) * day
			end
		end
	end
end

local function soldier(character: Model, eye: Vector3, view: number, level: Rules.Level)
	local away = (character:GetPivot().Position - eye).Magnitude
	if Rules.seen(TALL, away, view, level.pictures) then
		wanted[character] = os.clock()
		Wear.plain(character, false)
	elseif os.clock() - (wanted[character] or -KEEP) >= KEEP then
		Wear.plain(character, true)
	end
	if Rules.seen(TALL, away, view, level.full + CLEARLY) then
		Wear.light(character, false)
	elseif not Rules.seen(TALL, away, view, level.full) then
		Wear.light(character, true)
	end
	for _, name in HOLDERS do
		local holder = character:FindFirstChild(name)
		for _, part in if holder then holder:GetChildren() else {} do
			-- The magazine is hidden by whoever changes it (Client/Acts).
			if not part:IsA("MeshPart") or part.Name == "Magazine" then
				continue
			end
			local size = math.max(part.Size.X, part.Size.Y, part.Size.Z)
			-- The plain head under this one is hidden (Client/Wear).
			local vital = part.Name == "Head_Face"
			local hide = if vital or Rules.seen(size, away, view, level.pixels) then 0 else 1
			if part.LocalTransparencyModifier ~= hide then
				part.LocalTransparencyModifier = hide
			end
			local shadow = away < level.gearShadows and size > 0.5 and part.Transparency < 0.2
			if part.CastShadow ~= shadow then
				part.CastShadow = shadow
			end
		end
	end
end

function Nearby.start()
	-- One that comes on somewhere far away stays off here; `lamps` puts on what is near.
	local function added(part: Instance)
		if part:IsA("BasePart") then
			lit[part] = true
		end
	end
	CollectionService:GetInstanceAddedSignal("MapLamp"):Connect(added)
	for _, part in CollectionService:GetTagged("MapLamp") do
		added(part)
	end
	Wear.isFar = function(character: Model): boolean
		local camera = workspace.CurrentCamera
		if camera == nil or character == Players.LocalPlayer.Character then
			return false
		end
		local away = (character:GetPivot().Position - camera.CFrame.Position).Magnitude
		return not Rules.seen(TALL, away, camera.FieldOfView, Speed.now().pictures)
	end
	CollectionService:GetInstanceRemovedSignal("Soldier"):Connect(function(character)
		wanted[character :: Model] = nil
	end)
	local waited = EVERY
	RunService.Heartbeat:Connect(function(dt)
		waited += dt
		local camera = workspace.CurrentCamera
		if waited < EVERY or camera == nil then
			return
		end
		waited = 0
		local eye, level = camera.CFrame.Position, Speed.now()
		lamps(eye, level)
		windows(eye)
		local own = Players.LocalPlayer.Character
		for _, character in CollectionService:GetTagged("Soldier") do
			if character ~= own and character:IsA("Model") then
				soldier(character, eye, camera.FieldOfView, level)
			end
		end
	end)
end

return Nearby
