--!strict
-- Every item in the game by id. Each file next to this one returns a list.
local Types = require("@self/Types")

export type Def = Types.Def
export type Item = Types.Item
export type Slot = Types.Slot
export type Zone = Types.Zone

local files: { { Types.Def } } = {
	require("@self/Guns"),
}

local list: { Types.Def } = {}
local byId: { [string]: Types.Def } = {}
for _, file in files do
	for _, def in file do
		assert(byId[def.id] == nil, `item {def.id} is listed twice`)
		byId[def.id] = def
		table.insert(list, def)
	end
end

return {
	list = list,
	get = function(id: string): Types.Def?
		return byId[id]
	end,
}
