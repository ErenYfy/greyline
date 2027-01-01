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
local AT_ONCE = 4 -- paths worked out at the same time
-- Finding out that there is no way takes the longest, and somebody on top of a
-- truck moves all the time. So they ask less often each time it failed.
local REST, MOST_REST = 0.5, 2 -- seconds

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
local function path(from: Vector3, goal: Vector3, jump: boolean): { PathWaypoint }?
	local found = PathfindingService:CreatePath({
		AgentRadius = 1.6,
		AgentHeight = 5.4,
		AgentCanJump = jump,
		WaypointSpacing = 7,
		Costs = { Water = 30 },
	})
	local ok = pcall(found.ComputeAsync, found, from, goal)
	return if ok and found.Status == Enum.PathStatus.Success then found:GetWaypoints() else nil
end

local function ask(w: Walker, goal: Vector3)
	w.asked += 1
	local number = w.asked
	w.waiting = true
	busy += 1
	task.spawn(function()
		local points = path(w.root.Position, goal, true)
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
			w.points, w.index = points, 2 -- the first one is where it stands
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
		w.waiting, w.stuck, w.points, w.index = false, false, {}, 0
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
