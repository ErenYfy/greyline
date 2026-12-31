--!strict
-- Armor, chest rigs, plate carriers, backpacks and armbands. A rig or carrier
-- comes with its pouches built in; each pouch is its own small grid.
local Types = require("./Types")

local list: { Types.Def } = {}

type Grid = { w: number, h: number }

local COLOURS = {
	bk = "Black",
	cy = "Coyote",
	rg = "Ranger Green",
	od = "Olive",
	tn = "Tan",
	gy = "Grey",
	sd = "Sand",
	wl = "Woodland",
	vd = "Veldt",
	mg = "Mossgrid",
	ag = "Ashgrid",
}

-- One item per colour. The first colour is the model's own and has no ending
-- in its id: "bk cy" makes carrier_x (black) and carrier_x_cy.
local function add(
	id: string,
	colours: string,
	name: string,
	short: string,
	slot: Types.Slot,
	size: Grid,
	weight: number,
	price: number,
	armor: Types.Armor?,
	grids: { Grid }?,
	trophy: boolean?
)
	for i, colour in string.split(colours, " ") do
		table.insert(list, {
			id = if i == 1 then id else `{id}_{colour}`,
			name = if colour == "" then name else `{COLOURS[colour]} {name}`,
			short = if colour == "" then short else `{short} {string.upper(colour)}`,
			size = size,
			weight = weight,
			price = price,
			stack = 1,
			slots = { slot },
			armor = armor,
			grids = grids,
			trophy = trophy,
		})
	end
end

-- Pouches written as "6 1x2, 2 1x1".
local function pouches(text: string): { Grid }
	local grids = {}
	for count, w, h in string.gmatch(text, "(%d+) (%d+)x(%d+)") do
		for _ = 1, tonumber(count) :: number do
			table.insert(grids, { w = tonumber(w) :: number, h = tonumber(h) :: number })
		end
	end
	return grids
end

local CHEST: { Types.Zone } = { "thorax" }
local TRUNK: { Types.Zone } = { "thorax", "stomach" }
local ARMS: { Types.Zone } = { "thorax", "stomach", "leftArm", "rightArm" }
local FRONT: { Types.Area } = { "front" }
local PLATES: { Types.Area } = { "front", "back" }

-- Without `covers` it goes all the way around.
local function armor(
	class: number,
	durability: number,
	zones: { Types.Zone },
	covers: { Types.Area }?
): Types.Armor
	return { class = class, durability = durability, zones = zones, covers = covers }
end

local M, L, XL = { w = 3, h = 3 }, { w = 3, h = 4 }, { w = 4, h = 4 }
local FLAT, WIDE = { w = 3, h = 2 }, { w = 2, h = 1 }

local function vest(
	id: string,
	colours: string,
	name: string,
	short: string,
	size: Grid,
	weight: number,
	price: number,
	stops: Types.Armor
)
	add(id, colours, name, short, "armor", size, weight, price, stops)
