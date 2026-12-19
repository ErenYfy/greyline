--!strict
-- Bullet flight: gravity, linear drag and segment-vs-box tests. Pure module.
--
-- Lune has no Vector3 or CFrame, so this module works on plain tables:
--   Vec3 = { x, y, z }            from a Vector3:  Projectile.vec(v.X, v.Y, v.Z)
--                                 to a Vector3:    Vector3.new(p.x, p.y, p.z)
--   Box  = { position, right, up, look } (unit axes) from a CFrame `cf`:
--          { position = vec(cf.Position), right = vec(cf.RightVector),
--            up = vec(cf.UpVector), look = vec(cf.LookVector) }
--          halfSize = vec(part.Size / 2), matching right/up/look to X/Y/Z.
--
-- Motion model (exact for any dt, so tracers on clients match the server):
--   dv/dt = -drag * v - GRAVITY * up
-- Units are studs and seconds (1 stud = 0.28 m; GRAVITY 35 ~ 9.8 m/s^2).

export type Vec3 = { x: number, y: number, z: number }
export type Box = { position: Vec3, right: Vec3, up: Vec3, look: Vec3 }
export type Shot = { position: Vec3, velocity: Vec3, time: number, drag: number }

local Projectile = {}

Projectile.GRAVITY = 35

-- Below this drag the closed forms switch to their drag-free limits.
local TINY_DRAG = 1e-6
local EPSILON = 1e-9

function Projectile.vec(x: number, y: number, z: number): Vec3
	return { x = x, y = y, z = z }
end

function Projectile.newShot(origin: Vec3, velocity: Vec3, drag: number, time: number?): Shot
	return {
		position = { x = origin.x, y = origin.y, z = origin.z },
		velocity = { x = velocity.x, y = velocity.y, z = velocity.z },
		time = time or 0,
		drag = drag,
	}
end

-- Fraction of the start velocity carried as displacement over dt:
-- integral of exp(-k t) from 0 to dt.
local function carry(k: number, dt: number): number
	if k < TINY_DRAG then
		return dt
	end
	return (1 - math.exp(-k * dt)) / k
end

-- Drop from gravity alone over dt with drag k (positive number, studs).
local function gravityDrop(k: number, dt: number): number
	if k < TINY_DRAG then
		return 0.5 * Projectile.GRAVITY * dt * dt
	end
	return Projectile.GRAVITY / k * (dt - carry(k, dt))
end

-- Advances `shot` by dt in place. Returns the segment it travelled (start, end).
function Projectile.step(shot: Shot, dt: number): (Vec3, Vec3)
	local k = math.max(shot.drag, 0)
	local p, v = shot.position, shot.velocity
	local start: Vec3 = { x = p.x, y = p.y, z = p.z }
	local c = carry(k, dt)
	local decay = math.exp(-k * dt)
	-- Velocity change from gravity over dt with drag: -(g/k)(1 - e^-k dt) = -g * c.
	local finish: Vec3 = {
		x = p.x + v.x * c,
		y = p.y + v.y * c - gravityDrop(k, dt),
		z = p.z + v.z * c,
	}
	shot.velocity = { x = v.x * decay, y = v.y * decay - Projectile.GRAVITY * c, z = v.z * decay }
	shot.position = finish
	shot.time += dt
	return start, { x = finish.x, y = finish.y, z = finish.z }
end

-- Seconds for a level shot at `speed` to cover `distance` horizontally;
-- math.huge if drag stops it first.
function Projectile.travelTime(speed: number, distance: number, drag: number): number
	if distance <= 0 then
		return 0
	end
	if speed <= 0 then
		return math.huge
	end
	if drag < TINY_DRAG then
		return distance / speed
	end
	local left = 1 - drag * distance / speed
	if left <= 0 then
		return math.huge
	end
	return -math.log(left) / drag
end

-- Studs of drop below the bore line for a level shot at `distance` (zeroing, tests).
function Projectile.dropAt(speed: number, distance: number, drag: number): number
	local t = Projectile.travelTime(speed, distance, drag)
	if t == math.huge then
		return math.huge
	end
	return gravityDrop(math.max(drag, 0), t)
end

local function sub(a: Vec3, b: Vec3): Vec3
	return { x = a.x - b.x, y = a.y - b.y, z = a.z - b.z }
end

local function dot(a: Vec3, b: Vec3): number
	return a.x * b.x + a.y * b.y + a.z * b.z
end

-- Slab test of segment a -> b against an oriented box. Returns t in [0, 1] of
-- the first point inside the box (0 if `a` starts inside), or nil on a miss.
function Projectile.segmentHitsBox(a: Vec3, b: Vec3, box: Box, halfSize: Vec3): number?
	local ra, rb = sub(a, box.position), sub(b, box.position)
	local axes: { Vec3 } = { box.right, box.up, box.look }
	local halves: { number } = { halfSize.x, halfSize.y, halfSize.z }
	local tMin, tMax = 0, 1
	for i = 1, 3 do
		local axis = axes[i]
		local h = halves[i]
		local la = dot(ra, axis)
		local d = dot(rb, axis) - la
		if math.abs(d) < EPSILON then
			if math.abs(la) > h then
				return nil
			end
		else
			local t1 = (-h - la) / d
			local t2 = (h - la) / d
			if t1 > t2 then
				t1, t2 = t2, t1
			end
			tMin = math.max(tMin, t1)
			tMax = math.min(tMax, t2)
			if tMin > tMax then
				return nil
			end
		end
	end
	return tMin
end

return table.freeze(Projectile)
