--!strict
-- Decides what lies where. There is no list to keep up to date: every item with
-- a price can be found. The place decides which sort of thing (a medical shelf
-- has medicine), the price decides how rare it is among its sort. See what comes
-- of it with tools/loot.
local Features = require("../Features")
local GunLoad = require("./GunLoad")
local Gunsmith = require("../Gunsmith")
local Guns = require("../Guns")
local Inventory = require("../Inventory")
local Items = require("../Items")
local Here = require("../Map/Here")
local Roots = require("./Roots")
local Sizes = require("../View/Sizes")
local There = require("../Items/There")
local Types = require("../Items/Types")

type Item = Types.Item
export type Sort =
	"gun"
	| "magazine"
	| "part"
	| "ammo"
	| "armor"
	| "worn"
	| "bag"
	| "medical"
	| "food"
	| "money"
	| "other"

-- Finer than Sort: a kitchen has tea but no keys, a wardrobe hats but no axes.
export type Heap =
	"gun"
	| "magazine"
	| "part"
	| "ammo" -- loose
	| "box" -- ammo in its box
	| "grenade"
	| "blade"
	| "armor"
	| "clothes"
	| "gear" -- headsets, and what goes on a helmet
	| "bag"
	| "medical"
	| "food"
	| "money"
	| "tool"
	| "valuable"
	| "device" -- radios, cameras, beacons
	| "key"
	| "case"
export type Rarity = "common" | "uncommon" | "rare" | "very rare"

export type Place = {
	empty: number, -- chance that there's nothing
	rolls: { number }?, -- containers: fewest and most things inside
	rarity: number, -- 1 is normal; lower finds dear things more often
	sorts: { [Heap]: number },
	also: { [string]: number }?, -- single things that belong there, by id
	least: number?, -- nothing that takes fewer cells
}

local LootRoll = {}

local CLOTHES: { [string]: number } = {
	hat_watchcap = 1.6,
	hat_bandana = 1.4,
	hat_ballcap = 1.2,
	hat_shemagh_wrap = 0.8,
	hat_beret = 0.8,
	hat_patrol = 0.8,
	hat_boonie = 0.6,
	hat_ushanka = 0.5,
	face_hollowmere_neoprene = 0.8,
	face_hollowmere_shemagh = 0.8,
	face_hollowmere_bala = 0.6,
	eyes_ostrin_roamer = 0.5,
}

local LUGGAGE = table.clone(CLOTHES)
LUGGAGE.brass_lighter = 1
LUGGAGE.silver_coin = 0.6
LUGGAGE.tea_tin = 0.6
LUGGAGE.town_map = 0.4
LUGGAGE.old_watch = 0.4
LUGGAGE.pocket_compass = 0.3
LUGGAGE.gold_chain = 0.3

-- Fallen behind, or thrown out by mistake.
local RUBBISH: { [string]: number } = {
	hat_bandana = 0.5,
	cable_ties = 0.6,
	fuse_ceramic = 0.6,
	duct_tape = 0.4,
	copper_wire = 0.4,
	bandage = 0.5,
	circuit_board = 0.25,
	multitool = 0.06,
	silver_coin = 0.08,
	gold_chain = 0.04,
	data_drive = 0.03,
}

-- LootPoint's `Kind` attribute, and what Map/Furniture has in its spaces.
-- The heavy things the hideout asks for: where people worked, not in a chest.
local WORKSHOP: { [string]: number } = {
	car_battery = 0.75,
	electric_motor = 0.42,
	relay_board = 0.35,
	gas_analyser = 0.12,
	copper_wire = 1.2,
	bolts_box = 0.9,
	wrench_adjust = 0.5,
}

