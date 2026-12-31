--!strict
-- The stations of the hideout and what they need. Never change an `id`:
-- it is in people's saves.

local Recipes = require("./Recipes")

export type Need = Recipes.Need
export type Recipe = Recipes.Recipe

-- What it takes to get to a level.
export type Step = {
	time: number, -- seconds
	marks: number,
	goods: { Need },
	rooms: { [string]: number }?, -- other stations that have to be there first
	skills: { [string]: number }?, -- and levels of the player's skills
	trust: { [string]: number }?, -- and of traders
	gives: string, -- what the level brings, in one line
}

-- What a station changes outside the hideout. All are multipliers.
export type Help =
	"fuel" -- burned
	| "work" -- time to make things
	| "fix_guns" -- what repairs cost
	| "fix_armor"
	| "hunger" -- in a raid
	| "thirst"
	| "breath" -- how long you can run
	| "treat" -- time to treat a wound
	| "mend" -- how fast injuries heal after a raid
	| "xp" -- earned in a raid
	| "train_body" -- Endurance and Strength
	| "train_hands" -- Medic, Quick hands and Searching
	| "train_guns" -- Recoil control
	| "pause" -- between drifter runs
	| "insurance" -- until lost gear is back
	| "reward" -- Marks for quests
	| "fee" -- of the market

export type Room = {
	id: string,
	name: string,
	about: string,
	steps: { Step }, -- to level 1, 2, 3
	helps: { [Help]: { number } }?, -- by level; what several stations give is multiplied
	-- Rooms that make something by themselves while the power is on, by level.
	makes: { id: string, every: { number }, most: { number } }?,
}

local MINUTE, HOUR = 60, 3600

local Rooms = {}

Rooms.recipes = Recipes

-- What each of them says, with how much more, less or faster it is, in percent.
Rooms.WORDS = {
	fuel = "Fuel lasts % longer",
	work = "Things get made % faster",
	fix_guns = "Gun repairs % cheaper",
	fix_armor = "Armor repairs % cheaper",
	hunger = "You get hungry % slower",
	thirst = "You get thirsty % slower",
	breath = "You run % longer",
	treat = "You treat wounds % faster",
	mend = "Injuries heal % faster",
	xp = "% more experience in raids",
	train_body = "Strength and Endurance grow % faster",
	train_hands = "Medic, Quick hands and Searching grow % faster",
	train_guns = "Recoil control grows % faster",
	pause = "Drifter runs % sooner",
	insurance = "Insured gear is back % sooner",
	reward = "Quests pay % more",
	fee = "Market fee % lower",
} :: { [Help]: string }

