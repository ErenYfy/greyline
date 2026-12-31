--!strict
-- Finds sounds by the name of their file. A name can have several takes
-- (steps/wood_1, steps/wood_2), so repeats don't sound like a machine.
local Ids = require("@self/Ids")

local Sounds = {}

-- Every take of a sound. Empty when nothing is uploaded, which means silent.
function Sounds.takes(name: string): { string }
	local found: { string } = {}
	if Ids[name] then
		table.insert(found, Ids[name])
	end
	local i = 1
	while Ids[`{name}_{i}`] do
		table.insert(found, Ids[`{name}_{i}`])
		i += 1
	end
	return found
end

-- The first of these that is uploaded, for a sound that still has a stand-in.
function Sounds.either(...: string): { string }
	for _, name in { ... } do
		local takes = Sounds.takes(name)
		if #takes > 0 then
			return takes
		end
	end
	return {}
end

-- Every sound whose name starts like this, to have it here before it's needed.
function Sounds.under(folder: string): { string }
	local found: { string } = {}
	for name, id in Ids :: { [string]: string } do
		if string.sub(name, 1, #folder) == folder then
			table.insert(found, id)
		end
	end
	return found
end

return Sounds
