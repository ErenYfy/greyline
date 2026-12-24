--!strict
-- Secure containers: what is inside comes home, however the raid ends. They
-- have no price, so they are never loot, for sale or insured. The bigger ones
-- come from the Broker (Traders/People).
--
-- Storage cases make room in the stash: each takes less space than it holds, but
-- only for one sort of thing. Filled ones stay home, or they would be bigger
-- backpacks; only the key case comes along.
local Types = require("./Types")

local function case(id: string, name: string, w: number, h: number, weight: number): Types.Def
	return {
		id = id,
		name = name,
		short = "Secure",
		size = { w = w, h = h },
		weight = weight,
		price = 0,
		stack = 1,
		slots = { "secure" },
		grids = { { w = w, h = h } },
	}
end

local function storage(
	id: string,
	name: string,
	short: string,
	size: { w: number, h: number },
	inside: { w: number, h: number },
	keeps: { string },
	weight: number,
	price: number,
	carry: boolean?
): Types.Def
	return {
		id = id,
		name = name,
		short = short,
		size = size,
		weight = weight,
		price = price,
		stack = 1,
		slots = {},
		grids = { inside },
		keeps = keeps,
		carry = carry,
	}
end

return {
	case("secure_box_s", "Small secure container", 2, 2, 0.6),
	case("secure_box_m", "Medium secure container", 3, 2, 0.9),
	case("secure_box_l", "Large secure container", 3, 3, 1.3),
	storage("case_keys", "Key case", "Keys", { w = 1, h = 1 }, { w = 4, h = 4 }, { "key" }, 0.4, 95000, true),
	storage(
		"case_money",
		"Cash box",
		"Cash",
		{ w = 2, h = 2 },
		{ w = 6, h = 4 },
		{ "money", "valuable" },
		2.2,
		120000
	),
	storage(
		"case_grenades",
		"Grenade crate",
		"Grenades",
		{ w = 3, h = 2 },
		{ w = 8, h = 5 },
		{ "grenade" },
		5,
		130000
	),
	storage(
		"case_ammo",
		"Ammunition case",
		"Ammo",
		{ w = 2, h = 2 },
		{ w = 7, h = 7 },
		{ "ammo", "pack" },
		2.4,
		190000
	),
	storage(
		"case_medical",
		"Medical case",
		"Medical",
		{ w = 3, h = 2 },
		{ w = 7, h = 7 },
		{ "medical" },
		3,
		210000
	),
	storage(
		"case_mags",
		"Magazine case",
		"Magazines",
		{ w = 3, h = 2 },
		{ w = 8, h = 7 },
		{ "magazine" },
		3,
		220000
	),
	storage(
		"case_weapons",
		"Long gun case",
		"Guns",
		{ w = 5, h = 2 },
		{ w = 10, h = 6 },
		{ "gun" },
		6,
		420000
	),
	storage("case_items", "Item case", "Items", { w = 4, h = 3 }, { w = 10, h = 8 }, { "any" }, 7, 900000),
}
