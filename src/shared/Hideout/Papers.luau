--!strict
-- What the shooting range shows you: paper targets with rings, the screen by the
-- bench with your hits on it, and the switch of its lamps. Where they are and what
-- a hit counts; client/RangeTargets draws them, Corners builds what they hang on.
local Spots = require("./Spots")

-- From the middle of a paper, in studs: to the right and up, as you see it.
export type Hit = { x: number, y: number }

local Papers = {}

local CM = 100 / 3.57 -- in a stud

local FROM = Spots.RANGE.from
Papers.STAND, Papers.MIDDLE = FROM + 4.4, 0.35 -- where one stands behind the bench, beside the ear muffs

export type Paper = { x: number, z: number, level: number, high: number, tall: number, man: boolean? }

-- `high` is the middle of a paper and of its rings, `z` leaves a clear line to each one.
Papers.list = {
	{ x = FROM + 22, z = 2.2, level = 1, high = 4.7, tall = 2.5 },
	{ x = FROM + 42, z = -1.3, level = 1, high = 4.4, tall = 3.5, man = true },
	{ x = FROM + 68, z = 0.9, level = 2, high = 4.7, tall = 2.5 },
	{ x = FROM + 30, z = -3.2, level = 3, high = 4.4, tall = 3.5, man = true },
} :: { Paper }
Papers.WIDE = 2
Papers.RINGS, Papers.RING = 10, 0.095 -- how many, and how wide each is
Papers.BLACK = 4 -- of them, in the middle

-- Hangs over the lane, where neither the gun nor the bench hides it.
Papers.SCREEN = { x = FROM + 10.5, y = 7.35, z = 0.35, wide = 2.6, tall = 1.6, lean = -18 }
Papers.SWITCH = { x = FROM + 4, y = 4.6, z = Spots.RANGE.z }

local PAUSE = 4 -- seconds without a hit, then the next one begins a new group

export type Group = { paper: number, hits: { Hit }, at: number }

-- 10 in the middle, 0 beside the rings.
function Papers.score(hit: Hit): number
	local ring = math.floor(math.sqrt(hit.x * hit.x + hit.y * hit.y) / Papers.RING)
	return math.max(0, Papers.RINGS - ring)
end

-- One more hit. A hit on another paper or after a pause starts anew.
function Papers.add(group: Group?, paper: number, hit: Hit, now: number): Group
	local same = if group and group.paper == paper and now - group.at < PAUSE then group else nil
	local next: Group = same or { paper = paper, hits = {}, at = now }
	table.insert(next.hits, hit)
	next.at = now
	return next
end

-- How far the two furthest hits are apart, in centimetres. Nil with one alone.
function Papers.spread(hits: { Hit }): number?
	if #hits < 2 then
		return nil
	end
	local most = 0
	for i, a in hits do
		for j = i + 1, #hits do
			local b = hits[j]
			most = math.max(most, (a.x - b.x) ^ 2 + (a.y - b.y) ^ 2)
		end
	end
	return math.sqrt(most) * CM
end

function Papers.metres(paper: number): number
	return math.floor((Papers.list[paper].x - Papers.STAND) * CM / 100 + 0.5)
end

-- What the screen says: how far away, how many, how good, how close together.
function Papers.words(group: Group?): { string }
	if group == nil then
		return { "Ready" }
	end
	local sum = 0
	for _, hit in group.hits do
		sum += Papers.score(hit)
	end
	local spread = Papers.spread(group.hits)
	return {
		`{Papers.metres(group.paper)} m`,
		if #group.hits == 1 then "1 hit" else `{#group.hits} hits`,
		`{sum} points`,
		if spread then `{math.floor(spread + 0.5)} cm apart` else "",
	}
end

-- Whether one is at the switch and looks at it. `yaw` in degrees, 0 looks north.
function Papers.atSwitch(x: number, z: number, yaw: number): boolean
	local dx, dz = Papers.SWITCH.x - x, Papers.SWITCH.z - z
	local far = math.sqrt(dx * dx + dz * dz)
	local a = math.rad(yaw)
	return far < 4.5 and far > 0.1 and (-math.sin(a) * dx - math.cos(a) * dz) / far > 0.8
end

return Papers
