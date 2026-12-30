--!strict
-- Sights that magnify by different amounts: how far they turn, and how much
-- wider the view is while they aren't turned all the way.
local Types = require("./Types")

local Scope = {}

local CLICK = 1.3 -- times as much with every click of the wheel
Scope.QUICK = 9 -- how quickly the view follows, per second

-- What it magnifies after a click of the wheel. One with a lever only knows its
-- two ends.
function Scope.turned(range: Types.Magnifies, now: number, way: number): number
	if range.lever then
		return if way > 0 then range.most else range.least
	end
	local new = math.clamp(now * CLICK ^ way, range.least, range.most)
	-- Close to an end it is there, or the last click would hardly do anything.
	if new > range.most / CLICK ^ 0.5 then
		return range.most
	elseif new < range.least * CLICK ^ 0.5 then
		return range.least
	end
	return new
end

-- The view on the way from one to the other: the same share every moment.
function Scope.follow(shown: number, now: number, dt: number): number
	local new = shown * (now / shown) ^ (1 - math.exp(-dt * Scope.QUICK))
	return if math.abs(new / now - 1) < 0.002 then now else new
end

return Scope
