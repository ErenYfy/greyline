--!strict
-- Floors and roads under the open sky get dark and shiny in the rain and dry
-- slowly after it.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Soak = require(ReplicatedStorage.Shared.Effects.Soak)

type Floor = { part: BasePart, colour: Color3, shine: number, wet: number, open: boolean? }

local Wet = {}

local AT_ONCE = 50 -- floors looked at in one frame
local STEP = 0.06 -- a change smaller than this isn't worth it
local SKY = Vector3.new(0, 160, 0)

local floors: { Floor } = {}
local known: { [Instance]: Floor } = {}

local function add(thing: Instance)
	if thing:IsA("BasePart") and Soak.soaks(thing.Name, thing.Size.X, thing.Size.Y, thing.Size.Z) then
		local floor: Floor =
			{ part = thing, colour = thing.Color, shine = thing.Reflectance, wet = 0, open = nil }
		known[thing] = floor
		table.insert(floors, floor)
	end
end

local function show(floor: Floor, wet: number)
	if floor.open == nil then
		-- Once is enough: nothing on the map gets a roof later.
		local params = RaycastParams.new()
		params.FilterDescendantsInstances = { floor.part }
		local top = floor.part.Position + Vector3.new(0, floor.part.Size.Y / 2 + 0.1, 0)
		floor.open = workspace:Raycast(top, SKY, params) == nil
	end
	if not floor.open or math.abs(floor.wet - wet) < STEP and not (wet == 0 and floor.wet > 0) then
		return
	end
	floor.wet = wet
	floor.part.Color = floor.colour:Lerp(Color3.new(), Soak.DARK * wet)
	floor.part.Reflectance = floor.shine + Soak.SHINE * wet
end

function Wet.start()
	local function watch(map: Instance)
		map.DescendantAdded:Connect(add)
		map.DescendantRemoving:Connect(function(thing)
			-- The list is cleaned on the way through. The same floor may come back
			-- when the player does, so it leaves dry.
			local floor = known[thing]
			if floor then
				floor.part.Color, floor.part.Reflectance = floor.colour, floor.shine
				known[thing] = nil
			end
		end)
		for _, thing in map:GetDescendants() do
			add(thing)
		end
	end
	task.spawn(function()
		local map = workspace:WaitForChild("Map", math.huge)
		if map then
			watch(map)
		end
	end)
	local wet: number? = nil
	local at = 1
	RunService.Heartbeat:Connect(function(dt)
		local rain = (workspace:GetAttribute("Rain") :: number?) or 0
		-- Whoever comes later finds the ground as wet as the rain makes it.
		local now = Soak.step(wet or rain, rain, dt)
		wet = now
		for _ = 1, math.min(AT_ONCE, #floors) do
			if at > #floors then
				at = 1
			end
			local floor = floors[at]
			if known[floor.part] ~= floor then
				floors[at] = floors[#floors]
				table.remove(floors)
			else
				if now > 0 or floor.wet > 0 then
					show(floor, now)
				end
				at += 1
			end
			if #floors == 0 then
				break
			end
		end
	end)
end

return Wet
