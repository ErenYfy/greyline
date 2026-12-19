--!strict
-- Weighted loot tables. Pure module; the random source is passed in so the
-- server owns all rolls and tests can be deterministic.

export type Entry = { id: string, weight: number, min: number?, max: number? }
export type Table = { rolls: { min: number, max: number }, entries: { Entry } }

local tables: { [string]: Table } = {
	-- Loose items on shelves and floors.
	loose = {
		rolls = { min = 1, max = 1 },
		entries = {
			{ id = "bandage", weight = 10 },
			{ id = "energy_bar", weight = 8 },
			{ id = "water_bottle", weight = 6 },
			{ id = "pliers", weight = 8 },
			{ id = "copper_wire", weight = 6 },
			{ id = "ammo_9mm_fmj", weight = 6, min = 8, max = 20 },
			{ id = "ammo_9mm_hp", weight = 3, min = 6, max = 15 },
			{ id = "ammo_556_fmj", weight = 4, min = 10, max = 30 },
			{ id = "ammo_556_sp", weight = 3, min = 8, max = 20 },
			{ id = "mag_p9_15", weight = 3 },
			{ id = "mag_ar_20", weight = 2 },
		},
	},
	-- Generic wooden supply crate.
	crate = {
		rolls = { min = 2, max = 4 },
		entries = {
			{ id = "bandage", weight = 8 },
			{ id = "ration_can", weight = 6 },
			{ id = "water_bottle", weight = 6 },
			{ id = "copper_wire", weight = 6 },
			{ id = "relay_board", weight = 3 },
			{ id = "fuel_canister", weight = 3 },
			{ id = "car_battery", weight = 2 },
			{ id = "ammo_9mm_fmj", weight = 6, min = 15, max = 40 },
			{ id = "ammo_556_fmj", weight = 6, min = 20, max = 60 },
			{ id = "ammo_9mm_hp", weight = 3, min = 10, max = 30 },
			{ id = "ammo_9mm_ap", weight = 1, min = 5, max = 15 },
			{ id = "ammo_556_sp", weight = 3, min = 15, max = 40 },
			{ id = "ammo_556_ap", weight = 1, min = 5, max = 20 },
			{ id = "mag_p9_15", weight = 3 },
			{ id = "mag_p9_21", weight = 1 },
			{ id = "mag_ar_20", weight = 2 },
			{ id = "mag_ar_30", weight = 2 },
			{ id = "p9_warden", weight = 1 },
			{ id = "key_yard_office", weight = 1 },
			{ id = "key_apartment_3b", weight = 1 },
		},
	},
	-- Factory lab benches: rare, valuable.
	lab = {
		rolls = { min = 1, max = 3 },
		entries = {
			{ id = "lab_flask", weight = 5 },
			{ id = "relay_board", weight = 5 },
			{ id = "key_freight_gate", weight = 1 },
			{ id = "ammo_556_ap", weight = 2, min = 10, max = 30 },
			{ id = "mag_ar_30", weight = 1 },
			{ id = "ar556_sentry", weight = 1 },
			{ id = "key_factory_lab", weight = 1 },
		},
	},
}

local LootTables = {}

export type Roll = { id: string, stack: number }

function LootTables.has(name: string): boolean
	return tables[name] ~= nil
end

-- `random` must be a Random-like object with :NextInteger(min, max).
function LootTables.roll(name: string, random: { NextInteger: (any, number, number) -> number }): { Roll }
	local t = tables[name]
	assert(t ~= nil, `unknown loot table {name}`)
	local total = 0
	for _, e in t.entries do
		total += e.weight
	end
	local results: { Roll } = {}
	for _ = 1, random:NextInteger(t.rolls.min, t.rolls.max) do
		local pick = random:NextInteger(1, total)
		for _, e in t.entries do
			pick -= e.weight
			if pick <= 0 then
				local stack = random:NextInteger(e.min or 1, e.max or 1)
				table.insert(results, { id = e.id, stack = stack })
				break
			end
		end
	end
	return results
end

function LootTables.allItemIds(): { string }
	local ids = {}
	for _, t in tables do
		for _, e in t.entries do
			table.insert(ids, e.id)
		end
	end
	return ids
end

return table.freeze(LootTables)