local places: { [string]: Place } = {
	shelf = {
		empty = 0.45,
		rarity = 1,
		sorts = {
			food = 5,
			tool = 3.5,
			ammo = 1.4,
			box = 0.6,
			medical = 1,
			magazine = 1,
			money = 1,
			valuable = 0.5,
			grenade = 0.3,
			device = 0.4,
		},
	},
	kitchen = { empty = 0.35, rarity = 1, sorts = { food = 10, tool = 1, blade = 0.3, valuable = 0.3 } },
	medical = {
		empty = 0.35,
		rarity = 0.9,
		sorts = { medical = 10, money = 0.4, device = 0.1 },
		also = { lab_flask = 0.25 },
	},
	tools = {
		empty = 0.4,
		rarity = 1,
		sorts = { tool = 9, box = 0.5, part = 1, blade = 0.5, device = 0.3 },
		also = WORKSHOP,
	},
	clothes = {
		empty = 0.4,
		rarity = 1,
		sorts = { clothes = 7, gear = 0.7, bag = 3, armor = 1, money = 2, key = 0.1 },
	},
	weapon = {
		empty = 0.3,
		rarity = 0.8,
		sorts = {
			ammo = 3.5,
			box = 1.5,
			magazine = 4,
			part = 4,
			gun = 2,
			armor = 1,
			bag = 1,
			gear = 0.5,
			grenade = 0.8,
			blade = 0.3,
		},
	},
	crate = {
		empty = 0.15,
		rolls = { 1, 4 },
		rarity = 0.95,
		sorts = {
			tool = 3.6,
			ammo = 2.8,
			box = 1.2,
			food = 3,
			magazine = 2,
			medical = 2,
			clothes = 0.6,
			blade = 0.4,
			money = 1,
			part = 1,
			gun = 0.4,
			valuable = 0.5,
			grenade = 0.5,
			device = 0.4,
		},
	},
	-- The longest guns and the biggest bags fit into no furniture. They lie in a few
	-- places that are locked, high up or far from cover, and mostly nothing is there.
	longgun = { empty = 0.7, rarity = 0.9, sorts = { gun = 1 }, least = 14 },
	pack = { empty = 0.6, rarity = 1, sorts = { bag = 1 }, least = 16 },
	-- The box and the bag of a medic.
	medbox = { empty = 0.08, rolls = { 1, 3 }, rarity = 0.75, sorts = { medical = 1 } },
	gunbox = {
		empty = 0.05,
		rolls = { 3, 5 },
		rarity = 0.7,
		sorts = {
			ammo = 2,
			box = 2,
			magazine = 4,
			part = 9,
			gun = 5,
			armor = 2.2,
			gear = 1.3,
			grenade = 1,
			blade = 0.3,
		},
	},
	ammobox = {
		empty = 0.08,
		rolls = { 2, 4 },
		rarity = 0.55,
		sorts = { ammo = 4, box = 6, magazine = 1.5, grenade = 1 },
		also = { case_ammo = 0.008 },
	},
	-- What a crew kept on the outside of its tank: for the engine, for the gun, and their own things.
	stowage = {
		empty = 0.06,
		rolls = { 2, 4 },
		rarity = 0.8,
		sorts = {
			tool = 6,
			box = 2.5,
			magazine = 1.5,
			part = 1.5,
			bag = 0.8,
			gear = 0.8,
			medical = 0.8,
			grenade = 0.8,
			food = 0.8,
			device = 0.4,
			gun = 0.25,
		},
		also = { fuel_canister = 2 },
	},
	-- The crate from the plane (Raid/Supply).
	supply = {
		empty = 0,
		rolls = { 4, 7 },
		rarity = 0.7,
		sorts = {
			ammo = 3,
			box = 2,
			magazine = 2,
			part = 3,
			gun = 2.5,
			armor = 2,
			gear = 1,
			bag = 1,
			medical = 4,
			grenade = 1.5,
			tool = 0.5,
			device = 0.5,
			case = 0.05,
		},
	},
	-- What lies in the open, one thing at a time: on a table or a shelf at home,
	table = {
		empty = 0.5,
		rarity = 1,
		sorts = { food = 5, medical = 0.8, money = 1, device = 0.12, key = 0.03 },
		also = {
			brass_lighter = 0.8,
			pliers = 0.4,
			duct_tape = 0.5,
			hat_ballcap = 0.3,
			hat_watchcap = 0.3,
			eyes_ostrin_roamer = 0.2,
			lamp_fuel = 0.3,
			ammobox_9x18 = 0.2,
			ammobox_12 = 0.15,
			old_watch = 0.1,
			pocket_compass = 0.1,
			silver_coin = 0.15,
			melee_k4 = 0.15,
		},
	},
	-- the one table where somebody put down what was dear to them,
	keepsake = {
		empty = 0.35,
		rarity = 1,
		sorts = { money = 2.5, valuable = 0.7 },
		also = {
			brass_lighter = 1.2,
			silver_coin = 1.2,
			old_watch = 1,
			pocket_compass = 0.6,
			gold_chain = 0.6,
			vm9_wren = 0.2,
		},
	},
	-- on a bed or a sofa, thrown there while packing,
	bed = {
		empty = 0.45,
		rarity = 1,
		sorts = { clothes = 5, bag = 2.2, armor = 0.25, medical = 0.6, money = 0.4 },
		also = { water_bottle = 0.5, chocolate_bar = 0.4, brass_lighter = 0.3, vm9_wren = 0.08 },
	},
	-- on the floor of a home, left behind,
	floor = {
		empty = 0.6,
		rarity = 1.1,
		sorts = { bag = 2, clothes = 2, tool = 1.5, food = 2, blade = 0.3 },
		also = { fuel_canister = 0.5, medkit_car = 0.3 },
	},
	-- on a desk or a counter,
	counter = {
		empty = 0.5,
		rarity = 1,
		sorts = { money = 2, food = 1.5, device = 0.8, medical = 0.5, key = 0.08 },
		also = {
			brass_lighter = 0.8,
			cable_ties = 0.5,
			fuse_ceramic = 0.5,
			circuit_board = 0.3,
			pocket_compass = 0.2,
			old_watch = 0.15,
			data_drive = 0.04,
			hat_patrol = 0.3,
		},
	},
	-- and where soldiers slept, ate and kept watch.
	post = {
		empty = 0.45,
		rarity = 0.9,
		sorts = {
			box = 2.6,
			ammo = 0.8,
			magazine = 2.6,
			food = 2.4,
			medical = 1.6,
			grenade = 0.6,
			part = 0.6,
			armor = 0.6,
			gear = 0.4,
			bag = 0.5,
			clothes = 0.8,
			gun = 0.35,
			device = 0.4,
			blade = 0.3,
			money = 0.4,
		},
	},
	-- Behind the doors of a kitchen cupboard, and in its drawers.
	-- What soldiers took from people at a checkpoint: it still lies on their table.
	seized = {
		empty = 0.5,
		rarity = 1,
		sorts = { money = 2.5, device = 2, valuable = 0.8, blade = 0.8, food = 0.8, key = 0.05 },
	},
	pantry = {
		empty = 0.1,
		rolls = { 1, 3 },
		rarity = 0.9,
		sorts = { food = 11 },
		also = { lamp_fuel = 0.4 },
	},
	drawer = {
		empty = 0.35,
		rolls = { 1, 2 },
		rarity = 1,
		sorts = { money = 3, ammo = 0.8, key = 0.1 },
		also = {
			brass_lighter = 2.4,
			duct_tape = 1.6,
			cable_ties = 1.2,
			fuse_ceramic = 1.2,
			bandage = 1.2,
			pliers = 1,
			silver_coin = 0.6,
			multitool = 0.5,
			old_watch = 0.3,
			gold_chain = 0.15,
		},
	},
	-- In a desk, next to the paper.
	office = {
		empty = 0.3,
		rolls = { 1, 2 },
		rarity = 1,
		sorts = { money = 2.5, key = 0.3, device = 0.6 },
		also = {
			brass_lighter = 1.2,
			cable_ties = 1,
			chocolate_bar = 1,
			painkillers = 0.9,
			coffee_can = 0.8,
			fuse_ceramic = 0.6,
			circuit_board = 0.6,
			capacitors = 0.5,
			silver_coin = 0.4,
			pocket_compass = 0.25,
			old_watch = 0.25,
			data_drive = 0.15,
			case_keys = 0.01,
		},
	},
	-- Beside a bed: what helps one sleep, and what one takes off before it.
	bedside = {
		empty = 0.3,
		rolls = { 1, 2 },
		rarity = 1,
		sorts = { money = 2, ammo = 0.5, key = 0.15 },
		also = {
			painkillers = 1.4,
			chocolate_bar = 1.2,
			brass_lighter = 1,
			water_bottle = 0.8,
			bandage = 0.7,
			painkiller_calmex = 0.6,
			eyes_ostrin_roamer = 0.4,
			silver_coin = 0.4,
			old_watch = 0.4,
			gold_chain = 0.2,
			vm9_wren = 0.25,
			hn9_regent = 0.15,
			r357_lantern = 0.1,
			case_money = 0.006,
		},
	},
	till = {
		empty = 0.2,
		rolls = { 2, 3 },
		rarity = 1,
		sorts = { money = 10, key = 0.2 },
		also = { silver_coin = 1, brass_lighter = 0.5, cable_ties = 0.4 },
	},
	bin = {
		empty = 0.55,
		rolls = { 1, 2 },
		rarity = 1.3,
		sorts = { food = 3, ammo = 0.4, key = 0.04 },
		also = RUBBISH,
	},
	-- One pocket of a jacket on its hook.
	jacket = {
		empty = 0.66,
		rolls = { 1, 1 },
		rarity = 1,
		sorts = { money = 5, key = 0.8, clothes = 0.3 },
		also = {
			brass_lighter = 1.6,
			chocolate_bar = 0.8,
			energy_bar = 0.7,
			bandage = 0.7,
			painkillers = 0.6,
			silver_coin = 0.5,
			eyes_ostrin_navigator = 0.4,
			old_watch = 0.3,
			melee_t78 = 0.2,
			multitool = 0.2,
			pocket_compass = 0.15,
			gold_chain = 0.1,
			data_drive = 0.03,
		},
	},
	-- Among folded clothes.
	linen = {
		empty = 0.3,
		rolls = { 1, 2 },
		rarity = 1,
		sorts = { money = 1.5, clothes = 1.5 },
		also = CLOTHES,
	},
	toolbox = {
		empty = 0.15,
		rolls = { 1, 3 },
		rarity = 0.95,
		sorts = { tool = 10, blade = 0.3, part = 1.2 },
		also = { bandage = 0.4, trail_camera = 0.1 },
	},
	tools_chest = {
		empty = 0.12,
		rolls = { 1, 4 },
		rarity = 0.95,
		sorts = {
			tool = 9,
			ammo = 2,
			box = 1,
			magazine = 1,
			medical = 1.5,
			part = 1.6,
			food = 1,
			blade = 0.3,
			device = 0.2,
		},
		also = WORKSHOP,
	},
	-- A long chest has room for a gun or a bag.
	trunk = {
		empty = 0.12,
		rolls = { 2, 4 },
		rarity = 0.85,
		sorts = {
			ammo = 2.6,
			box = 1.4,
			magazine = 3,
			part = 4,
			gun = 1,
			armor = 1.8,
			bag = 1.8,
			medical = 1.5,
			clothes = 0.6,
			gear = 0.9,
			blade = 0.4,
			grenade = 0.5,
			tool = 1.6,
			case = 0.02,
		},
	},
	parlour = {
		empty = 0.4,
		rolls = { 1, 2 },
		rarity = 1,
		sorts = { money = 2, food = 1.5 },
		also = {
			tea_tin = 2.2,
			brass_lighter = 1.2,
			silver_coin = 0.8,
			old_watch = 0.4,
			pocket_compass = 0.3,
			field_camera = 0.3,
			gold_chain = 0.2,
			grey_star_medal = 0.03,
			painkillers = 0.6,
		},
	},
	oven = {
		empty = 0.6,
		rolls = { 1, 1 },
		rarity = 1,
		sorts = {},
		also = { ration_can = 2, stew_can = 2, coffee_can = 1, tea_tin = 1 },
	},
	-- What somebody took along who had to leave.
	luggage = {
		empty = 0.35,
		rolls = { 1, 2 },
		rarity = 1,
		sorts = { money = 3, clothes = 1, food = 1.5, medical = 1.2, key = 0.1 },
		also = LUGGAGE,
	},
	safe = {
		empty = 0.2,
		rolls = { 1, 3 },
		rarity = 0.55,
		sorts = { valuable = 6, money = 6, case = 0.2, key = 0.4, box = 0.5 },
		also = { data_drive = 0.5, hn57_wisp = 0.2, c50_monarch = 0.2 },
	},
	-- Somebody's hoard under a floor or behind a wall.
	stash = {
		empty = 0.06,
		rolls = { 3, 5 },
		rarity = 0.75,
		sorts = {
			medical = 2.5,
			food = 2,
			tool = 2,
			valuable = 1.6,
			money = 1.5,
			ammo = 1.4,
			box = 1.4,
			magazine = 1.4,
			part = 2,
			grenade = 0.8,
			gun = 0.7,
			bag = 0.6,
			blade = 0.4,
			gear = 0.9,
			armor = 0.7,
			device = 0.3,
			key = 0.15,
			case = 0.1,
		},
	},
}
LootRoll.places = places

