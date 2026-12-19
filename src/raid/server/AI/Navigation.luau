--!strict
-- PathfindingService wrapper for NPCs: computes paths on demand (cached by
-- start/goal cell for a while, a few computes in flight at once), follows
-- waypoints with Humanoid:MoveTo, jumps where the path says so, and recovers
-- from getting stuck (jump, then re-path, then give up).
--
-- Usage from a brain tick:
--   Navigation.moveTo(nav, goal, Navigation.RUN)
--   local status = Navigation.update(nav)   -- "computing" | "moving" | "arrived" | "failed" | "idle"

local PathfindingService = game:GetService("PathfindingService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Health = require(ReplicatedStorage.Shared.Health)
local NpcLogic = require(ReplicatedStorage.Shared.NpcLogic)
local Npc = require(script.Parent.Npc)

export type Status = "idle" | "computing" | "moving" | "arrived" | "failed"

export type Nav = {
	npc: Npc.Npc,
	status: Status,
	goal: Vector3?,
	speed: number,
	points: { Vector3 },
	jumps: { boolean },
	index: number,
	request: number, -- bumps on every new order; stale computes are dropped
	throttled: boolean, -- a compute is waiting for a free slot
	path: Path?,
	blocked: RBXScriptConnection?,
	connections: { RBXScriptConnection },
	moveIssuedAt: number,
	progressPos: Vector3,
	progressAt: number,
	stuckCount: number,
	repaths: number,
	arriveRadius: number,
}

type CacheEntry = { points: { Vector3 }, jumps: { boolean }, at: number }

local Navigation = {}

Navigation.WALK = 8 -- patrol pace
Navigation.JOG = 12
Navigation.RUN = 16

local CELL = 6 -- studs per cache cell
local CACHE_TTL = 45
local CACHE_MAX = 300
local MAX_IN_FLIGHT = 6
local WAYPOINT_REACHED = 2.5
local REISSUE_MOVE = 6 -- Humanoid:MoveTo gives up after 8 s; re-issue before that
local STUCK_WINDOW = 1.5
local MAX_REPATHS = 3
local DIRECT_FALLBACK = 30 -- studs: when no path is found but the goal is this close, walk straight

local cache: { [string]: CacheEntry } = {}
local cacheSize = 0
local inFlight = 0

local function cell(v: number): number
	return math.floor(v / CELL + 0.5)
end

local function cacheKey(from: Vector3, to: Vector3): string
	return `{cell(from.X)},{cell(from.Y)},{cell(from.Z)}>{cell(to.X)},{cell(to.Y)},{cell(to.Z)}`
end

local function flat(a: Vector3, b: Vector3): number
	local dx, dz = a.X - b.X, a.Z - b.Z
	return math.sqrt(dx * dx + dz * dz)
end

local function setSpeed(nav: Nav)
	local npc = nav.npc
	npc.humanoid.WalkSpeed = nav.speed * Health.moveSpeedMultiplier(npc.health, os.clock())
end

local function issueMove(nav: Nav)
	local point = nav.points[nav.index]
	if point == nil then
		return
	end
	local npc = nav.npc
	npc.humanoid.AutoRotate = true
	setSpeed(nav)
	npc.humanoid:MoveTo(point)
	if nav.jumps[nav.index] then
		npc.humanoid.Jump = true
	end
	nav.moveIssuedAt = os.clock()
end

local function arrive(nav: Nav)
	nav.status = "arrived"
	nav.points = {}
	nav.jumps = {}
	nav.index = 0
	local npc = nav.npc
	if npc.alive then
		npc.humanoid:MoveTo(npc.root.Position)
	end
end

local function advance(nav: Nav)
	nav.index += 1
	nav.progressPos = nav.npc.root.Position
	nav.progressAt = os.clock()
	if nav.index > #nav.points then
		arrive(nav)
	else
		issueMove(nav)
	end
end

local function begin(nav: Nav, points: { Vector3 }, jumps: { boolean })
	nav.points = points
	nav.jumps = jumps
	nav.index = 0
	nav.status = "moving"
	nav.stuckCount = 0
	advance(nav)
end

local function direct(nav: Nav, goal: Vector3)
	begin(nav, { goal }, { false })
end

local function newPath(): Path
	return PathfindingService:CreatePath({
		AgentRadius = 2,
		AgentHeight = 5.5,
		AgentCanJump = true,
		AgentCanClimb = false,
		WaypointSpacing = 8,
		Costs = { Water = 20 },
	})
end

local compute: (nav: Nav, goal: Vector3, useCache: boolean) -> ()

local function dropPath(nav: Nav)
	local conn = nav.blocked
	if conn ~= nil then
		conn:Disconnect()
		nav.blocked = nil
	end
	local path = nav.path
	if path ~= nil then
		path:Destroy()
		nav.path = nil
	end
end

function compute(nav: Nav, goal: Vector3, useCache: boolean)
	local npc = nav.npc
	local from = npc.root.Position
	local key = cacheKey(from, goal)
	local now = os.clock()
	nav.throttled = false
	if useCache then
		local hit = cache[key]
		if hit ~= nil and now - hit.at < CACHE_TTL then
			dropPath(nav)
			begin(nav, table.clone(hit.points), table.clone(hit.jumps))
			return
		end
	end
	nav.status = "computing"
	if inFlight >= MAX_IN_FLIGHT then
		nav.throttled = true -- retried on the next update
		return
	end
	inFlight += 1
	local request = nav.request
	dropPath(nav)
	-- One Path object per compute: a Path can't run two computes at once.
	local path = newPath()
	nav.path = path
	task.spawn(function()
		local ok = pcall(function()
			path:ComputeAsync(from, goal)
		end)
		inFlight -= 1
		if nav.request ~= request or not npc.alive then
			return
		end
		if ok and path.Status == Enum.PathStatus.Success then
			local points: { Vector3 } = {}
			local jumps: { boolean } = {}
			for _, wp in path:GetWaypoints() do
				table.insert(points, wp.Position)
				table.insert(jumps, wp.Action == Enum.PathWaypointAction.Jump)
			end
			-- The first waypoint is the start position.
			local dropped = 0
			if #points > 1 and flat(points[1], from) < 1 then
				table.remove(points, 1)
				table.remove(jumps, 1)
				dropped = 1
			end
			if cacheSize >= CACHE_MAX then
				table.clear(cache)
				cacheSize = 0
			end
			if cache[key] == nil then
				cacheSize += 1
			end
			cache[key] = { points = table.clone(points), jumps = table.clone(jumps), at = os.clock() }
			nav.blocked = path.Blocked:Connect(function(blockedIndex: number)
				local goalNow = nav.goal
				if
					nav.request == request
					and nav.status == "moving"
					and blockedIndex - dropped >= nav.index
					and goalNow ~= nil
				then
					cache[key] = nil
					nav.repaths += 1
					nav.request += 1
					compute(nav, goalNow, false)
				end
			end)
			begin(nav, points, jumps)
		elseif flat(npc.root.Position, goal) <= DIRECT_FALLBACK then
			direct(nav, goal)
		else
			nav.status = "failed"
		end
	end)
end

function Navigation.new(npc: Npc.Npc): Nav
	local nav: Nav = {
		npc = npc,
		status = "idle",
		goal = nil,
		speed = Navigation.JOG,
		points = {},
		jumps = {},
		index = 0,
		request = 0,
		throttled = false,
		path = nil,
		blocked = nil,
		connections = {},
		moveIssuedAt = 0,
		progressPos = npc.root.Position,
		progressAt = os.clock(),
		stuckCount = 0,
		repaths = 0,
		arriveRadius = WAYPOINT_REACHED,
	}
	table.insert(
		nav.connections,
		npc.humanoid.MoveToFinished:Connect(function(reached: boolean)
			if reached and nav.status == "moving" then
				advance(nav)
			end
		end)
	)
	return nav
end

-- Order a move. Repeating the same goal (within 3 studs) keeps the current path.
function Navigation.moveTo(nav: Nav, goal: Vector3, speed: number?)
	nav.speed = speed or Navigation.JOG
	local current = nav.goal
	if
		current ~= nil
		and (current - goal).Magnitude < 3
		and (nav.status == "moving" or nav.status == "computing" or nav.status == "arrived")
	then
		if nav.status == "moving" then
			setSpeed(nav)
		end
		return
	end
	nav.goal = goal
	nav.request += 1
	nav.repaths = 0
	nav.stuckCount = 0
	nav.progressPos = nav.npc.root.Position
	nav.progressAt = os.clock()
	if flat(nav.npc.root.Position, goal) <= nav.arriveRadius then
		nav.status = "arrived"
		return
	end
	compute(nav, goal, true)
end

-- Walk straight at a point (short hops like side-steps), no pathfinding.
function Navigation.moveDirect(nav: Nav, goal: Vector3, speed: number?)
	nav.speed = speed or Navigation.JOG
	nav.goal = goal
	nav.request += 1
	nav.repaths = 0
	nav.progressPos = nav.npc.root.Position
	nav.progressAt = os.clock()
	direct(nav, goal)
end

function Navigation.stop(nav: Nav)
	nav.request += 1
	nav.throttled = false
	nav.goal = nil
	nav.status = "idle"
	nav.points = {}
	nav.jumps = {}
	nav.index = 0
	local npc = nav.npc
	if npc.alive then
		npc.humanoid:MoveTo(npc.root.Position)
	end
end

-- NPCs open unlocked doors they walk up to (paths already go through them).
local Locks = require(script.Parent.Parent.Locks)
local DOOR_CHECK = 0.4
local DOOR_RADIUS = 7
local doorCheckAt: { [Nav]: number } = setmetatable({}, { __mode = "k" }) :: any

function Navigation.update(nav: Nav): Status
	local npc = nav.npc
	if not npc.alive then
		return "failed"
	end
	local goal = nav.goal
	if nav.throttled and goal ~= nil and inFlight < MAX_IN_FLIGHT then
		-- A compute that waited for a free slot.
		compute(nav, goal, true)
	end
	if nav.status ~= "moving" then
		return nav.status
	end
	local now = os.clock()
	local root = npc.root
	if now >= (doorCheckAt[nav] or 0) then
		doorCheckAt[nav] = now + DOOR_CHECK
		Locks.openNear(root.Position, DOOR_RADIUS)
	end
	local point = nav.points[nav.index]
	if
		point ~= nil
		and flat(root.Position, point) <= nav.arriveRadius
		and math.abs(root.Position.Y - point.Y) < 6
	then
		advance(nav)
		if nav.status ~= "moving" then
			return nav.status
		end
	elseif now - nav.moveIssuedAt > REISSUE_MOVE then
		issueMove(nav)
	else
		setSpeed(nav)
	end
	-- Stuck detection.
	local elapsed = now - nav.progressAt
	if elapsed >= STUCK_WINDOW then
		local moved = flat(root.Position, nav.progressPos)
		if NpcLogic.isStuck(moved, elapsed, npc.humanoid.WalkSpeed, STUCK_WINDOW) then
			nav.stuckCount += 1
			npc.humanoid.Jump = true
			if nav.stuckCount >= 2 and goal ~= nil then
				nav.repaths += 1
				nav.stuckCount = 0
				if nav.repaths > MAX_REPATHS then
					Navigation.stop(nav)
					nav.status = "failed"
					return "failed"
				end
				-- The cached route got us stuck: drop it and compute fresh.
				cache[cacheKey(root.Position, goal)] = nil
				nav.request += 1
				compute(nav, goal, false)
			end
		end
		nav.progressPos = root.Position
		nav.progressAt = now
	end
	return nav.status
end

function Navigation.status(nav: Nav): Status
	return nav.status
end

function Navigation.destroy(nav: Nav)
	nav.request += 1
	for _, c in nav.connections do
		c:Disconnect()
	end
	table.clear(nav.connections)
	dropPath(nav)
end

return Navigation
