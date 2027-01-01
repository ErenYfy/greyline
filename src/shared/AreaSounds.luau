--!strict
-- What each part of the map sounds like: a quiet loop of its own on top of the
-- wind and birds, and single sounds now and then somewhere in it. None of them
-- can be taken for steps, a door or a gun. The names are files in
-- sounds/world/parts/ambience.
local Plan = require("./Map/Plan")

local AreaSounds = {}

export type Area = Plan.Sound
type When = "day" | "night"
export type Single = { name: string, when: When? } -- without `when` at any hour

AreaSounds.LOOPS = {
	sawmill = "ambience/sawmill",
	docks = "ambience/docks",
	factory = "ambience/factory",
	rails = "ambience/rails",
	town = "ambience/town",
	radio = "ambience/radio",
} :: { [Area]: string }

AreaSounds.SINGLES = {
	sawmill = {
		{ name = "ambience/creak_wood" },
		{ name = "ambience/creak_wood" },
		{ name = "ambience/chain" },
		{ name = "ambience/crow", when = "day" },
		{ name = "ambience/wings", when = "day" },
	},
	docks = {
		{ name = "ambience/gull", when = "day" },
		{ name = "ambience/gull", when = "day" },
		{ name = "ambience/creak_wood" },
		{ name = "ambience/chain" },
	},
	factory = {
		{ name = "ambience/creak_metal" },
		{ name = "ambience/clank" },
		{ name = "ambience/chain" },
		{ name = "ambience/drip" },
		{ name = "ambience/rat", when = "night" },
	},
	rails = {
		{ name = "ambience/creak_metal" },
		{ name = "ambience/clank" },
		{ name = "ambience/wire" },
		{ name = "ambience/crow", when = "day" },
	},
	town = {
		{ name = "ambience/shutter" },
		{ name = "ambience/dog", when = "night" },
		{ name = "ambience/crow", when = "day" },
		{ name = "ambience/wings", when = "day" },
	},
	radio = {
		{ name = "ambience/static" },
		{ name = "ambience/wire" },
		{ name = "ambience/creak_metal" },
	},
} :: { [Area]: { Single } }

local EDGE = 90 -- studs outside an area until its loop is gone
local OUTSIDE, INSIDE = 0.55, 0.3 -- volume of the loop, inside a building only this
local HALL = 0.6 -- the factory's sound is the one of its halls
local NEAR, FAR = 45, 130 -- studs to a single sound
local WET = 0.4 -- so much rain keeps animals quiet
local ANIMAL = {
	["ambience/crow"] = true,
	["ambience/gull"] = true,
	["ambience/dog"] = true,
	["ambience/wings"] = true,
}

-- How much of each area is heard at a place, 0 to 1. Areas not in it are silent.
function AreaSounds.at(x: number, z: number): { [Area]: number }
	local shares: { [Area]: number } = {}
	for _, pad in Plan.pads do
		local area = pad.sound
		if area then
			local dx = math.max(pad.x0 - x, 0, x - pad.x1)
			local dz = math.max(pad.z0 - z, 0, z - pad.z1)
			local share = 1 - math.sqrt(dx * dx + dz * dz) / EDGE
			if share > (shares[area] or 0) then
				shares[area] = share
			end
		end
	end
	return shares
end

function AreaSounds.volume(area: Area, share: number, indoors: boolean): number
	return share * (if not indoors then OUTSIDE elseif area == "factory" then HALL else INSIDE)
end

-- The area someone is in, or nil out in the woods and fields.
function AreaSounds.main(x: number, z: number): Area?
	local best: Area?, most = nil, 0.5
	for area, share in AreaSounds.at(x, z) do
		if share > most then
			best, most = area, share
		end
	end
	return best
end

-- One of the area's single sounds that fits the hour and the weather. `roll` is
-- 0 to 1. `watched` is where dogs and crows only make a noise because of somebody
-- (shared/Dogs, shared/Crows): there it stays quiet instead.
function AreaSounds.single(area: Area, clock: number, rain: number, roll: number, watched: boolean?): string?
	local light = clock > 6 and clock < 20
	local fits: { string } = {}
	for _, single in AreaSounds.SINGLES[area] do
		local hour = single.when == nil or (single.when == "day") == light
		if hour and not (rain > WET and ANIMAL[single.name]) then
			table.insert(fits, single.name)
		end
	end
	local name = fits[math.min(#fits, math.floor(roll * #fits) + 1)]
	return if watched and ANIMAL[name] then nil else name
end

-- Where it comes from, seen from the listener. Both rolls are 0 to 1.
function AreaSounds.away(turn: number, roll: number): Vector3
	local angle, far = turn * 2 * math.pi, NEAR + (FAR - NEAR) * roll
	return Vector3.new(math.cos(angle) * far, 6, math.sin(angle) * far)
end

-- Seconds until the next one.
function AreaSounds.pause(roll: number): number
	return 14 + 26 * roll
end

return AreaSounds
