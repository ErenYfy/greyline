--!strict
-- Glass that breaks and lamps that go out. The server decides, and what it
-- changes is part of the map, so everyone sees the same and whoever joins later
-- finds it broken. A short-lived part tagged "Burst" tells the clients what they
-- should see and hear (client/Effects/Bursts).
local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Ai = require("./Ai")
local Cells = require(ReplicatedStorage.Shared.Core.Cells)
local Fragile = require(ReplicatedStorage.Shared.Map.Fragile)
local Grenades = require("./Grenades")
local GunServer = require("./GunServer")
local Map = require("./Map")
local Melee = require("./Melee")
local Senses = require(ReplicatedStorage.Shared.Ai.Senses)

type Window = { model: Instance, pane: Fragile.Pane, middle: Vector3 }
type Lamp = { part: BasePart, model: Model, bulb: Vector3 } -- `part` is where it shines from

local Breakables = {}

local LINGER = 3 -- seconds a burst stays for the clients to find
local CELL = 32 -- studs
local WIDEST = 13 -- studs from the middle of the widest window to its corner
local DARK = Color3.fromRGB(58, 58, 56)
-- How far a grenade breaks things, in studs.
local BLASTS: { [string]: { glass: number, lamps: number } } = {
	frag = { glass = 34, lamps = 18 },
	flash = { glass = 9, lamps = 0 },
}

local windows = Cells.new(CELL)
local lamps: { [Model]: { Lamp } } = {}
local folder: Instance

-- Shows something bursting and lets the enemies hear it. `size` is that of the
-- glass, `blow` the way it was hit.
function Breakables.burst(kind: string, at: CFrame, size: Vector3, blow: Vector3)
	local part = Instance.new("Part")
	part.Name = "Burst"
	part.Anchored = true
	part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow = false, false, false, false
	part.Transparency = 1
	part.Size = size
	part.CFrame = at
	part:SetAttribute("Kind", kind)
	part:SetAttribute("Blow", blow)
	part:SetAttribute("At", workspace:GetServerTimeNow())
	part:AddTag("Burst")
	part.Parent = folder
	Debris:AddItem(part, LINGER)
	Ai.hear(at.Position, (Senses.LOUDNESS :: { [string]: number })[kind] or 40, nil)
end

local function smash(window: Window, blow: Vector3)
	local model, pane = window.model, window.pane
	windows:remove(window)
	local twin = if model:IsA("Model") then Map.model(Fragile.broken(model.Name), pane.at, 1) else nil
	if model:IsA("BasePart") then
		model:Destroy() -- a sheet without a model leaves a hole
	elseif twin then
		twin.Parent = model.Parent
		model:Destroy()
	else
		model:RemoveTag("Window")
		for _, part in model:GetDescendants() do
			if part:IsA("BasePart") and string.sub(part.Name, 1, 5) == "glass" then
				part:Destroy()
			end
		end
	end
	Breakables.burst(
		"window",
		pane.at * CFrame.new(0, pane.high / 2, 0),
		Vector3.new(pane.wide, pane.high, 0.1),
		blow
	)
end

local function douse(lamp: Lamp, blow: Vector3)
	local part, model = lamp.part, lamp.model
	local list = lamps[model]
	table.remove(list, table.find(list, lamp) :: number)
	part:RemoveTag("MapLamp") -- clients and enemies go by this tag
	local light = part:FindFirstChildWhichIsA("Light")
	if light then
		light:Destroy()
	end
	if #list == 0 then
		lamps[model] = nil
		for _, bulb in model:GetDescendants() do
			if bulb:IsA("BasePart") and bulb.Material == Enum.Material.Neon then
				bulb.Material = Enum.Material.Glass
				bulb.Color = DARK
			end
		end
	end
	Breakables.burst("lamp", CFrame.new(lamp.bulb), Vector3.one * 0.5, blow)
end

-- Something flew from here to there: every pane in between breaks.
local function path(from: Vector3, to: Vector3)
	for _, window: Window in windows:along(from, to, WIDEST) do
		if Fragile.crossing(window.pane, from, to) then
			smash(window, (to - from).Unit)
		end
	end
end

local function struck(result: RaycastResult, blow: Vector3)
	local model = result.Instance:FindFirstAncestorOfClass("Model")
	if model == nil then
		return
	end
	local list = lamps[model]
	if list then
		for _, lamp in table.clone(list) do
			if (lamp.bulb - result.Position).Magnitude < Fragile.SHOT then
				douse(lamp, blow)
			end
		end
	elseif
		model:HasTag("Door")
		and result.Instance.Name == "Leaf"
		and result.Instance:IsA("BasePart")
		and result.Material == Enum.Material.Glass
	then
		-- The frame is left. It still opens and stops people.
		local leaf = result.Instance
		leaf.CanQuery = false
		for _, part in model:GetDescendants() do
			if part:IsA("BasePart") and string.sub(part.Name, 1, 5) == "glass" then
				part.Transparency = 1
			end
		end
		Breakables.burst("window", leaf.CFrame, leaf.Size, blow)
	end
end

local function blast(kind: string, position: Vector3)
	local reach = BLASTS[kind]
	if reach == nil then
		return
	end
	local from = position + Vector3.new(0, 0.5, 0)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { folder, workspace.Terrain }
	local function open(to: Vector3, model: Instance): boolean
		local hit = workspace:Raycast(from, to - from, params)
		return hit == nil or hit.Instance:IsDescendantOf(model)
	end
	for _, window: Window in windows:near(from, reach.glass) do
		local way = window.middle - from
		if way.Magnitude < reach.glass and open(window.middle, window.model) then
			smash(window, way.Unit)
		end
	end
	for model, list in table.clone(lamps) do
		for _, lamp in table.clone(list) do
			local way = lamp.bulb - from
			if way.Magnitude < reach.lamps and open(lamp.bulb, model) then
				douse(lamp, way.Unit)
			end
		end
	end
end

-- Finds the windows and lamps of a map that was just built.
function Breakables.start()
	folder = workspace:FindFirstChild("Map") or workspace
	for _, model in CollectionService:GetTagged("Window") do
		local pane = Fragile.pane(model)
		if pane then
			local middle = pane.at * Vector3.new(0, pane.high / 2, 0)
			windows:put({ model = model, pane = pane, middle = middle }, middle)
		end
	end
	local models = Cells.new(CELL)
	for _, model in CollectionService:GetTagged("LampModel") do
		if model:IsA("Model") then
			models:put(model, model:GetPivot().Position)
		end
	end
	for _, part in CollectionService:GetTagged("MapLamp") do
		if not part:IsA("BasePart") then
			continue
		end
		local bulb = (part:GetAttribute("Bulb") :: Vector3?) or part.Position
		local house: Model?, nearest = nil, math.huge
		for _, model: Model in models:near(bulb, CELL / 2) do
			local away = Fragile.housed(model.Name, model:GetPivot(), bulb)
			if away and away < nearest then
				house, nearest = model, away
			end
		end
		if house then
			lamps[house] = lamps[house] or {}
			table.insert(lamps[house], { part = part, model = house, bulb = bulb })
		end
	end
	GunServer.onPath(path)
	GunServer.onHit(function(hit)
		struck(hit.result, hit.direction)
	end)
	Melee.onMiss(function(from, to, result)
		path(from, to)
		if result then
			struck(result, (to - from).Unit)
		end
	end)
	Grenades.onPath(function(from, to)
		if from ~= to then
			path(from, to)
		end
	end)
	Grenades.onBang(function(kind, position)
		blast(kind, position)
	end)
end

return Breakables