end
vest("armor_undercover", "bk tn", "Undercover Vest", "Hidden", FLAT, 1.4, 12000, armor(1, 30, CHEST, PLATES))
vest("vest_soft", "", "Bastel Concealable Soft Vest", "Soft", FLAT, 2, 24000, armor(2, 40, TRUNK, PLATES))
vest("armor_beat2", "", "Bastel Beat-2 Flak Jacket", "Beat-2", M, 3, 28000, armor(2, 48, TRUNK))
vest("armor_flak9", "od ag mg wl", "Flak-9 Vest", "Flak-9", M, 4, 34000, armor(2, 58, TRUNK))
vest("armor_grimwald_ot2", "wl", "Grimwald OT-2 Vest", "OT-2", M, 5.2, 46000, armor(3, 60, TRUNK))
vest(
	"armor_grimwald_guardian2",
	"",
	"Grimwald Guardian-2 Vest",
	"Guardian-2",
	M,
	3.8,
	52000,
	armor(3, 54, TRUNK)
)
vest("armor_grimwald_k23", "", "Grimwald K-23 Vest", "K-23", M, 7.4, 78000, armor(4, 58, TRUNK, PLATES))
vest("armor_grimwald_k3", "", "Grimwald K-3 Assault Vest", "K-3", M, 6.4, 68000, armor(3, 84, TRUNK))
vest("armor_gatekeeper", "gy ag bk", "Gatekeeper Wrap Vest", "Gate", M, 4.6, 58000, armor(3, 62, TRUNK))
vest("armor_slab", "", "Bastel Slab Plate Vest", "Slab", M, 2.4, 50000, armor(4, 46, CHEST, FRONT))
vest(
	"armor_featherline",
	"tn bk",
	"Featherline Plate Vest",
	"Feather",
	M,
	2.8,
	70000,
	armor(4, 42, CHEST, PLATES)
)
vest("armor_pi4", "rg bk mg", "PI-4 Patrol Vest", "PI4", M, 6.2, 84000, armor(4, 64, TRUNK, PLATES))
vest("vest_plate", "", "Corran Slick Plate Vest", "Slick", FLAT, 4.8, 90000, armor(4, 52, TRUNK, PLATES))
vest("armor_grimwald_iv", "ag", "Grimwald IV Vest", "IV", M, 7.8, 98000, armor(4, 66, TRUNK))
vest("armor_grimwald_k45", "mg", "Grimwald K-45 Armor", "K-45", M, 6.8, 114000, armor(4, 70, TRUNK))
vest("armor_kiln", "sd", "Kiln Ceramic Vest", "Kiln", M, 8.4, 158000, armor(5, 60, TRUNK, PLATES))
vest("armor_pi5s", "", "Bastel PI-5S Plate Vest", "PI-5S", M, 10, 172000, armor(5, 70, TRUNK))
-- What bosses made for themselves: never in a shop.
add(
	"armor_minecart",
	"",
	"Breastplate from Mine Cart 4",
	"Cart 4",
	"armor",
	M,
	14.5,
	185000,
	armor(5, 90, CHEST, PLATES),
	nil,
	true
)
vest("vest_heavy", "", "Bastel Bastion Assault Armor", "Bastion", M, 11.8, 190000, armor(5, 75, ARMS))
vest("armor_rampart", "", "Kordava Rampart Assault Armor", "Rampart", L, 12.8, 320000, armor(6, 85, TRUNK))
vest("armor_citadel", "", "Kordava Citadel Heavy Armor", "Citadel", XL, 17.5, 480000, armor(6, 110, ARMS))

local function rig(
	id: string,
	colours: string,
	name: string,
	short: string,
	size: Grid,
	weight: number,
	price: number,
	space: string
)
	add(id, colours, name, short, "rig", size, weight, price, nil, pouches(space))
end
rig("rig_bandolier", "", "Oakhurne Crossdraw Bandolier", "Bandolier", { w = 2, h = 2 }, 0.4, 7500, "4 1x1")
rig("rig_strap", "od bk cy", "Strap Chest Rig", "Strap", { w = 2, h = 2 }, 0.5, 9000, "2 1x2, 1 1x1")
rig("rig_minnow", "bk cy rg", "Minnow Placard", "Minnow", WIDE, 0.35, 11000, "3 1x2")
rig("rig_grimwald_t56", "od", "Grimwald T-56 Chest Rig", "T-56", FLAT, 0.6, 12000, "3 1x2, 2 1x1")
rig("rig_hollowmere_micro", "vd", "Hollowmere Micro Rig", "Micro", WIDE, 0.4, 14000, "3 1x2, 1 1x1")
rig("rig_grimwald_lifchik", "", "Grimwald Lifchik Chest Rig", "Lifchik", FLAT, 0.7, 16000, "3 1x2, 4 1x1")
rig("rig_miner", "", "Miner's Chest Rig", "Miner", FLAT, 0.7, 13500, "3 1x2, 3 1x1")
rig("rig_recce", "tn bk vd", "Recce Chest Rig", "Recce", FLAT, 0.8, 22000, "4 1x2, 2 1x1")
rig("rig_hollowmere_mk3", "vd", "Hollowmere MK-3 Rig", "MK-3", FLAT, 0.9, 26000, "5 1x2")
rig("rig_hollowmere_recon4", "", "Hollowmere Recon-4 Rig", "Recon-4", FLAT, 0.9, 28000, "4 1x2, 4 1x1")
rig("rig_fieldman", "wl bk od", "Fieldman Chest Rig", "Fieldman", M, 1, 27000, "4 1x2, 2 2x1")
rig("rig_grimwald_harrier", "od", "Grimwald Harrier Harness", "Harrier", M, 1.3, 30000, "4 1x2, 1 2x2")
rig("rig_tactical", "", "Oakhurne Tactical Chest Rig", "Tac rig", M, 1.2, 34000, "5 1x2, 3 1x1")
rig("rig_split6", "rg bk cy vd", "Split-6 Chest Rig", "Split", FLAT, 1.1, 36000, "6 1x2")
rig("rig_brigand", "", "Kordava Brigand Assault Rig", "Brigand", M, 1.6, 48000, "5 1x2, 1 2x2, 1 1x1")
rig("rig_haul4", "cy bk", "Haul-4 Chest Rig", "Haul", M, 1.8, 52000, "4 1x2, 2 2x2")
rig("rig_packmule", "", "Oakhurne Packmule Load Rig", "Packmule", L, 2.2, 64000, "5 1x2, 2 2x2")

