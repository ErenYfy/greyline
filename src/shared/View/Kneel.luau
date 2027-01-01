--!strict
-- Down on one knee to treat one's own leg: the view sinks and looks down at it. The
-- way there and back is soft, also when it's broken off halfway.
export type Kneel = { at: number, speed: number }

local Kneel = {}

local DOWN = math.rad(30) -- how much further down one looks
local LOWEST = math.rad(-58) -- nobody is pushed past this; who looks there already sees the leg
local SINKS = 1.25 -- studs
local SOON = 11 -- per second

function Kneel.new(): Kneel
	return { at = 0, speed = 0 }
end

-- `much` is how far down one should be, `pitch` where the player looks by themselves
-- (radians, up is positive), `low` how low they are already: 0 standing, 1 lying.
-- Returns by how much the view turns, and how many studs it sinks.
function Kneel.step(self: Kneel, much: number, pitch: number, low: number, dt: number): (number, number)
	local left = dt
	while left > 0 do
		local d = math.min(left, 1 / 120)
		self.speed += (SOON * SOON * (much - self.at) - 2 * SOON * self.speed) * d
		self.at += self.speed * d
		left -= d
	end
	if much == 0 and math.abs(self.at) < 1e-4 and math.abs(self.speed) < 1e-3 then
		self.at, self.speed = 0, 0
	end
	local turn = math.clamp(LOWEST - pitch, -DOWN, 0)
	return turn * self.at, SINKS * (1 - math.clamp(low, 0, 1)) * self.at
end

return Kneel
