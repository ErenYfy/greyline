--!strict
-- How brightly somebody is lit, for the eyes of enemies: the sky, less of it
-- under a roof, or a lamp that is still whole. 0 is pitch dark, 1 daylight.
local Glow = {}

local INDOORS = 0.5 -- share of the daylight that comes in through windows
local LAMP = 0.85 -- right under one
local FULL = 0.6 -- brightness of a lamp that is as good as it gets

function Glow.sky(daylight: number, roofed: boolean): number
	return if roofed then daylight * INDOORS else daylight
end

-- What a lamp gives at a place. `cone` is how wide one that shines down does,
-- in degrees; others shine all round.
function Glow.lamp(offset: Vector3, range: number, bright: number, cone: number?): number
	local away = offset.Magnitude
	if away >= range then
		return 0
	elseif cone and away > 0.1 then
		local off = math.deg(math.acos(math.clamp(-offset.Y / away, -1, 1)))
		if off > cone / 2 then
			return 0
		end
	end
	return LAMP * math.min(1, bright / FULL) * (1 - away / range)
end

return Glow
