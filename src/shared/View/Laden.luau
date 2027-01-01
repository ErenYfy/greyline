--!strict
-- What a heavy load does to the hands, 0 to 1 of a full one (Stamina.load). What it
-- does to the legs is in Movement and Stamina, to the head in Heave.
local Laden = {}

local RAISES = 0.3 -- longer to bring the sights up
local TIRES = 0.5 -- faster with them up
local TRAILS = 0.45 -- more gun to swing about: it comes after a turn, and up from a run, later

function Laden.raises(load: number): number
	return 1 + RAISES * load
end

function Laden.tires(load: number): number
	return 1 + TIRES * load
end

function Laden.trails(load: number): number
	return 1 + TRAILS * load
end

return Laden
