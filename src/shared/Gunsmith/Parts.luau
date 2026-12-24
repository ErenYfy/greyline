--!strict
-- Every gun part by id.
local Types = require("./Types")

local files: { { Types.Part } } = {
	require("./Data/Sights"),
	require("./Data/Muzzles"),
	require("./Data/Core"),
	require("./Data/Rails"),
	require("./Data/Holds"),
	require("./Data/Magazines"),
}

local list: { Types.Part } = {}
local byId: { [string]: Types.Part } = {}
for _, file in files do
	for _, part in file do
		assert(byId[part.id] == nil, `part {part.id} is listed twice`)
		byId[part.id] = part
		table.insert(list, part)
	end
end

return {
	list = list,
	get = function(id: string): Types.Part?
		return byId[id]
	end,
}