Rooms.list = {
	{
		id = "stash",
		name = "Stash",
		about = "More shelves for everything you own.",
		steps = {
			{ time = 0, marks = 0, goods = {}, gives = "10 × 30 places" },
			{
				time = 1 * HOUR,
				marks = 55000,
				goods = { { id = "bolts_box", count = 3 }, { id = "wrench_adjust", count = 1 } },
				rooms = { vents = 1 },
				gives = "10 × 44 places",
			},
			{
				time = 6 * HOUR,
				marks = 260000,
				goods = { { id = "bolts_box", count = 6 }, { id = "multitool", count = 2 } },
				rooms = { vents = 2, heat = 2 },
				gives = "10 × 56 places",
			},
			{
				time = 14 * HOUR,
				marks = 620000,
				goods = { { id = "electric_motor", count = 2 }, { id = "multitool", count = 3 } },
				rooms = { generator = 3, workbench = 3, heat = 3, intel = 2 },
				gives = "10 × 70 places",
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
				rooms = { door = 1 },
				gives = "One canister lasts 20 hours",
			},
			{
				time = 3 * HOUR,
				marks = 55000,
				goods = {
					{ id = "electric_motor", count = 1 },
					{ id = "fuse_ceramic", count = 4 },
					{ id = "capacitors", count = 2 },
				},
				rooms = { vents = 1 },
				gives = "One canister lasts 30 hours",
			},
			{
				time = 10 * HOUR,
				marks = 240000,
				goods = { { id = "car_battery", count = 2 }, { id = "relay_board", count = 2 } },
				rooms = { door = 3, vents = 3 },
				gives = "One canister lasts 45 hours",
			},
		},
	},
	{
		id = "workbench",
		name = "Workbench",
		about = "Ammunition, grenades and tools, made from what you find. Repairs of guns get cheaper.",
		helps = { fix_guns = { 1, 0.95, 0.9 } },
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
				marks = 48000,
				goods = { { id = "soldering_iron", count = 1 }, { id = "multitool", count = 1 } },
				rooms = { light = 1 },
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
				rooms = { generator = 2, stash = 2 },
				gives = "Radios and relays",
			},
		},
	},
	{
		id = "medical",
		name = "Medical room",
		about = "Better medicine out of simple medicine. What you learn here makes you quicker with wounds, and injuries heal faster.",
		helps = { treat = { 0.95, 0.9, 0.85 }, mend = { 1.25, 1.5, 2 } },
		steps = {
			{
				time = 5 * MINUTE,
				marks = 15000,
				goods = { { id = "duct_tape", count = 1 }, { id = "cable_ties", count = 2 } },
				gives = "Bandages and tourniquets",
			},
			{
				time = 3 * HOUR,
				marks = 48000,
				goods = { { id = "pressure_gauge", count = 1 }, { id = "medkit_car", count = 2 } },
				rooms = { generator = 1 },
				skills = { medic = 2 },
				gives = "Trauma kits and splints",
			},
			{
				time = 10 * HOUR,
				marks = 240000,
				goods = { { id = "lab_flask", count = 1 }, { id = "gas_analyser", count = 1 } },
				rooms = { generator = 2, washroom = 2 },
				gives = "Surgery and strong painkillers",
			},
		},
	},
	{
		id = "water",
		name = "Water filter",
		about = "Clean water, bottle by bottle, as long as the power is on. You get thirsty later.",
		helps = { thirst = { 0.93, 0.86, 0.8 } },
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
				marks = 50000,
				goods = { { id = "pressure_gauge", count = 2 }, { id = "lab_flask", count = 1 } },
				rooms = { workbench = 1 },
				gives = "A bottle every 4 hours",
			},
			{
				time = 10 * HOUR,
				marks = 190000,
				goods = { { id = "electric_motor", count = 2 }, { id = "gas_analyser", count = 1 } },
				rooms = { generator = 3, heat = 2 },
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
				rooms = { intel = 2 },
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
				rooms = { solar = 1, water = 3 },
				gives = "36 Crowns an hour",
			},
		},
	},
	{
		id = "door",
		name = "Main door",
		about = "The way in. Behind a good door you can build good things, and drifters who trust it knock more often.",
		helps = { pause = { 0.95, 0.9, 0.85 } },
		steps = {
			{
				time = 5 * MINUTE,
				marks = 8000,
				goods = { { id = "bolts_box", count = 1 }, { id = "wrench_adjust", count = 1 } },
				gives = "The door shuts",
			},
			{
				time = 2 * HOUR,
				marks = 40000,
				goods = { { id = "bolts_box", count = 4 }, { id = "multitool", count = 1 } },
				rooms = { light = 1 },
				skills = { endurance = 2 },
				gives = "A steel bar and a spy hole",
			},
			{
				time = 8 * HOUR,
				marks = 170000,
				goods = {
					{ id = "electric_motor", count = 1 },
					{ id = "trail_camera", count = 2 },
					{ id = "circuit_board", count = 2 },
				},
				rooms = { light = 3 },
				gives = "Motor lock and cameras",
			},
		},
	},
	{
		id = "light",
		name = "Lights",
		about = "You see what you are doing, so work goes faster. Better stations need better light.",
		helps = { work = { 0.95, 0.9, 0.85 } },
		steps = {
			{
				time = 5 * MINUTE,
				marks = 6000,
				goods = { { id = "copper_wire", count = 1 }, { id = "duct_tape", count = 1 } },
				gives = "Bulbs on a cord",
			},
			{
				time = 90 * MINUTE,
				marks = 35000,
				goods = { { id = "copper_wire", count = 2 }, { id = "fuse_ceramic", count = 3 } },
				rooms = { generator = 1 },
				gives = "Tubes over every corner",
			},
			{
				time = 5 * HOUR,
				marks = 130000,
				goods = {
					{ id = "copper_wire", count = 4 },
					{ id = "relay_board", count = 1 },
					{ id = "capacitors", count = 2 },
				},
				rooms = { generator = 2, workbench = 1 },
				gives = "Big lamps, bright as day",
			},
		},
	},
	{
		id = "vents",
		name = "Air shafts",
		about = "Fresh air from above. Engines, stoves and sleepers all need it, and wounds close faster in it.",
		helps = { mend = { 1.1, 1.2, 1.3 } },
		steps = {
			{
				time = 10 * MINUTE,
				marks = 9000,
				goods = { { id = "duct_tape", count = 2 }, { id = "bolts_box", count = 1 } },
				gives = "The old shafts are open again",
			},
			{
				time = 2 * HOUR,
				marks = 38000,
				goods = { { id = "electric_motor", count = 1 }, { id = "bolts_box", count = 2 } },
				gives = "Fans and new ducts",
			},
			{
				time = 7 * HOUR,
				marks = 150000,
				goods = { { id = "electric_motor", count = 2 }, { id = "gas_analyser", count = 1 } },
				rooms = { generator = 1 },
				skills = { strength = 2 },
				gives = "Quiet air in every corner",
			},
		},
	},
	{
		id = "heat",
		name = "Stove",
		about = "Whoever sleeps warm eats less.",
		helps = { hunger = { 0.96, 0.92, 0.88 } },
		steps = {
			{
				time = 5 * MINUTE,
				marks = 7000,
				goods = { { id = "brass_lighter", count = 1 }, { id = "pliers", count = 1 } },
				gives = "A fire in a barrel",
			},
			{
				time = 90 * MINUTE,
				marks = 36000,
				goods = { { id = "wrench_adjust", count = 2 }, { id = "bolts_box", count = 3 } },
				rooms = { vents = 1 },
				skills = { endurance = 1 },
				gives = "A proper stove",
			},
			{
				time = 6 * HOUR,
				marks = 150000,
				goods = {
					{ id = "pressure_gauge", count = 2 },
					{ id = "fuel_canister", count = 1 },
					{ id = "multitool", count = 1 },
				},
				rooms = { generator = 2, workbench = 2 },
				trust = { tinker = 2 },
				gives = "Radiators along the walls",
			},
		},
	},
	{
		id = "washroom",
		name = "Washroom",
		about = "Water, soap, and a table for sewing. Clean armor is cheaper to repair.",
		helps = { fix_armor = { 1, 0.95, 0.9 } },
		steps = {
			{
				time = 10 * MINUTE,
				marks = 10000,
				goods = { { id = "duct_tape", count = 1 }, { id = "wrench_adjust", count = 1 } },
				gives = "Ties and gauze",
			},
			{
				time = 2 * HOUR,
				marks = 42000,
				goods = { { id = "pressure_gauge", count = 1 }, { id = "bolts_box", count = 2 } },
				rooms = { water = 1, vents = 1 },
				gives = "Simple rigs and bags",
			},
			{
				time = 7 * HOUR,
				marks = 160000,
				goods = { { id = "pressure_gauge", count = 2 }, { id = "electric_motor", count = 1 } },
				rooms = { vents = 2, water = 2 },
				gives = "Big backpacks",
			},
		},
	},
	{
		id = "kitchen",
		name = "Kitchen",
		about = "Warm food out of cold tins. After a good meal you get hungry later.",
		helps = { hunger = { 0.94, 0.87, 0.8 } },
		steps = {
			{
				time = 20 * MINUTE,
				marks = 20000,
				goods = { { id = "pliers", count = 1 }, { id = "ration_can", count = 3 } },
				rooms = { generator = 1 },
				gives = "Bars and coffee",
			},
			{
				time = 3 * HOUR,
				marks = 42000,
				goods = { { id = "electric_motor", count = 1 }, { id = "stew_can", count = 3 } },
				rooms = { washroom = 2 },
				gives = "Stew and energy drinks",
			},
			{
				time = 8 * HOUR,
				marks = 180000,
				goods = {
					{ id = "electric_motor", count = 1 },
					{ id = "pressure_gauge", count = 2 },
					{ id = "stew_can", count = 6 },
				},
				rooms = { generator = 2, stash = 2 },
				gives = "Field rations",
			},
		},
	},
	{
		id = "rest",
		name = "Bunks",
		about = "A bed, then sofas. Rested legs carry you further.",
		helps = { breath = { 1.04, 1.08, 1.12 } },
		steps = {
			{
				time = 15 * MINUTE,
				marks = 15000,
				goods = { { id = "duct_tape", count = 2 }, { id = "cable_ties", count = 2 } },
				rooms = { vents = 1 },
				gives = "A mattress and a blanket",
			},
			{
				time = 3 * HOUR,
				marks = 45000,
				goods = { { id = "multitool", count = 1 }, { id = "chocolate_bar", count = 4 } },
				rooms = { generator = 1 },
				gives = "A real bed",
			},
			{
				time = 8 * HOUR,
				marks = 170000,
				goods = {
					{ id = "coffee_can", count = 6 },
					{ id = "tea_tin", count = 3 },
					{ id = "old_watch", count = 1 },
				},
				gives = "Beds, and sofas to sit on",
			},
		},
	},
	{
		id = "intel",
		name = "Map table",
		about = "Who is where, and who pays for knowing it.",
		helps = {
			pause = { 0.85, 0.85, 0.8 },
			insurance = { 1, 0.8, 0.8 },
			reward = { 1, 1.1, 1.1 },
			fee = { 1, 1, 0.7 },
		},
		steps = {
			{
				time = 4 * HOUR,
				marks = 58000,
				goods = { { id = "circuit_board", count = 2 }, { id = "pocket_compass", count = 1 } },
				rooms = { door = 1, vents = 1, generator = 1, workbench = 1 },
				gives = "A map, and drifters who talk",
			},
			{
				time = 10 * HOUR,
				marks = 230000,
				goods = { { id = "field_radio", count = 1 }, { id = "data_drive", count = 1 } },
				rooms = { door = 2, medical = 2, kitchen = 2 },
				skills = { search = 3 },
				gives = "A radio, and people who look for your gear",
			},
			{
				time = 20 * HOUR,
				marks = 520000,
				goods = {
					{ id = "field_radio", count = 3 },
					{ id = "data_drive", count = 3 },
					{ id = "relay_board", count = 3 },
				},
				rooms = { workbench = 3, generator = 3 },
				gives = "A line to everybody who trades",
			},
		},
	},
	{
		id = "range",
		name = "Shooting range",
		about = "Your own guns, and rounds that never run out.",
		helps = { train_guns = { 1, 1.05, 1.1 } },
		steps = {
			{
				time = 10 * MINUTE,
				marks = 12000,
				goods = { { id = "duct_tape", count = 1 }, { id = "bolts_box", count = 1 } },
				rooms = { light = 1 },
				gives = "Try every gun you own",
			},
			{
				time = 4 * HOUR,
				marks = 85000,
				goods = { { id = "copper_wire", count = 2 }, { id = "multitool", count = 1 } },
				rooms = { light = 3, workbench = 2 },
				gives = "More targets",
			},
			{
				time = 10 * HOUR,
				marks = 210000,
				goods = { { id = "electric_motor", count = 2 }, { id = "relay_board", count = 1 } },
				gives = "A lane like the army has",
			},
		},
	},
	{
		id = "library",
		name = "Bookshelf",
		about = "Manuals, maps and old newspapers.",
		helps = { xp = { 1.15 }, train_hands = { 1.3 } },
		steps = {
			{
				time = 12 * HOUR,
				marks = 280000,
				goods = {
					{ id = "data_drive", count = 1 },
					{ id = "old_watch", count = 1 },
					{ id = "tea_tin", count = 4 },
				},
				rooms = { rest = 3 },
				skills = { search = 5 },
				gives = "A whole wall to read",
			},
		},
	},
	{
		id = "filter",
		name = "Air scrubber",
		about = "Air as clean as in the hills. You train better in it.",
		helps = { train_body = { 1.4 } },
		steps = {
			{
				time = 12 * HOUR,
				marks = 300000,
				goods = {
					{ id = "gas_analyser", count = 2 },
					{ id = "electric_motor", count = 2 },
					{ id = "lab_flask", count = 1 },
				},
				rooms = { generator = 3, vents = 3 },
				gives = "Clean air, day and night",
			},
		},
	},
	{
		id = "still",
		name = "Fuel still",
		about = "Makes old fuel clean enough for lamps. Drifters sit in the dark and do a lot for a bottle.",
		steps = {
			{
				time = 8 * HOUR,
				marks = 190000,
				goods = {
					{ id = "pressure_gauge", count = 3 },
					{ id = "copper_wire", count = 4 },
					{ id = "lab_flask", count = 1 },
				},
				rooms = { water = 3, kitchen = 3 },
				gives = "Clean lamp fuel",
			},
		},
	},
	{
		id = "runner",
		name = "Runner",
		about = "A drifter with a hand cart. Give him money and he comes back with something.",
		steps = {
			{
				time = 6 * HOUR,
				marks = 160000,
				goods = { { id = "field_radio", count = 1 }, { id = "brass_lighter", count = 2 } },
				rooms = { intel = 2 },
				gives = "Send him out for things",
			},
		},
	},
	{
		id = "solar",
		name = "Roof panels",
		about = "Up on the roof, wired down to a wall of batteries.",
		helps = { fuel = { 0.5 } },
		steps = {
			{
				time = 24 * HOUR,
				marks = 900000,
				goods = {
					{ id = "car_battery", count = 6 },
					{ id = "relay_board", count = 4 },
					{ id = "copper_wire", count = 8 },
				},
				rooms = { generator = 3, workbench = 3 },
				gives = "The roof feeds the batteries",
			},
		},
	},
	{
		id = "wall",
		name = "Blocked tunnel",
		about = "Somebody walled it up from this side. There is a draught between the bricks.",
		helps = { fuel = { 0.98, 0.96, 0.94, 0.9, 0.86, 0.8 } },
		steps = {
			{
				time = 30 * MINUTE,
				marks = 10000,
				goods = { { id = "pliers", count = 1 }, { id = "duct_tape", count = 1 } },
				rooms = { medical = 1, water = 1 },
				gives = "You see how thick it is",
			},
			{
				time = HOUR,
				marks = 20000,
				goods = { { id = "wrench_adjust", count = 1 }, { id = "pliers", count = 2 } },
				gives = "The loose bricks are out",
			},
			{
				time = 2 * HOUR,
				marks = 28000,
				goods = { { id = "multitool", count = 1 }, { id = "bolts_box", count = 2 } },
				gives = "A hole to look through",
			},
			{
				time = 3 * HOUR,
				marks = 38000,
				goods = { { id = "electric_motor", count = 1 }, { id = "wrench_adjust", count = 2 } },
				gives = "A hole to crawl through",
			},
			{
				time = 4 * HOUR,
				marks = 50000,
				goods = { { id = "fuel_canister", count = 1 }, { id = "multitool", count = 1 } },
				gives = "The rubble is gone",
			},
			{
				time = 6 * HOUR,
				marks = 70000,
				goods = { { id = "electric_motor", count = 1 }, { id = "bolts_box", count = 6 } },
				gives = "The old tunnel is yours",
			},
		},
	},
	{
		id = "gym",
		name = "Gym",
		about = "Iron, sweat and a mirror. Three workouts a day do you good.",
		steps = {
			{
				time = 6 * HOUR,
				marks = 140000,
				goods = {
					{ id = "bolts_box", count = 4 },
					{ id = "wrench_adjust", count = 2 },
					{ id = "duct_tape", count = 4 },
				},
				rooms = { wall = 6, light = 2, vents = 2 },
				gives = "Train Strength and Endurance",
			},
		},
	},
	{
		id = "trophies",
		name = "Trophy wall",
		about = "Medals, watches, things with a story. Each kind that hangs here makes you a little better with guns.",
		steps = {
			{
				time = 3 * HOUR,
				marks = 90000,
				goods = { { id = "duct_tape", count = 2 }, { id = "silver_coin", count = 1 } },
				rooms = { wall = 6, light = 2 },
				gives = "Room for 4 trophies",
			},
			{
				time = 8 * HOUR,
				marks = 200000,
				goods = { { id = "multitool", count = 1 }, { id = "silver_coin", count = 2 } },
				gives = "Room for 8 trophies",
			},
			{
				time = 16 * HOUR,
				marks = 420000,
				goods = { { id = "gold_chain", count = 1 }, { id = "grey_star_medal", count = 1 } },
				gives = "Room for 12 trophies",
			},
		},
	},
	{
		id = "guns",
		name = "Gun wall",
		about = "Guns that hang here take no room in your stash.",
		steps = {
			{
				time = 2 * HOUR,
				marks = 80000,
				goods = { { id = "bolts_box", count = 3 }, { id = "multitool", count = 1 } },
				rooms = { wall = 6, light = 3, stash = 2 },
				trust = { tinker = 2 },
				gives = "Room for 4 guns",
			},
			{
				time = 6 * HOUR,
				marks = 190000,
				goods = { { id = "bolts_box", count = 5 }, { id = "copper_wire", count = 2 } },
				rooms = { range = 2, workbench = 2, stash = 3 },
				gives = "Room for 8 guns",
			},
			{
				time = 12 * HOUR,
				marks = 380000,
				goods = { { id = "electric_motor", count = 1 }, { id = "multitool", count = 3 } },
				rooms = { range = 3, workbench = 3 },
				gives = "Room for 12 guns",
			},
		},
	},
	{
		id = "gear",
		name = "Gear stands",
		about = "A whole set of gear on each. One click and you wear it instead of yours.",
		steps = {
			{
				time = 2 * HOUR,
				marks = 70000,
				goods = { { id = "duct_tape", count = 2 }, { id = "cable_ties", count = 3 } },
				rooms = { wall = 6, light = 2 },
				trust = { quartermaster = 2 },
				gives = "One stand",
			},
			{
				time = 6 * HOUR,
				marks = 170000,
				goods = { { id = "multitool", count = 1 }, { id = "cable_ties", count = 5 } },
				rooms = { trophies = 1 },
				trust = { quartermaster = 3 },
				gives = "Two stands",
			},
			{
				time = 12 * HOUR,
				marks = 340000,
				goods = { { id = "multitool", count = 2 }, { id = "bolts_box", count = 6 } },
				rooms = { trophies = 2 },
				trust = { quartermaster = 4 },
				gives = "Three stands",
			},
		},
	},
	{
		id = "hatch",
		name = "The hatch",
		about = "A round steel lid in the floor. What you leave on it is gone in the morning, and something else lies there.",
		steps = {
			{
				time = HOUR,
				marks = 30000,
				goods = { { id = "brass_lighter", count = 1 }, { id = "tea_tin", count = 1 } },
				rooms = { door = 1 },
				gives = "Leave up to five things",
			},
		},
	},
} :: { Room }

return Rooms
