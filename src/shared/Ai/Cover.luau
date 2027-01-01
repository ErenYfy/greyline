--!strict
-- Finds something to hide behind, by asking what stops a bullet. Works on any
-- map without marked cover points.
export type Spot = {
	position: Vector3, -- on the ground
	low: boolean, -- hidden only when crouched; stand up to shoot
	peek: Vector3, -- where to stand to shoot (the same place for low cover)
	lean: Vector3?, -- and the way to lean there: the body stays behind it
	under: Peek?, -- or this, staying crouched: round the end of it, or low at the corner
}

export type Peek = { at: Vector3, lean: Vector3 }

-- The feet of one of them, and where it is going.
export type Other = { at: Vector3, goal: Vector3? }

export type Map = {
	-- True when a bullet gets from one point to the other.
	clear: (from: Vector3, to: Vector3) -> boolean,
	-- The ground near this point if someone fits there, else nil.
	ground: (near: Vector3) -> Vector3?,
	-- Everybody else on their side around here, other groups too (Apart).
	others: ((at: Vector3, reach: number) -> { Other })?,
}

type Try = { at: Vector3, low: boolean, score: number }

local Cover = {}

Cover.EYE = Vector3.new(0, 4.6, 0)
Cover.LOW = Vector3.new(0, 3.4, 0) -- top of a crouched head
Cover.CHEST = Vector3.new(0, 3.2, 0)

-- How far the head and the gun come over when they lean (Movement.LEAN).
Cover.LEAN, Cover.LEAN_GUN = 0.85, 0.5

-- Eye and gun of somebody crouched, a bit low to be sure.
local DOWN_EYE, DOWN_GUN = Vector3.new(0, 2.9, 0), Vector3.new(0, 2.3, 0)

Cover.APART = 4.5 -- studs between two of them
local ROOM = 9 -- studs within which two are enough
local LOOKS = 14 -- studs around a place where others count
local FLOOR = 4 -- studs up or down is another floor

local KNEE = Vector3.new(0, 1.2, 0)

local RINGS = { 5, 11, 18, 27, 38 }
local AROUND = 12
local OUT = 5 -- studs to step away from a wall the gun is in
local TURNS = { 180, 135, -135, 90, -90, 45, -45, 0 } -- degrees off where the gun points, best first
local PEEK = 3.6 -- studs to step out sideways where leaning isn't enough
local SHORT_STEPS = { 1.9, 2.4, 2.9 } -- and before leaning; the shorter, the less of them shows
local SLACK = 0.4 -- studs they may stop short of that
local BEST = 8 -- places looked at closely
local SWAY = 6 -- studs they may move until it is there
local TOO_CLOSE = 14 -- studs from the threat
local ALONG = { 4, 8, 12 } -- studs along a wall to its other end
local SHOULDER = 0.8 -- studs from the middle of the head; what hides less than that is no cover
local ELSEWHERE = 3.5 -- studs from where they expect the next head

-- Whether others fill this place already: a small room takes two.
-- Only who is `there` by now counts, or also who is on the way.
function Cover.full(map: Map, at: Vector3, there: boolean?): boolean
	local others = map.others
	if others == nil then
		return false
	end
	local many = 0
	for _, other in others(at, LOOKS) do
		local place = if there then other.at else other.goal or other.at
		if math.abs(place.Y - at.Y) > FLOOR then
			continue
		end
		local far = ((place - at) * Vector3.new(1, 0, 1)).Magnitude
		if far < Cover.APART and not there then
			return true
		elseif far < ROOM and map.clear(at + Cover.CHEST, place + Cover.CHEST) then
			many += 1
		end
	end
	return many >= 2
end

-- Whether what hides this head is only a pole or a thin tree. At the edge of a wall
-- one shoulder may stick out, as long as the wall goes on behind the other.
local function thin(map: Map, head: Vector3, threat: Vector3): boolean
	local toward = (threat - head) * Vector3.new(1, 0, 1)
	if toward.Magnitude < 0.01 then
		return false
	end
	local side = toward.Unit:Cross(Vector3.yAxis) * SHOULDER
	local right, left = map.clear(threat, head + side), map.clear(threat, head - side)
	if right == left then
		return right
	end
	return map.clear(threat, head + side * (if right then -2 else 2))
end

function Cover.shields(map: Map, spot: Spot, threat: Vector3): boolean
	local head = spot.position + (if spot.low then Cover.LOW else Cover.EYE)
	return not map.clear(threat, head) and not thin(map, head, threat)
end

-- Whether they can be shot at from there. Some places only hide.
function Cover.shoots(map: Map, spot: Spot, threat: Vector3): boolean
	return map.clear(spot.peek + Cover.EYE + (spot.lean or Vector3.zero) * Cover.LEAN, threat)
end

-- Where to shoot from and which way to lean there, or nil if the spot is only
-- good for hiding.
local function peekFrom(map: Map, at: Vector3, low: boolean, threat: Vector3): (Vector3?, Vector3?)
	if low then
		return at, nil
	end
	local toward = (threat - at) * Vector3.new(1, 0, 1)
	if toward.Magnitude < 0.01 then
		return nil, nil
	end
	local side = toward.Unit:Cross(Vector3.yAxis)
	for _, step in SHORT_STEPS do
		for _, way in { side, -side } do
			local out = map.ground(at + way * step)
			if
				out
				and map.clear(out + Cover.EYE + way * (Cover.LEAN - SLACK), threat)
				and map.clear(out + Cover.CHEST + way * (Cover.LEAN_GUN - SLACK), threat)
				and map.clear(at + Cover.CHEST, out + Cover.CHEST)
			then
				return out, way
			end
		end
	end
	for _, way in { side, -side } do
		local out = map.ground(at + way * PEEK)
		if out and map.clear(out + Cover.EYE, threat) and map.clear(at + Cover.CHEST, out + Cover.CHEST) then
			return out, nil
		end
	end
	return nil, nil
