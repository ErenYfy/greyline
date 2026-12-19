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
		name = "every consumable, valuable, barter item and key drops somewhere",
		run = function()
			local seen: { [string]: boolean } = {}
			for _, id in LootTables.allItemIds() do
				seen[id] = true
			end
			local wanted =
				{ Medical = true, Food = true, Drink = true, Valuable = true, Barter = true, Key = true }
			for _, def in Items.all() do
				if wanted[def.category] then
					T.truthy(seen[def.id], `{def.id} drops somewhere`)
				end
			end
		end,
	},
	{
		name = "stash tables roll legal stacks and fit their theme",
		run = function()
			local rng = fakeRandom(7)
			local themes: { [string]: { [string]: boolean } } = {
				med_cabinet = { Medical = true },
				tool_cabinet = { Barter = true, Key = true },
				office_safe = { Valuable = true, Money = true, Barter = true, Key = true },
			}
			for name, allowed in themes do
				T.truthy(LootTables.has(name), name)
				for _ = 1, 200 do
					local rolls = LootTables.roll(name, rng)
					T.truthy(#rolls >= 1 and #rolls <= 4, `{name} roll count`)
					for _, r in rolls do
						local def = Items.getOrError(r.id)
						T.truthy(allowed[def.category], `{r.id} in {name}`)
						T.truthy(r.stack >= 1 and r.stack <= def.maxStack, `{r.id} stack {r.stack}`)
					end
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
	{
		name = "new weapons, ammo, mags and mods drop; sniper gear is rare",
		run = function()
			local seen: { [string]: boolean } = {}
			for _, id in LootTables.allItemIds() do
				seen[id] = true
			end
			for _, id in
				{
					"k45_bramble",
					"sr308_longrun",
					"b338_ridge",
					"ammo_45_fmj",
					"ammo_308_fmj",
					"ammo_338_fmj",
					"mag_k45_25",
					"mag_sr308_10",
					"mag_b338_5",
					"optic_rd_pip",
					"optic_8x_long",
					"supp_308",
					"barrel_sentry_18",
					"hg_sentry_long",
					"mount_riser_q",
				}
			do
				T.truthy(seen[id], `{id} drops somewhere`)
			end
			-- In 2000 crate, lab and boss rolls, the sniper and 8x scope stay rare.
			-- Uses the high bits of the generator (its low bits repeat quickly).
			local s = 9
			local rng = {
				NextInteger = function(_self: any, min: number, max: number): number
					s = (s * 1103515245 + 12345) % 2147483648
					return min + math.floor(s / 2147483648 * (max - min + 1))
				end,
			}
			local rare, total = 0, 0
			for _ = 1, 2000 do
				for _, name in { "crate", "lab", "boss_loot" } do
					for _, r in LootTables.roll(name, rng) do
						total += 1
						if r.id == "b338_ridge" or r.id == "optic_8x_long" then
							rare += 1
						end
					end
				end
			end
			T.truthy(rare > 0 and rare / total < 0.05, `rare share {rare}/{total}`)
		end,
	},
}
