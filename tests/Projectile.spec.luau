--!strict
local Ammo = require("../src/shared/Ammo")
local Projectile = require("../src/shared/Projectile")
local T = require("./TestKit")

local vec = Projectile.vec

local function near(actual: number, expected: number, tolerance: number, label: string?)
	if math.abs(actual - expected) > tolerance then
		error(`{label or "value"}: expected {expected}, got {actual}`, 2)
	end
end

local function ammo(id: string): Ammo.AmmoStats
	local a = Ammo.get(id)
	assert(a ~= nil, id)
	return a
end

local AXIS_BOX: Projectile.Box = {
	position = vec(0, 0, 0),
	right = vec(1, 0, 0),
	up = vec(0, 1, 0),
	look = vec(0, 0, -1),
}

return {
	{
		name = "no drag: exact ballistic arc",
		run = function()
			local shot = Projectile.newShot(vec(0, 0, 0), vec(100, 20, 0), 0)
			local a, b = Projectile.step(shot, 1)
			near(a.x, 0, 1e-9)
			near(b.x, 100, 1e-9, "x")
			near(b.y, 20 - 0.5 * Projectile.GRAVITY, 1e-9, "y")
			near(shot.velocity.y, 20 - Projectile.GRAVITY, 1e-9, "vy")
			near(shot.time, 1, 1e-9, "time")
		end,
	},
	{
		name = "many small steps land where one big step does",
		run = function()
			local one = Projectile.newShot(vec(0, 5, 0), vec(900, 10, 300), 0.12)
			local many = Projectile.newShot(vec(0, 5, 0), vec(900, 10, 300), 0.12)
			Projectile.step(one, 0.6)
			for _ = 1, 60 do
				Projectile.step(many, 0.01)
			end
			near(many.position.x, one.position.x, 1e-6, "x")
			near(many.position.y, one.position.y, 1e-6, "y")
			near(many.position.z, one.position.z, 1e-6, "z")
			near(many.velocity.x, one.velocity.x, 1e-6, "vx")
			T.truthy(one.velocity.x < 900, "drag slows")
		end,
	},
	{
		name = "dropAt matches stepping to the same distance",
		run = function()
			local speed, drag, distance = 2950, 0.05, 1500
			local t = Projectile.travelTime(speed, distance, drag)
			local shot = Projectile.newShot(vec(0, 0, 0), vec(speed, 0, 0), drag)
			Projectile.step(shot, t)
			near(shot.position.x, distance, 1e-6, "distance")
			near(-shot.position.y, Projectile.dropAt(speed, distance, drag), 1e-6, "drop")
			T.eq(Projectile.travelTime(100, 5000, 0.1), math.huge, "drag stops a slow round")
			T.eq(Projectile.dropAt(100, 5000, 0.1), math.huge)
		end,
	},
	{
		name = "drop and travel time numbers are sane",
		run = function()
			local fmj = ammo("ammo_556_fmj")
			local drop = Projectile.dropAt(fmj.velocity, 300, Ammo.dragOf(fmj))
			T.truthy(drop > 0 and drop < 3, `5.56 FMJ drop at 300 studs: {drop}`)
			local lapua = ammo("ammo_338_fmj")
			local t = Projectile.travelTime(lapua.velocity, 1000, Ammo.dragOf(lapua))
			T.truthy(t < 0.9, `.338 to 1000 studs: {t}`)
			local acp = ammo("ammo_45_fmj")
			T.truthy(
				Projectile.dropAt(acp.velocity, 300, Ammo.dragOf(acp)) > drop * 4,
				".45 drops far more than 5.56"
			)
		end,
	},
	{
		name = "segment vs axis-aligned box",
		run = function()
			local half = vec(1, 2, 1)
			local t = Projectile.segmentHitsBox(vec(-5, 0, 0), vec(5, 0, 0), AXIS_BOX, half)
			near(t :: number, 0.4, 1e-9, "enters at x = -1")
			T.eq(Projectile.segmentHitsBox(vec(-5, 3, 0), vec(5, 3, 0), AXIS_BOX, half), nil, "passes above")
			T.eq(Projectile.segmentHitsBox(vec(-5, 0, 0), vec(-2, 0, 0), AXIS_BOX, half), nil, "stops short")
			T.eq(Projectile.segmentHitsBox(vec(0, 0, 0), vec(5, 0, 0), AXIS_BOX, half), 0, "starts inside")
			T.eq(Projectile.segmentHitsBox(vec(0, 5, 5), vec(0, 5, -5), AXIS_BOX, half), nil, "parallel miss")
		end,
	},
	{
		name = "segment vs rotated box",
		run = function()
			-- Box at (10, 0, 0) turned 45 degrees about Y, long along its local X.
			local s = math.sqrt(0.5)
			local box: Projectile.Box = {
				position = vec(10, 0, 0),
				right = vec(s, 0, -s),
				up = vec(0, 1, 0),
				look = vec(-s, 0, -s),
			}
			local half = vec(4, 1, 0.5)
			-- Along the long diagonal: hits.
			local t = Projectile.segmentHitsBox(vec(10 - 10 * s, 0, 10 * s), vec(10, 0, 0), box, half)
			T.truthy(t ~= nil and t > 0 and t < 1, "diagonal hit")
			-- Across the thin axis well past the end of the box: misses.
			T.eq(Projectile.segmentHitsBox(vec(0, 0, 8), vec(20, 0, 8), box, half), nil, "miss")
		end,
	},
}