-- An armored rig: it goes in the rig slot and is the armor as well.
local function carrier(
	id: string,
	colours: string,
	name: string,
	short: string,
	size: Grid,
	weight: number,
	price: number,
	stops: Types.Armor,
	space: string
)
	add(`carrier_{id}`, colours, name, short, "rig", size, weight, price, stops, pouches(space))
end
carrier(
	"patrolman",
	"",
	"Bastel Patrolman Vest",
	"Patrolman",
	M,
	3.2,
	42000,
	armor(2, 44, TRUNK, PLATES),
	"4 1x2, 4 1x1"
)
carrier(
	"hollowmere_slick",
	"vd bk od tn",
	"Hollowmere Slick Carrier",
	"Slick",
	M,
	2.3,
	52000,
	armor(3, 38, CHEST, PLATES),
	"2 1x2, 2 1x1"
)
carrier(
	"lpv2",
	"tn bk rg vd",
	"LPV-2 Plate Carrier",
	"LPV2",
	M,
	3.4,
	58000,
	armor(3, 40, CHEST, PLATES),
	"4 1x2"
)
carrier(
	"strake_ranger",
	"rg",
	"Strake Ranger Carrier",
	"Ranger",
	M,
	3.8,
	62000,
	armor(3, 50, CHEST, PLATES),
	"4 1x2"
)
carrier(
	"drift3",
	"gy bk cy",
	"Drift-3 Plate Carrier",
	"Drift-3",
	M,
	4,
	70000,
	armor(3, 46, CHEST),
	"4 1x2, 1 2x1"
)
carrier(
	"lowline4",
	"bk cy",
	"Lowline-4 Plate Harness",
	"Lowline",
	M,
	3.6,
	68000,
	armor(4, 50, CHEST, FRONT),
	"3 1x2"
)
carrier("strake_lv", "vd", "Strake LV Carrier", "LV", M, 3.4, 78000, armor(4, 42, CHEST, PLATES), "4 1x2")
carrier(
	"grimwald_jump",
	"vd",
	"Grimwald Jump Carrier",
	"Jump",
	M,
	3.9,
	84000,
	armor(4, 44, CHEST, PLATES),
	"4 1x2, 4 1x1"
)
carrier(
	"hollowmere_lasercut",
	"vd",
	"Hollowmere Lasercut Carrier",
	"Laser",
	M,
	2.8,
	88000,
	armor(4, 44, CHEST, PLATES),
	"4 1x2"
)
carrier(
	"strake_op6",
	"cy",
	"Strake OP-6 Carrier",
	"OP-6",
	M,
	4.2,
	88000,
	armor(4, 45, CHEST, PLATES),
	"4 1x2, 1 2x2"
)
carrier(
	"grimwald_assaulter",
	"vd rg",
	"Grimwald Assaulter Carrier",
	"Assault",
	M,
	4.8,
	96000,
	armor(4, 46, CHEST, PLATES),
	"5 1x2, 1 2x2"
)
carrier(
	"rook",
	"bk cy rg vd",
	"Rook Plate Carrier",
	"Rook",
	M,
	5.8,
	110000,
	armor(4, 52, TRUNK, PLATES),
	"6 1x2"
)
carrier(
	"phalanx",
	"od bk cy",
	"Phalanx Plate Carrier",
	"Phalanx",
	M,
	7,
	128000,
	armor(4, 60, TRUNK),
	"4 1x2, 1 2x2"
)
carrier(
	"trench5",
	"wl rg vd",
	"Trench-5 Split Carrier",
	"Trench",
	M,
	8.4,
	168000,
	armor(5, 62, TRUNK, PLATES),
	"4 1x2"
)
carrier(
	"breacher",
	"bk cy vd",
	"Breacher Assault Carrier",
	"Breacher",
	L,
	9.8,
	210000,
	armor(5, 68, TRUNK),
	"5 1x2, 1 2x2, 1 1x1"
)
carrier(
	"hold6",
	"rg bk",
	"Hold-6 Wrap Vest",
	"Hold",
	L,
	13,
	380000,
	armor(6, 80, TRUNK),
	"5 1x2, 1 2x2, 1 1x1"
)

local function pack(
	id: string,
	colours: string,
	name: string,
	short: string,
	size: Grid,
	weight: number,
	price: number,
	inside: Grid
)
	add(id, colours, name, short, "backpack", size, weight, price, nil, { inside })
