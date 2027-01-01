--!strict
-- Grows grass near the camera. Where it grows comes from Map/Scatter, the same
-- for everybody, so none of it is sent over the network. Patches are moved and
-- used again instead of being made and destroyed.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Ground = require(ReplicatedStorage.Shared.Map.Ground)
local Here = require(ReplicatedStorage.Shared.Map.Here)
local Models = require("./Models")
local Scatter = require(ReplicatedStorage.Shared.Map.Scatter)

local Rules = require(ReplicatedStorage.Shared.Speed)
local Speed = require("./Speed")

local Grass = {}

local RADIUS = Rules.LEVELS[#Rules.LEVELS].grass -- studs, at the most
local SLACK = Scatter.CELL * 2
local BUDGET = 0.0012 -- seconds a frame may spend on it
local AWAY = CFrame.new(0, -5000, 0)

type Patch = { model: PVInstance, id: string }

local function cell(v: number): number
	return math.floor(v / Scatter.CELL)
end

-- Cells inside the circle, nearest first, so close grass appears first.
local function rings(): { { number } }
	local reach = math.ceil(RADIUS / Scatter.CELL)
	local found: { { number } } = {}
	for dx = -reach, reach do
		for dz = -reach, reach do
			if (dx * dx + dz * dz) * Scatter.CELL ^ 2 <= RADIUS ^ 2 then
				table.insert(found, { dx, dz })
			end
		end
	end
	local function far(c: { number }): number
		return c[1] * c[1] + c[2] * c[2]
	end
	table.sort(found, function(a: { number }, b: { number })
		return far(a) < far(b)
	end)
	return found
end

local function grow()
	local models: { [string]: Instance? } =
		{ grass_a = Models.find("Props", "grass_a"), grass_b = Models.find("Props", "grass_b") }
	if models.grass_a == nil or models.grass_b == nil then
		return
	end

	local folder = Instance.new("Folder")
	folder.Name = "Grass"
	folder.Parent = workspace

	local spare: { [string]: { PVInstance } } = { grass_a = {}, grass_b = {} }
	local growing: { [string]: Patch | false } = {}
	local order, step = rings(), 1
	local homeX, homeZ = math.huge, math.huge
	local reach, last = 0, 0 -- how far it grows now, and the last cell in that circle

	local function take(id: string): PVInstance
		local old = table.remove(spare[id])
		if old then
			return old
		end
		local model = (models[id] :: PVInstance):Clone()
		for _, part in model:GetDescendants() do
			if part:IsA("BasePart") then
				part.Anchored = true
				part.CanCollide = false
				part.CanQuery = false
				part.CanTouch = false
				part.CastShadow = false
			end
		end
		model.Parent = folder
		return model
	end

	local function clear()
		for key, patch in growing do
			local x, z = string.match(key, "^(-?%d+),(-?%d+)$")
			local dx = (tonumber(x) :: number) - homeX
			local dz = (tonumber(z) :: number) - homeZ
			if (dx * dx + dz * dz) * Scatter.CELL ^ 2 > (reach + SLACK) ^ 2 then
				if patch then
					patch.model:PivotTo(AWAY)
					table.insert(spare[patch.id], patch.model)
				end
				growing[key] = nil
			end
		end
	end

	RunService.Heartbeat:Connect(function()
		local camera = workspace.CurrentCamera
		if camera == nil or not Here.has(Here.OLD) then
			return -- the new town brings its own
		end
		local x, z = cell(camera.CFrame.X), cell(camera.CFrame.Z)
		local wanted = Speed.now().grass
		if x ~= homeX or z ~= homeZ or wanted ~= reach then
			homeX, homeZ, step = x, z, 1
			if wanted ~= reach then
				reach, last = wanted, 0
				for i, c in order do
					if (c[1] * c[1] + c[2] * c[2]) * Scatter.CELL ^ 2 <= reach ^ 2 then
						last = i
					end
				end
			end
			clear()
		end
		local stop = os.clock() + BUDGET
		while step <= last and os.clock() < stop do
			local cx, cz = homeX + order[step][1], homeZ + order[step][2]
			step += 1
			local key = `{cx},{cz}`
			if growing[key] ~= nil then
				continue
			end
			local plant = Scatter.grass(cx, cz)
			if plant == nil then
				growing[key] = false
				continue
			end
			local model = take(plant.id)
			model:PivotTo(
				CFrame.new(plant.x, Ground.height(plant.x, plant.z), plant.z)
					* CFrame.Angles(0, math.rad(plant.turn), 0)
			)
			growing[key] = { model = model, id = plant.id }
		end
	end)
end

function Grass.start()
	Models.with({ "Props/grass_a", "Props/grass_b" }, grow)
end

return Grass
