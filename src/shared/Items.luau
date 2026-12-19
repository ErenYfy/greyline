--!strict
-- Item definitions. Single source of truth for sizes, prices and stacking.
-- Pure module. Names are original to Greyline.

local Types = require("./Types")

type ItemDef = Types.ItemDef

local defs: { ItemDef } = {
	-- Weapons
	{
		id = "p9_warden",
		name = "P9 Warden 9mm pistol",
		shortName = "P9",
		category = "Weapon",
		slot = "holster",
		width = 2,
		height = 1,
		weight = 0.8,
		basePrice = 18_000,
		maxStack = 1,
	},
	{
		id = "ar556_sentry",
		name = "AR-556 Sentry rifle",
		shortName = "Sentry",
		category = "Weapon",
		slot = "primary",
		width = 5,
		height = 2,
		weight = 3.2,
		basePrice = 62_000,
		maxStack = 1,
	},
	-- Ammo
	{
		id = "ammo_9mm_fmj",
		name = "9mm FMJ round",
		shortName = "9 FMJ",
		category = "Ammo",
		width = 1,
		height = 1,
		weight = 0.008,
		basePrice = 90,
		maxStack = 60,
	},
	{
		id = "ammo_556_fmj",
		name = "5.56mm FMJ round",
		shortName = "556 FMJ",
		category = "Ammo",
		width = 1,
		height = 1,
		weight = 0.012,
		basePrice = 180,
		maxStack = 60,
	},
	-- Medical, food, drink
	{
		id = "bandage",
		name = "Field bandage",
		shortName = "Bandage",
		category = "Medical",
		width = 1,
		height = 1,
		weight = 0.05,
		basePrice = 2_500,
		maxStack = 1,
	},
	{
		id = "ration_can",
		name = "Canned ration",
		shortName = "Ration",
		category = "Food",
		width = 1,
		height = 1,
		weight = 0.4,
		basePrice = 6_000,
		maxStack = 1,
	},
	{
		id = "water_bottle",
		name = "Bottle of water",
		shortName = "Water",
		category = "Drink",
		width = 1,
		height = 2,
		weight = 0.6,
		basePrice = 7_000,
		maxStack = 1,
	},
	-- Containers and gear
	{
		id = "secure_box_s",
		name = "Small secure box",
		shortName = "Secure",
		category = "Container",
		width = 2,
		height = 2,
		weight = 0.5,
		basePrice = 0,
		maxStack = 1,
		gridWidth = 2,
		gridHeight = 2,
	},
	{
		id = "daypack",
		name = "Canvas daypack",
		shortName = "Daypack",
		category = "Backpack",
		width = 4,
		height = 4,
		weight = 0.9,
		basePrice = 14_000,
		maxStack = 1,
		gridWidth = 4,
		gridHeight = 5,
	},
	-- Barter and keys
	{
		id = "copper_wire",
		name = "Spool of copper wire",
		shortName = "Wire",
		category = "Barter",
		width = 1,
		height = 1,
		weight = 0.3,
		basePrice = 9_000,
		maxStack = 1,
	},
	{
		id = "relay_board",
		name = "Industrial relay board",
		shortName = "Relay",
		category = "Barter",
		width = 2,
		height = 1,
		weight = 0.4,
		basePrice = 32_000,
		maxStack = 1,
	},
	{
		id = "key_freight_gate",
		name = "Freight gate key",
		shortName = "Gate key",
		category = "Key",
		width = 1,
		height = 1,
		weight = 0.05,
		basePrice = 40_000,
		maxStack = 1,
	},
	{
		id = "marks",
		name = "Marks (cash)",
		shortName = "Marks",
		category = "Money",
		width = 1,
		height = 1,
		weight = 0,
		basePrice = 1,
		maxStack = 500_000,
	},
	{
		id = "pliers",
		name = "Rusty pliers",
		shortName = "Pliers",
		category = "Barter",
		width = 1,
		height = 1,
		weight = 0.3,
		basePrice = 4_000,
		maxStack = 1,
	},
	{
		id = "car_battery",
		name = "Truck battery",
		shortName = "Battery",
		category = "Barter",
		width = 2,
		height = 2,
		weight = 12,
		basePrice = 48_000,
		maxStack = 1,
	},
	{
		id = "fuel_canister",
		name = "Fuel canister",
		shortName = "Fuel",
		category = "Barter",
		width = 2,
		height = 3,
		weight = 9,
		basePrice = 36_000,
		maxStack = 1,
	},
	{
		id = "lab_flask",
		name = "Sealed lab flask",
		shortName = "Flask",
		category = "Barter",
		width = 1,
		height = 2,
		weight = 0.5,
		basePrice = 75_000,
		maxStack = 1,
	},
	{
		id = "energy_bar",
		name = "Energy bar",
		shortName = "Bar",
		category = "Food",
		width = 1,
		height = 1,
		weight = 0.1,
		basePrice = 3_500,
		maxStack = 1,
	},
}

local byId: { [string]: ItemDef } = {}
for _, def in defs do
	local id = def.id
	if byId[id] ~= nil then
		error(`duplicate item id {id}`)
	end
	assert(def.width >= 1 and def.height >= 1, `bad size for {def.id}`)
	assert(def.maxStack >= 1, `bad maxStack for {def.id}`)
	byId[id] = def
	-- Freeze after storing: the checker narrows a frozen table to a read-only type.
	table.freeze(def)
end

local Items = {}

function Items.get(id: string): ItemDef?
	return byId[id]
end

function Items.getOrError(id: string): ItemDef
	local def = byId[id]
	if def == nil then
		error(`unknown item id {id}`)
	end
	return def
end

function Items.all(): { ItemDef }
	return table.clone(defs)
end

return table.freeze(Items)
