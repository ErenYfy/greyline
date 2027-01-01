--!strict
-- The lamps of the mining town. They come with the map as parts in the folder
-- Lamps; here they become lamps like all others: enemies see who stands under
-- one (Ai/Glow), only the near ones shine (client/Nearby), and a shot or a
-- grenade puts one out for good. At night those on the town's mains are dead
-- (Sky/Town.burns) until somebody throws the main switch (server/Mains).
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Breakables = require("./Breakables")
local Cells = require(ReplicatedStorage.Shared.Core.Cells)
local Grenades = require("./Grenades")
local GunServer = require("./GunServer")
local Town = require(ReplicatedStorage.Shared.Sky.Town)

type Lamp = {
	part: BasePart,
	twin: BasePart?, -- the faint glow around it
	bulb: BasePart?, -- its glass, when that is a piece of its own
	cover: BasePart?, -- hides the bulb while it's off, when it isn't
	on: boolean?,
	fed: boolean, -- the mains are back for this one
}

local TownLamps = {}

local CELL = 32
local BULB = 0.75 -- studs from the middle a shot may pass
local BLAST = 18
local PAIR = 1.5 -- studs between a lamp and its glow
local OUT = Color3.fromRGB(46, 46, 44)
local GLASS = Vector3.new(1.06, 1.1, 1.06) -- hides the bulb, which is one piece with others

local BY_DAY = 0.3 -- of a way out's green lamp: at full strength it paints whole walls
local STREET = 0.6 -- of a street lamp: the post office was all yellow at noon (Studio, copy 35)
-- Of a lamp in a room: at full strength it made everything near it pale at noon, a black
-- gun 94 of 255 instead of 23 and a white stove 245 (Studio, copy 41).
local ROOM = 0.35
local FAINT = 0.55 -- of the glowing mist around lamps is enough in the dark

local lamps = Cells.new(CELL)
local halos: { BillboardGui } = {}
-- Lamps that are weaker by day: how bright at night, and what is left of that.
local weak: { [Light]: { bright: number, day: number } } = {}
local rooms: { [Light]: number } = {} -- those in rooms: how bright at night
local cut: { [Lamp]: boolean } = {} -- those without power at night

-- A glass of its own goes dark; one that hangs together with others gets a cover.
local function glow(lamp: Lamp, on: boolean)
	local bulb = lamp.bulb
	if bulb == nil then
		return
	end
	if bulb:GetAttribute("Burning") == nil then
		bulb:SetAttribute("Burning", bulb.Color)
	end
	bulb.Material = if on then Enum.Material.Neon else Enum.Material.SmoothPlastic
	bulb.Color = if on then bulb:GetAttribute("Burning") :: Color3 else OUT
end

local function cover(lamp: Lamp)
	if lamp.cover or lamp.bulb then
		return
	end
	local part = Instance.new("Part")
	part.Name = "DeadLamp"
	part.Anchored = true
	part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow = false, false, false, false
	part.Material, part.Color, part.Size = Enum.Material.SmoothPlastic, OUT, GLASS
	part.CFrame = CFrame.new(lamp.part.Position)
	part.Parent = workspace
	lamp.cover = part
end

-- A lamp without its tag is off for everybody; the light itself stays for later.
-- Clients turn it on when they are near (client/Nearby).
local function switch(part: BasePart, on: boolean)
	if on then
		part:AddTag("MapLamp")
	else
		part:RemoveTag("MapLamp")
	end
	for _, shine in part:GetChildren() do
		if shine:IsA("BillboardGui") or (shine:IsA("Light") and not on) then
			shine.Enabled = on
		end
	end
end

local function show(lamp: Lamp)
	local on = lamp.fed or workspace:GetAttribute("Power") ~= false
	if lamp.on == on then
		return
	end
	lamp.on = on
	switch(lamp.part, on)
	if lamp.twin then
		switch(lamp.twin, on)
	end
	glow(lamp, on)
	if not on then
		cover(lamp)
	elseif lamp.cover then
		lamp.cover:Destroy()
		lamp.cover = nil
	end
end

local function power()
	local on = workspace:GetAttribute("Power") ~= false
	for _, gui in halos do
		gui.Brightness = if on then 1 else FAINT
	end
	for light, lamp in weak do
		light.Brightness = lamp.bright * (if on then lamp.day else 1)
	end
	-- As dim as the day outside is bright: at dawn a room still needs its lamp.
	local day = if on then (workspace:GetAttribute("Windows") :: number?) or 1 else 0
	for light, bright in rooms do
		light.Brightness = bright * (1 + (ROOM - 1) * day)
	end
	for lamp in cut do
		show(lamp)
	end