end

-- Where they can shoot from without getting up.
local function under(map: Map, at: Vector3, threat: Vector3): Peek?
	local toward = (threat - at) * Vector3.new(1, 0, 1)
	if toward.Magnitude < 0.01 then
		return nil
	end
	local side = toward.Unit:Cross(Vector3.yAxis)
	for _, step in SHORT_STEPS do
		for _, way in { side, -side } do
			local out = map.ground(at + way * step)
			if
				out
				and map.clear(out + DOWN_EYE + way * (Cover.LEAN - SLACK), threat)
				and map.clear(out + DOWN_GUN + way * (Cover.LEAN_GUN - SLACK), threat)
				and map.clear(at + KNEE, out + KNEE)
			then
				return { at = out, lean = way }
			end
		end
	end
	return nil
end

-- The same cover, but up on the other side of it, or a few steps further along
-- when it's low. Nil when there is only one way.
function Cover.other(map: Map, spot: Spot, threat: Vector3, first: number): Spot?
	local toward = (threat - spot.position) * Vector3.new(1, 0, 1)
	if toward.Magnitude < 1 then
		return nil
	end
	local side = toward.Unit:Cross(Vector3.yAxis) * first
	for _, along in ALONG do
		for _, way in { side, -side } do
			local at = map.ground(spot.position + way * along)
			if at == nil or map.clear(threat, at + Cover.LOW) then
				continue
			end
			local low = map.clear(threat, at + Cover.EYE)
			if thin(map, at + (if low then Cover.LOW else Cover.EYE), threat) then
				continue
			end
			local peek, lean = peekFrom(map, at, low, threat)
			if peek and (peek - spot.peek).Magnitude > ELSEWHERE then
				return { position = at, low = low, peek = peek, lean = lean, under = under(map, at, threat) }
			end
		end
	end
	return nil
end

local function steady(map: Map, try: Try, threat: Vector3): boolean
	local way = ((threat - try.at) * Vector3.new(1, 0, 1)).Unit:Cross(Vector3.yAxis) * SWAY
	local head = try.at + (if try.low then Cover.LOW else Cover.EYE)
	return not map.clear(threat + way, head) and not map.clear(threat - way, head)
end

-- The best spot within `reach`. `threat` is the eye it must hide from. With
-- `far`, getting away matters more than being able to shoot back.
function Cover.find(
	map: Map,
	from: Vector3,
	threat: Vector3,
	reach: number,
	far: boolean,
	turn: number?,
	taken: { Vector3 }?
): Spot?
	local tries: { Try } = {}
	local fromThreat = (threat - from).Magnitude
	for ring, radius in RINGS do
		if radius > reach then
			break
		end
		for i = 1, AROUND do
			local angle = ((i + ring * 0.5) / AROUND + (turn or 0)) * 2 * math.pi
			local at = from + Vector3.new(math.cos(angle), 0, math.sin(angle)) * radius
			local distance = (threat - at).Magnitude
			if distance < TOO_CLOSE or map.clear(threat, at + Cover.LOW) then
				continue
			end
			local crowded = false
			for _, other in taken or {} do
				crowded = crowded or (other - at).Magnitude < 5
			end
			local ground = if crowded or Cover.full(map, at) then nil else map.ground(at)
			if ground == nil then
				continue
			end
			-- On a slope the spot may stick out after all.
			if math.abs(ground.Y - at.Y) > 0.5 and map.clear(threat, ground + Cover.LOW) then
				continue
			end
			local low = map.clear(threat, ground + Cover.EYE)
			if thin(map, ground + (if low then Cover.LOW else Cover.EYE), threat) then
				continue
			end
			-- Running at the threat is worse than running a bit further.
			local score = radius + math.max(0, fromThreat - distance) * 0.8
			if far then
				score = radius * 0.4 - (distance - fromThreat) + (if low then 25 else 0)
			end
			table.insert(tries, { at = ground, low = low, score = score })
		end
	end
	table.sort(tries, function(a: Try, b: Try): boolean
		return a.score < b.score
	end)
	-- First what still hides after they took a step to either side: right at the edge
	-- it would be off to the next one as soon as it's there.
	local list: { Try }, edge: { Try } = {}, {}
	for i = 1, math.min(BEST, #tries) do
		table.insert(if steady(map, tries[i], threat) then list else edge, tries[i])
	end
	for _, try in table.move(edge, 1, #edge, #list + 1, list) do
		local peek, lean = peekFrom(map, try.at, try.low, threat)
		if peek then
			local below = under(map, try.at, threat)
			return { position = try.at, low = try.low, peek = peek, lean = lean, under = below }
		end
	end
	-- Nothing to shoot from. Hiding is still better than standing there.
	local first = tries[1]
	return if first then { position = first.at, low = first.low, peek = first.at } else nil
end

-- A step to get the gun out of a wall it points into: backwards when that is
-- free, another way the next time it's tried. Nil when nothing is free.
function Cover.out(map: Map, from: Vector3, gun: Vector3, try: number): Vector3?
	local way = gun * Vector3.new(1, 0, 1)
	way = if way.Magnitude > 0.01 then way.Unit else Vector3.zAxis
	for i = 0, #TURNS - 1 do
		local turn = TURNS[(try + i) % #TURNS + 1]
		local to = from + CFrame.Angles(0, math.rad(turn), 0):VectorToWorldSpace(way) * OUT
		if map.clear(from + Cover.CHEST, to + Cover.CHEST) and map.clear(from + KNEE, to + KNEE) then
			return to
		end
	end
	return nil
end

return Cover
