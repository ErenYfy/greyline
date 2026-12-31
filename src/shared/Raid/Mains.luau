--!strict
-- The town's mains. At night the street posts and most hanging lamps are dead
-- until somebody throws the main switch (server/Mains). Then the lamps come on
-- one after another, further and further away from it, and the electric locks
-- let go.
local Mains = {}

Mains.REACH = 8 -- studs from someone's middle to the switch
Mains.LOUD = 320 -- studs at which enemies hear the relays slam in
Mains.BELL = 160 -- and the bell over a door whose lock lets go

local START = 2.2 -- seconds from the lever to the first lamp
local SPEED = 55 -- studs per second it goes through the town
local UNEVEN = 0.9 -- seconds one lamp is later than its neighbour, at most

-- Seconds after the lever until what is this far away has power.
function Mains.after(far: number, roll: number): number
	return START + far / SPEED + UNEVEN * roll
end

-- The five small lamps on the switchboard, one for each part of the town: Area1
-- is the square. Each comes on as the power gets to the middle of its part.
Mains.AREAS = {
	Vector3.new(10, 5, 70), -- square
	Vector3.new(5, 5, -40), -- station
	Vector3.new(105, 5, -20), -- goods yard
	Vector3.new(15, 5, 270), -- main street
	Vector3.new(320, 5, -30), -- miners' flats
}

Mains.FLICKER = 1.3 -- seconds until a lamp burns steadily
local STEPS = {
	{ 0, 0.7 },
	{ 0.07, 0 },
	{ 0.24, 0.35 },
	{ 0.31, 0 },
	{ 0.62, 0.9 },
	{ 0.7, 0.15 },
	{ 0.86, 0.6 },
}

-- How bright a lamp is that got power `since` seconds ago, 1 is as always.
function Mains.flicker(since: number): number
	if since >= Mains.FLICKER then
		return 1
	end
	local now = 0
	for _, step in STEPS do
		if since >= step[1] then
			now = step[2]
		end
	end
	return if since > 0.86 then now + (1 - now) * (since - 0.86) / (Mains.FLICKER - 0.86) else now
end

return Mains
