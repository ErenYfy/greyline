--!strict
-- Which recording the next footfall gets: walking and running have their own,
-- and nobody hears the same one again right away.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Sounds = require(ReplicatedStorage.Shared.Sounds)
local WorldSounds = require(ReplicatedStorage.Shared.WorldSounds)

local Steps = {}

local last: { [string]: { string } } = {} -- the two takes heard before, by name

-- One take for Sfx.at, whether it was recorded at this pace, and which of the
-- names it is. The first one that has recordings counts (WorldSounds.steps).
function Steps.take(names: { string }, speed: number): ({ string }, boolean, string)
	local ground, name, takes, own = names[1], "", {} :: { string }, false
	for _, each in names do
		ground, name = each, `steps/{each}_{WorldSounds.gait(speed)}`
		takes = Sounds.takes(name)
		own = #takes > 0
		if not own then
			takes = Sounds.takes(`steps/{each}`)
		end
		if #takes > 0 then
			break
		end
	end
	if #takes < 4 then
		return takes, own, ground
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
	return { take }, own, ground
end

return Steps
