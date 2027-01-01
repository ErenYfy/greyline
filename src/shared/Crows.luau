--!strict
-- Crows that sit in a few places of the town and fly up when somebody comes too
-- close. They give away players and enemies alike, for everybody the same, and
-- they never lie: where they fly up, someone has just walked or shot. Whoever
-- creeps gets nearer to them before they go.
export type Mover = { at: Vector3, speed: number, player: boolean? } -- studs per second

local Crows = {}

Crows.LOOK = 0.5 -- seconds between looks
local STILL = 0.8 -- studs per second; slower is standing
local SHY, QUICK = 3, 1.05 -- studs at which they go, and more for every stud per second
local LEAST, MOST = 7, 24
local BANG = 0.12 -- of how far a shot or a bang carries, they fly up; more emptied half the town
local ALONE = 45 -- studs: nobody may be closer when they come back
local AWAY, LONGER = 160, 140 -- seconds they stay away, and up to that much more
local WET = 0.4 -- so much rain and they sit somewhere dry

-- How close this one may come.
function Crows.reach(speed: number): number
	return if speed < STILL then 0 else math.clamp(SHY + QUICK * speed, LEAST, MOST)
end

-- Who makes those at `middle` fly up, if anybody does.
function Crows.startled(middle: Vector3, movers: { Mover }): Mover?
	for _, mover in movers do
		if (mover.at - middle).Magnitude < Crows.reach(mover.speed) then
			return mover
		end
	end
	return nil
end

function Crows.banged(distance: number, carries: number): boolean
	return distance < carries * BANG
end

-- By day, when it isn't pouring. At night the town has its dogs.
function Crows.about(night: boolean, rain: number): boolean
	return not night and rain <= WET
end

function Crows.pause(roll: number): number
	return AWAY + LONGER * roll
end

function Crows.clear(middle: Vector3, movers: { Mover }): boolean
	for _, mover in movers do
		if (mover.at - middle).Magnitude < ALONE then
			return false
		end
	end
	return true
end

-- Ways to fly, best first: away from whoever came, or any if nobody did.
function Crows.ways(middle: Vector3, from: Vector3?, roll: number): { Vector3 }
	local away = if from then (middle - from) * Vector3.new(1, 0, 1) else Vector3.zero
	local first = if away.Magnitude > 0.5 then math.atan2(away.X, away.Z) else roll * 2 * math.pi
	local ways: { Vector3 } = {}
	for _, turn in { 0, 35, -35, 70, -70, 110, -110, 150, -150 } do
		local angle = first + math.rad(turn)
		table.insert(ways, Vector3.new(math.sin(angle), 0, math.cos(angle)))
	end
	return ways
end

Crows.STEEP = 0.75 -- studs up for each one forward at first; what has to be free
Crows.GONE = 9.5 -- seconds until the mist has them
local LAG = 0.55 -- seconds the last one is behind the first
local START, FULL = 9, 24 -- studs per second
local SPREAD = 34 -- degrees between the outer ones after a while

-- One of them `since` seconds after they flew up, seen from where it sat, when
-- `way` is ahead: where it is, which way it flies and how its wings stand
-- (degrees up, 0 is flat). nil as long as it still sits. `roll` is its own, 0 to 1.
function Crows.flight(way: Vector3, roll: number, since: number): (Vector3?, Vector3, number)
	local t = since - LAG * roll
	if t <= 0 then
		return nil, way, 0
	end
	local quick = FULL * (0.9 + 0.2 * roll)
	local along = if t < 2 then START * t + (quick - START) * t * t / 4 else START + quick + quick * (t - 2)
	local turn = math.rad((roll - 0.5) * SPREAD * math.min(1, t / 4))
	local cos, sin = math.cos(turn), math.sin(turn)
	local ahead = Vector3.new(way.X * cos + way.Z * sin, 0, way.Z * cos - way.X * sin)
	local climb = 26 * (1 - math.exp(-t * 0.5)) + 1.6 * t
	-- Hard beats at first, then slower, each one in its own time.
	local beats = if t < 2.5 then t * 5.2 else 13 + (t - 2.5) * 3.6
	local wide = if t < 2.5 then 52 else 34
	local wings = 8 + wide * math.sin((beats + roll) * 2 * math.pi)
	return ahead * along + Vector3.new(0, climb, 0), ahead, wings
end

local COMES = 5 -- seconds from above until they sit again
Crows.COMES = COMES

-- The same backwards and slower, for landing: how many seconds of the flight are
-- still left, `since` seconds after they turned back.
function Crows.landing(since: number): number
	local left = math.clamp(1 - since / COMES, 0, 1)
	return 3.4 * left ^ 1.6
end

return Crows
