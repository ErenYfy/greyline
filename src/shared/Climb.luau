--!strict
-- Getting over something too high to jump: a low wall, a fence, a crate, a
-- window sill. The jump key does it when such a thing is right in front. At a
-- run it is one flowing move; walking it takes a moment, and what is as high as
-- the head takes both arms and a lot of breath.
local Ease = require("./Core/Ease")
local Movement = require("./Movement")
local Senses = require("./Ai/Senses")
local Validate = require("./Core/Validate")

export type Hit = { at: Vector3, normal: Vector3 }
export type Cast = (from: Vector3, move: Vector3) -> Hit?
export type Kind = "vault" | "climb" | "pull"
export type Way = {
	kind: Kind,
	from: Vector3, -- all three are at the feet
	top: Vector3, -- over the edge
	to: Vector3, -- where they are let go
	edge: Vector3, -- where the left hand goes
	height: number,
	low: boolean, -- something is close above it, so they duck through
	crouch: boolean, -- no room to stand up on it
	up: number, -- seconds until the feet are over the edge
	time: number, -- seconds for all of it
	lead: number, -- studs still to go to the wall
	begin: number, -- studs per second ahead: at first, over the edge, and at the end
	cross: number,
	leave: number,
}
export type Head = { down: number, pitch: number, roll: number } -- studs, radians
export type Rise = { up: number, flat: number, time: number, still: number, told: boolean, fell: number }

local Climb = {}

Climb.LOW = 1.3 -- studs; below that a jump does it
Climb.HIGH = 4.4 -- as high as the chest
Climb.PULL = 5.6 -- as high as the head
Climb.RUNS = 13 -- studs per second; from here on it's a vault
Climb.VAULT = 3.6 -- studs; higher than that nobody gets over in one go
local REACH = 2 -- studs from the body's middle to the thing
local EARLY = 0.08 -- seconds a runner may be early
local ROOM = 2.9 -- studs free above it, enough to duck through a window
local STANDS, CROUCHES = 5.3, 3.8 -- studs a body needs on top of it
local FRONT = 0.55 -- studs from the body's middle to its front
local BODY = 1 -- half as thick as a body, with some air
local THICK = 1.6 -- anything thicker is stood on, not gone over
local FLAT = 0.7 -- steeper than that nobody stands on
local DROP = 12 -- studs the ground behind it may lie lower; more would hurt
local LIFT = 0.15 -- studs the feet clear the edge by

local LOADED = 0.5 -- a full load makes it this much slower
local STANDING = 1.3 -- without any speed it takes this much longer than from a walk
local KEEPS = 0.65 -- of a run is left after a vault, less with a load
local SET = 0.14 -- share of the way up that passes before the arms push

-- Breath, before the load.
local BREATH, PER_STUD = 4, 2.2
local BOTH_ARMS = 1.5

local function up(y: number): Vector3
	return Vector3.new(0, y, 0)
end

-- Fills in how long it takes and how fast they are at each point.
local function timed(way: Way, speed: number, load: number)
	local heavy = 1 + LOADED * math.clamp(load, 0, 1)
	local height = way.height
	local far = ((way.to - way.from) * Vector3.new(1, 0, 1)).Magnitude - way.lead
	local over
	if way.kind == "vault" then
		way.up = (0.1 + 0.07 * height) * heavy
		over = far / (0.7 * speed) * heavy
		way.cross = far / over
		way.leave = speed * KEEPS * (1 - 0.3 * math.clamp(load, 0, 1))
	else
		local walk = math.clamp(speed / Movement.WALK, 0, 1)
		local slow = heavy * (STANDING + (1 - STANDING) * walk)
		local pull = way.kind == "pull"
		way.up = (if pull then 0.5 + 0.2 * height else 0.2 + 0.1 * height) * slow
		over = (if pull then 0.5 else 0.34) * slow
		way.cross = 0.8 * far / over
		way.leave = if pull then 0 else 0.5 * math.min(speed, Movement.WALK)
	end
	-- Evenly up to the wall, so a run never stands still in front of it.
	local even = way.lead / way.up
	way.begin, way.cross = math.min(speed, 1.2 * even), math.min(way.cross, 1.5 * even)
	way.time = way.up + over
end

