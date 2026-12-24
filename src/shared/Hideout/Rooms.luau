--!strict
-- The rooms of the hideout and what can be made in them. Never change an `id`:
-- it is in people's saves.

export type Need = { id: string, count: number }

-- What it takes to get to a level.
export type Step = {
	time: number, -- seconds
	marks: number,
	goods: { Need },
	rooms: { [string]: number }?, -- other rooms that have to be there first
	gives: string, -- what the level brings, in one line
}

export type Room = {
	id: string,
	name: string,
	about: string,
	steps: { Step }, -- to level 1, 2, 3
	-- Rooms that make something by themselves while the power is on, by level.
	makes: { id: string, every: { number }, most: { number } }?,
}

export type Recipe = {
	id: string,
	room: string,
	level: number,
	time: number, -- seconds
	needs: { Need },
	gives: Need,
}

local MINUTE, HOUR = 60, 3600

local Rooms = {}

Rooms.list = {
	{
		id = "stash",
		name = "Stash",
		about = "More shelves for everything you own.",
		steps = {
			{ time = 0, marks = 0, goods = {}, gives = "10 x 30 places" },
			{
				time = 1 * HOUR,
				marks = 90000,
				goods = { { id = "bolts_box", count = 3 }, { id = "wrench_adjust", count = 1 } },
				gives = "10 x 44 places",
			},
			{
				time = 6 * HOUR,
				marks = 260000,
				goods = { { id = "bolts_box", count = 6 }, { id = "multitool", count = 2 } },
				rooms = { workbench = 1 },
				gives = "10 x 56 places",
			},
			{
				time = 14 * HOUR,
				marks = 620000,
				goods = { { id = "electric_motor", count = 2 }, { id = "multitool", count = 3 } },
				rooms = { workbench = 2 },
				gives = "10 x 70 places",
			},
		},
	},
	{
		id = "generator",
		name = "Generator",
		about = "Burns fuel. With the power on, work goes faster and some rooms run by themselves.",
		steps = {
			{
				time = 10 * MINUTE,
				marks = 25000,
				goods = { { id = "spark_plugs", count = 2 }, { id = "copper_wire", count = 1 } },
				gives = "One canister lasts 20 hours",
			},
			{
				time = 3 * HOUR,
				marks = 90000,
				goods = {
					{ id = "electric_motor", count = 1 },
					{ id = "fuse_ceramic", count = 4 },
					{ id = "capacitors", count = 2 },
				},
				gives = "One canister lasts 30 hours",
			},
			{
				time = 10 * HOUR,
				marks = 240000,
				goods = { { id = "car_battery", count = 2 }, { id = "relay_board", count = 2 } },
				gives = "One canister lasts 45 hours",
			},
		},
	},
	{
		id = "workbench",
		name = "Workbench",
		about = "Ammunition, grenades and tools, made from what you find.",
		steps = {
			{
				time = 5 * MINUTE,
				marks = 15000,
				goods = {
					{ id = "wrench_adjust", count = 1 },
					{ id = "pliers", count = 1 },
					{ id = "bolts_box", count = 2 },
				},
				gives = "Rounds, magazines and smoke",
			},
			{
				time = 3 * HOUR,
				marks = 80000,
				goods = { { id = "soldering_iron", count = 1 }, { id = "multitool", count = 1 } },
				rooms = { generator = 1 },
				gives = "Grenades and simple electronics",
			},
			{
				time = 10 * HOUR,
				marks = 220000,
				goods = {
					{ id = "electric_motor", count = 1 },
					{ id = "relay_board", count = 1 },
					{ id = "gas_analyser", count = 1 },
				},
				rooms = { generator = 2 },
				gives = "Radios and relays",
			},
		},
	},
	{
		id = "medical",
		name = "Medical room",
		about = "A clean table and good light. Makes better medicine out of simple medicine.",
		steps = {
			{
				time = 5 * MINUTE,
				marks = 15000,
				goods = { { id = "duct_tape", count = 1 }, { id = "cable_ties", count = 2 } },
				gives = "Bandages and tourniquets",
			},
			{
				time = 3 * HOUR,
				marks = 85000,
				goods = { { id = "pressure_gauge", count = 1 }, { id = "medkit_car", count = 2 } },
				rooms = { generator = 1 },
				gives = "Trauma kits and splints",
			},
			{
				time = 10 * HOUR,
				marks = 240000,
				goods = { { id = "lab_flask", count = 1 }, { id = "gas_analyser", count = 1 } },
				rooms = { generator = 2 },
				gives = "Surgery and strong painkillers",
			},
		},
	},
	{
		id = "water",
		name = "Water filter",
		about = "Clean water, bottle by bottle, as long as the power is on.",
		makes = { id = "water_bottle", every = { 6 * HOUR, 4 * HOUR, 3 * HOUR }, most = { 3, 5, 8 } },
		steps = {
			{
				time = 30 * MINUTE,
				marks = 30000,
				goods = { { id = "pressure_gauge", count = 1 }, { id = "duct_tape", count = 2 } },
				rooms = { generator = 1 },
				gives = "A bottle every 6 hours",
			},
			{
				time = 4 * HOUR,
				marks = 85000,
				goods = { { id = "pressure_gauge", count = 2 }, { id = "lab_flask", count = 1 } },
				rooms = { generator = 2 },
				gives = "A bottle every 4 hours",
			},
			{
				time = 10 * HOUR,
				marks = 190000,
				goods = { { id = "electric_motor", count = 2 }, { id = "gas_analyser", count = 1 } },
				rooms = { generator = 3 },
				gives = "A bottle every 3 hours",
			},
		},
	},
	{
		id = "server",
		name = "Server rack",
		about = "The Broker rents it and never says what for. Earns Crowns while the power is on.",
		makes = { id = "crowns", every = { 360, 180, 100 }, most = { 240, 600, 1200 } },
		steps = {
			{
				time = 6 * HOUR,
				marks = 150000,
				goods = { { id = "circuit_board", count = 2 }, { id = "data_drive", count = 1 } },
				rooms = { generator = 2, workbench = 2 },
				gives = "10 Crowns an hour",
			},
			{
				time = 12 * HOUR,
				marks = 320000,
				goods = { { id = "relay_board", count = 2 }, { id = "data_drive", count = 2 } },
				rooms = { generator = 3 },
				gives = "20 Crowns an hour",
			},
			{
				time = 24 * HOUR,
				marks = 650000,
				goods = { { id = "circuit_board", count = 6 }, { id = "data_drive", count = 4 } },
				gives = "36 Crowns an hour",
			},
		},
	},
} :: { Room }

