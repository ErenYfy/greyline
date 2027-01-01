--!strict
-- Glass, lamps and bottles bursting. The server puts a part tagged "Burst" where
-- it happened (server/Breakables); whoever comes near later doesn't see it again.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Pool = require("./Pool")
local Senses = require(ReplicatedStorage.Shared.Ai.Senses)
local Sfx = require("../Sfx")
local Sounds = require(ReplicatedStorage.Shared.Sounds)

local Bursts = {}

local OLD = 1.5 -- seconds after which it's too late to show it
local PIECE = 7 -- square studs of glass that burst together
local PIECES = 7
local DROP = 14 -- studs the shards fall at most
local TINKLE = "breaks/shards"
local BOTTLE = Color3.fromRGB(70, 92, 52)

local function facing(at: Vector3, way: Vector3): CFrame
	return CFrame.lookAt(at, at + way, Vector3.new(0.1, 1, 0.1))
end

-- What fell down rings on the floor a moment later.
local function tinkle(at: Vector3, volume: number)
	local ground = workspace:Raycast(at, Vector3.new(0, -DROP, 0))
	if ground == nil then
		return
	end
	local fall = math.sqrt(2 * ground.Distance / 35)
	for _ = 1, 3 do
		task.delay(fall + math.random() * 0.35, function()
			Sfx.at(Sounds.takes(TINKLE), ground.Position, volume * (0.5 + math.random() * 0.5), 45)
		end)
	end
end

local function window(at: CFrame, size: Vector3, blow: Vector3)
	Sfx.at(Sounds.takes("breaks/window"), at.Position, 1.3, Senses.carries(Senses.LOUDNESS.window))
	tinkle(at.Position, 0.25)
	if Pool.lost(at.Position) then
		return
	end
	for _ = 1, math.clamp(math.round(size.X * size.Y / PIECE), 1, PIECES) do
		local spot = at * Vector3.new((math.random() - 0.5) * size.X, (math.random() - 0.5) * size.Y, 0)
		Pool.play("glass", facing(spot, blow), 1)
	end
end

local function add(part: Instance)
	local kind, blow = part:GetAttribute("Kind"), part:GetAttribute("Blow")
	local at = part:GetAttribute("At")
	if not part:IsA("BasePart") or typeof(blow) ~= "Vector3" or type(at) ~= "number" then
		return
	elseif workspace:GetServerTimeNow() - at > OLD then
		return
	end
	if kind == "window" then
		window(part.CFrame, part.Size, blow)
		return
	end
	local lamp = kind == "lamp"
	Sfx.at(
		Sounds.takes(if lamp then "breaks/lamp" else "breaks/bottle"),
		part.Position,
		if lamp then 0.6 else 0.9,
		Senses.carries(if lamp then Senses.LOUDNESS.lamp else Senses.LOUDNESS.bottle)
	)
	tinkle(part.Position, 0.15)
	if not Pool.lost(part.Position) then
		if kind == "lamp" then
			Pool.play("lamp", facing(part.Position, -Vector3.yAxis), 1, nil, 1)
		else
			Pool.play("bottle", facing(part.Position, blow), 1, BOTTLE)
		end
	end
end

function Bursts.start()
	CollectionService:GetInstanceAddedSignal("Burst"):Connect(add)
end

return Bursts
