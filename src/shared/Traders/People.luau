--!strict
-- The four traders. There is no list of stock: what a trader sells follows
-- from the kind of an item and its price, so a new item is for sale the moment
-- it exists.
export type Trader = {
	id: string,
	name: string,
	role: string,
	line: string, -- what they say when you walk in
	currency: "marks" | "crowns",
	per: number, -- Marks traded for one point of trust; less where goods are cheap
	repairs: boolean?, -- guns and armor, for Marks
	-- By kind (see Traders.kind): the dearest price on the shelf at level 1, 2,
	-- 3 and 4. What costs more than that isn't sold, only found or swapped.
	sells: { [string]: { number } },
	-- By kind: the part of the shop price they pay. `any` is for all the rest.
	buys: { [string]: number },
}

-- Something for things instead of money.
export type Swap = {
	trader: string,
	level: number,
	gives: { id: string, count: number },
	wants: { { id: string, count: number } },
	most: number, -- per restock
}

local People = {}

-- What a trader only sells (or swaps) once a quest is finished: item, quests.
-- One of them is enough, for not every map has every quest. Nothing that a quest
-- before it asks for may be here.
People.quests = {
	quartermaster = {
		grenade_frag = { "qm_loud" },
		-- Rounds that go through armor, one kind of gun after the other.
		ammo_12_flech = { "qm_pump" },
		ammo_9mm_ap = { "qm_sidearm" },
		ammo_45_ap = { "qm_sidearm" },
		ammo_9x21_ap = { "qm_sidearm" },
		ammo_357_ap = { "qm_sidearm" },
		ammo_46_ap = { "qm_quiet" },
		ammo_57_ap = { "qm_quiet" },
		ammo_556_ap = { "qm_far" },
		ammo_545_ap = { "qm_far" },
		ammo_300_ap = { "qm_far" },
		ammo_762x39_ap = { "qm_night" },
		ammo_9x39_ap = { "qm_night" },
		ammo_308_ap = { "qm_bolt" },
		ammo_762x54_ap = { "qm_bolt" },
		ammo_300wm_ap = { "qm_bolt" },
		hp_nvg_m14 = { "qm_night" },
		pack_ruck = { "qm_station", "qm_shift" },
		vest_plate = { "qm_guards", "qm_roadblock" },
		vest_heavy = { "qm_foreman", "qm_bolt" },
	},
	ilse = {
		surgery_kit = { "ilse_theatre" },
		surgery_suture = { "ilse_pain" },
		medkit_ward = { "ilse_pharmacy", "ilse_tally" },
		painkiller_numbra = { "ilse_pain" },
	},
	tinker = {
		field_radio = { "tinker_radio", "tinker_band" },
		-- Who builds for him gets what he keeps under the counter.
		supp_9_slim = { "tinker_order1" },
		supp_12 = { "tinker_order2" },
		supp_556 = { "tinker_order3" },
		supp_545_closed = { "tinker_order3" },
		optic_lpvo_8 = { "tinker_order4" },
		supp_308 = { "tinker_order5" },
		optic_10x_longwatch = { "tinker_order5" },
	},
	broker = {
		key_freight_gate = { "broker_gate" },
		field_radio = { "tinker_radio", "tinker_band" },
		secure_box_m = { "broker_routes", "broker_till" },
		secure_box_l = { "broker_drop", "broker_lookout" },
		case_weapons = { "broker_silver" },
	},
} :: { [string]: { [string]: { string } } }

People.list = {
	{
		id = "quartermaster",
		name = "Quartermaster",
		role = "Guns, ammunition and gear",
		line = "Sign for it, pay for it, bring it back in one piece.",
		per = 2500,
		currency = "marks",
		sells = {
			gun = { 45000, 75000, 120000, 200000 },
			magazine = { 3500, 5000, 9000, 20000 },
			ammo = { 120, 250, 500, 900 },
			box = { 2500, 6000, 12000, 30000 },
			armor = { 30000, 70000, 130000, 220000 },
			worn = { 15000, 40000, 80000, 150000 },
			bag = { 20000, 50000, 90000, 160000 },
			grenade = { 10000, 15000, 30000, 60000 },
			melee = { 8000, 20000, 40000, 80000 },
		},
		buys = {
			gun = 0.5,
			magazine = 0.5,
			ammo = 0.5,
			box = 0.5,
			armor = 0.5,
			worn = 0.45,
			bag = 0.45,
			grenade = 0.5,
			melee = 0.45,
			part = 0.35,
		},
	},
	{
		id = "ilse",
		name = "Doc Ilse",
		role = "Medicine and food",
		line = "Sit down. Where does it hurt, and can you pay?",
		per = 350,
		currency = "marks",
		sells = {
			medical = { 9500, 22000, 48000, 90000 },
			food = { 9000, 20000, 40000, 80000 },
		},
		buys = { medical = 0.5, food = 0.5 },
	},
	{
		id = "tinker",
		name = "Tinker",
		role = "Gun parts, tools and repairs",
		line = "Don't throw that away. I can use that.",
		repairs = true,
		per = 1100,
		currency = "marks",
		sells = {
			part = { 8000, 20000, 45000, 120000 },
			tool = { 8000, 16000, 33000, 50000 },
			quest = { 30000, 30000, 30000, 30000 }, -- cameras and beacons, from the first day
		},
		buys = { part = 0.5, tool = 0.5, quest = 0.5, gun = 0.35 },
	},
	{
		id = "broker",
		name = "The Broker",
		role = "Keys, valuables and swaps, in Crowns",
		line = "I never ask where you got it.",
		per = 1000,
		currency = "crowns",
		sells = {
			money = { 130, 130, 130, 130 },
			key = { 0, 50000, 90000, 200000 },
			case = { 130000, 220000, 450000, 1000000 },
			other = { 30000, 60000, 90000, 200000 },
		},
		buys = { valuable = 0.6, key = 0.5, money = 0.92, any = 0.35 },
	},
} :: { Trader }

