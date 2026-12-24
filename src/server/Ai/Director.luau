--!strict
-- Decides when and where enemies join a raid. Places come from the map: parts
-- tagged EnemySpawn (attributes Zone, Danger, Kind) and EnemyPatrol (Zone).
local CollectionService = game:GetService("CollectionService")

local Enemy = require("./Enemy")
local Eyes = require("./Eyes")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Squad = require(ReplicatedStorage.Shared.Ai.Squad)
local Waves = require(ReplicatedStorage.Shared.Ai.Waves)

type Group = { kinds: { string }, first: boolean }

local Director = {}

local WATCHED = 700 -- studs: from further away nobody can tell someone appeared
local RETRY = 4 -- seconds
local APART = 7

local startedAt: number? = nil
local wave = 0
local waiting: { Group } = {}
local retryAt = 0

local function points(): { Waves.Point }
	local list = {}
	for _, part in CollectionService:GetTagged("EnemySpawn") do
		if part:IsA("BasePart") and part:IsDescendantOf(workspace) then
			local danger, kind = part:GetAttribute("Danger"), part:GetAttribute("Kind")
			table.insert(list, {
				position = part.Position,
				zone = tostring(part:GetAttribute("Zone") or part.Name),
				danger = if type(danger) == "number" then danger else 0.3,
				kind = if type(kind) == "string" then kind else "drifter",
			})
		end
	end
	return list
end

local function patrol(zone: string): { Vector3 }
	local list = {}
	for _, part in CollectionService:GetTagged("EnemyPatrol") do
		if part:IsA("BasePart") and part:GetAttribute("Zone") == zone then
			table.insert(list, part.Position)
		end
	end
	return list
end

local function plan(now: number, players: number, alive: number, places: { Waves.Point })
	local started = startedAt
	if started == nil then
		return
	end
	local nextAt = Waves.TIMES[wave + 1]
	if nextAt == nil or now - started < nextAt then
		return
	end
	wave += 1
	for _, size in Waves.groups(Waves.size(wave, players, alive), Enemy.random) do
		table.insert(waiting, { kinds = table.create(size, "drifter"), first = wave == 1 })
	end
	if wave == 1 and Enemy.random() < Waves.BOSS then
		for _, place in places do
			if place.kind == "foreman" then
				local crew = table.create(Waves.GUARDS, "guard")
				table.insert(crew, 1, "foreman") -- the first one leads
				table.insert(waiting, 1, { kinds = crew, first = true })
				break
			end
		end
	end
end

local function place(group: Group, places: { Waves.Point }, prey: { Enemy.Prey }, alive: { Enemy.Enemy })
	local keep = {}
	for _, p in prey do
		table.insert(keep, { position = p.root.Position, distance = Waves.CLEAR })
	end
	if group.first then
		for _, part in CollectionService:GetTagged("PlayerSpawn") do
			if part:IsA("BasePart") then
				table.insert(keep, { position = part.Position, distance = Waves.QUIET_START })
			end
		end
	end
	local crowd: { [string]: number } = {}
	for _, e in alive do
		crowd[e.zone] = (crowd[e.zone] or 0) + 1
	end
	return Waves.place(places, group.kinds[1], keep, crowd, function(point)
		for _, p in prey do
			local eye = p.head.Position
			if (eye - point).Magnitude < WATCHED and Eyes.clear(eye, point + Vector3.new(0, 4, 0)) then
				return true
			end
		end
		return false
	end, Enemy.random)
end

-- Called about once a second. Returns the enemies that joined.
function Director.step(
	now: number,
	prey: { Enemy.Prey },
	alive: { Enemy.Enemy },
	folder: Instance
): { Enemy.Enemy }
	if startedAt == nil and #prey > 0 then
		startedAt = now
	end
	local places = points()
	if #places == 0 then
		return {}
	end
	plan(now, #prey, #alive, places)
	local group = waiting[1]
	if group == nil or now < retryAt then
		return {}
	end
	-- One group at a time, so a wave never costs a whole frame.
	local spot = place(group, places, prey, alive)
	if spot == nil then
		retryAt = now + RETRY
		table.insert(waiting, table.remove(waiting, 1) :: Group)
		return {}
	end
	table.remove(waiting, 1)
	local squad = Squad.new()
	local walk = patrol(spot.zone)
	if #walk == 0 then
		walk = { spot.position }
	end
	local joined = {}
	for i, kind in group.kinds do
		local angle = i / #group.kinds * 2 * math.pi
		local out = if i == 1 then Vector3.zero else Vector3.new(math.cos(angle), 0, math.sin(angle)) * APART
		local at = Eyes.ground(spot.position + out) or Eyes.ground(spot.position) or spot.position
		table.insert(
			joined,
			Enemy.new({
				kind = kind,
				danger = spot.danger,
				zone = spot.zone,
				at = at,
				squad = squad,
				patrol = walk,
				parent = folder,
			})
		)
	end
	return joined
end

return Director
