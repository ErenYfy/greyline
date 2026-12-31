--!strict
-- Dogs somewhere in the town that bark when somebody goes past. Nobody ever
-- sees them, but they never lie: where one barks, someone has just moved.
export type Mover = { at: Vector3, moved: number } -- studs since the last look

local Dogs = {}

Dogs.LOOK = 3 -- seconds between looks
local WOKEN = 9 -- studs in that time; whoever creeps gets past
local NEAR, FAR = 28, 55 -- studs from them to the dog
local SHY = 24 -- studs from anyone, or they'd see that no dog is there
local WET = 0.4 -- so much rain and it stays inside
local BY_DAY = 0.25 -- of the barking at night

-- Seconds before one may bark again. `roll` is 0 to 1.
function Dogs.pause(roll: number, dark: boolean): number
	return (25 + 50 * roll) / (if dark then 1 else BY_DAY)
end

-- Who wakes it: one of those who moved enough, quick ones more likely.
function Dogs.woken(movers: { Mover }, rain: number, roll: number): Mover?
	if rain > WET then
		return nil
	end
	local total = 0
	for _, mover in movers do
		total += math.max(0, mover.moved - WOKEN)
	end
	local left = roll * total
	for _, mover in movers do
		left -= math.max(0, mover.moved - WOKEN)
		if left < 0 then
			return mover
		end
	end
	return nil
end

-- Where the dog is, or nil when it would stand next to somebody. Rolls are 0 to 1.
function Dogs.place(mover: Mover, everyone: { Mover }, turn: number, roll: number): Vector3?
	local angle, far = turn * 2 * math.pi, NEAR + (FAR - NEAR) * roll
	local at = mover.at + Vector3.new(math.cos(angle) * far, 0, math.sin(angle) * far)
	for _, other in everyone do
		if (other.at - at).Magnitude < SHY then
			return nil
		end
	end
	return at
end

local AWAY = 150 -- studs; from here on it's the recording from far off

-- The recordings to look for, best first.
function Dogs.sound(distance: number): (string, string)
	return if distance > AWAY then "night/dog_far" else "night/dog", "ambience/dog"
end

return Dogs
