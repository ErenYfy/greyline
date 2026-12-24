--!strict
-- Looks up where a bullet comes out of what it hit. Server and screens ask the
-- same question and get the same answer.
local Pierce = require("./Pierce")

export type Way = {
	out: RaycastResult, -- the far side, seen from behind
	share: number, -- of its speed that is left
}

local Punch = {}

-- Looked from ever further behind, so the first sheet of something hollow counts
-- by itself.
local BEHIND = { 0.12, 0.35, 0.8, Pierce.DEEP + 0.1 }

-- Nil when the bullet stays in there. `speed` is the share of its muzzle speed.
function Punch.through(hit: RaycastResult, direction: Vector3, penetration: number, speed: number): Way?
	if hit.Instance == workspace.Terrain or Pierce.left(hit.Material.Name, 0, penetration, speed) == nil then
		return nil
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { hit.Instance }
	for _, behind in BEHIND do
		local out = workspace:Raycast(hit.Position + direction * behind, -direction * behind, params)
		if out then
			local share = Pierce.left(hit.Material.Name, behind - out.Distance, penetration, speed)
			return if share then { out = out, share = share } else nil
		end
	end
	return nil
end

return Punch