function LootRoll.sort(def: Types.Def): Sort
	if def.gun then
		return "gun"
	elseif def.magazine then
		return "magazine"
	elseif def.part then
		return "part"
	elseif def.ammo or def.pack then
		return "ammo"
	elseif def.medical then
		return "medical"
	elseif def.food then
		return "food"
	elseif def.money then
		return "money"
	elseif def.armor then
		return "armor"
	elseif def.grids then
		return "bag"
	elseif #def.slots > 0 then
		return "worn"
	end
	return "other"
end

-- Where a price says the wrong thing.
local HEAPS: { [string]: Heap } = {
	tea_tin = "food",
	lamp_fuel = "tool",
	field_radio = "device",
	signal_beacon = "device",
	trail_camera = "device",
	field_camera = "device",
}
local RARITIES: { [string]: Rarity } = { crowns = "uncommon" }

function LootRoll.heap(def: Types.Def): Heap
	local sort = LootRoll.sort(def)
	if HEAPS[def.id] then
		return HEAPS[def.id]
	elseif def.keeps then
		return "case"
	elseif def.key then
		return "key"
	elseif def.grenade then
		return "grenade"
	elseif def.melee then
		return "blade"
	elseif def.pack then
		return "box"
	elseif sort == "other" then
		return if def.goods == "valuable" then "valuable" else "tool"
	elseif sort == "worn" or sort == "armor" then
		for _, slot in def.slots do
			if slot == "helmet" or slot == "armor" or slot == "rig" then
				return if sort == "worn" then "clothes" else "armor"
			elseif slot == "face" or slot == "eyes" or slot == "armband" then
				return "clothes"
			end
		end
		return "gear"
	end
	return sort :: Heap
