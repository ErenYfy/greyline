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

-- Whether a throw could end within `near` of a place `far` studs ahead, over open ground.
-- A quick sum, hop by hop: flying all of them step by step makes a frame long.
local function may(
	from: Vector3,
	velocity: Vector3,
	floor: number,
	fuse: number,
	far: number,
	near: number
): boolean
	local along = (velocity * FLAT).Magnitude
	local under = velocity.Y * velocity.Y + 2 * Flight.PULL * (from.Y - floor)
	if under < 0 then
		return true -- never gets as high as the target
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
	return gone - MARGIN <= far + near and gone + along * SKIDS + MARGIN >= far - near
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
	local ways: { Way } = {}
	for _, toss in { false, true } do
		for degrees = LOWEST, HIGHEST, STEP do
			local angle = math.rad(degrees)
			local direction = ahead * math.cos(angle) + Vector3.new(0, math.sin(angle), 0)
			local velocity = Grenades.velocity(direction, toss)
			if not may(from, velocity, target.Y, kind.fuse, flat.Magnitude, NEAR[kind.kind]) then
				continue
			end
			local bang, points = fly(from, velocity, target.Y, kind.fuse)
			local off = (bang - target).Magnitude
			if off <= NEAR[kind.kind] then
				table.insert(
					ways,
					{ velocity = velocity, toss = toss, bang = bang, points = points, off = off }
				)
			end
		end
	end
	table.sort(ways, function(a: Way, b: Way): boolean
		return a.off < b.off
	end)
	for i = 1, math.min(TRIES, #ways) do
		local way, open = ways[i], true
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
