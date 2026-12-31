--!strict
-- Leaves out what nobody can see: the map's lamps that are far away, shadows of
-- all but the nearest ones, and the tiny pieces and the pictures on the gear of
-- distant soldiers.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Rules = require(ReplicatedStorage.Shared.Speed)
local Speed = require("./Speed")
local Wear = require("./Wear")

local Nearby = {}

local EVERY = 0.3 -- seconds
local TALL = 5.3 -- studs, a soldier
local KEEP = 20 -- seconds the pictures stay on after they're needed, for scopes
local HOLDERS = { "Gear", "HeldGun", "SlungGun1", "SlungGun2", "SlungGun3" }

-- Lamps in rooms shine through walls without a shadow, so they go on late.
local ROOM = 85
local WINDOW = 45

local lit: { [BasePart]: boolean } = {}
local wanted: { [Model]: number } = {} -- when somebody was last close enough for pictures

local function lamps(eye: Vector3, level: Rules.Level)
	local near: { { part: BasePart, away: number } } = {}
	local dark = workspace:GetAttribute("Dark") == true
	for _, part in CollectionService:GetTagged("MapLamp") do
		if part:IsA("BasePart") and (dark or not part:GetAttribute("Night")) then
			local away = (part.Position - eye).Magnitude
			if away < (if part:GetAttribute("Inside") then math.min(ROOM, level.lamps) else level.lamps) then
				table.insert(near, { part = part, away = away })
			end
		end
	end
	table.sort(near, function(a: { part: BasePart, away: number }, b: { part: BasePart, away: number })
		return a.away < b.away
	end)
	local on: { [BasePart]: boolean } = {}
	for i, lamp in near do
		local light = lamp.part:FindFirstChildWhichIsA("Light")
		if light then
			light.Shadows = i <= level.shadows and not lamp.part:GetAttribute("Plain")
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
