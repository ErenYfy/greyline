--!strict
-- Getting over something too high to jump: a low wall, a fence, a crate, a
-- window sill. The jump key does it when such a thing is right in front.
local Ease = require("./Core/Ease")

export type Hit = { at: Vector3, normal: Vector3 }
export type Cast = (from: Vector3, move: Vector3) -> Hit?
export type Way = {
	from: Vector3, -- all three are at the feet
	top: Vector3, -- over the edge
	to: Vector3, -- where they are let go
	time: number, -- seconds
}

local Climb = {}

Climb.LOW = 1.3 -- studs; below that a jump does it
Climb.HIGH = 4.4 -- as high as the chest
local REACH = 2 -- studs from the body's middle to the thing
local ROOM = 2.9 -- studs free above it, enough to duck through a window
local BODY = 1 -- half as thick as a body, with some air
local THICK = 1.6 -- anything thicker is stood on, not gone over
local FLAT = 0.7 -- steeper than that nobody stands on
local DROP = 12 -- studs the ground behind it may lie lower; more would hurt
local LIFT = 0.15 -- studs the feet clear the edge by

local function up(y: number): Vector3
	return Vector3.new(0, y, 0)
end

-- `feet` is the ground under them, `look` is flat and one long.
function Climb.find(cast: Cast, feet: Vector3, look: Vector3): Way?
	local ahead: number? = nil
	for _, height in { Climb.LOW, 2.2, 3, 3.8 } do
		local hit = cast(feet + up(height), look * REACH)
		if hit then
			local away = (hit.at - feet):Dot(look)
			ahead = math.min(ahead or away, away)
		end
	end
	if ahead == nil then
		return nil
	end
	-- Its top, just behind the edge.
	local over = Climb.HIGH + 0.3
	local edge = feet + look * (ahead + 0.12)
	if cast(feet, up(over + ROOM)) then
		return nil -- something is over their head
	end
	local top = cast(edge + up(over), up(Climb.LOW - over))
	if top == nil or top.normal.Y < FLAT then
		return nil
	end
	local height = top.at.Y - feet.Y
	if height < Climb.LOW or height > Climb.HIGH then
		return nil
	end
	-- Free all the way: at the edge, for the feet and for the head.
	local across = ahead + THICK + BODY
	for _, clear in { 0.4, 1.5, ROOM } do
		if cast(feet + up(height + clear), look * across) then
			return nil
		end
	end
	local far = feet + look * across + up(height + 0.4)
	local under = cast(far, up(-1))
	local to = far - up(0.4 - LIFT)
	if under == nil then
		if cast(far, up(-height - 0.4 - DROP)) == nil then
			return nil
		end
		-- Thin, with air behind it: they drop down on the other side.
		to -= look * 0.4
	end
	return {
		from = feet,
		top = edge + up(height + LIFT),
		to = to,
		time = 0.45 + 0.13 * height,
	}
end

-- Where the feet are, `share` of the way through: up first, then across.
function Climb.at(way: Way, share: number): Vector3
	local rise = Ease.smooth(math.clamp(share / 0.6, 0, 1))
	local go = Ease.smooth(math.clamp((share - 0.45) / 0.55, 0, 1))
	local flat = way.from:Lerp(way.to, go)
	return Vector3.new(flat.X, way.from.Y + (way.top.Y - way.from.Y) * rise, flat.Z)
end

-- How far the head goes down on the way, in studs, so it fits through a window.
function Climb.duck(share: number): number
	return -1.5 * math.sin(math.pi * math.clamp(share, 0, 1))
end

return Climb
