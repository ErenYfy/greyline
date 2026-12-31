--!strict
-- The army train, a way out that isn't always there. In some raids it rolls into
-- the station at a time nobody knows, stands for a while and leaves with whoever
-- is on board. Pure: the server runs it for real (RaidFlow, server/Train), the
-- clients show it from the same numbers (client/Train).
--
-- It comes along the X of its Extract part, which is as big as the wagon one can
-- ride in; the engine is behind that and pushes it in.
local Train = {}

export type Plan = {
	stands: number, -- server time at which it stops
	leaves: number, -- and at which whoever is on board is out
}

Train.CHANCE = 0.5 -- of the raids have one
Train.WAITS = 240 -- seconds it stands there
Train.CALLS = 45 -- seconds before it stands that its horn is heard far away
Train.WHISTLE = 20 -- seconds before it leaves that everybody hears it will
Train.SHUTS = 2.4 -- seconds before it leaves that its doors start to close
Train.PULLS = 0.6 -- seconds from the last moment to get out until it moves
Train.LOUD = 220 -- studs at which enemies hear it stop, and whistle
Train.IDLE = 70 -- and the engine while it stands
Train.ENGINE = 40 -- studs it is longer than the wagon, behind it
Train.NOSE = 3 -- and in front of it
Train.UNDER = 3 -- studs from the bottom of the zone down to the rails

local FIRST, LAST = 11 * 60, 24 * 60 -- seconds into the raid between which it stops
local SPEED = 32 -- studs per second it comes with
local BRAKE = 11 -- seconds it takes to stop
local FAR = 300 -- studs away from where it is seen, out in the mist
local SLIDE = 1.8 -- seconds a door takes
local FOLD = 1.3 -- seconds the steps take
local PULL = 2.4 -- studs per second, more every second, as it leaves

-- Seconds from the mist to the stop, and from the stop into the mist.
Train.ROLLS = BRAKE / 2 + FAR / SPEED
Train.GOES = math.sqrt(2 * FAR / PULL)

-- When it comes to a raid that began at `startedAt`, or nil. Takes two rolls.
function Train.plan(startedAt: number, random: () -> number): Plan?
	local comes, when = random() < Train.CHANCE, random()
	if not comes then
		return nil
	end
	local stands = startedAt + FIRST + (LAST - FIRST) * when
	return { stands = stands, leaves = stands + Train.WAITS }
end

-- How far it is from its stop, in studs, and how fast it goes; nil while it is
-- nowhere to be seen.
function Train.away(plan: Plan, now: number): (number?, number)
	local left, gone = plan.stands - now, now - plan.leaves - Train.PULLS
	if left > Train.ROLLS or gone > Train.GOES then
		return nil, 0
	elseif left > BRAKE then
		return SPEED * (left - BRAKE / 2), SPEED
	elseif left > 0 then
		return SPEED * left * left / (2 * BRAKE), SPEED * left / BRAKE
	elseif gone > 0 then
		return PULL * gone * gone / 2, PULL * gone
	end
	return 0, 0
end

-- Whether people can get on and off.
function Train.stands(plan: Plan, now: number): boolean
	return now >= plan.stands and now <= plan.leaves + Train.PULLS
end

local function share(now: number, from: number, long: number): number
	return math.clamp((now - from) / long, 0, 1)
end

-- How far the doors are shut and the steps folded up, 0 to 1 each. The doors open
-- first and the steps come up last, a moment before it moves.
function Train.shut(plan: Plan, now: number): (number, number)
	local open, down = plan.stands + 0.2, plan.stands + 1
	local close = plan.leaves - Train.SHUTS
	return math.max(1 - share(now, open, SLIDE), share(now, close, SLIDE)),
		math.max(1 - share(now, down, FOLD), share(now, close + SLIDE - 0.2, FOLD))
end

-- The space the whole train fills when it is `away` from its stop. `at` and
-- `size` are those of the Extract part.
function Train.body(at: CFrame, size: Vector3, away: number): (CFrame, Vector3)
	local long = size.X + Train.ENGINE + Train.NOSE
	local tall = size.Y + Train.UNDER
	return at * CFrame.new(-away + (Train.NOSE - Train.ENGINE) / 2, -Train.UNDER / 2, 0),
		Vector3.new(long, tall, size.Z)
end

return Train
