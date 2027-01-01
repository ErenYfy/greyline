--!strict
-- Works out how to throw a grenade so it goes off where it should, with the
-- same flight every grenade has.
local Flight = require("../Grenades/Flight")
local Grenades = require("../Grenades")

export type Throw = { velocity: Vector3, toss: boolean, bang: Vector3 }

local Throws = {}

local LOWEST, HIGHEST, STEP = -10, 78, 4 -- degrees
local TRIES = 5 -- ways to throw that are checked against the map
-- Whoever it is meant for hears it land and has this long to get up and run. A lob
-- that comes down just as it goes off is only thrown where nothing else gets there:
-- a second less counts like so many studs beside the target.
local LIES, SHORT = 1.6, 8
-- How hard, in studs a second, and how far that gets it at most on even ground.
local HARD = { { Grenades.TOSS, 32 }, { 32, 48 }, { 40, 69 }, { 50, 104 }, { Grenades.THROW, math.huge } }
local OVER = Vector3.new(0, 0.5, 0) -- the last piece ends above the ground, not in it
local PIECE = 0.15 -- seconds of flight per checked line
-- Studs beside the target that still do the job.
local NEAR: { [string]: number } = { frag = 9, flash = 24, smoke = 12 }

type Way = { velocity: Vector3, toss: boolean, bang: Vector3, points: { Vector3 }, score: number }

-- Where it flies over open ground at the height of the target. `points` go up
-- to where it first touches down. Given up once it is `most` studs away: it only
-- ever goes on from there.
local function fly(
	from: Vector3,
	velocity: Vector3,
	floor: number,
	fuse: number,
	most: number?
): (Vector3, { Vector3 }, number)
	local flight = Flight.new(from, velocity)
	local function cast(at: Vector3, move: Vector3): { Position: Vector3, Normal: Vector3 }?
		if move.Y >= 0 or at.Y + move.Y > floor or at.Y < floor then
			return nil
		end
		return { Position = at + move * ((floor - at.Y) / move.Y), Normal = Vector3.yAxis }
	end
	local points, time, landed = { from }, 0, fuse
	while time < fuse and not flight.resting do
		local piece = math.min(PIECE, fuse - time)
		Flight.step(flight, piece, cast)
		time += piece
		local gone = flight.position - from
		if most and gone.X * gone.X + gone.Z * gone.Z > most * most then
			break
		end
		if flight.bounces == 0 then
			table.insert(points, flight.position)
		elseif landed == fuse then
			landed = time
			table.insert(points, flight.position + OVER)
		end
	end
	return flight.position, points, landed
end

local function open(points: { Vector3 }, clear: (from: Vector3, to: Vector3) -> boolean): boolean
	for p = 2, #points do
		if not clear(points[p - 1], points[p]) then
			return false
		end
	end
	return true
end

-- The best way to throw `kind` from a hand to a place on the ground, or nil when
-- it can't get there. `clear` tells whether the map lets something through.
function Throws.plan(
	kind: Grenades.Grenade,
	from: Vector3,
	target: Vector3,
	clear: (from: Vector3, to: Vector3) -> boolean
): Throw?
	local flat = (target - from) * Vector3.new(1, 0, 1)
	if flat.Magnitude < 1 then
		return nil
	end
	local ahead = flat.Unit
	-- No harder than it has to be, or it only gets there as a high lob.
	local speeds = { Grenades.THROW }
	for _, hard in HARD do
		if #speeds < 3 and hard[2] >= flat.Magnitude and hard[1] < Grenades.THROW then
			table.insert(speeds, hard[1])
		end
	end
	local most = flat.Magnitude + NEAR[kind.kind]
	local ways: { Way } = {}
	for _, speed in speeds do
		local toss = speed <= 32
		for degrees = LOWEST, HIGHEST, STEP do
			local angle = math.rad(degrees)
			local direction = ahead * math.cos(angle) + Vector3.new(0, math.sin(angle), 0)
			local velocity = Grenades.velocity(direction, toss).Unit * speed
			local bang, points, landed = fly(from, velocity, target.Y, kind.fuse, most)
			local off = (bang - target).Magnitude
			if off <= NEAR[kind.kind] then
				local late = if kind.kind == "frag" then math.max(0, LIES - (kind.fuse - landed)) else 0
				local score = off + late * SHORT
				table.insert(
					ways,
					{ velocity = velocity, toss = toss, bang = bang, points = points, score = score }
				)
			end
		end
	end
	table.sort(ways, function(a: Way, b: Way): boolean
		return a.score < b.score
	end)
	for i = 1, math.min(TRIES, #ways) do
		local way = ways[i]
		if open(way.points, clear) then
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

-- The same throw by somebody who isn't perfect, but sees the window frame and the
-- corner he must not hit: it would come back to him and his friends.
function Throws.hand(
	kind: Grenades.Grenade,
	from: Vector3,
	plan: Throw,
	degrees: number,
	random: () -> number,
	clear: (from: Vector3, to: Vector3) -> boolean
): Vector3
	for _ = 1, 4 do
		local velocity = Throws.spread(plan.velocity, degrees, random)
		local _, points = fly(from, velocity, plan.bang.Y, kind.fuse)
		if open(points, clear) then
			return velocity
		end
	end
	return plan.velocity
end

return Throws
