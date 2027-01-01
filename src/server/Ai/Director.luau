--!strict
-- Decides when and where enemies join a raid. Places come from the map: parts
-- tagged EnemySpawn (attributes Zone, Danger, Kind) and EnemyPatrol (Zone).
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Bosses = require(ReplicatedStorage.Shared.Ai.Bosses)
local Enemy = require("./Enemy")
local Marks = require(ReplicatedStorage.Shared.Map.Marks)
local Eyes = require("./Eyes")
local Rooms = require(ReplicatedStorage.Shared.Ai.Rooms)
local Squad = require(ReplicatedStorage.Shared.Ai.Squad)
local Places = require(ReplicatedStorage.Shared.Ai.Places)
local Waves = require(ReplicatedStorage.Shared.Ai.Waves)

type Group = {
	kinds: { string },
	place: string, -- attribute Kind of the spawn points it may use
	zone: string?, -- only there
	from: number, -- seconds into the raid
	first: boolean, -- there from the start, so not where players begin
	roams: boolean,
	radio: boolean,
	to: Vector3?, -- where it was called to
	near: Vector3?, -- and it comes from not too far away
	dead: number?, -- gives up looking for a place then
}

-- `next` is when it may get more drifters, `came` how many it had.
type Area = { next: number?, came: number, fresh: boolean? }

local Director = {}

local WATCHED = 700 -- studs: from further away nobody can tell someone appeared
local RETRY = 4 -- seconds
local APART = 7
local HOLDS = 0.45 -- how often drifters in a building stay in it
local SETTLED = 45 -- seconds before someone with a long gun watches the map
local ALONE = 10 -- studs around a place for one
local HELP_FROM = 420 -- studs: help comes from somewhere in the area
local HELP_WAITS = 40 -- seconds
local WAITS = 90 -- seconds a group waits for a place nobody watches

local MAP: Rooms.Walls = { places = Places.near, clear = Eyes.clear }

local startedAt: number? = nil
local invited = false
local areas: { [string]: Area } = {}
local waiting: { Group } = {}

local function group(kinds: { string }, place: string): Group
	return {
		kinds = kinds,
		place = place,
		zone = nil,
		from = 0,
		first = false,
		roams = false,
		radio = false,
		to = nil,
		near = nil,
		dead = nil,
	}
end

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

-- Without a zone it's every place on the map.
local function patrol(zone: string?): { Vector3 }
	local list = {}
	for _, part in CollectionService:GetTagged("EnemyPatrol") do
		if part:IsA("BasePart") and (zone == nil or part:GetAttribute("Zone") == zone) then
			table.insert(list, part.Position)
		end
	end
	return list
end

-- Bosses, the cordon and lookouts: decided once, at the start.
local function invite(places: { Waves.Point })
	local kinds: { [string]: boolean } = {}
	local lookouts = {}
	for _, point in places do
		kinds[point.kind] = true
		if point.kind == "lookout" then
			table.insert(lookouts, point)
		end
	end
	local coming = Bosses.roll(function(kind)
		return kinds[kind] == true
	end, Enemy.random, Marks.small())
	for _, arrival in coming do
		local party = arrival.party
		local new = group(party.kinds, party.place)
		new.from, new.first = arrival.at, arrival.at == 0
		new.roams, new.radio = party.roams, party.help ~= nil
		table.insert(waiting, new)
	end
	local count = 0
	for _ = 1, #lookouts do
		if count < Bosses.LOOKOUTS and Enemy.random() < Bosses.LOOKOUT then
			count += 1
			local new = group({ "lookout" }, "lookout")
			new.from, new.first = SETTLED, true
			table.insert(waiting, new)
		end
	end
end

-- No bosses and no lookouts: they had their turn in this raid.
function Director.quiet()
	invited = true
end

