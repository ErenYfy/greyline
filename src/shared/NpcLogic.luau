--!strict
-- Small pure rules the server AI uses: raycast budgets, when to flee, how hurt
-- an NPC is for aiming, tick rates, stuck detection, which loot to grab,
-- patrol points from the map plan, cover scoring and flank positions.
-- Pure module: plain numbers and tables only, so it runs under Lune.

local Health = require("./Health")
local Types = require("./Types")

export type Budget = { perFrame: number, frame: number, used: number }
export type Point = { x: number, y: number }
export type LootCandidate = { uid: string, value: number, cells: number }
export type Rect = { x0: number, y0: number, x1: number, y1: number }

local NpcLogic = {}

NpcLogic.FLEE_FRACTION = 0.25 -- total HP fraction below which an NPC runs and hides
NpcLogic.NEAR_INTERVAL = 0.15 -- seconds between brain ticks near players (~6.7 Hz)
NpcLogic.FAR_INTERVAL = 1 -- seconds between brain ticks far from every player
NpcLogic.FAR_DISTANCE = 600 -- studs
NpcLogic.DOOR_MIN_WEST_WIDTH = 40 -- Greybox only cuts a west door in buildings wider than this

-- A per-frame counter shared by everything that raycasts for the AI.
function NpcLogic.newBudget(perFrame: number): Budget
	return { perFrame = perFrame, frame = -1, used = 0 }
end

-- Spends `n` raycasts in frame `frame`. False (and nothing spent) when the frame is out of budget.
function NpcLogic.spend(budget: Budget, frame: number, n: number): boolean
	if budget.frame ~= frame then
		budget.frame = frame
		budget.used = 0
	end
	if budget.used + n > budget.perFrame then
		return false
	end
	budget.used += n
	return true
end

function NpcLogic.remaining(budget: Budget, frame: number): number
	if budget.frame ~= frame then
		return budget.perFrame
	end
	return budget.perFrame - budget.used
end

-- Flee and hide when a leg is destroyed or total HP is below a quarter.
function NpcLogic.shouldFlee(state: Health.HealthState): boolean
	if state.dead then
		return false
	end
	if state.parts.leftLeg.hp <= 0 or state.parts.rightLeg.hp <= 0 then
		return true
	end
	local hp, max = Health.total(state)
	return max > 0 and hp / max < NpcLogic.FLEE_FRACTION
end

-- 0..1: how much wounds and pain spoil an NPC's aim (AimModel painOrInjury).
function NpcLogic.injury(state: Health.HealthState, now: number): number
	local hp, max = Health.total(state)
	local value = if max > 0 then (1 - hp / max) * 0.6 else 0
	for _, name in { "leftArm", "rightArm" } :: { Types.BodyPart } do
		local arm = state.parts[name]
		if arm.hp <= 0 then
			value += 0.25
		elseif arm.fracture then
			value += 0.15
		end
	end
	if Health.inPain(state, now) then
		value += 0.1
	end
	return math.clamp(value, 0, 1)
end

-- Seconds between brain ticks for an NPC whose nearest player is `distance` studs away.
function NpcLogic.tickInterval(distance: number): number
	return if distance > NpcLogic.FAR_DISTANCE then NpcLogic.FAR_INTERVAL else NpcLogic.NEAR_INTERVAL
end

-- Phase offset so NPCs spawned together don't all tick on the same frame.
function NpcLogic.stagger(index: number, interval: number): number
	return ((index * 0.618034) % 1) * interval
end

-- Stuck: after at least `minTime` seconds of trying, covered under a fifth of the expected distance.
function NpcLogic.isStuck(moved: number, elapsed: number, expectedSpeed: number, minTime: number?): boolean
	if elapsed < (minTime or 1.2) then
		return false
	end
	return moved < expectedSpeed * elapsed * 0.2
end