end

-- Up to which price something is common, uncommon and rare among its own: 20000
-- is little for armor and much for a can.
local PRICES: { [Heap]: { number } } = {
	gun = { 10000, 25000, 45000 },
	magazine = { 2800, 4000, 8000 },
	part = { 5000, 11000, 24000 },
	ammo = { 115, 230, 450 },
	box = { 2500, 4500, 6000 },
	grenade = { 7000, 10000, 20000 },
	blade = { 9000, 20000, 40000 },
	armor = { 20000, 55000, 100000 },
	clothes = { 2500, 4500, 9000 },
	gear = { 10000, 30000, 60000 },
	bag = { 12000, 27000, 45000 },
	medical = { 7000, 14000, 30000 },
	food = { 6000, 8000, 12000 },
	money = { 1000, 1000, 1000 },
	tool = { 7000, 16000, 60000 },
	valuable = { 9000, 26000, 60000 },
	device = { 10000, 15000, 50000 },
	key = { 20000, 40000, 65000 },
	case = { 0, 0, 130000 },
}
local WEIGHTS: { [Rarity]: number } = { common = 100, uncommon = 35, rare = 11, ["very rare"] = 3.5 }
local RARER = 0.5 -- how much rarer still the dearest of the very rare are
-- Of these there are so many that each is hard to find anyway: here a dear one is
-- closer to a cheap one. 1 is as for everything else.
local FLATTER: { [Heap]: number } =
	{ part = 0.4, armor = 0.45, gear = 0.5, clothes = 0.6, bag = 0.6, case = 0.6, gun = 0.7, magazine = 0.7 }

