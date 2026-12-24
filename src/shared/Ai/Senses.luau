--!strict
-- What an enemy can see and hear, as plain maths. Walls are looked up by the
-- caller, who knows the map.
export type Eyes = {
	range: number, -- studs in daylight
	angle: number, -- degrees, side to side
	close: number, -- studs at which it notices someone even behind its back
	ears: number, -- multiplier on how far it hears
}

export type Seen = {
	position: Vector3,
	speed: number, -- studs per second
	crouched: boolean,
	light: number, -- 0 pitch dark, 1 daylight
}

local Senses = {}

-- How far each noise carries in the open, in studs.
Senses.LOUDNESS = {
	shot = 750,
	quietShot = 170, -- with a suppressor
	sprint = 44,
	walk = 20,
	crouch = 7,
	reload = 16,
	door = 40,
	lamp = 95, -- one shot to pieces
	shout = 90,
	frag = 900,
	flash = 650,
	smoke = 55,
}

local QUICKEST = 3.4 -- full notices per second, up close in the open
local SHARP = 20 -- degrees from the middle where eyes are at their best
local EDGE = 0.35 -- how much of that is left at the edge of view
local WALL = 0.55 -- what one wall leaves of a sound

-- How fast someone is noticed: 0 is not at all, 1 takes a second. The caller
-- has checked that nothing is in the way.
function Senses.notice(eyes: Eyes, eye: Vector3, look: Vector3, seen: Seen): number
	local offset = seen.position - eye
	local distance = offset.Magnitude
	if distance < eyes.close then
		return QUICKEST
	end
	local range = eyes.range * (0.3 + 0.7 * seen.light)
	if distance >= range then
		return 0
	end
	local angle = math.deg(math.acos(math.clamp(look.Unit:Dot(offset / distance), -1, 1)))
	local edge = eyes.angle / 2
	if angle > edge then
		return 0
	end
	local middle = if angle <= SHARP then 1 else 1 + (EDGE - 1) * (angle - SHARP) / (edge - SHARP)
	local near = 1 - distance / range
	local moving = 0.7 + 0.7 * math.clamp(seen.speed / 18, 0, 1)
	local size = if seen.crouched then 0.55 else 1
	return QUICKEST * near * middle * moving * size
end

-- How loud a noise arrives: 0 is unheard, 1 is right here.
function Senses.heard(eyes: Eyes, loudness: number, distance: number, walls: number): number
	local reach = loudness * eyes.ears * WALL ^ walls
	return if distance >= reach then 0 else 1 - distance / reach
end

-- Studs an enemy may be wrong about where a noise came from.
function Senses.doubt(strength: number, distance: number): number
	return 3 + distance * 0.25 * (1 - strength)
end

-- The noise someone makes by moving, or nil when they're quiet.
function Senses.steps(speed: number, crouched: boolean): number?
	if speed < 1.5 then
		return nil
	elseif crouched then
		return Senses.LOUDNESS.crouch
	end
	return if speed > 13 then Senses.LOUDNESS.sprint else Senses.LOUDNESS.walk
end

-- How close a shot passed by, or nil if it never came near on its way.
function Senses.passing(origin: Vector3, direction: Vector3, reach: number, ear: Vector3): number?
	local along = (ear - origin):Dot(direction)
	if along < 0 or along > reach then
		return nil
	end
	return (origin + direction * along - ear).Magnitude
end

return Senses
