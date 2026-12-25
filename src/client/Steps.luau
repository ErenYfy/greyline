--!strict
-- Which recording the next footfall gets: walking and running have their own,
-- and nobody hears the same one again right away.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Sounds = require(ReplicatedStorage.Shared.Sounds)
local WorldSounds = require(ReplicatedStorage.Shared.WorldSounds)

local Steps = {}

local last: { [string]: { string } } = {} -- the two takes heard before, by name

-- One take for Sfx.at, and whether it was recorded at this pace.
function Steps.take(ground: WorldSounds.Ground, speed: number): ({ string }, boolean)
	local name = `steps/{ground}_{WorldSounds.gait(speed)}`
	local takes = Sounds.takes(name)
	local own = #takes > 0
	if not own then
		takes = Sounds.takes(`steps/{ground}`)
	end
	if #takes < 4 then
		return takes, own
	end
	local before = last[name] or {}
	local fresh = {}
	for _, take in takes do
		if not table.find(before, take) then
			table.insert(fresh, take)
		end
	end
	local take = fresh[math.random(#fresh)]
	last[name] = { take, before[1] }
	return { take }, own
end

return Steps
