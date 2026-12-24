--!strict
-- A bullet in flight. The server and the shooter's screen step the same numbers.
export type Projectile = { position: Vector3, velocity: Vector3, travelled: number, drag: number }

local Projectile = {}

Projectile.GRAVITY = Vector3.new(0, -35, 0) -- 9.81 m/s² at 3.57 studs per metre
Projectile.MAX_RANGE = 3500 -- studs, about 1 km
Projectile.STEP = 1 / 60

-- `drag` is the share of its speed it loses each second (Ballistics.drag).
function Projectile.new(origin: Vector3, direction: Vector3, speed: number, drag: number): Projectile
	return { position = origin, velocity = direction.Unit * speed, travelled = 0, drag = drag }
end

-- Moves the bullet and returns the straight piece it covered this step.
function Projectile.step(p: Projectile, dt: number): (Vector3, Vector3)
	local from = p.position
	local velocity = p.velocity * math.exp(-p.drag * dt) + Projectile.GRAVITY * dt
	local move = (p.velocity + velocity) * 0.5 * dt
	p.velocity = velocity
	p.position = from + move
	p.travelled += move.Magnitude
	return from, move
end

-- It comes out of something it went through, with this share of its speed.
function Projectile.leave(p: Projectile, at: Vector3, share: number)
	p.travelled -= (p.position - at).Magnitude
	p.position = at
	p.velocity *= share
end

function Projectile.spent(p: Projectile): boolean
	return p.travelled >= Projectile.MAX_RANGE
end

return Projectile
