--!strict
-- Decides when and where enemies join a raid. Places come from the map: parts
-- tagged EnemySpawn (attributes Zone, Danger, Kind) and EnemyPatrol (Zone).
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Beats = require("../Beats")
local Bosses = require(ReplicatedStorage.Shared.Ai.Bosses)
local Clashes = require(ReplicatedStorage.Shared.Ai.Clashes)
local Enemy = require("./Enemy")
local Marks = require(ReplicatedStorage.Shared.Map.Marks)
local Eyes = require("./Eyes")
local Rooms = require(ReplicatedStorage.Shared.Ai.Rooms)
local Squad = require(ReplicatedStorage.Shared.Ai.Squad)
local Newcomer = require(ReplicatedStorage.Shared.Raid.Newcomer)
local Newcomers = require("../Newcomers")
local Mind = require(ReplicatedStorage.Shared.Ai.Mind)
local Places = require(ReplicatedStorage.Shared.Ai.Places)
local Visits = require(ReplicatedStorage.Shared.Ai.Visits)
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
	seeks: Squad.Squad?, -- a patrol that is about to run into these
	dead: number?, -- gives up looking for a place then
	camps: boolean, -- for the night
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
local HAIL = 45 -- studs at which he tells them
local EMPTY = 20 -- seconds until an area tries again that found no place
local WAITS = 90 -- seconds a group waits for a place nobody watches

local MAP: Rooms.Walls = { places = Places.near, clear = Eyes.clear }

local startedAt: number? = nil
local invited = false
local areas: { [string]: Area } = {}
local waiting: { Group } = {}
local clashes: { Clashes.Clash } = {}
local camps = 0 -- so far in this raid
local meeting: { patrol: Squad.Squad, found: Squad.Squad, since: number, fell: Vector3, most: number }? = nil
local alone: { [BasePart]: Visits.Wait } = {} -- by player: when an enemy was last near
local leaving: { { squad: Squad.Squad, from: number } } = {}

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
		seeks = nil,
		dead = nil,
		camps = false,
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
	local learning = Newcomers.only()
	for _, arrival in coming do
		local party = arrival.party
		if party.boss and learning then
			continue -- there is time enough for him in a later raid
		end
		local new = group(party.kinds, party.place)
		new.from, new.first = arrival.at, arrival.at == 0
		new.roams, new.radio = party.roams, party.help ~= nil
		table.insert(waiting, new)
	end
	clashes = Clashes.plan(Enemy.random)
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
			Waves.crowd(zone, players, small),
			first,
			there[zone] or 0,
			area.came,
			all,
			if small then Waves.SMALL.most else nil
		)
		local camp = first
			and small
			and size > 0
			and camps < Waves.CAMPS.most
			and workspace:GetAttribute("Dark") == true
			and Enemy.random() < Waves.CAMPS.chance
		if camp then
			camps += 1
			size = Waves.CAMPS.size
		end
		area.came += size
		count(zone, size)
		for _, some in if camp then { size } else Waves.groups(size, Enemy.random) do
			local new = group(Bosses.drifters(some, Enemy.random), "drifter")
			new.zone, new.from, new.first, new.camps = zone, time, first, camp
			new.dead = os.clock() + WAITS
			table.insert(waiting, new)
		end
	end
end

local function place(new: Group, places: { Waves.Point }, prey: { Enemy.Prey }, alive: { Enemy.Enemy })
	local keep, small = {}, Marks.small()
	local early = new.first and new.from < Waves.SMALL.early
	local clear = if not small then Waves.CLEAR elseif early then Waves.SMALL.start else Waves.SMALL.clear
	-- A boss and his men never stand next to where somebody begins: they come once
	-- there is room, or as soon as those have gone elsewhere.
	if small and #new.kinds > 1 and new.place ~= "drifter" then
		clear = Waves.SMALL.boss
	end
	for _, p in prey do
		local far = if small and Newcomers.body(p.model) then clear * Newcomer.ROOM else clear
		table.insert(keep, { position = p.root.Position, distance = far })
	end
	if new.first and not small then
		for _, part in CollectionService:GetTagged("PlayerSpawn") do
			if part:IsA("BasePart") then
				table.insert(keep, { position = part.Position, distance = Waves.QUIET_START })
			end
		end
	end
	local near, zone = new.near, new.zone
	local seeks = new.seeks ~= nil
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
			if
				if seeks
					then Clashes.from(point.position, near)
					else (point.position - near).Magnitude < HELP_FROM
			then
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

