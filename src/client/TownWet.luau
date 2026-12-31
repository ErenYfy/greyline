--!strict
-- Rain makes the mining town's streets and roofs dark and shiny. The shine is
-- light from the sky's picture and the lamps (Lighting's EnvironmentSpecularScale,
-- set by Weather); here the stone itself gets darker.
local TownWet = {}

local STEP = 0.1 -- of the rain, before it's worth going through the town again
local DARKER = 0.42 -- in the heaviest rain
local EACH = 60 -- parts a frame
-- What lies under the open sky, by the name of its surface.
local OUTSIDE = { "cobble", "slabs", "turf", "earth", "roof", "ballast", "sack", "canvas", "bark" }

type Stone = { part: BasePart, dry: Color3 }

local function wets(look: unknown): boolean
	if type(look) == "string" then
		for _, name in OUTSIDE do
			if string.find(look, name, 1, true) then
				return true
			end
		end
	end
	return false
end

function TownWet.start()
	if workspace:GetAttribute("Mist") ~= true then
		return
	end
	task.spawn(function()
		local stones: { Stone } = {}
		for _, part in (workspace:WaitForChild("Street", math.huge) :: Instance):GetChildren() do
			if part:IsA("BasePart") and wets(part:GetAttribute("Look")) then
				table.insert(stones, { part = part, dry = part.Color })
			end
		end
		local shown = 0
		while true do
			local rain = (workspace:GetAttribute("Rain") :: number?) or 0
			if math.abs(rain - shown) >= STEP or (rain == 0 and shown ~= 0) then
				shown = rain
				for i, stone in stones do
					stone.part.Color = stone.dry:Lerp(Color3.new(0, 0, 0), DARKER * rain)
					if i % EACH == 0 then
						task.wait()
					end
				end
			end
			task.wait(2)
		end
	end)
end

return TownWet