-- The `count` best items to take: highest value per grid cell first, ties by value, then uid.
function NpcLogic.pickLoot(candidates: { LootCandidate }, count: number): { string }
	local sorted = table.clone(candidates)
	table.sort(sorted, function(a: LootCandidate, b: LootCandidate): boolean
		local da, db = a.value / math.max(1, a.cells), b.value / math.max(1, b.cells)
		if da ~= db then
			return da > db
		elseif a.value ~= b.value then
			return a.value > b.value
		end
		return a.uid < b.uid
	end)
	local picked: { string } = {}
	for _, c in sorted do
		if #picked >= count then
			break
		end
		if c.value > 0 then
			table.insert(picked, c.uid)
		end
	end
	return picked
end

-- Plan coordinates (0..size, y to the south) to world X/Z (map centred on the origin), like Greybox.
function NpcLogic.planToWorld(x: number, y: number, size: number): (number, number)
	return x - size / 2, y - size / 2
end

-- Plan positions just outside each doorway Greybox cuts into a building.
function NpcLogic.doorPoints(b: Rect, outside: number): { Point }
	local mx, my = (b.x0 + b.x1) / 2, (b.y0 + b.y1) / 2
	local points: { Point } = {
		{ x = mx, y = b.y0 - outside }, -- north
		{ x = b.x1 + outside, y = my }, -- east
		{ x = mx, y = b.y1 + outside }, -- south
	}
	if b.x1 - b.x0 > NpcLogic.DOOR_MIN_WEST_WIDTH then
		table.insert(points, { x = b.x0 - outside, y = my }) -- west
	end
	return points
end

-- Up to `count` point indices within `radius` of `start`, visited nearest-neighbour first.
-- `rng` (0..1) shuffles which points are chosen when more are in range.
function NpcLogic.patrolRoute(
	points: { Point },
	start: Point,
	radius: number,
	count: number,
	rng: () -> number
): { number }
	local inRange: { number } = {}
	for i, p in points do
		if math.sqrt((p.x - start.x) ^ 2 + (p.y - start.y) ^ 2) <= radius then
			table.insert(inRange, i)
		end
	end
	-- Fisher-Yates with the injected rng.
	for i = #inRange, 2, -1 do
		local j = math.clamp(math.floor(rng() * i) + 1, 1, i)
		inRange[i], inRange[j] = inRange[j], inRange[i]
	end
	local chosen: { number } = {}
	for i = 1, math.min(count, #inRange) do
		table.insert(chosen, inRange[i])
	end
	-- Order by nearest neighbour from the start.
	local route: { number } = {}
	local cx, cy = start.x, start.y
	while #chosen > 0 do
		local best, bestD = 1, math.huge
		for k, idx in chosen do
			local p = points[idx]
			local d = (p.x - cx) ^ 2 + (p.y - cy) ^ 2
			if d < bestD then
				best, bestD = k, d
			end
		end
		local idx = table.remove(chosen, best) :: number
		table.insert(route, idx)
		cx, cy = points[idx].x, points[idx].y
	end
	return route
end

-- Lower is better. math.huge when the spot is unusable (too close to the threat or out of range).
function NpcLogic.coverScore(distFromNpc: number, distToThreat: number, maxDistance: number): number
	if distFromNpc > maxDistance or distToThreat < 12 then
		return math.huge
	end
	-- Prefer close spots; mildly prefer not hugging the threat.
	return distFromNpc + math.max(0, 30 - distToThreat) * 0.5
end

-- A point `radius` from the threat, swung `angleDeg` to one `side` (1 or -1) of the
-- line from the threat to `from`. Works on the horizontal plane (x, y = world X, Z).
function NpcLogic.flankPoint(
	threat: Point,
	from: Point,
	side: number,
	radius: number,
	angleDeg: number?
): Point
	local dx, dy = from.x - threat.x, from.y - threat.y
	local len = math.sqrt(dx * dx + dy * dy)
	if len < 1e-3 then
		dx, dy, len = 1, 0, 1
	end
	dx, dy = dx / len, dy / len
	local a = math.rad(angleDeg or 75) * (if side < 0 then -1 else 1)
	local c, s = math.cos(a), math.sin(a)
	local rx, ry = dx * c - dy * s, dx * s + dy * c
	return { x = threat.x + rx * radius, y = threat.y + ry * radius }
end

return table.freeze(NpcLogic)