local function plan(time: number, players: number, alive: { Enemy.Enemy }, places: { Waves.Point })
	if not invited then
		invited = true
		invite(places)
	end
	local small = Marks.small()
	local all, there = 0, {} :: { [string]: number }
	local function count(zone: string, more: number)
		all += more
		there[zone] = (there[zone] or 0) + more
	end
	for _, e in alive do
		-- Lookouts come on top of the others.
		if e.kind.folk == "drifter" and e.kind.nature ~= "post" then
			count(e.zone, 1)
		end
	end
	for _, new in waiting do
		if new.zone then
			count(new.zone, #new.kinds)
		end
	end
	for _, point in places do
		local zone = point.zone
		if point.kind ~= "drifter" then
			continue
		end
		local calm = Waves.SMALL.calm
		local begins = if small then calm[1] + (calm[2] - calm[1]) * Enemy.random() else 0
		local area = areas[zone] or { next = begins, came = 0, fresh = true } :: Area
		local first = area.fresh == true
		areas[zone] = area
		local at = area.next
		if at == nil or time < at then
			continue
		end
		area.fresh = nil
		area.next = Waves.again(time, Enemy.random)
		local size = Waves.size(
			Waves.crowd(zone, players),
			first,
			there[zone] or 0,
			area.came,
			all,
			if small then Waves.SMALL.most else nil
		)
		area.came += size
		count(zone, size)
		for _, some in Waves.groups(size, Enemy.random) do
			local new = group(Bosses.drifters(some, Enemy.random), "drifter")
			new.zone, new.from, new.first = zone, time, first
			new.dead = os.clock() + WAITS
			table.insert(waiting, new)
		end
	end
end

local function place(new: Group, places: { Waves.Point }, prey: { Enemy.Prey }, alive: { Enemy.Enemy })
	local keep, small = {}, Marks.small()
	local clear = if not small then Waves.CLEAR elseif new.first then Waves.SMALL.start else Waves.SMALL.clear
	-- A boss and his men never stand next to where somebody begins: they come once
	-- there is room, or as soon as those have gone elsewhere.
	if small and #new.kinds > 1 and new.place ~= "drifter" then
		clear = Waves.SMALL.boss
	end
	for _, p in prey do
		table.insert(keep, { position = p.root.Position, distance = clear })
	end
	if new.first and not small then
		for _, part in CollectionService:GetTagged("PlayerSpawn") do
			if part:IsA("BasePart") then
				table.insert(keep, { position = part.Position, distance = Waves.QUIET_START })
			end
		end
	end
	local near, zone = new.near, new.zone
	if zone then
		local inside = {}
		for _, point in places do
			if point.zone == zone then
				table.insert(inside, point)
			end
		end
		places = inside
	end
	if near then
		local around = {}
		for _, point in places do
			if (point.position - near).Magnitude < HELP_FROM then
				table.insert(around, point)
			end
		end
		places = around
	end
	if #new.kinds == 1 and new.place ~= "drifter" then
		for _, e in alive do
			table.insert(keep, { position = e.root.Position, distance = ALONE })
		end
	end
	local crowd: { [string]: number } = {}
	for _, e in alive do
		crowd[e.zone] = (crowd[e.zone] or 0) + 1
	end
	return Waves.place(places, new.place, keep, crowd, function(point)
		for _, p in prey do
			local eye = p.head.Position
			if (eye - point).Magnitude < WATCHED and Eyes.clear(eye, point + Vector3.new(0, 4, 0)) then
				return true
			end
		end
		return false
	end, Enemy.random)
end

-- Somebody called for help: it comes from nearby, if there is a way in unseen.
function Director.help(e: Enemy.Enemy, to: Vector3)
	local party = Bosses.of(e.kind.id)
	if party == nil or party.help == nil then
		return
	end
	local new = group(party.help, "drifter")
	new.to, new.near = to, e.root.Position
	new.dead = os.clock() + HELP_WAITS
	table.insert(waiting, 1, new)
end

-- The next group whose time has come. One that finds no place now goes to the end.
local function nextUp(now: number, time: number): Group?
	for i, new in waiting do
		if new.dead and now > new.dead then
			table.remove(waiting, i)
			local area = if new.zone then areas[new.zone] else nil
			if area then
				area.came -= #new.kinds
			end
			return nil
		elseif time >= new.from then
			return table.remove(waiting, i)
		end
	end
	return nil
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
	local started = startedAt
	local places = points()
	if #places == 0 or started == nil then
		return {}
	end
	plan(now - started, #prey, alive, places)
	-- One group at a time, so a wave never costs a whole frame.
	local new = nextUp(now, now - started)
	if new == nil then
		return {}
	end
	local spot = place(new, places, prey, alive)
	if spot == nil then
		new.from = now - started + RETRY
		table.insert(waiting, new)
		return {}
	end
	local squad = Squad.new(new.radio)
	-- Some have settled in the building they were in.
	squad.holds = new.place == "drifter"
		and not new.roams
		and new.to == nil
		and Rooms.inside(MAP, spot.position)
		and Enemy.random() < HOLDS
	local walk = patrol(if new.roams then nil else spot.zone)
	if #walk == 0 then
		walk = { spot.position }
	end
	local joined = {}
	for i, kind in new.kinds do
		local angle = i / #new.kinds * 2 * math.pi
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
				to = new.to,
			})
		)
	end
	return joined
end

return Director
