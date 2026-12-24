--!strict
-- What a hit on someone looks like. The server says who was hit and whether
-- armor stopped it; walls and floors behind them get the rest.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Marks = require("./Marks")
local Net = require(ReplicatedStorage.Shared.Net)
local Pool = require("./Pool")

local Blood = {}

local REACH = 9 -- studs behind someone that can still be splashed
local POOL_AFTER, POOL_TIME = 3, 25 -- seconds until a body's pool starts, and to its full size
local FLOOR = 6

-- Only the world: nobody wears a splash that would hang in the air later.
local function world(): RaycastParams
	local params = RaycastParams.new()
	params.CollisionGroup = "Debris"
	params.RespectCanCollide = true
	params.IgnoreWater = true
	return params
end

local function splash(name: string, from: Vector3, way: Vector3, size: number)
	local params = world()
	local hit = workspace:Raycast(from, way, params)
	if hit then
		Marks.add(name, hit, size * (0.6 + 0.8 * hit.Distance / way.Magnitude), params)
	end
end

local function struck(what: string, position: Vector3, direction: Vector3?)
	if Pool.lost(position) then
		return
	end
	local way = if direction and direction.Magnitude > 0.1 then direction.Unit else Vector3.yAxis
	local side = if math.abs(way.Y) > 0.95 then Vector3.xAxis else Vector3.yAxis
	if what == "plate" or what == "helmet" then
		Pool.play(
			if what == "plate" then "armor" else "helmet",
			CFrame.lookAt(position, position - way, side),
			1
		)
		return
	end
	local shot = what == "flesh"
	Pool.play("blood", CFrame.lookAt(position, position - way, side), if shot then 0.7 else 0.9)
	if shot then
		local behind = position + way * 0.9
		Pool.play("blood", CFrame.lookAt(behind, behind + way, side), 1.1)
		splash("blood_splash", behind, way * REACH, 1.5)
	end
	local loose = Vector3.new(math.random() - 0.5, 0, math.random() - 0.5) * 2
	splash("blood_drops", position + way * 0.5 + loose, Vector3.new(0, -FLOOR - 2, 0), 1)
end

-- Bodies bleed out where they lie.
local function body(model: Instance)
	task.wait(POOL_AFTER)
	local chest = model:FindFirstChild("UpperTorso") :: BasePart?
	if chest and model.Parent and not Pool.lost(chest.Position) then
		local params = world()
		local floor = workspace:Raycast(chest.Position, Vector3.new(0, -FLOOR, 0), params)
		if floor and floor.Normal.Y > 0.8 then
			Marks.add("blood_pool", floor, 2.4 + math.random() * 1.2, params, POOL_TIME)
		end
	end
end

function Blood.start()
	Net.event("HitHeard").OnClientEvent:Connect(struck)
	local function watch(folder: Instance)
		folder.ChildAdded:Connect(body)
	end
	local bodies = workspace:FindFirstChild("Bodies")
	if bodies then
		watch(bodies)
	else
		workspace.ChildAdded:Connect(function(child)
			if child.Name == "Bodies" then
				watch(child)
				for _, model in child:GetChildren() do
					task.spawn(body, model)
				end
			end
		end)
	end
end

return Blood