local function find(
	cast: Cast,
	feet: Vector3,
	look: Vector3,
	reach: number,
	least: number,
	most: number
): Way?
	local ahead: number? = nil
	for _, height in { Climb.LOW, 2.2, 3, 3.8 } do
		local hit = cast(feet + up(height), look * reach)
		if hit then
			local away = (hit.at - feet):Dot(look)
			ahead = math.min(ahead or away, away)
		end
	end
	if ahead == nil then
		return nil
	end
	-- Its top, just behind the edge.
	local over = most + 0.3
	local edge = feet + look * (ahead + 0.12)
	if cast(feet, up(over + ROOM)) then
		return nil -- something is over their head
	end
	local top = cast(edge + up(over), up(Climb.LOW - over))
	if top == nil or top.normal.Y < FLAT then
		return nil
	end
	local height = top.at.Y - feet.Y
	if height < least or height > most then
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
	local to = far - up(0.4 - LIFT)
	local crouch = false
	if cast(far, up(-1)) then
		-- Stood on, so there must be room to stay there.
		crouch = cast(far, up(STANDS - 0.4)) ~= nil
		if crouch and cast(far, up(CROUCHES - 0.4)) then
			return nil
		end
	else
		if cast(far, up(-height - 0.4 - DROP)) == nil then
			return nil
		end
		-- Thin, with air behind it: they drop down on the other side.
		to -= look * 0.4
	end
	return {
		kind = if height > Climb.HIGH then "pull" else "climb",
		from = feet,
		top = edge + up(height + LIFT),
		to = to,
		edge = edge + up(height) + up(1):Cross(look) * 0.38,
		height = height,
		low = cast(edge + up(height + 0.4), up(STANDS)) ~= nil,
		crouch = crouch,
		up = 0,
		time = 0,
		lead = math.max(0, ahead - FRONT),
		begin = 0,
		cross = 0,
		leave = 0,
	}
end

-- `feet` is the ground under them, `look` is flat and one long. `speed` is how
-- fast they come at it, `load` 0 to 1.
function Climb.find(cast: Cast, feet: Vector3, look: Vector3, speed: number?, load: number?): Way?
	local fast = math.max(0, speed or 0)
	local reach = REACH + EARLY * fast
	-- What is as high as the head needs more room above, so it comes second.
	local way = find(cast, feet, look, reach, Climb.LOW, Climb.HIGH)
		or find(cast, feet, look, reach, Climb.HIGH, Climb.PULL)
	if way then
		if fast >= Climb.RUNS and way.height <= Climb.VAULT and not way.crouch then
			way.kind = "vault"
		end
		timed(way, fast, load or 0)
	end
	return way
end

-- What it takes out of the legs. The load comes on top (Stamina.can).
function Climb.breath(way: Way): number
	return (BREATH + PER_STUD * way.height) * (if way.kind == "pull" then BOTH_ARMS else 1)
end

-- From one place to another with these speeds at the ends, never back.
local function glide(t: number, time: number, from: number, to: number, first: number, last: number): number
	local way = to - from
	if time <= 0 or way <= 0 then
		return to
	end
	local u = math.clamp(t / time, 0, 1)
	local a, b = math.min(first * time, 3 * way), math.min(last * time, 3 * way)
	return from + way * (3 - 2 * u) * u * u + a * u * (1 - u) * (1 - u) - b * u * u * (1 - u)
end

-- The share of the height at this share of the way up.
local function lifted(way: Way, k: number): number
	if way.kind == "vault" then
		return Ease.smooth(k)
	end
	local push = (k - SET) / (1 - SET)
	if way.kind == "pull" then
		-- The arms bring the chest to the edge, then they push from above.
		return 0.55 * Ease.smooth(push / 0.55) + 0.45 * Ease.smooth((push - 0.42) / 0.58)
	end
	return Ease.smooth(push)
end

-- Where the feet are, `share` of the way through: up first, then across.
function Climb.at(way: Way, share: number): Vector3
	local t = math.clamp(share, 0, 1) * way.time
	local flat = (way.to - way.from) * Vector3.new(1, 0, 1)
	local far = flat.Magnitude
	local go = if t < way.up
		then glide(t, way.up, 0, way.lead, way.begin, way.cross)
		else glide(t - way.up, way.time - way.up, way.lead, far, way.cross, way.leave)
	local rise = (way.top.Y - way.from.Y) * lifted(way, t / way.up)
	return way.from + flat / far * go + up(rise)
end