function LootRoll.rarity(def: Types.Def): Rarity
	local prices = PRICES[LootRoll.heap(def)]
	if RARITIES[def.id] then
		return RARITIES[def.id]
	elseif def.price <= prices[1] then
		return "common"
	elseif def.price <= prices[2] then
		return "uncommon"
	end
	return if def.price <= prices[3] then "rare" else "very rare"
end

-- How much of everything of its heap this is.
local function share(def: Types.Def, heap: Heap): number
	local weight = WEIGHTS[LootRoll.rarity(def)]
	return (weight * math.min(1, PRICES[heap][3] / def.price) ^ RARER) ^ (FLATTER[heap] or 1)
end

local byHeap: { [Heap]: { Types.Def } }? = nil
local doors: { [string]: boolean }? = nil -- LootRoll.keys

-- False for a key to a door that this map doesn't have.
function LootRoll.fits(def: Types.Def): boolean
	return def.key == nil or doors == nil or doors[def.id] == true
end

local function sorted(): { [Heap]: { Types.Def } }
	if byHeap then
		return byHeap
	end
	local made: { [Heap]: { Types.Def } } = {}
	for _, def in Items.list do
		if def.price > 0 and not def.trophy and There.is(def) and LootRoll.fits(def) then
			local heap = LootRoll.heap(def)
			made[heap] = made[heap] or {}
			table.insert(made[heap], def)
		end
	end
	byHeap = made
	return made