end

-- Gives every dead lamp its power back; `later` says when each one's turn is.
function TownLamps.feed(later: (at: Vector3, run: () -> ()) -> ())
	for lamp in cut do
		later(lamp.part.Position, function()
			if not cut[lamp] then
				return -- shot out by now
			end
			lamp.fed = true
			-- By day it was burning anyway.
			if not lamp.on then
				for _, part in { lamp.part, lamp.twin } do
					part:SetAttribute("Fed", workspace:GetServerTimeNow()) -- client/Mains
				end
			end
			show(lamp)
		end)
	end
end

-- No mains, as at the start of a raid.
function TownLamps.dead()
	for lamp in cut do
		lamp.fed = false
		show(lamp)
	end
end

local function dark(part: BasePart)
	part:RemoveTag("MapLamp")
	for _, shine in part:GetChildren() do -- the light and the mist that glows around it
		shine:Destroy()
	end
end

local function douse(lamp: Lamp, blow: Vector3)
	lamps:remove(lamp)
	cut[lamp] = nil
	local at = lamp.part.Position
	dark(lamp.part)
	if lamp.twin then
		dark(lamp.twin)
	end
	glow(lamp, false)
	cover(lamp)
	Breakables.burst("lamp", CFrame.new(at), Vector3.one * 0.5, blow)
end

-- How close a flight from here to there comes to a place.
local function passes(from: Vector3, to: Vector3, place: Vector3): number
	local way = to - from
	local length = way:Dot(way)
	local share = if length > 0 then math.clamp((place - from):Dot(way) / length, 0, 1) else 0
	return (from + way * share - place).Magnitude
end

local function path(from: Vector3, to: Vector3)
	for _, lamp: Lamp in lamps:along(from, to, BULB) do
		if passes(from, to, lamp.part.Position) < BULB then
			douse(lamp, if from == to then Vector3.yAxis else (to - from).Unit)
		end
	end
end

local function blast(kind: string, position: Vector3)
	if kind ~= "frag" then
		return
	end
	for _, lamp: Lamp in lamps:near(position, BLAST) do
		local way = lamp.part.Position - position
		if way.Magnitude < BLAST then
			douse(lamp, if way.Magnitude > 0 then way.Unit else Vector3.yAxis)
		end
	end
end

function TownLamps.start()
	local folder = workspace:FindFirstChild("Lamps")
	if folder == nil then
		return
	end
	local glows: { BasePart } = {}
	local street = workspace:FindFirstChild("Street")
	local found: { Lamp } = {}
	for _, part in folder:GetChildren() do
		local light: any = part:FindFirstChildWhichIsA("Light")
		if not part:IsA("BasePart") or light == nil then
			continue
		elseif part:GetAttribute("Window") then
			part:SetAttribute("Bright", light.Brightness)
			part:AddTag("MapWindow")
			continue
		elseif part:GetAttribute("Plain") then
			table.insert(glows, part)
		else
			local name = part:GetAttribute("Bulb")
			local bulb = if street and type(name) == "string" then street:FindFirstChild(name) else nil
			table.insert(found, { part = part, bulb = bulb :: BasePart?, fed = false })
		end
		local halo = part:FindFirstChildWhichIsA("BillboardGui")
		if halo then
			table.insert(halos, halo)
		end
		local far = light.Range >= 30
		if part:GetAttribute("WayOut") or far then
			weak[light] = { bright = light.Brightness, day = if far then STREET else BY_DAY }
		else
			rooms[light] = light.Brightness
		end
		-- Street lamps reach far and light only what is under them.
		part:SetAttribute("Inside", not far or nil)
		part:AddTag("MapLamp")
	end
	for _, lamp in found do
		for _, glow in glows do
			if (glow.Position - lamp.part.Position).Magnitude < PAIR then
				lamp.twin = glow
			end
		end
		lamps:put(lamp, lamp.part.Position)
		local light: any = lamp.part:FindFirstChildWhichIsA("Light")
		if not Town.burns(lamp.part.Position, if light:IsA("SpotLight") then light.Angle else nil) then
			cut[lamp] = true
		end
	end
	workspace:GetAttributeChangedSignal("Power"):Connect(power)
	workspace:GetAttributeChangedSignal("Windows"):Connect(power)
	power()
	GunServer.onPath(path)
	Grenades.onBang(blast)
end

return TownLamps