-- Everybody of this squad who lives, and where the first of them is.
local function living(squad: Squad.Squad, alive: { Enemy.Enemy }): ({ Enemy.Enemy }, Vector3?)
	local list = {}
	for _, e in alive do
		if e.squad == squad then
			table.insert(list, e)
		end
	end
	return list, if list[1] then list[1].root.Position else nil
end

-- A patrol of the cordon sets out for people who are somewhere near a player.
local function clash(now: number, time: number, prey: { Enemy.Prey }, alive: { Enemy.Enemy })
	local next = clashes[1]
	if next == nil or time < next.at or meeting then
		return
	end
	local free = Beats.free(next.at, Clashes.APART)
	if time < free then
		return
	elseif time > free + Clashes.WAITS then
		table.remove(clashes, 1)
		return
	end
	local squads: { Squad.Squad }, groups: { Clashes.Group } = {}, {}
	for _, e in alive do
		local fine = e.kind.folk == "drifter" and e.kind.nature ~= "post"
		if fine and not table.find(squads, e.squad) and not Mind.inFight(e.mind, now) then
			table.insert(squads, e.squad)
			table.insert(groups, { at = e.root.Position, size = #e.squad.members })
		end
	end
	local players = {}
	for _, p in prey do
		table.insert(players, p.root.Position)
	end
	local found = Clashes.pick(groups, players, time > free + Clashes.WAITS / 2, Enemy.random)
	if found then
		table.remove(clashes, 1)
		Beats.add(time)
		local new = group(table.create(Clashes.size(groups[found].size), "cordon"), "drifter")
		new.roams, new.seeks, new.near = true, squads[found], groups[found].at
		new.dead = now + HELP_WAITS
		table.insert(waiting, 1, new)
	end
end

-- Nobody gets up from a fire or out of a bed for a walk.
local function rests(squad: Squad.Squad): boolean
	local outing = squad.outing
	return squad.camps or (outing ~= nil and (outing.kind == "fire" or outing.kind == "bed"))
end

-- Whoever has had nobody near for too long hears some of those who are there come past.
local function visit(now: number, time: number, prey: { Enemy.Prey }, alive: { Enemy.Enemy })
	local there: { [BasePart]: boolean } = {}
	for _, p in prey do
		local at, root = p.root.Position, p.root
		there[root] = true
		local wait = alone[root] or Visits.wait(now, Enemy.random)
		alone[root] = wait
		for _, e in alive do
			if (e.root.Position - at).Magnitude < Visits.NEAR then
				wait.near = now
				break
			end
		end
		if time < Visits.FIRST or not Visits.due(wait, now) or Newcomers.body(p.model) then
			continue
		end
		local squads: { Squad.Squad }, groups: { Visits.Group } = {}, {}
		for _, e in alive do
			local fine = e.kind.folk == "drifter" and e.kind.nature ~= "post"
			if
				fine
				and not rests(e.squad)
				and not table.find(squads, e.squad)
				and not Mind.inFight(e.mind, now)
			then
				table.insert(squads, e.squad)
				table.insert(groups, { at = e.root.Position, size = #e.squad.members })
			end
		end
		local found = Visits.pick(groups, at)
		local past = Visits.past(patrol(nil), at, Enemy.random)
		if found and past then
			for _, e in living(squads[found], alive) do
				Mind.seek(e.mind, now, past)
			end
			-- Time to walk here comes on top, for everybody who is with him.
			for _, other in prey do
				local theirs = alone[other.root]
				if theirs and (other.root.Position - at).Magnitude < Visits.NEAR then
					alone[other.root] = Visits.wait(now + 45, Enemy.random)
				end
			end
		end
	end
	for root in alone do
		if not there[root] then
			alone[root] = nil
		end
	end
end

-- Until they have met, the patrol goes where the others are. The last one of
-- those who were found doesn't stay there: he gets the next group to come along.
local function meet(now: number, alive: { Enemy.Enemy })
	local m = meeting
	if m == nil then
		return
	end
	local patrol = living(m.patrol, alive)
	local found, at = living(m.found, alive)
	local fought = #patrol < m.patrol.most or #found < m.most
	if at and not fought then
		m.fell = at
	end
	local last = found[1]
	if fought and #found == 1 and #patrol > 0 and last then
		local best: Enemy.Enemy?, least = nil, Clashes.FETCHES
		for _, e in alive do
			local away = (e.root.Position - last.root.Position).Magnitude
			local friend = e.kind.side == last.kind.side
				and e.kind.folk == "drifter"
				and e.kind.nature ~= "post"
			if friend and e.squad ~= m.found and away < least then
				best, least = e, away
			end
		end
		if best and least > HAIL then
			Mind.seek(last.mind, now, best.root.Position)
		elseif best then
			Mind.joins(last.mind, best.squad)
			last.squad = best.squad
			for _, e in living(best.squad, alive) do
				Mind.sent(e.mind, Enemy.world(e), m.fell)
			end
			found = {}
		end
	elseif not fought and at and now - m.since < Clashes.SEEKS then
		for _, e in patrol do
			Mind.seek(e.mind, now, at)
		end
		return
	end
	if #patrol == 0 or #found == 0 or now - m.since > Clashes.SEEKS * 2 then
		meeting = nil
		if #patrol > 0 then
			table.insert(leaving, { squad = m.patrol, from = now + (if fought then Clashes.STAYS else 0) })
		end
	end
end

-- Where soldiers come from and go back to: the nearest gap in the fence round the town.
local function post(at: Vector3): Vector3
	local best, least = at, math.huge
	for _, part in CollectionService:GetTagged("Extract") do
		if part:IsA("BasePart") and part:IsDescendantOf(workspace) then
			local away = (part.Position - at).Magnitude
			if away < least then
				best, least = part.Position, away
			end
		end
	end
	return best
end

local function watched(at: Vector3, prey: { Enemy.Prey }): boolean
	for _, p in prey do
		local eye = p.head.Position
		local away = (eye - at).Magnitude
		if away < Clashes.NEAR or away < WATCHED and Eyes.clear(eye, at + Vector3.new(0, 4, 0)) then
			return true
		end
	end
	return false
end

-- A patrol that is done walks home with what it took. Returns who is out of
-- sight there, or has been on the way for too long: they are gone.
function Director.left(now: number, prey: { Enemy.Prey }, alive: { Enemy.Enemy }): { Enemy.Enemy }
	local left = {}
	for i = #leaving, 1, -1 do
		local one = leaving[i]
		local squad, at = living(one.squad, alive)
		if at == nil then
			table.remove(leaving, i)
		elseif now >= one.from then
			local home = post(at)
			for _, e in squad do
				local here = e.root.Position
				Mind.seek(e.mind, now, Eyes.ground(home) or home)
				local arrived = ((here - home) * Vector3.new(1, 0, 1)).Magnitude < Clashes.HOME
				if
					(arrived or now > one.from + Clashes.LONG)
					and not Mind.inFight(e.mind, now)
					and not watched(here, prey)
				then
					table.insert(left, e)
				end
			end
		end
	end
	return left
end

-- The next group whose time has come. One that finds no place now goes to the end.
local function nextUp(now: number, time: number): Group?
	for i, new in waiting do
		if new.dead and now > new.dead then
			table.remove(waiting, i)
			local area = if new.zone then areas[new.zone] else nil
			if area then
				area.came -= #new.kinds
				area.fresh = if area.came == 0 then true else nil
				camps -= if new.camps then 1 else 0
				if area.next then -- soon again: a quiet street must not stay empty for minutes
					area.next = math.min(area.next, time + EMPTY)
				end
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
	clash(now, now - started, prey, alive)
	meet(now, alive)
	if Marks.small() then
		visit(now, now - started, prey, alive)
	end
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
	squad.camps = new.camps
	-- Some have settled in the building they were in.
	squad.holds = new.place == "drifter"
		and not new.roams
		and not new.camps
		and new.to == nil
		and Rooms.inside(MAP, spot.position)
		and Enemy.random() < HOLDS
	local walk = patrol(if new.roams then nil else spot.zone)
	if #walk == 0 then
		walk = { spot.position }
	end
	local seeks = new.seeks
	if seeks then
		squad.strips = true
		meeting = {
			patrol = squad,
			found = seeks,
			since = now,
			fell = new.near or spot.position,
			most = #seeks.members,
		}
	end
	local joined = {}
	for i, kind in new.kinds do
		if i > 1 then
			task.wait() -- a body a frame: a whole group in one is felt by everybody
		end
		local angle = i / #new.kinds * 2 * math.pi
		local out = if i == 1 then Vector3.zero else Vector3.new(math.cos(angle), 0, math.sin(angle)) * APART
		local at = Eyes.ground(spot.position + out) or Eyes.ground(spot.position) or spot.position
		table.insert(
			joined,
			Enemy.new({
				kind = kind,
				danger = if seeks then 0 else spot.danger, -- plain soldiers, not the best
				zone = spot.zone,
				at = at,
				squad = squad,
				patrol = walk,
				parent = folder,
				to = new.to,
				green = seeks ~= nil,
			})
		)
	end
	return joined
end

return Director
