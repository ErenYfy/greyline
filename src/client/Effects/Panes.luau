--!strict
-- Rain on the outside of windows near the player: drops that stand on the glass
-- and others that run down it.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Fragile = require(ReplicatedStorage.Shared.Map.Fragile)
local Pictures = require(ReplicatedStorage.Shared.Effects.Pictures)
local Speed = require("../Speed")

local Panes = {}

local MOST = 10 -- windows at once on a good device
local FAR = 45 -- studs
local LOOK = 0.5 -- seconds between searches for the nearest ones
local RUN = 1.1 -- studs a second that drops run down in heavy rain
local DRY = 25 -- seconds until the drops are gone after the rain
local THIN = 0.03

type Pane = { part: Part, drops: { Texture }, runs: { Texture }, on: Model? }
local panes: { Pane } = {}

local function sheet(part: Part, name: string, face: Enum.NormalId): Texture
	local texture = Instance.new("Texture")
	texture.Name = name
	texture.Texture = Pictures.sheet(name) or ""
	texture.StudsPerTileU, texture.StudsPerTileV = Pictures.sheets[name], Pictures.sheets[name]
	texture.Face = face
	texture.Transparency = 1
	texture.Parent = part
	return texture
end

local function new(folder: Instance): Pane
	local part = Instance.new("Part")
	part.Name = "WetPane"
	part.Anchored = true
	part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow = false, false, false, false
	part.Transparency = 1
	part.Parent = folder
	local pane: Pane = { part = part, drops = {}, runs = {}, on = nil }
	-- From both sides: one looks out through it as often as in.
	for i, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
		pane.drops[i], pane.runs[i] = sheet(part, "pane_drops", face), sheet(part, "pane_runs", face)
	end
	return pane
end

local function lay(pane: Pane, model: Model?)
	if pane.on == model then
		return
	end
	pane.on = model
	local wide, high = nil :: number?, nil :: number?
	if model then
		wide, high = Fragile.window(model.Name)
	end
	if model and wide and high then
		pane.part.Size = Vector3.new(wide, high, THIN)
		pane.part.CFrame = model:GetPivot() * CFrame.new(0, high / 2, 0.06)
	else
		pane.part.CFrame = CFrame.new(0, -4000, 0)
	end
end

local function nearest(eye: Vector3, most: number): { Model }
	local near: { { model: Model, away: number } } = {}
	for _, model in CollectionService:GetTagged("Window") do
		if model:IsA("Model") then
			local away = (model:GetPivot().Position - eye).Magnitude
			if away < FAR then
				table.insert(near, { model = model, away = away })
			end
		end
	end
	table.sort(near, function(a: { model: Model, away: number }, b: { model: Model, away: number })
		return a.away < b.away
	end)
	local list = {}
	for i = 1, math.min(most, #near) do
		list[i] = near[i].model
	end
	return list
end

-- Windows that stay among the nearest keep the pane they have.
local function spread(models: { Model })
	local wanted: { [Model]: boolean } = {}
	for _, model in models do
		wanted[model] = true
	end
	local free = {}
	for _, pane in panes do
		if pane.on and wanted[pane.on] then
			wanted[pane.on] = nil
		else
			table.insert(free, pane)
		end
	end
	for _, pane in free do
		local model = next(wanted)
		if model then
			wanted[model] = nil
		end
		lay(pane, model)
	end
end

function Panes.start(folder: Instance)
	if Pictures.sheet("pane_drops") == nil then
		return -- the pictures aren't in the game yet
	end
	local wet, since, ran = 0, LOOK, 0
	RunService.Heartbeat:Connect(function(dt)
		local camera = workspace.CurrentCamera
		local rain = (workspace:GetAttribute("Rain") :: number?) or 0
		wet = if rain > 0 then math.min(rain, wet + dt / 4) else math.max(0, wet - dt / DRY)
		if camera == nil or (wet == 0 and #panes == 0) then
			return
		elseif wet == 0 then
			for _, pane in panes do
				pane.part:Destroy()
			end
			table.clear(panes)
			return
		end
		since += dt
		if since >= LOOK then
			since = 0
			local most = math.max(2, math.round(MOST * Speed.now().rain))
			while #panes < most do
				table.insert(panes, new(folder))
			end
			while #panes > most do
				(table.remove(panes) :: Pane).part:Destroy()
			end
			spread(nearest(camera.CFrame.Position, most))
		end
		ran = (ran + dt * RUN * (0.4 + 0.6 * rain)) % Pictures.sheets.pane_runs
		for _, pane in panes do
			for i, drops in pane.drops do
				drops.Transparency = 1 - 0.75 * math.min(1, wet * 1.6)
				local runs = pane.runs[i]
				runs.Transparency = 1 - 0.8 * math.min(1, rain * 1.4)
				runs.OffsetStudsV = -ran
			end
		end
	end)
end

return Panes