end

type Choice = { def: Types.Def, chance: number }
export type Room = { w: number, h: number }

local ANY: Room = { w = 100, h = 100 }
local TURN = 0.13 -- things lie up to this far from straight (client/Lying)
local madeFor: string? = nil -- what the map and the quests were when this was worked out
local chosen: { [Place]: { [string]: { Choice } } } = setmetatable({}, { __mode = "k" }) :: any

-- Which keys fit something on this map, by id: no others are found on it. nil is
-- all of them.
function LootRoll.keys(fit: { [string]: boolean }?)
	doors, byHeap = fit, nil
	table.clear(chosen)
end

-- Everything that can turn up in one go, always in the same order, so one seed
-- always gives the same loot. What is too big for the room isn't looked for there.
-- `space` is for what lies in the open: how long, high and wide in studs.
local function choices(place: Place, room: Room, space: Vector3?): { Choice }
	local state = `{Here.version} {Features.quests}`
	if state ~= madeFor then
		madeFor, byHeap = state, nil
		table.clear(chosen)
	end
	local known = chosen[place] or {}
	chosen[place] = known
	local key = `{room.w}x{room.h} {space or ""}`
	if known[key] then
		return known[key]
	end
	local function fits(def: Types.Def): boolean
		local w, h = def.size.w, def.size.h
		if w * h < (place.least or 0) then
			return false
		end
		if space then
			local size = Sizes[def.id]
			if size == nil or size[2] > space.Y or def.slots[1] == "armband" then
				return false -- (an armband without an arm is a strange ring)
			end
			local long, wide = size[1], size[3]
			return long + wide * TURN <= space.X and wide + long * TURN <= space.Z
		end
		return w <= room.w and h <= room.h or h <= room.w and w <= room.h
	end
	local list: { Choice }, total = {}, 0
	local heaps: { Heap } = {}
	for heap in place.sorts do
		table.insert(heaps, heap)
	end
	table.sort(heaps)
	for _, heap in heaps do
		local all, first = 0, #list + 1
		for _, def in sorted()[heap] or {} do
			if fits(def) then
				local weight = share(def, heap) ^ place.rarity
				all += weight
				table.insert(list, { def = def, chance = weight })
			end
		end
		for i = first, #list do
			list[i].chance *= place.sorts[heap] / all
		end
		total += if all > 0 then place.sorts[heap] else 0
	end
	local names: { string } = {}
	for id in place.also or {} do
		table.insert(names, id)
	end
	table.sort(names)
	for _, id in names do
		local def, weight = Items.get(id), (place.also :: { [string]: number })[id]
		if def and There.is(def) and fits(def) then
			total += weight
			table.insert(list, { def = def, chance = weight })
		end
	end
	if space then
		-- A spot with much room is rather for something big.
		total = 0
		for _, choice in list do
			choice.chance *= 0.3 + Sizes[choice.def.id][1] / space.X
			total += choice.chance
		end
	end
	for _, choice in list do
		choice.chance /= total
	end
	known[key] = list
	return list
