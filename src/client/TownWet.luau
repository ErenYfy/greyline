--!strict
-- Rain makes the mining town's streets and roofs dark and shiny. The stones wear
-- pictures, which hardly take a darker colour, so a thin dark film that shines
-- lies over the street around the player. It comes in half a minute and dries slowly.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Soak = require(ReplicatedStorage.Shared.Effects.Soak)

local WetLights = require("./WetLights")

local TownWet = {}

local STEP = 0.08 -- of the wetness, before it's worth going through the town again
local DARKER = 0.42 -- when soaked
local EACH = 60 -- parts a frame
-- What lies under the open sky, by the name of its surface.
local OUTSIDE = { "cobble", "slabs", "turf", "earth", "roof", "ballast", "sack", "canvas", "bark" }

local FILMED = { cobble = true, slabs = true }
local FILM_COLOUR = Color3.fromRGB(34, 38, 43)
local FILM = 0.48 -- how much of the stone it covers when soaked
local SHINE = 0.16 -- of the sky in it
-- When the map brings pictures of wet stone (WetStone, a look for each surface), the
-- film wears those: dry-looking tops are gone, water stands in the joints.
local WET_STONE = 0.9
local HIGHER = 0.015 -- studs over the stones
local NEAR = 110 -- studs up to which there is a film
local OPEN = 0.5 -- share of a piece without a roof over it, or it stays dry
-- Pools that only come with rain. The map brings them unseen (RainPools); they
-- fill once the ground is soaked and are the last to dry.
local FILLS = 0.35 -- wetness at which the first water stands
local WATER = Color3.fromRGB(118, 118, 118) -- darker than its picture
local SKY = Vector3.new(0, 120, 0)

type Stone = { part: BasePart, dry: Color3, filmed: boolean, open: boolean?, film: BasePart? }

type Pool = { part: BasePart, look: SurfaceAppearance? }

-- They wear what the puddles that are always there wear.
local function fill(list: { Pool }, wet: number, street: Instance)
	local water = math.clamp((wet - FILLS) / (1 - FILLS), 0, 1)
	for _, pool in list do
		local part = pool.part
		if water == 0 then
			part.Parent = nil
			continue
		end
		if pool.look == nil then
			for _, other in street:GetChildren() do
				local look = other:GetAttribute("Leaf") == part:GetAttribute("Leaf")
					and other:FindFirstChildWhichIsA("SurfaceAppearance")
				if look then
					local own = look:Clone()
					own.Color = WATER
					own.Parent = part
					pool.look = own
					break
				end
			end
		end
		-- Without its picture a pool would be a plain grey plate.
		part.Transparency = if pool.look then 1 - water else 1
		part.Parent = street
	end
end

local function wets(look: string): boolean
	for _, name in OUTSIDE do
		if string.find(look, name, 1, true) then
			return true
		end
	end
	return false
end

-- Whether most of it lies under the sky.
local function open(part: BasePart): boolean
	local clear = 0
	for x = -1, 1 do
		for z = -1, 1 do
			local at = part.CFrame
				* Vector3.new(x * part.Size.X / 3, part.Size.Y / 2 + 0.5, z * part.Size.Z / 3)
			if workspace:Raycast(at, SKY) == nil then
				clear += 1
			end
		end
	end
	return clear / 9 >= OPEN
end

local function away(part: BasePart, eye: Vector3): number
	local at, half = part.CFrame:PointToObjectSpace(eye), part.Size / 2
	return (at - at:Max(-half):Min(half)).Magnitude
end

local function newFilm(part: BasePart): BasePart
	local film = part:Clone()
	film:ClearAllChildren()
	for name in film:GetAttributes() do
		film:SetAttribute(name, nil)
	end
	film.Name = "Film"
	if film:IsA("MeshPart") then
		film.TextureID = ""
	end
	film.Material = Enum.Material.SmoothPlastic
	film.Color = FILM_COLOUR
	film.CastShadow, film.CanCollide, film.CanQuery, film.CanTouch = false, false, false, false
	film.CFrame += Vector3.new(0, HIGHER, 0)
	return film
end

local function lay(stone: Stone, wet: number, eye: Vector3, folder: Instance)
	local on = wet > 0.02 and away(stone.part, eye) < NEAR
	if on and stone.open == nil then
		stone.open = open(stone.part)
	end
	local film = stone.film
	if not on or not stone.open then
		if film then
			film.Parent = nil
		end
		return
	end
	if film == nil then
		film = newFilm(stone.part)
		stone.film = film
	end
	local shown = film :: BasePart
	local pictured = shown:FindFirstChildWhichIsA("SurfaceAppearance") ~= nil
	if not pictured then -- the pictures can come later than the rain
		local looks = ReplicatedStorage:FindFirstChild("WetStone")
		local look = looks and looks:FindFirstChild(stone.part:GetAttribute("Look") :: string)
		if look then
			shown.Color = Color3.new(1, 1, 1)
			look:Clone().Parent = shown
			pictured = true
		end
	end
	shown.Transparency = 1 - (if pictured then WET_STONE else FILM) * wet
	shown.Reflectance = if pictured then 0 else SHINE * wet
	if shown.Parent == nil then
		shown.Parent = folder
	end
end

local function darken(stone: Stone, wet: number)
	local now = stone.dry:Lerp(Color3.new(0, 0, 0), DARKER * wet)
	stone.part.Color = now
	for _, child in stone.part:GetChildren() do
		if child:IsA("SurfaceAppearance") then
			child.Color = Color3.new(1, 1, 1):Lerp(Color3.new(0, 0, 0), DARKER * wet)
		end
	end
end

function TownWet.start()
	if workspace:GetAttribute("Mist") ~= true then
		return
	end
	WetLights.start()
	local folder = Instance.new("Folder")
	folder.Name = "Films"
	folder.Parent = workspace
	task.spawn(function()
		local stones: { Stone } = {}
		local street = workspace:WaitForChild("Street", math.huge) :: Instance
		local pools: { Pool } = {}
		local brought = ReplicatedStorage:FindFirstChild("RainPools")
		for _, part in if brought then brought:GetChildren() else {} do
			if part:IsA("BasePart") then
				local pool: Pool = { part = part, look = nil }
				table.insert(pools, pool)
			end
		end
		for _, part in street:GetChildren() do
			local look = part:GetAttribute("Look")
			if part:IsA("BasePart") and type(look) == "string" and wets(look) then
				table.insert(stones, { part = part, dry = part.Color, filmed = FILMED[look] == true })
			end
		end
		local wet: number? = nil
		local shown, last = 0, os.clock()
		while true do
			local rain = (workspace:GetAttribute("Rain") :: number?) or 0
			local now = os.clock()
			-- Whoever joins in the rain finds it wet already.
			local soaked = if wet then Soak.step(wet, rain, now - last) else rain
			wet, last = soaked, now
			if math.abs(soaked - shown) >= STEP or (soaked == rain and shown ~= soaked) then
				shown = soaked
				for i, stone in stones do
					darken(stone, soaked)
					if i % EACH == 0 then
						task.wait()
					end
				end
			end
			WetLights.wet = soaked
			fill(pools, soaked, street)
			local camera = workspace.CurrentCamera
			if camera then
				for _, stone in stones do
					if stone.filmed then
						lay(stone, soaked, camera.CFrame.Position, folder)
					end
				end
			end
			task.wait(1)
		end
	end)
end

return TownWet
