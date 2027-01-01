--!strict
-- What is seen between getting out and being home (View/Leave): the bus driving
-- away with you (client/Ride), your own steps out of the town, or the army train
-- rolling off with you on board. Ending shows it, EndLayout makes it dark.
--
-- A way out that is left on foot has WalkWay on its Extract part: points on the
-- ground as text (Ride.write), from the middle of it to somewhere in the mist.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Leave = require(ReplicatedStorage.Shared.View.Leave)
local Net = require(ReplicatedStorage.Shared.Net)
local Path = require(ReplicatedStorage.Shared.View.Ride)
local Ride = require("./Ride")
local Rules = require(ReplicatedStorage.Shared.Raid.Train)
local Sfx = require("./Sfx")
local Steps = require("./Steps")
local WorldSounds = require(ReplicatedStorage.Shared.WorldSounds)

local WayOut = {}

local DEEP = 12 -- studs to look down for the ground

type Now = {
	how: Leave.How,
	from: CFrame,
	way: Path.Road?,
	zone: BasePart?,
	plan: Rules.Plan?,
	steps: number,
}

local now: Now? = nil
local zone: BasePart? = nil -- the way out you stood in last
local feet: Vector3? = nil -- and where, as long as you were there

local function below(at: Vector3): RaycastResult?
	local params = RaycastParams.new()
	params.CollisionGroup = "Debris" -- passes through people
	return workspace:Raycast(at, Vector3.new(0, -DEEP, 0), params)
end

-- Nothing solid between two places on the ground, for a person who goes there.
local function clear(from: Vector3, to: Vector3): boolean
	local params = RaycastParams.new()
	params.CollisionGroup = "Debris"
	for _, high in { 2, 4.5 } do
		local up = Vector3.new(0, high, 0)
		if workspace:Raycast(from + up, to - from, params) then
			return false
		end
	end
	return true
end

local function number(part: BasePart, name: string): number?
	local value = part:GetAttribute(name)
	return if type(value) == "number" then value else nil
end

-- You're out. What will be seen, or nil.
function WayOut.begin(camera: Camera): Leave.How?
	now = nil
	if Ride.leave() then
		return "bus"
	end
	local part = zone
	if part == nil then
		return nil
	end
	local from = camera.CFrame
	local text, leaves = part:GetAttribute("WalkWay"), number(part, "Leaves")
	if leaves then
		local plan = { stands = number(part, "Comes") or leaves - Rules.WAITS, leaves = leaves }
		now = { how = "train", from = from, way = nil, zone = part, plan = plan, steps = 0 }
	elseif type(text) == "string" then
		local points = Path.read(text)
		local hit = below(from.Position)
		local start = if hit then hit.Position else feet
		if #points > 0 and start then
			local way = Leave.way(start, points, clear)
			now = { how = "walk", from = from, way = way, zone = nil, plan = nil, steps = 0 }
		end
	end
	return if now then now.how else nil
end

local function footfall(at: Vector3)
	local hit = below(at)
	local ground: WorldSounds.Ground = "dirt"
	if hit then
		ground = WorldSounds.ground(hit.Material.Name, hit.Instance:GetAttribute("Ground"))
	end
	local takes = Steps.take(WorldSounds.steps(ground, false, false), Leave.PACE)
	Sfx.at(takes, at - Vector3.new(0, 4, 0), 0.5, 60)
end

-- The picture, `since` seconds after it.
function WayOut.film(since: number, camera: Camera)
	local all = now
	if all == nil then
		Ride.film(since, camera)
		return
	end
	camera.CameraType = Enum.CameraType.Scriptable
	local way, part, plan = all.way, all.zone, all.plan
	if way then
		camera.CFrame = Leave.walk(way, all.from, since)
		local steps = Leave.steps(since)
		if steps > all.steps then
			all.steps = steps
			footfall(camera.CFrame.Position)
		end
	elseif part and plan then
		-- On board: the eyes go where the wagon goes.
		local away = Rules.away(plan, workspace:GetServerTimeNow()) or 0
		camera.CFrame = all.from + part.CFrame:VectorToWorldSpace(Vector3.new(-away, 0, 0))
	end
end

function WayOut.clear()
	now = nil
	Ride.clear()
end

function WayOut.start()
	Net.event("RaidExit").OnClientEvent:Connect(function(exit: any)
		local id = exit and exit.id
		if id == nil then
			zone = nil
			return
		end
		for _, part in CollectionService:GetTagged("Extract") do
			if part:IsA("BasePart") and part:GetAttribute("Id") == id then
				zone = part
			end
		end
		local character = Players.LocalPlayer.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		feet = if root then root.Position - Vector3.new(0, 3, 0) else nil
	end)
end

return WayOut