end

-- How likely each thing is, by id, each time something is looked for there.
function LootRoll.chances(place: Place, room: Room?): { [string]: number }
	local chances: { [string]: number } = {}
	for _, choice in choices(place, room or ANY) do
		chances[choice.def.id] = (chances[choice.def.id] or 0) + choice.chance
	end
	return chances
end

export type Random = () -> number -- 0 up to 1

local function between(low: number, high: number, random: Random): number
	return math.min(high, low + math.floor(random() * (high - low + 1)))
end

-- The commonest round that fits, so a found gun is never a surprise full of
-- the best ammo.
function LootRoll.roundFor(caliber: string): Types.Def?
	local cheapest: Types.Def? = nil
	for _, def in Items.list do
		if def.ammo and def.ammo.caliber == caliber and (cheapest == nil or def.price < cheapest.price) then
			cheapest = def
		end
	end
	return cheapest
end

-- The cheapest magazine of the size a gun comes with.
function LootRoll.magazineFor(gunId: string): Types.Def?
	local gun = Guns.get(gunId)
	local best: Types.Def? = nil
	for _, def in Items.list do
		local mag = def.magazine
		if gun and mag and mag.size == gun.magSize and table.find(mag.fits, gunId) then
			if best == nil or def.price < best.price then
				best = def
			end
		end
	end
	return best
end

local function fillMagazine(item: Item, def: Types.Def, random: Random)
	local magazine = def.magazine :: { caliber: string, size: number, fits: { string } }
	local round = LootRoll.roundFor(magazine.caliber)
	if round then
		item.rounds = table.create(between(0, magazine.size, random), round.id)
	end
end

