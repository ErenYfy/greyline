--!strict
-- Gets an enemy from here to there: asks Roblox for a path, follows it, jumps
-- where it says so, and notices when it's going nowhere.
local PathfindingService = game:GetService("PathfindingService")

local Doors = require("../Doors")

export type Walker = {
	humanoid: Humanoid,
	root: BasePart,
	goal: Vector3?,
	points: { PathWaypoint },
	index: number,
	asked: number, -- a newer number makes an older answer worthless
	waiting: boolean,
	stuck: boolean,
	checkAt: number,
	checkFrom: Vector3,
	tries: number,
	sentAt: number,
	doorsAt: number,
	storms: boolean, -- comes in with the boot first
	failed: number, -- paths in a row that didn't exist
	restTill: number, -- no new path before this
	short: boolean, -- the way ends before the goal: the rest is asked for on its last leg
	rest: { PathWaypoint }?, -- what was left of the way to the last goal
}

local Walker = {}

local SAME = 2.5 -- studs: this close to the old goal is the same goal
local AGAIN = 1 -- and this close once it has got there
-- Further off it needn't be that exact: a goal that moves would mean a new way all
-- the time, and every new one starts with a step aside.
local ROUGHLY, MOST = 0.3, 8 -- of the studs still to go, and studs
local REACHED = 2.2
local BRAKE = 0.18 -- seconds of their speed it still takes them to stop
local EXACT = 1.3 -- on stairs and landings, where cutting a corner ends at the wall between the flights
local STEEP = 0.2 -- of a stud up for every one ahead: stairs
local CHECK = 1.2 -- seconds
local OFF = 3.2 -- studs from the goal at the end of the way: then it can't be reached
local HIP = 3 -- studs from the ground to the middle of the body
local RESEND = 5 -- Humanoid:MoveTo gives up by itself after 8 seconds
local DOORS = 0.15 -- seconds between looks for a door in the way
local FALL = 7 -- studs down from one point of a path to the next; stairs go down 5
-- A new way that begins with a step back is only taken when it saves something.
local BACK, WORTH = -0.3, 15 -- how far back that is, and studs
local SETS, TURNED = 5, -0.5 -- studs that show which way a path goes, and how far back that may be
-- How wide they take themselves to be: with room at door frames, and where there is no
-- way like that, just wide enough, for the aisle of a train.
local USUAL, THIN = 1.6, 1
local AT_ONCE = 4 -- paths worked out at the same time
-- Finding out that there is no way takes the longest, and somebody on top of a
-- truck moves all the time. So they ask less often each time it failed.
local REST, MOST_REST = 0.5, 2 -- seconds

local LEVEL = Vector3.new(1, 0, 1)

local busy = 0

function Walker.new(humanoid: Humanoid, root: BasePart): Walker
	return {
		humanoid = humanoid,
		root = root,
		goal = nil,
		points = {},
		index = 0,
		asked = 0,
		waiting = false,
		stuck = false,
		checkAt = 0,
		checkFrom = root.Position,
		tries = 0,
		sentAt = 0,
		doorsAt = 0,
		storms = false,
		failed = 0,
		restTill = 0,
		short = false,
	}
end

local function flat(a: Vector3, b: Vector3): number
	return ((a - b) * Vector3.new(1, 0, 1)).Magnitude
end

local function send(w: Walker, now: number)
	local point = w.points[w.index]
	if point then
		w.humanoid:MoveTo(point.Position)
		if point.Action == Enum.PathWaypointAction.Jump then
			w.humanoid.Jump = true
		end
		w.sentAt = now
	end
end

-- Over a railing and down a floor is a way to Roblox, but it breaks their legs.
function Walker.falls(points: { PathWaypoint }): boolean
	for i = 2, #points do
		if points[i - 1].Position.Y - points[i].Position.Y > FALL then
			return true
		end
	end
	return false
end

-- Yields.
local function path(from: Vector3, goal: Vector3, jump: boolean, thin: boolean?): { PathWaypoint }?
	local found = PathfindingService:CreatePath({
		AgentRadius = if thin then THIN else USUAL,
		AgentHeight = 5.4,
		AgentCanJump = jump,
		WaypointSpacing = 7,
		Costs = { Water = 30 },
	})
	local ok = pcall(found.ComputeAsync, found, from, goal)
	return if ok and found.Status == Enum.PathStatus.Success then found:GetWaypoints() else nil
end

-- Which way one sets off on it.
function Walker.sets(points: { PathWaypoint }): Vector3?
	local way = Vector3.zero
	for i = 2, #points do
		way = (points[i].Position - points[1].Position) * LEVEL
		if way.Magnitude > SETS then
			break
		end
	end
	return if way.Magnitude > 0.5 then way.Unit else nil
end

-- The first of `goals` whose way doesn't begin back where they came from, or nil.
-- Yields: call it when there is time.
function Walker.leads(from: Vector3, came: Vector3, goals: { Vector3 }): number?
	for i, goal in goals do
		while busy >= AT_ONCE do
			task.wait(0.1)
		end
		busy += 1
		local points = path(from, goal, true)
		busy -= 1
		local way = if points and not Walker.falls(points) then Walker.sets(points) else nil
		if way and way:Dot(came) > TURNED then
			return i
		end
	end
	return nil
end

local function length(points: { PathWaypoint }, from: Vector3, first: number): number
	local sum, at = 0, from
	for i = first, #points do
		sum += flat(points[i].Position, at)
		at = points[i].Position
	end
	return sum
end

