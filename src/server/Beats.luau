--!strict
-- When something big happens in this raid (a crate from the sky, a fight
-- between two groups of enemies), so that two of them don't come at once.
-- Seconds into the raid, kept on Workspace: everything on the server adds its own.
local Beats = {}

local NAME = "Beats"

local function list(): { number }
	local all = {}
	local written = workspace:GetAttribute(NAME)
	for word in string.gmatch(if type(written) == "string" then written else "", "%S+") do
		table.insert(all, tonumber(word) or 0)
	end
	return all
end

function Beats.add(at: number)
	local written = workspace:GetAttribute(NAME)
	local new = string.format("%.0f", at)
	workspace:SetAttribute(NAME, if type(written) == "string" then `{written} {new}` else new)
end

-- The first moment from `at` on that is `apart` seconds away from all of them.
function Beats.free(at: number, apart: number): number
	local all = list()
	table.sort(all)
	for _, beat in all do
		if math.abs(beat - at) < apart then
			at = beat + apart
		end
	end
	return at
end

return Beats
