--!strict
-- What the owner hears when something in the hideout changed.
local Hideout = require("../Hideout")

local Heard = {}

-- Whether a job is being made there, not an errand or a workout.
local function made(now: Hideout.State, before: Hideout.State): boolean
	for room, job in now.jobs do
		if before.jobs[room] == nil and job.took == nil then
			return true
		end
	end
	return false
end

local function more(before: { [string]: any }, now: { [string]: any }): boolean
	for key in now do
		if before[key] == nil then
			return true
		end
	end
	return false
end

-- The sound of what is different now, or nil when nothing was done.
function Heard.changed(before: Hideout.State, now: Hideout.State): string?
	for room, level in now.rooms do
		if level > (before.rooms[room] or 0) then
			return "work/done"
		end
	end
	if more(before.work, now.work) then
		return "work/build"
	elseif made(now, before) then
		return "work/make"
	elseif more(before.jobs, now.jobs) then
		return "menu/confirm"
	elseif now.power.left > before.power.left + 1 then
		return "work/fuel"
	elseif now.power.on ~= before.power.on then
		return "work/switch"
	elseif more(now.jobs, before.jobs) then
		return "work/collect"
	end
	for room, had in before.made do
		if (now.made[room] or 0) < had - 0.5 then
			return "work/collect"
		end
	end
	return nil
end

return Heard
