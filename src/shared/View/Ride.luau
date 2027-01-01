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
Ride.NOSE, Ride.TAIL = 9.6, 8.4 -- studs from the middle of the bus to its front and back wheels
Ride.CLOSE = 30 -- studs from the bus at which a camera down the road stops turning
Ride.LEAST = 8 -- and at least, or the bus runs it over

local BRAKE = 2.6 -- seconds of slowing down
local PULL = 9 -- studs per second, more every second, when it drives away
local ROLLING = 5 -- and how fast it is when the picture comes
local AHEAD, UP = 24, 3.6 -- studs in front of where the bus stood, and above the road

-- The road it comes on, from the mist to its stop: points on the ground under
-- the middle of the bus.
export type Road = { points: { Vector3 }, length: number }

function Ride.road(points: { Vector3 }): Road
	local length = 0
	for i = 2, #points do
		length += (points[i] - points[i - 1]).Magnitude
	end
	return { points = points, length = length }
end

-- The point `far` studs along it. Before it begins and after it ends it goes on
-- straight.
function Ride.along(road: Road, far: number): Vector3
	local points = road.points
	for i = 2, #points do
		local from, to = points[i - 1], points[i]
		local long = (to - from).Magnitude
		if far <= long or i == #points then
			return from + (to - from) * (far / math.max(long, 1e-3))
		end
		far -= long
	end
	return points[1]
end

-- How the bus stands with its middle there: its front wheels and its back wheels
-- on the road, so it tips over the top of a hill. `back` when it drives away.
function Ride.stand(road: Road, far: number, back: boolean): CFrame
	local way = if back then -1 else 1
	local ahead: Vector3 = Ride.along(road, far + Ride.NOSE * way)
	local behind: Vector3 = Ride.along(road, far - Ride.TAIL * way)
	local middle = behind:Lerp(ahead, Ride.TAIL / (Ride.NOSE + Ride.TAIL))
	return CFrame.lookAlong(middle, (ahead - behind).Unit)
end

-- A road as text, for an attribute on the way out, and back.
function Ride.write(points: { Vector3 }): string
	local list = {}
	for _, p in points do
		table.insert(list, string.format("%.2f,%.3f,%.2f", p.X, p.Y, p.Z))
	end
	return table.concat(list, ";")
end

function Ride.read(text: string): { Vector3 }
	local points = {}
	for _, one in string.split(text, ";") do
		local p = string.split(one, ",")
		local x, y, z = tonumber(p[1]), tonumber(p[2]), tonumber(p[3])
		if x and y and z then
			table.insert(points, Vector3.new(x, y, z))
		end
	end
	return points
end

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

-- The camera of a way out that says where it stands (`eye`, somewhere down the
-- road): it looks at the bus until that is close, and then lets it drive past.
function Ride.watch(road: Road, eye: Vector3, away: number): CFrame
	local stood = road.points[#road.points]
	local most = math.max(0, (eye - stood).Magnitude - Ride.CLOSE)
	local bus = Ride.along(road, road.length - math.min(away, most))
	return CFrame.lookAt(eye, bus + Vector3.new(0, 4, 0))
end

-- The camera at the side of the road. The bus passes it and gets lost in the mist.
-- `across` is how far to the right of the road it stands, `bus` where that is now.
function Ride.camera(stood: Vector3, way: Vector3, across: number, bus: Vector3): CFrame
	local right = way:Cross(Vector3.yAxis).Unit
	local eye = Ride.eye(stood, way, across)
	-- Turns after it, but never all the way back to where it came from.
	local gone = (bus - stood):Dot(way) - AHEAD
	local aim = eye - right * across * 0.9 + way * math.max(gone * 0.6, -4)
	-- Down a hill after it too.
	aim += Vector3.new(0, 1.6 + math.min(0, bus.Y - stood.Y) * 0.6, 0)
	return CFrame.lookAt(eye, aim)
end

return Ride
