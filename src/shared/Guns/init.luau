--!strict
-- Every gun in the game by id.
local Types = require("@self/Types")

export type Gun = Types.Gun
export type Rig = Types.Rig
export type FireMode = Types.FireMode
export type ReloadKind = Types.ReloadKind

local list: { Types.Gun } = {
	require("@self/ar556_sentry"),
}

local byId: { [string]: Types.Gun } = {}
for _, gun in list do
	assert(byId[gun.id] == nil, `gun {gun.id} is listed twice`)
	byId[gun.id] = gun
end

return {
	list = list,
	get = function(id: string): Types.Gun?
		return byId[id]
	end,
}