-- What comes out costs more in a shop than what goes in, but no trader pays
-- more for it than the parts cost (tests/hideout.spec checks both).
Rooms.recipes = {
	{
		id = "fmj",
		room = "workbench",
		level = 1,
		time = 40 * MINUTE,
		needs = { { id = "copper_wire", count = 1 } },
		gives = { id = "ammo_556_fmj", count = 120 },
	},
	{
		id = "magazines",
		room = "workbench",
		level = 1,
		time = 30 * MINUTE,
		needs = { { id = "duct_tape", count = 1 } },
		gives = { id = "mag_ar556_30", count = 3 },
	},
	{
		id = "smoke",
		room = "workbench",
		level = 1,
		time = 45 * MINUTE,
		needs = { { id = "fuse_ceramic", count = 1 }, { id = "duct_tape", count = 1 } },
		gives = { id = "grenade_smoke", count = 2 },
	},
	{
		id = "frag",
		room = "workbench",
		level = 2,
		time = 90 * MINUTE,
		needs = { { id = "bolts_box", count = 2 }, { id = "capacitors", count = 1 } },
		gives = { id = "grenade_frag", count = 2 },
	},
	{
		id = "stun",
		room = "workbench",
		level = 2,
		time = 90 * MINUTE,
		needs = { { id = "capacitors", count = 1 }, { id = "fuse_ceramic", count = 2 } },
		gives = { id = "grenade_flash", count = 3 },
	},
	{
		id = "circuits",
		room = "workbench",
		level = 2,
		time = 2 * HOUR,
		needs = { { id = "capacitors", count = 1 }, { id = "copper_wire", count = 1 } },
		gives = { id = "circuit_board", count = 2 },
	},
	{
		id = "relay",
		room = "workbench",
		level = 3,
		time = 3 * HOUR,
		needs = { { id = "circuit_board", count = 1 }, { id = "copper_wire", count = 1 } },
		gives = { id = "relay_board", count = 1 },
	},
	{
		id = "radio",
		room = "workbench",
		level = 3,
		time = 3 * HOUR,
		needs = { { id = "circuit_board", count = 1 }, { id = "fuse_ceramic", count = 1 } },
		gives = { id = "field_radio", count = 1 },
	},
	{
		id = "bandages",
		room = "medical",
		level = 1,
		time = 20 * MINUTE,
		needs = { { id = "duct_tape", count = 1 } },
		gives = { id = "bandage", count = 4 },
	},
	{
		id = "tourniquets",
		room = "medical",
		level = 1,
		time = 20 * MINUTE,
		needs = { { id = "cable_ties", count = 2 } },
		gives = { id = "tourniquet", count = 2 },
	},
	{
		id = "splint",
		room = "medical",
		level = 2,
		time = 45 * MINUTE,
		needs = { { id = "splint", count = 1 }, { id = "bolts_box", count = 1 } },
		gives = { id = "splint_alu", count = 1 },
	},
	{
		id = "trauma",
		room = "medical",
		level = 2,
		time = 90 * MINUTE,
		needs = { { id = "bandage", count = 4 }, { id = "tourniquet", count = 2 } },
		gives = { id = "medkit_field", count = 1 },
	},
	{
		id = "strong",
		room = "medical",
		level = 3,
		time = 2 * HOUR,
		needs = { { id = "painkillers", count = 2 } },
		gives = { id = "painkiller_numbra", count = 2 },
	},
	{
		id = "surgery",
		room = "medical",
		level = 3,
		time = 3 * HOUR,
		needs = { { id = "surgery_suture", count = 1 }, { id = "pliers", count = 1 } },
		gives = { id = "surgery_kit", count = 1 },
	},
	{
		id = "ward",
		room = "medical",
		level = 3,
		time = 4 * HOUR,
		needs = { { id = "medkit_field", count = 2 }, { id = "painkillers", count = 2 } },
		gives = { id = "medkit_ward", count = 1 },
	},
} :: { Recipe }

return Rooms
