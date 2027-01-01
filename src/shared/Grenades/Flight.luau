--!strict
-- A grenade in the air and rolling out on the ground. The server and every
-- screen step the same numbers, so nothing about the flight has to be sent.
export type Flight = { position: Vector3, velocity: Vector3, resting: boolean, bounces: number, left: number }

-- What a ray hits along a move, or nil.
export type Cast = (from: Vector3, move: Vector3) -> { Position: Vector3, Normal: Vector3 }?

local Flight = {}

local STEP = 1 / 60
local PULL = 35
local GRAVITY = Vector3.new(0, -PULL, 0) -- 9.81 m/s², the same as bullets
local SIZE = 0.13 -- studs from its middle to what it touches
Flight.OVER = SIZE
Flight.PULL = PULL
local SPRING = 0.34 -- share of the speed it bounces back with
Flight.SPRING = SPRING
local GRIP = 0.68 -- share of the speed along the ground it keeps per bounce
Flight.GRIP = GRIP
local SLOW = 3.2 -- studs per second; slower than this on the ground it stays

function Flight.new(position: Vector3, velocity: Vector3): Flight
	return { position = position, velocity = velocity, resting = false, bounces = 0, left = 0 }
end

local function step(flight: Flight, cast: Cast)
	local velocity = flight.velocity + GRAVITY * STEP
	local move = (flight.velocity + velocity) * 0.5 * STEP
	flight.velocity = velocity
	local hit = if move.Magnitude > 1e-6 then cast(flight.position, move + move.Unit * SIZE) else nil
	if hit == nil then
		flight.position += move
		return
	end
	local normal = hit.Normal
	-- Stay on the near side, also when it comes in at a flat angle.
	flight.position = hit.Position + normal * SIZE
	local into = velocity:Dot(normal)
	if into < 0 then
		local along = velocity - normal * into
		flight.velocity = along * GRIP - normal * into * SPRING
		flight.bounces += 1
	end
	if normal.Y > 0.6 and flight.velocity.Magnitude < SLOW then
		flight.velocity = Vector3.zero
		flight.resting = true
	end
end

function Flight.step(flight: Flight, dt: number, cast: Cast)
	flight.left += dt
	while flight.left >= STEP do
		flight.left -= STEP
		if not flight.resting then
			step(flight, cast)
		end
	end
end

return Flight
