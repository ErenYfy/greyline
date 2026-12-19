--!strict
-- Stance rules (stand, crouch, prone) and leaning. Pure module. The server
-- validates and applies stance changes; the client predicts the camera.

local Types = require("./Types")

type Stance = Types.Stance

local Stance = {}

local speed: { [Stance]: number } = { stand = 1, crouch = 0.55, prone = 0.2 }
Stance.SPEED = table.freeze(speed)

-- Studs the eye drops below standing eye height (R15 eye ~4.5 studs up).
local cameraOffset: { [Stance]: number } = { stand = 0, crouch = 1.6, prone = 3.6 }
Stance.CAMERA_OFFSET = table.freeze(cameraOffset)

Stance.LEAN_DEGREES = 18
Stance.LEAN_OFFSET = 1.1 -- studs of sideways head offset at full lean

-- Height rank used for transition times.
local LEVEL: { [Stance]: number } = { stand = 0, crouch = 1, prone = 2 }
local TIME_PER_LEVEL: { number } = { 0.25, 0.6 } -- stand<->crouch, crouch<->prone

-- False for no-op changes, diving prone out of a sprint, and standing straight
-- up from prone with broken legs (crouch first).
function Stance.canChange(from: Stance, to: Stance, sprinting: boolean, legsBroken: boolean): boolean
	if from == to then
		return false
	end
	if sprinting and to == "prone" then
		return false
	end
	if legsBroken and from == "prone" and to == "stand" then
		return false
	end
	return true
end

-- Seconds a stance change takes; stand <-> prone goes through crouch.
function Stance.transitionTime(from: Stance, to: Stance): number
	local a, b = LEVEL[from], LEVEL[to]
	local lo, hi = math.min(a, b), math.max(a, b)
	local total = 0
	for i = lo + 1, hi do
		total += TIME_PER_LEVEL[i]
	end
	return total
end

-- Perception.LOUDNESS key for a footstep in this stance (nil = silent).
function Stance.noiseKind(stance: Stance, sprinting: boolean): string?
	if stance == "prone" then
		return "crawl"
	elseif stance == "crouch" then
		return "crouchWalk"
	end
	return if sprinting then "sprint" else "walk"
end

function Stance.canSprint(stance: Stance): boolean
	return stance == "stand"
end

function Stance.canLean(stance: Stance): boolean
	return stance ~= "prone"
end

return table.freeze(Stance)