-- Where they go moves on all the time when they follow somebody, and the best way
-- there may then lead round the other side of a hedge. Whoever is under way already
-- finishes the old one first, if its end is much nearer to the new goal than they are.
function Walker.onward(w: Walker, points: { PathWaypoint }, goal: Vector3): { PathWaypoint }?
	local rest = w.rest
	local first = points[2]
	if rest == nil or #rest < 2 or first == nil then
		return nil
	end
	local going = w.root.AssemblyLinearVelocity * LEVEL
	local at = w.root.Position
	local way = (first.Position - at) * LEVEL
	if going.Magnitude < 1 or way.Magnitude < 1 or going.Unit:Dot(way.Unit) > BACK then
		return nil
	end
	local last = rest[#rest].Position
	local open = math.abs(last.Y - goal.Y) < OFF and flat(last, goal) < flat(at, goal) / 2
	if open and length(rest, at, 2) + flat(last, goal) < length(points, at, 2) + WORTH then
		return rest
	end
	return nil
end

local function ask(w: Walker, goal: Vector3)
	w.asked += 1
	local number = w.asked
	w.waiting = true
	busy += 1
	task.spawn(function()
		local points = path(w.root.Position, goal, true)
		if points == nil and w.failed == 0 then
			points = path(w.root.Position, goal, true, true) -- once, as it costs as much again
		end
		if points and Walker.falls(points) then
			points = path(w.root.Position, goal, false)
			if points and Walker.falls(points) then
				points = nil
			end
		end
		busy -= 1
		if w.asked ~= number then
			return
		end
		w.waiting = false
		if points then
			local onward = Walker.onward(w, points, goal)
			w.short, w.rest = onward ~= nil, nil
			w.points, w.index = onward or points, 2 -- the first one is where it stands
			w.checkAt, w.checkFrom = os.clock() + CHECK, w.root.Position
			w.failed = 0
			send(w, os.clock())
		else
			w.stuck = true
			w.failed += 1
			w.restTill = os.clock() + math.min(REST * w.failed, MOST_REST)
		end
	end)
end

function Walker.stop(w: Walker)
	if w.goal then
		w.goal = nil
		w.asked += 1
		w.waiting, w.stuck, w.points, w.index, w.rest = false, false, {}, 0, nil
		local going = w.root.AssemblyLinearVelocity * Vector3.new(1, 0, 1)
		w.humanoid:MoveTo(w.root.Position + going * BRAKE)
	end
end

-- Whether somebody who stands here is not where they wanted to be.
function Walker.off(root: Vector3, goal: Vector3): boolean
	return flat(root, goal) > OFF or math.abs(root.Y - HIP - goal.Y) > OFF
end

-- Studs left to the end of the way when that is near, or nil.
function Walker.left(w: Walker): number?
	local last = w.points[#w.points]
	return if last and w.index >= #w.points then flat(w.root.Position, last.Position) else nil
end

-- Whether the way goes up or down to this point from the one before.
local function climbs(w: Walker, index: number): boolean
	local before, point = w.points[index - 1], w.points[index]
	if before == nil or point == nil then
		return false
	end
	local up = math.abs(point.Position.Y - before.Position.Y)
	return up > 0.3 and up > flat(point.Position, before.Position) * STEEP
end

-- Call often. Keeps going to the same goal until it's told another.
function Walker.step(w: Walker, goal: Vector3?, now: number)
	if goal == nil then
		Walker.stop(w)
		return
	end
	local old = w.goal
	local there = #w.points > 0 and w.points[w.index] == nil
	local slack = if there or old == nil
		then AGAIN
		elseif w.stuck then SAME
		else math.clamp(flat(w.root.Position, old) * ROUGHLY, SAME, MOST)
	if old == nil or (old - goal).Magnitude > slack then
		w.goal, w.stuck, w.tries = goal, false, 0
		-- The first one is taken for where it stands.
		w.rest = if #w.points >= w.index and w.index > 1
			then table.move(w.points, w.index - 1, #w.points, 1, {})
			else nil
		w.points, w.index = {}, 0
		w.asked += 1
		w.waiting = false
	end
	if w.waiting or w.stuck then
		return
	end
	if #w.points == 0 then
		if busy < AT_ONCE and now >= w.restTill then
			ask(w, w.goal :: Vector3)
		end
		return
	end
	if w.short and w.index >= #w.points and busy < AT_ONCE then
		w.short = false
		ask(w, w.goal :: Vector3)
		return
	end
	local point = w.points[w.index]
	if point == nil then
		-- There, or as near as the way went: behind the wall or under the floor of it.
		if now >= w.checkAt and Walker.off(w.root.Position, w.goal :: Vector3) then
			w.stuck = true
		end
		return
	end
	if now >= w.doorsAt then
		w.doorsAt = now + DOORS
		Doors.push(
			w.root.Position,
			point.Position - w.root.Position,
			if w.storms then w.root.Parent :: Model else nil
		)
	end
	-- A landing may have a hole beside it: the turn before the stairs counts too.
	local stairs = climbs(w, w.index) or climbs(w, w.index + 1) or climbs(w, w.index + 2)
	if flat(w.root.Position, point.Position) <= (if stairs then EXACT else REACHED) then
		w.index += 1
		w.checkAt, w.checkFrom = now + CHECK, w.root.Position
		send(w, now)
	elseif now >= w.checkAt then
		if flat(w.root.Position, w.checkFrom) < w.humanoid.WalkSpeed * CHECK * 0.2 then
			w.tries += 1
			if w.tries == 1 then
				w.humanoid.Jump = true
			elseif w.tries <= 3 then
				w.points = {} -- something's in the way now: ask again
			else
				w.stuck = true
			end
		end
		w.checkAt, w.checkFrom = now + CHECK, w.root.Position
		send(w, now)
	elseif now - w.sentAt > RESEND then
		send(w, now)
	end
end

return Walker
