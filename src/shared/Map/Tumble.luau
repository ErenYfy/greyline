--!strict
-- How hard loose things are sent off, in studs per second.
local Loose = require("./Loose")

local Tumble = {}

local METRE = 3.57
local FASTEST = 34
local TAKEN = 0.4 -- share of a bullet's push that stays in what it hits
local BLAST = 260 -- at arm's length, for one kilo

Tumble.BLAST_REACH = 20 -- studs
Tumble.BOOT = 1.7 -- studs from somebody's feet
Tumble.WALK = 5 -- studs per second; slower than this nobody kicks anything

-- `grams` of a bullet at this many studs per second.
function Tumble.shot(kind: Loose.Kind, grams: number, speed: number): number
	return math.min(FASTEST, grams / 1000 * speed / kind.kilos * TAKEN)
end

function Tumble.blast(kind: Loose.Kind, away: number): number
	local near = math.clamp(1 - away / Tumble.BLAST_REACH, 0, 1)
	return math.min(FASTEST, BLAST * near ^ 2 / (1 + kind.kilos))
end

-- A blow with a melee weapon.
function Tumble.blow(kind: Loose.Kind): number
	return math.min(FASTEST, 7 * METRE / math.max(1, kind.kilos) ^ 0.5)
end

-- The push of a boot that walks into it, or nil when it stays.
function Tumble.kick(kind: Loose.Kind, walk: Vector3): Vector3?
	local flat = Vector3.new(walk.X, 0, walk.Z)
	if not kind.kicked or flat.Magnitude < Tumble.WALK then
		return nil
	end
	return flat * (0.75 / math.max(1, kind.kilos) ^ 0.5) + Vector3.new(0, 3, 0)
end

local FALL = 196.2 -- Workspace.Gravity
local SOFTEST, LOUDEST = 5, 32 -- studs per second it is stopped or thrown by

-- How hard something loose was knocked between two frames, 0 to 1, or nil when
-- it only fell on.
function Tumble.knock(before: Vector3, now: Vector3, dt: number): number?
	local turned = now - before
	local change = math.min(turned.Magnitude, (turned + Vector3.new(0, FALL * dt, 0)).Magnitude)
	if change < SOFTEST then
		return nil
	end
	return math.clamp(0.2 + 0.8 * (change - SOFTEST) / (LOUDEST - SOFTEST), 0, 1)
end

-- How loud it rolls at this speed, 0 to 1.
function Tumble.roll(velocity: Vector3): number
	if math.abs(velocity.Y) > 2.5 then
		return 0 -- in the air
	end
	return math.clamp((Vector3.new(velocity.X, 0, velocity.Z).Magnitude - 0.8) / 9, 0, 1)
end

return Tumble
