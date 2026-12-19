--!strict
local Grid = require("../src/shared/Grid")
local Items = require("../src/shared/Items")
local Keys = require("../src/shared/Keys")
local LootTables = require("../src/shared/LootTables")
local Types = require("../src/shared/Types")
local T = require("./TestKit")

local function key(uid: string, defId: string, usesLeft: number?): Types.ItemInstance
	return { uid = uid, defId = defId, stack = 1, foundInRaid = true, usesLeft = usesLeft }
end

return {
	{
		name = "every lock names a real key with limited uses",
		run = function()
			for id, lock in Keys.all() do
				local def = Items.get(lock.key)
				T.truthy(def ~= nil, `{id} key exists`)
				local d = def :: Types.ItemDef
				T.eq(d.category, "Key", `{id} key category`)
				T.truthy(d.keyUses ~= nil and d.keyUses >= 1, `{id} key uses`)
			end
			T.eq(Keys.get("nope"), nil)
		end,
	},
	{
		name = "new keys drop from loot tables",
		run = function()
			local ids = LootTables.allItemIds()
			for _, id in { "key_factory_lab", "key_yard_office", "key_apartment_3b" } do
				T.truthy(table.find(ids, id) ~= nil, `{id} in loot`)
			end
		end,
	},
	{
		name = "spending uses wears the key out",
		run = function()
			local k = key("k", "key_factory_lab")
			T.eq(Keys.usesLeft(k), 3, "fresh key")
			T.falsy(Keys.spend(k))
			T.eq(Keys.usesLeft(k), 2)
			T.falsy(Keys.spend(k))
			T.truthy(Keys.spend(k), "last use")
			T.eq(Keys.usesLeft(k), 0)
		end,
	},
	{
		name = "non-key items have unlimited uses",
		run = function()
			local b = key("b", "bandage")
			T.eq(Keys.usesLeft(b), nil)
			T.falsy(Keys.spend(b))
		end,
	},
	{
		name = "find prefers the earlier grid and the most worn copy",
		run = function()
			local pockets = Grid.new(4, 1)
			local pack = Grid.new(4, 4)
			Grid.autoPlace(pack, key("fresh", "key_yard_office"))
			local first = Keys.find({ pockets, pack }, "key_yard_office")
			T.eq((first :: Types.ItemInstance).uid, "fresh")
			Grid.autoPlace(pockets, key("worn", "key_yard_office", 1))
			Grid.autoPlace(pockets, key("half", "key_yard_office", 3))
			local found, grid = Keys.find({ pockets, pack }, "key_yard_office")
			T.eq((found :: Types.ItemInstance).uid, "worn")
			T.eq(grid, pockets)
			T.eq(Keys.find({ pockets, pack }, "key_apartment_3b"), nil)
		end,
	},
}
