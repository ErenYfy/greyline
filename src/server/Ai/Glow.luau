--!strict
-- Who stands in the light and who in the dark. Lamps count while they are
-- tagged MapLamp; one that was shot out loses the tag.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Cells = require(ReplicatedStorage.Shared.Core.Cells)
local Eyes = require("./Eyes")
local Rules = require(ReplicatedStorage.Shared.Ai.Glow)
local Weather = require("../Weather")

local Glow = {}

local FRESH = 0.6 -- seconds one answer is good for
local REACH = 60 -- studs, the furthest any lamp shines
local ROOF = Vector3.new(0, 90, 0)
local LAMPS = 3 -- lamps looked at closely, the strongest first

type Answer = { at: number, light: number }

local cells = Cells.new(40)
local answers: { [Model]: Answer } = setmetatable({}, { __mode = "k" }) :: any
local listening = false

local function add(part: Instance)
	if part:IsA("BasePart") then
		cells:put(part, part.Position)
	end
end

local function listen()
	listening = true
	CollectionService:GetInstanceAddedSignal("MapLamp"):Connect(add)
	CollectionService:GetInstanceRemovedSignal("MapLamp"):Connect(function(part)
		cells:remove(part)
	end)
	for _, part in CollectionService:GetTagged("MapLamp") do
		add(part)
	end
end

local function work(model: Model, chest: Vector3): number
	if model:GetAttribute("HoldsLight") then
		return 1
	end
	local day = Weather.light()
	local sky = Rules.sky(day, day > 0.05 and not Eyes.clear(chest, chest + ROOF))
	local near: { { at: Vector3, light: number } } = {}
	local dark = workspace:GetAttribute("Dark") == true
	for _, part: BasePart in cells:near(chest, REACH) do
		if part:GetAttribute("Night") and not dark then
			continue -- lamps outside are off by day
		end
		local light: any = part:FindFirstChildWhichIsA("Light")
		if light then
			local cone = if light:IsA("SpotLight") then light.Angle else nil
			local gives = Rules.lamp(chest - part.Position, light.Range, light.Brightness, cone)
			if gives > sky then
				table.insert(near, { at = part.Position, light = gives })
			end
		end
	end
	table.sort(near, function(a: { at: Vector3, light: number }, b: { at: Vector3, light: number })
		return a.light > b.light
	end)
	for i = 1, math.min(LAMPS, #near) do
		if Eyes.clear(near[i].at, chest) then
			return near[i].light
		end
	end
	return sky
end

-- 0 to 1: how well somebody can be seen where they stand.
function Glow.on(model: Model, chest: Vector3, now: number): number
	if not listening then
		listen()
	end
	local answer = answers[model]
	if answer == nil or now - answer.at > FRESH then
		answer = { at = now, light = work(model, chest) }
		answers[model] = answer
	end
	return answer.light
end

return Glow
