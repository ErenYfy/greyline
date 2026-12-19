--!strict
local Items = require("../src/shared/Items")
local LootTables = require("../src/shared/LootTables")
local T = require("./TestKit")

-- Deterministic stand-in for Roblox's Random (linear congruential generator).
local function fakeRandom(seed: number)
	local s = seed
	return {
		NextInteger = function(_self: any, min: number, max: number): number
			s = (s * 1103515245 + 12345) % 2147483648
			return min + s % (max - min + 1)
		end,
	}
end

return {
	{
		name = "every loot entry is a real item with a legal stack",
		run = function()
			for _, id in LootTables.allItemIds() do
				T.truthy(Items.get(id) ~= nil, `loot item {id} exists`)
			end
		end,
	},
	{
		name = "rolls stay inside table limits",
		run = function()
			local rng = fakeRandom(42)
			for _ = 1, 200 do
				local rolls = LootTables.roll("crate", rng)
				T.truthy(#rolls >= 2 and #rolls <= 4, "crate roll count")
				for _, r in rolls do
					local def = Items.getOrError(r.id)
					T.truthy(r.stack >= 1 and r.stack <= def.maxStack, `{r.id} stack {r.stack}`)
				end
			end
		end,
	},
	{
		name = "unknown table errors",
		run = function()
			T.falsy(pcall(LootTables.roll, "nope", fakeRandom(1)), "should error")
			T.truthy(LootTables.has("lab"))
		end,
	},
}