-- One found item of this sort.
function LootRoll.make(def: Types.Def, newUid: Inventory.NewUid, random: Random): Item
	local item = Inventory.new(def.id, newUid())
	item.found = true
	if def.ammo then
		item.count = between(math.ceil(def.stack / 6), math.ceil(def.stack / 2), random)
	elseif def.money then
		-- Mostly pocket money, now and then a thick roll.
		item.count = math.ceil(100 * between(2, 2 + math.floor(78 * random() ^ 2), random) / def.price)
	elseif def.magazine then
		fillMagazine(item, def, random)
	elseif def.gun then
		item.durability = math.ceil(100 * (0.4 + 0.6 * random()))
		Gunsmith.factory(item, newUid)
		local other = LootRoll.magazineFor(def.id)
		local round = if def.holds then LootRoll.roundFor(def.holds.caliber) else nil
		if round then
			GunLoad.fill(item, round.id, random())
		elseif other then
			local mag = Inventory.new(other.id, newUid())
			fillMagazine(mag, other, random)
			local parts: { [string]: Item } = item.parts or {}
			parts.magazine = mag
			item.parts = parts
		end
		Inventory.walk(item, function(part)
			part.found = true
			return false
		end)
	end
	if def.armor then
		item.durability = math.ceil(def.armor.durability * (0.45 + 0.55 * random()))
	end
	return item
end

-- `room` is the space it has to go into, in cells or in studs.
function LootRoll.one(
	place: Place,
	newUid: Inventory.NewUid,
	random: Random,
	room: Room?,
	space: Vector3?
): Item?
	local list = choices(place, room or ANY, space)
	local left = random()
	for i, choice in list do
		left -= choice.chance
		if left < 0 or i == #list then
			return LootRoll.make(choice.def, newUid, random)
		end
	end
	return nil
end

-- What lies in one space, the biggest first, so that it gets in at all.
local function some(place: Place, room: Room, newUid: Inventory.NewUid, random: Random): { Item }
	local items: { Item } = {}
	if random() < place.empty then
		return items
	end
	local rolls = place.rolls or { 1, 1 }
	for _ = 1, between(rolls[1], rolls[2], random) do
		local item = LootRoll.one(place, newUid, random, room)
		if item then
			table.insert(items, item)
		end
	end
	local order: { [Item]: number } = {}
	for i, item in items do
		local w, h = Inventory.size(item, false)
		order[item] = i - 100 * w * h
	end
	table.sort(items, function(a: Item, b: Item): boolean
		return order[a] < order[b]
	end)
	return items
end

-- What is at a loot point this raid: a loose item, a container with things in
-- it, or nothing. A loose thing never sticks out of its `space`.
function LootRoll.at(kind: string, newUid: Inventory.NewUid, random: Random, space: Vector3?): Item?
	local place = places[kind] or places.shelf
	if place.rolls == nil then
		return if random() < place.empty then nil else LootRoll.one(place, newUid, random, nil, space)
	end
	-- An empty container is still there to be searched.
	local crate = Inventory.new("@crate", newUid())
	for _, item in some(place, Roots["@crate"].grids[1], newUid, random) do
		Inventory.add(crate, item) -- what doesn't fit was never there
	end
	return crate
end

-- Puts an item into one grid, somewhere it fits, turned if it has to be.
local function strew(root: Item, grid: number, item: Item, random: Random)
	local shape = Roots[root.id].grids[grid]
	local from = math.floor(random() * shape.w * shape.h)
	for _, turned in { false, true } do
		for i = 0, shape.w * shape.h - 1 do
			local cell = (from + i) % (shape.w * shape.h)
			local target =
				{ holder = root.uid, grid = grid, x = cell % shape.w, y = cell // shape.w, turned = turned }
			if Inventory.put(root, item, target) == nil then
				return
			end
		end
	end
end

-- Furniture with several spaces, each with its own sort of things.
function LootRoll.furniture(id: string, kinds: { string }, newUid: Inventory.NewUid, random: Random): Item
	local root = Inventory.new(id, newUid())
	for grid, kind in kinds do
		for _, item in some(places[kind], Roots[id].grids[grid], newUid, random) do
			strew(root, grid, item, random)
		end
	end
	return root
end

return LootRoll
