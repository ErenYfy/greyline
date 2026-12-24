--!strict
-- How badly a flash hits someone, from 0 to 1. Whether anything is in between
-- is up to the caller.
local Items = require("../Items")

local Flash = {}

Flash.BLIND = 5.5 -- seconds without sight at 1
Flash.DEAF = 9 -- seconds of ringing ears right next to it
local FULL = 16 -- studs; closer than this it's as bad as it gets
local NONE = 115

local function near(distance: number): number
	return math.clamp((NONE - distance) / (NONE - FULL), 0, 1)
end

function Flash.exposure(eye: Vector3, look: Vector3, position: Vector3): number
	local away = position - eye
	local distance = away.Magnitude
	local facing = if distance > 0.1 then look:Dot(away.Unit) else 1
	-- Full inside the view, a little from light off the walls behind it.
	local seen = 0.12 + 0.88 * math.clamp((facing + 0.1) / 0.6, 0, 1)
	return near(distance) ^ 1.5 * seen
end

-- How much of it gets to the eyes of someone with this on: 1 without goggles.
function Flash.through(person: Items.Item?): number
	local shade = 0
	for _, slot in { "eyes", "face" } do
		local worn = person and person.parts and person.parts[slot]
		local def = worn and Items.get(worn.id)
		shade = math.max(shade, def and def.shade or 0)
	end
	return 1 - shade
end

-- Ears don't care about looking away. `reach` is how far the bang still hurts.
function Flash.deafness(distance: number, reach: number): number
	return math.clamp(1 - distance / reach, 0, 1)
end

return Flash