-- What the head does meanwhile: down as the hands go on the edge, up with the
-- push, low and a little tipped while the legs come over. It is still down there
-- at the end: they straighten up as they come down, or on top.
function Climb.head(way: Way, share: number): Head
	local t = math.clamp(share, 0, 1) * way.time
	local k, over = t / way.up, way.time - way.up
	local set = Ease.window(k, 0, SET * 1.3, SET * 1.6, 0.6)
	local legs = Ease.ramp(t, way.up * 0.45, way.up)
	local low = legs * (1 - Ease.ramp(t, way.up + over * 0.35, way.time))
	local much = math.min(1, way.height / 3) -- a low thing is hardly worth ducking for
	local duck = if way.low then 1.75 else (if way.kind == "vault" then 1 else 0.95) * much
	local hangs = if way.kind == "pull" then Ease.window(k, 0.2, 0.4, 0.5, 0.85) else 0
	return {
		down = -0.26 * set * much - duck * legs,
		pitch = math.rad((-(if way.kind == "vault" then 1.6 else 2.6) * set - 3 * low) * much + 2 * hangs),
		roll = math.rad((if way.kind == "vault" then 2.6 else 1.4) * low * much - 0.8 * hangs),
	}
end

-- Whether the left hand is still on the edge.
function Climb.holds(way: Way, share: number): boolean
	return share * way.time < way.up + 0.3 * (way.time - way.up)
end

-- What others are told so they can see it (View/ClimbPose), or nil when a client
-- says something no climb can be. `body` is where the climber is right now.
local NEAR = 9 -- studs from there to the edge, with some lag
local LONGEST = 5 -- seconds

function Climb.write(edge: unknown, kind: unknown, up: unknown, time: unknown, body: Vector3): string?
	if
		(kind ~= "vault" and kind ~= "climb" and kind ~= "pull")
		or not Validate.position(edge, body, NEAR)
		or not Validate.number(time, 0.1, LONGEST)
		or not Validate.number(up, 0.05, time :: number)
	then
		return nil
	end
	local at = edge :: Vector3
	return string.format(
		"%s %.2f %.2f %.2f %.2f %.2f",
		kind :: string,
		at.X,
		at.Y,
		at.Z,
		up :: number,
		time :: number
	)
end

export type Told = { kind: Kind, edge: Vector3, up: number, time: number }

function Climb.read(written: unknown): Told?
	if type(written) ~= "string" then
		return nil
	end
	local words = string.split(written, " ")
	local x, y, z = tonumber(words[2]), tonumber(words[3]), tonumber(words[4])
	local over, time = tonumber(words[5]), tonumber(words[6])
	if not (x and y and z and over and time) then
		return nil
	end
	return { kind = words[1] :: Kind, edge = Vector3.new(x, y, z), up = over, time = time }
end

-- What others hear of it. Everybody works it out from how the body rises, so
-- nobody can climb without a sound.
local FIRST = 1.55 -- studs up before it counts; no jump gets that high
local STEEP = 0.8 -- up for every stud ahead; stairs are flatter
local RISING = 1.2 -- studs per second; anything less is standing
local WAITS = 0.3 -- seconds without rising until it's over; positions come unevenly
local SLOWEST, QUICKEST = 4, 9
local SOFT, LOUD = 8, 34 -- studs it carries

function Climb.rise(): Rise
	return { up = 0, flat = 0, time = 0, still = 0, told = false, fell = 0 }
end

-- How fast they came down, in studs per second, once they are on the ground.
function Climb.landed(self: Rise, higher: number, dt: number): number?
	local down = -higher / dt
	if down > self.fell then
		self.fell = down
	elseif self.fell > 0 and down < 0.3 * self.fell then
		local fell = self.fell
		self.fell = 0
		return if fell >= Senses.LANDS then fell else nil
	end
	return nil
end

-- `higher` and `flat` are the studs since the last step. Returns how far it
-- carries, once for each climb.
function Climb.noise(self: Rise, higher: number, flat: number, dt: number): number?
	self.still = if higher < RISING * dt then self.still + dt else 0
	if self.still > WAITS or higher < -RISING * dt then
		self.up, self.flat, self.time, self.told = 0, 0, 0, false
	end
	if self.up == 0 and self.still > 0 then
		return nil
	end
	self.up += math.max(0, higher)
	self.flat += flat
	self.time += dt
	if self.told or self.up < FIRST then
		return nil
	end
	self.told = true
	local speed = self.up / self.time
	if self.up < STEEP * self.flat then
		return nil
	end
	return SOFT + (LOUD - SOFT) * math.clamp((speed - SLOWEST) / (QUICKEST - SLOWEST), 0, 1)
end

return Climb
