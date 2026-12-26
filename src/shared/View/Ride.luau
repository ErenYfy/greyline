--!strict
-- The bus that comes for you at a way out (client/Ride): how it comes out of the
-- mist and stands there on time, and how it is seen driving away with you in it.
local Ride = {}

Ride.TIME = 6 -- seconds it takes to come
Ride.STAND = 1 -- seconds it stands there before you're in
Ride.SQUEAL = 1.1 -- seconds before it stands that the brakes are heard

-- The picture of it leaving, in seconds since you're out.
Ride.DOWN = 0.45 -- until it's dark
Ride.UP = 1.1 -- the picture comes
Ride.GONE = 5 -- and goes again
Ride.LEAVE = 5.7 -- all of it, then you're home
Ride.FIELD = 50
Ride.ACROSS = 15 -- studs from the middle of the road to the camera, at most
Ride.LEAST = 8 -- and at least, or the bus runs it over

local BRAKE = 2.6 -- seconds of slowing down
local PULL = 9 -- studs per second, more every second, when it drives away
local ROLLING = 5 -- and how fast it is when the picture comes
local AHEAD, UP = 24, 3.6 -- studs in front of where the bus stood, and above the road

-- How far it has come after `passed` of `whole` seconds, 0 to 1, and how fast
-- it is then (of the whole way per second).
function Ride.come(passed: number, whole: number): (number, number)
	local brake = math.min(whole * 0.5, BRAKE)
	local speed = 1 / (whole - brake / 2)
	local left = whole - passed
	if left <= 0 then
		return 1, 0
	elseif passed <= 0 then
		return 0, speed
	elseif left >= brake then
		return passed * speed, speed
	end
	return 1 - speed * left * left / (2 * brake), speed * left / brake
end

-- How far it is from where it stood once it drives away, in studs.
function Ride.away(since: number): number
	local t = math.max(0, since - Ride.UP)
	return ROLLING * t + PULL * t * t / 2
end

-- How dark the screen is while it leaves, 0 to 1.
function Ride.dark(since: number): number
	local function part(from: number, to: number): number
		local share = math.clamp((since - from) / (to - from), 0, 1)
		return share * share * (3 - 2 * share)
	end
	if since < Ride.UP then
		return part(0, Ride.DOWN)
	end
	return math.max(1 - part(Ride.UP, Ride.UP + 0.6), part(Ride.GONE, Ride.LEAVE - 0.1))
end

-- The spot beside the road from which `Ride.camera` looks.
function Ride.eye(stood: Vector3, way: Vector3, across: number): Vector3
	return stood + way * AHEAD + way:Cross(Vector3.yAxis).Unit * across + Vector3.new(0, UP, 0)
end

-- The camera at the side of the road. The bus passes it and gets lost in the mist.
-- `across` is how far to the right of the road it stands, `bus` where that is now.
function Ride.camera(stood: Vector3, way: Vector3, across: number, bus: Vector3): CFrame
	local right = way:Cross(Vector3.yAxis).Unit
	local eye = Ride.eye(stood, way, across)
	-- Turns after it, but never all the way back to where it came from.
	local gone = (bus - stood):Dot(way) - AHEAD
	local aim = eye - right * across * 0.9 + way * math.max(gone * 0.6, -4) + Vector3.new(0, 1.6, 0)
	return CFrame.lookAt(eye, aim)
end

return Ride
