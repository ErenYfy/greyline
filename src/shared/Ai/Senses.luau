--!strict
-- What an enemy can see and hear, as plain maths. Walls are looked up by the
-- caller, who knows the map.
local Movement = require("../Movement")
local Muffling = require("../Muffling")

export type Eyes = {
	range: number, -- studs in daylight
	angle: number, -- degrees, side to side
	close: number, -- studs at which it notices someone even behind its back
	ears: number, -- multiplier on how far it hears
	owl: boolean?, -- used to the dark: black is only dark to it
}

export type Seen = {
	position: Vector3,
	speed: number, -- studs per second
	crouched: boolean,
	light: number, -- 0 pitch dark, 1 daylight
	reach: number?, -- studs one sees at most through the mist
}

local Senses = {}

-- How far each noise carries in the open, in studs. The one table for everybody:
-- so far an enemy with usual ears notices it, and twice as far a player can make
-- it out in a quiet place (Senses.carries).
Senses.LOUDNESS = {
	shot = 750,
	sprint = 60, -- at a full run, and less the slower they go (Senses.steps)
	walk = 28,
	crouch = 7,
	reload = 20,
	treat = 14, -- bandages, tins, bottles
	search = 14, -- hands in somebody's bag
	drawer = 22, -- and lids and lockers
	gear = 13, -- drawing a gun, lying down, goggles, a pin
	loose = 40, -- a bottle or a can that a boot sends off
	ladder = 28,
	key = 16,
	door = 40,
	doorEased = 9,
	doorKick = 150, -- it holds
	doorBurst = 190,
	shout = 90,
	tell = 30, -- a safety, a slap on the magazine (Cues)
	knock = 70, -- on the gun, for friends
	window = 110, -- breaking
	lamp = 45,
	bottle = 60,
	crows = 80, -- a few of them flying up where somebody walked
	supply = 420, -- the crate as it lands
	supplyTown = 180, -- in the new town, or nobody in it stays where they are
	frag = 900,
	flash = 650,
	smoke = 55,
	-- Seen more than heard: they come and look what burns there.
	flare = 120,
	stick = 24,
}

local QUICKEST = 3.4 -- full notices per second, up close in the open
local SHARP = 20 -- degrees from the middle where eyes are at their best
local EDGE = 0.35 -- how much of that is left at the edge of view
local SILENT = 1.5 -- studs per second
local SOFTER = 1.3 -- how quickly steps get quieter below the usual walk
local GLOOM = 0.5 -- light below which it starts to be dark
local PITCH, BLIND = 0.12, 0.35 -- and below which it is black, with what is left of their sight then
local LADEN = 0.25 -- a full load makes them this much louder
local TWICE = 2 -- a player's sounds end at this many times the distance

-- How much further than on stone a step carries on it (WorldSounds.ground).
local GROUND: { [string]: number } = {
	glass = 1.4,
	stairs = 1.3,
	metal = 1.25,
	gravel = 1.2,
	rubble = 1.2,
	water = 1.2,
	wood = 1.1,
	dirt = 0.9,
	mud = 0.9,
	grass = 0.85,
	snow = 0.85,
	carpet = 0.65,
}

-- A shot by how far its sound carries for a player, in studs: they hear every
-- one of them, and come for the big ones from further away. Behind a silencer
-- it isn't a shot anybody knows from afar.
local COMES, QUIETLY = 0.214, 0.45
local QUIET = 900 -- studs; what carries less has a silencer

function Senses.shot(carries: number): number
	return carries * (if carries < QUIET then QUIETLY else COMES)
end

-- Studs after which a player hears nothing of a noise that carries that far.
function Senses.carries(reach: number): number
	return reach * TWICE
end

-- How fast someone is noticed: 0 is not at all, 1 takes a second. The caller
-- has checked that nothing is in the way.
function Senses.notice(eyes: Eyes, eye: Vector3, look: Vector3, seen: Seen): number
	local offset = seen.position - eye
	local distance = offset.Magnitude
	if distance < eyes.close then
		return QUICKEST
	end
	local range = math.min(eyes.range, seen.reach or math.huge)
		* (0.3 * (if eyes.owl then 1 else math.clamp(seen.light / PITCH, BLIND, 1)) + 0.7 * seen.light)
	-- In the dark one sees what moves and what stands out against the sky.
	local dark = math.clamp(1 - seen.light / GLOOM, 0, 1)
	local low, still = if seen.crouched then 0.25 else 0, if seen.speed < SILENT then 0.2 else 0
	range *= 1 - dark * (0.25 + low + still)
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

-- How loud a noise arrives: 0 is unheard, 1 is right here. Walls (Muffling)
-- take as much of it as they take from a player.
function Senses.heard(eyes: Eyes, loudness: number, distance: number, walls: number): number
	local reach = loudness * eyes.ears * Muffling.reach(walls)
	return if distance >= reach then 0 else 1 - distance / reach
end

-- Studs an enemy may be wrong about where a noise came from.
function Senses.doubt(strength: number, distance: number): number
	return 3 + distance * 0.25 * (1 - strength)
end

function Senses.ground(ground: string?): number
	return ground and GROUND[ground] or 1
end

-- The noise someone makes by moving, or nil when they're quiet. It grows with
-- every bit of speed. `load` is 0 to 1, `ground` what they walk on.
function Senses.steps(speed: number, crouched: boolean, load: number?, ground: string?): number?
	if speed < SILENT then
		return nil
	end
	local loud = Senses.LOUDNESS
	local heavy = (1 + LADEN * (load or 0)) * Senses.ground(ground)
	if crouched then
		return math.min(loud.walk, loud.crouch * (speed / Movement.CROUCH) ^ SOFTER) * heavy
	elseif speed < Movement.WALK then
		return loud.walk * (speed / Movement.WALK) ^ SOFTER * heavy
	end
	local running = math.min(1, (speed - Movement.WALK) / (Movement.SPRINT - Movement.WALK))
	return (loud.walk + (loud.sprint - loud.walk) * running) * heavy
end

-- Coming down from something, at `fell` studs per second. Off a kerb it's a
-- step; from a roof it carries further than a run.
Senses.LANDS = 15 -- studs per second; anything slower is walking down
local ROOF, HARD = 48, 1.4 -- studs per second, and how far it carries next to a run

function Senses.landing(fell: number, load: number?, ground: string?): number?
	if fell < Senses.LANDS then
		return nil
	end
	local loud = Senses.LOUDNESS
	local share = math.min(1, (fell - Senses.LANDS) / (ROOF - Senses.LANDS))
	return (loud.walk + (HARD * loud.sprint - loud.walk) * share)
		* (1 + LADEN * (load or 0))
		* Senses.ground(ground)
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