end
pack("pack_strake_hydro", "", "Strake Hydration Pack", "Hydro", { w = 2, h = 3 }, 0.6, 8000, { w = 3, h = 3 })
pack(
	"pack_hollowmere_sling",
	"",
	"Hollowmere Sling Bag",
	"Sling",
	{ w = 3, h = 3 },
	0.6,
	9000,
	{ w = 4, h = 3 }
)
pack(
	"pack_miner_sack",
	"",
	"Miner's Canvas Rucksack",
	"Mine sack",
	{ w = 3, h = 4 },
	1.9,
	10000,
	{ w = 4, h = 4 }
)
pack(
	"pack_mole_roll",
	"",
	"Canvas Roll with a Pickaxe",
	"Roll",
	{ w = 3, h = 4 },
	3.4,
	8000,
	{ w = 4, h = 3 }
)
pack("pack_decon", "", "Cordon Spray Tank", "Spray tank", { w = 3, h = 4 }, 6, 7500, { w = 3, h = 2 })
pack("daypack", "od bk vd", "Daypack", "Daypack", { w = 3, h = 4 }, 0.8, 11000, { w = 4, h = 4 })
pack("pack_medic", "cy bk vd", "Medic Assault Bag", "Medic", { w = 3, h = 4 }, 1, 16000, { w = 5, h = 4 })
pack("pack_grimwald_para", "", "Grimwald Para Pack", "Para", { w = 3, h = 4 }, 1.2, 17500, { w = 3, h = 7 })
pack("pack_grimwald_duffel", "", "Grimwald Duffel Bag", "Duffel", XL, 1.6, 18000, { w = 6, h = 4 })
pack("pack_grimwald_medic", "", "Grimwald Medic Pack", "Medic", XL, 1.1, 21000, { w = 6, h = 4 })
pack("pack_patrol", "bk cy rg", "Patrol Pack", "Patrol", XL, 1.5, 23000, { w = 5, h = 5 })
pack(
	"pack_hollowmere_needle",
	"vd bk rg",
	"Hollowmere Needle Pack",
	"Needle",
	{ w = 3, h = 5 },
	1.2,
	26000,
	{ w = 5, h = 5 }
)
pack("pack_grimwald_patrol3", "", "Grimwald Patrol-3 Pack", "Patrol-3", XL, 2, 27000, { w = 4, h = 7 })
pack("pack_grimwald_trizip", "cy", "Grimwald Tri-Zip Pack", "Tri-Zip", XL, 1.4, 30000, { w = 4, h = 7 })
pack(
	"pack_assault",
	"cy bk rg vd",
	"Three-Day Assault Pack",
	"Assault",
	{ w = 4, h = 5 },
	1.6,
	32000,
	{ w = 5, h = 6 }
)
pack("pack_grimwald_tripack", "", "Grimwald Tri-Pocket Pack", "Tri-Pocket", XL, 1.9, 35000, { w = 5, h = 6 })
pack(
	"pack_grimwald_fieldframe",
	"",
	"Grimwald Field Frame",
	"Field frame",
	{ w = 4, h = 5 },
	2.4,
	36000,
	{ w = 4, h = 8 }
)
pack(
	"pack_strake_longgun",
	"cy",
	"Strake Long-Gun Pack",
	"Long gun",
	{ w = 4, h = 5 },
	2.1,
	42000,
	{ w = 5, h = 7 }
)
pack("pack_ruck", "bk od wl", "Field Rucksack", "Ruck", { w = 5, h = 5 }, 2.4, 48000, { w = 6, h = 7 })
pack("pack_grimwald_raid", "", "Grimwald Raid Pack", "Raid", { w = 5, h = 5 }, 2.8, 56000, { w = 5, h = 9 })
pack("pack_grimwald_bergen", "", "Grimwald Bergen", "Bergen", { w = 5, h = 6 }, 3.2, 68000, { w = 6, h = 8 })
-- Heavy and with little room: the air in it is what it's worth.
add(
	"pack_rescue4",
	"",
	"Rescue Set of Mine 4",
	"Rescue 4",
	"backpack",
	{ w = 3, h = 4 },
	9.5,
	96000,
	nil,
	{ { w = 3, h = 3 } },
	true
)

for _, colour in { "blue", "red", "white", "yellow" } do
	local name = string.upper(string.sub(colour, 1, 1)) .. string.sub(colour, 2)
	add(
		`armband_{colour}`,
		"",
		`{name} Armband`,
		`Band {string.upper(string.sub(colour, 1, 2))}`,
		"armband",
		{ w = 1, h = 1 },
		0.02,
		900
	)
end

return list
