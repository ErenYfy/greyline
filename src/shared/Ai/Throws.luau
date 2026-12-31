--!strict
-- Works out how to throw a grenade so it goes off where it should, with the
-- same flight every grenade has.
local Flight = require("../Grenades/Flight")
local Grenades = require("../Grenades")

export type Throw = { velocity: Vector3, toss: boolean, bang: Vector3 }

local Throws = {}

local LOWEST, HIGHEST, STEP = -10, 78, 4 -- degrees
local TRIES = 5 -- ways to throw that are checked against the map
local MARGIN = 4 -- studs the quick sum may be off
local HOP = 1 / 30 -- seconds; after shorter ones it only skids along
local SKIDS = 0.6 -- seconds it does at most
local FLAT = Vector3.new(1, 0, 1)
local PIECE = 0.15 -- seconds of flight per checked line
-- Studs beside the target that still do the job.
local NEAR: { [string]: number } = { frag = 9, flash = 24, smoke = 12 }

type Way = { velocity: Vector3, toss: boolean, bang: Vector3, points: { Vector3 }, off: number }
type Guess = { velocity: Vector3, toss: boolean, least: number }

-- The least studs beside a place `far` ahead at which a throw could end, over open ground.
-- A quick sum, hop by hop: flying all of them step by step makes a frame long.
local function least(from: Vector3, velocity: Vector3, floor: number, fuse: number, far: number): number
	local along = (velocity * FLAT).Magnitude
	local under = velocity.Y * velocity.Y + 2 * Flight.PULL * (from.Y - floor)
	if under < 0 then
		-- Never gets as high as the target, so nothing stops it.
		local drop = from.Y + velocity.Y * fuse - Flight.PULL / 2 * fuse * fuse - floor
		return math.max(0, math.max(math.abs(drop), math.abs(along * fuse - far)) - MARGIN)
	end
	local down = math.sqrt(under)
	local hop, time, gone = (velocity.Y + down) / Flight.PULL, 0, 0
	while hop > HOP and time < fuse do
		gone += along * math.min(hop, fuse - time)
		time += hop
		along *= Flight.GRIP
		down *= Flight.SPRING
		hop = 2 * down / Flight.PULL
	end
	return math.max(0, gone - far - MARGIN, far - gone - along * SKIDS - MARGIN)
end

-- Where it flies over open ground at the height of the target. `points` go up
-- to where it first touches down.
local function fly(from: Vector3, velocity: Vector3, floor: number, fuse: number): (Vector3, { Vector3 })
	local flight = Flight.new(from, velocity)
	local function cast(at: Vector3, move: Vector3): { Position: Vector3, Normal: Vector3 }?
		if move.Y >= 0 or at.Y + move.Y > floor or at.Y < floor then
			return nil
		end
		return { Position = at + move * ((floor - at.Y) / move.Y), Normal = Vector3.yAxis }
	end
	local points, time = { from }, 0
	while time < fuse and not flight.resting do
		local piece = math.min(PIECE, fuse - time)
		Flight.step(flight, piece, cast)
		time += piece
		if flight.bounces == 0 then
			table.insert(points, flight.position)
		end
	end
	return flight.position, points
end

-- The best way to throw `kind` from a hand to a place on the ground, or nil when
-- it can't get there. `clear` tells whether the map lets something through.
function Throws.plan(
	kind: Grenades.Grenade,
	from: Vector3,
	target: Vector3,
	clear: (from: Vector3, to: Vector3) -> boolean
): Throw?
	local flat = (target - from) * FLAT
	if flat.Magnitude < 1 then
		return nil
	end
	local ahead = flat.Unit
	local near = NEAR[kind.kind]
	local guesses: { Guess } = {}
	for _, toss in { false, true } do
		for degrees = LOWEST, HIGHEST, STEP do
			local angle = math.rad(degrees)
			local direction = ahead * math.cos(angle) + Vector3.new(0, math.sin(angle), 0)
			local velocity = Grenades.velocity(direction, toss)
			local off = least(from, velocity, target.Y, kind.fuse, flat.Magnitude)
			if off <= near then
				table.insert(guesses, { velocity = velocity, toss = toss, least = off })
			end
		end
	end
	table.sort(guesses, function(a: Guess, b: Guess): boolean
		return a.least < b.least
	end)
	-- Flies them until none of the others can be better than the best so far.
	local flown: { Way } = {}
	local next = 1
	for _ = 1, TRIES do
		local best: number? = nil
		for i, way in flown do
			best = if best == nil or way.off < flown[best].off then i else best
		end
		while guesses[next] and (best == nil or guesses[next].least < flown[best].off) do
			local guess = guesses[next]
			next += 1
			local bang, points = fly(from, guess.velocity, target.Y, kind.fuse)
			table.insert(flown, {
				velocity = guess.velocity,
				toss = guess.toss,
				bang = bang,
				points = points,
				off = (bang - target).Magnitude,
			})
			best = if best == nil or flown[#flown].off < flown[best].off then #flown else best
		end
		if best == nil or flown[best].off > near then
			return nil
		end
		local way, open = table.remove(flown, best) :: Way, true
		for p = 2, #way.points do
			-- The last bit goes into the ground.
			if p < #way.points and not clear(way.points[p - 1], way.points[p]) then
				open = false
				break
			end
		end
		if open then
			return { velocity = way.velocity, toss = way.toss, bang = way.bang }
		end
	end
	return nil
end

-- Nobody throws perfectly.
function Throws.spread(velocity: Vector3, degrees: number, random: () -> number): Vector3
	local side = velocity:Cross(Vector3.yAxis)
	if side.Magnitude < 1e-3 then
		return velocity
	end
	local most = math.tan(math.rad(degrees)) * velocity.Magnitude
	local up = side:Cross(velocity).Unit
	return velocity + side.Unit * most * (random() * 2 - 1) + up * most * 0.5 * (random() * 2 - 1)
end

return Throws