-- Every swap costs less than the shop price of what you get, and more than any
-- trader pays for it (tests/traders.spec checks both).
People.swaps = {
	{
		trader = "quartermaster",
		level = 1,
		gives = { id = "mag_ar556_30", count = 3 },
		wants = { { id = "cable_ties", count = 2 } },
		most = 2,
	},
	{
		trader = "quartermaster",
		level = 1,
		gives = { id = "grenade_frag", count = 2 },
		wants = { { id = "bolts_box", count = 3 }, { id = "duct_tape", count = 1 } },
		most = 2,
	},
	{
		trader = "quartermaster",
		level = 2,
		gives = { id = "ar556_sentry", count = 1 },
		wants = { { id = "fuel_canister", count = 1 } },
		most = 1,
	},
	{
		trader = "ilse",
		level = 1,
		gives = { id = "medkit_field", count = 1 },
		wants = { { id = "coffee_can", count = 2 }, { id = "chocolate_bar", count = 2 } },
		most = 2,
	},
	{
		trader = "ilse",
		level = 2,
		gives = { id = "medkit_ward", count = 1 },
		wants = { { id = "gas_analyser", count = 1 }, { id = "pressure_gauge", count = 1 } },
		most = 1,
	},
	{
		trader = "ilse",
		level = 3,
		gives = { id = "surgery_kit", count = 1 },
		wants = {
			{ id = "multitool", count = 1 },
			{ id = "pliers", count = 2 },
			{ id = "brass_lighter", count = 1 },
		},
		most = 1,
	},
	{
		trader = "tinker",
		level = 1,
		gives = { id = "multitool", count = 1 },
		wants = {
			{ id = "pliers", count = 1 },
			{ id = "wrench_adjust", count = 1 },
			{ id = "bolts_box", count = 1 },
		},
		most = 2,
	},
	{
		trader = "tinker",
		level = 2,
		gives = { id = "field_radio", count = 1 },
		wants = { { id = "circuit_board", count = 1 }, { id = "copper_wire", count = 1 } },
		most = 1,
	},
	{
		trader = "tinker",
		level = 2,
		gives = { id = "gas_analyser", count = 1 },
		wants = { { id = "circuit_board", count = 1 }, { id = "pressure_gauge", count = 1 } },
		most = 1,
	},
	{
		trader = "broker",
		level = 1,
		gives = { id = "crowns", count = 420 },
		wants = { { id = "data_drive", count = 1 } },
		most = 3,
	},
	{
		trader = "broker",
		level = 1,
		gives = { id = "key_freight_gate", count = 1 },
		wants = {
			{ id = "silver_coin", count = 1 },
			{ id = "brass_lighter", count = 1 },
			{ id = "tea_tin", count = 1 },
		},
		most = 1,
	},
	{
		trader = "broker",
		level = 2,
		gives = { id = "secure_box_m", count = 1 },
		wants = { { id = "data_drive", count = 1 }, { id = "gold_chain", count = 1 } },
		most = 1,
	},
	{
		trader = "broker",
		level = 3,
		gives = { id = "secure_box_l", count = 1 },
		wants = {
			{ id = "grey_star_medal", count = 1 },
			{ id = "lab_flask", count = 1 },
			{ id = "data_drive", count = 1 },
		},
		most = 1,
	},
	{
		trader = "broker",
		level = 3,
		gives = { id = "grenade_frag", count = 4 },
		wants = { { id = "old_watch", count = 1 }, { id = "tea_tin", count = 1 } },
		most = 2,
	},
} :: { Swap }

return People
