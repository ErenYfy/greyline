--!strict
-- A grenade on a thin wire between two solid things: where it can be set up and
-- when somebody walks into it.
local Tripwire = {}

export type Line = { a: Vector3, b: Vector3 }

Tripwire.SET = 5 -- seconds
Tripwire.TAKE = 4
Tripwire.REACH = 5.5 -- studs from the middle of the body to the wire, to take it down
Tripwire.FUSE = 0.45 -- seconds after somebody walked into it
Tripwire.MOST = 3 -- of one player at a time

local AHEAD = 2.6 -- studs in front of the feet
local HIGH = 0.9 -- above the ground
local WIDE = 9 -- to each side at most
local LEAST = 2.5 -- altogether
local HIP = 3 -- from the ground to the middle of a body
local TOP = 2 -- and from there up

-- Across the way someone is looking. `cast` returns what a line hits first.
function Tripwire.span(
	middle: Vector3,
	look: Vector3,
	cast: (from: Vector3, move: Vector3) -> Vector3?
): Line?
	local flat = look * Vector3.new(1, 0, 1)
	if flat.Magnitude < 0.05 then
		return nil
	end
	flat = flat.Unit
	local ground = cast(middle + flat * AHEAD, Vector3.new(0, -HIP - 1.5, 0))
	if ground == nil or cast(middle, flat * AHEAD) then
		return nil
	end
	local from = ground + Vector3.new(0, HIGH, 0)
	local side = Vector3.new(-flat.Z, 0, flat.X)
	local a, b = cast(from, side * WIDE), cast(from, side * -WIDE)
	if a == nil or b == nil or (a - b).Magnitude < LEAST then
		return nil
	end
	return { a = a, b = b }
end

-- Whether a body whose middle went from `before` to `after` pulled the wire.
-- Jumping over it is fine, crawling under it isn't.
function Tripwire.pulled(line: Line, before: Vector3, after: Vector3): boolean
	local wire = (line.a.Y + line.b.Y) / 2
	if after.Y - HIP > wire or after.Y + TOP < wire then
		return false
	end
	local ax, az = line.b.X - line.a.X, line.b.Z - line.a.Z
	local function side(p: Vector3): number
		return ax * (p.Z - line.a.Z) - az * (p.X - line.a.X)
	end
	local one, two = side(before), side(after)
	if one * two > 0 or one == two then
		return false
	end
	local at = before:Lerp(after, one / (one - two))
	local along = ((at.X - line.a.X) * ax + (at.Z - line.a.Z) * az) / (ax * ax + az * az)
	return along >= 0 and along <= 1
end

-- The place on the wire that is closest to somebody.
function Tripwire.nearest(line: Line, to: Vector3): Vector3
	local way = line.b - line.a
	return line.a + way * math.clamp((to - line.a):Dot(way) / way:Dot(way), 0, 1)
end

return Tripwire
