--!strict
-- Models the planned areas need that nobody has made yet, with the size each
-- one takes up in the layout: `w` across, `h` high, `d` front to back, in studs
-- (3.57 to a metre). The origin is on the floor in the middle, front to +Z.
-- When a model exists it moves to Props.luau, with the same name.

export type Wanted = { w: number, h: number, d: number, lift: number?, what: string }

local Wanted: { [string]: Wanted } = {
	-- Streets and yards
	jersey_barrier = { w = 14, h = 3.6, d = 2.2, what = "concrete road barrier, long" },
	sandbags = { w = 12, h = 3.4, d = 3, what = "sandbag wall" },
	truck_box = { w = 9, h = 12, d = 28, what = "box lorry" },
	truck_tanker = { w = 9, h = 12, d = 34, what = "tank lorry" },
	-- Apartment blocks
	-- Shops, offices, public rooms
	bunk_bed = { w = 4, h = 6.4, d = 8, what = "steel bunk bed" },
	canteen_table = { w = 10, h = 3, d = 7, what = "table with fixed benches" },
	locker_row = { w = 9, h = 7, d = 2, what = "four steel lockers" },
	-- Containers with loot
	gun_crate = { w = 6, h = 2.4, d = 2.6, what = "long green weapon crate" },
	medical_crate = { w = 3.4, h = 2.6, d = 2.4, what = "white medical chest" },
	weapon_rack = { w = 8, h = 6, d = 1.6, what = "wall rack for rifles" },
	-- Factory
	barrel_pallet = { w = 5.4, h = 4.4, d = 5.4, what = "four drums on a pallet" },
	boiler = { w = 14, h = 13, d = 24, what = "horizontal boiler with pipes" },
	control_desk = { w = 14, h = 5, d = 4, what = "slanted panel with dials and lamps" },
	conveyor = { w = 34, h = 4, d = 4.4, what = "belt conveyor" },
	filling_machine = { w = 9, h = 10, d = 9, what = "drum filling station" },
	forklift = { w = 5, h = 8, d = 11, what = "forklift" },
	fume_hood = { w = 8, h = 8.6, d = 3.4, what = "lab fume hood" },
	guard_tower = { w = 8, h = 20, d = 8, what = "steel watch tower, platform at 13, open below" },
	lab_bench = { w = 12, h = 3.6, d = 5, what = "lab bench with glassware" },
	lathe = { w = 11, h = 5, d = 4, what = "metal lathe" },
	pallet_rack = { w = 24, h = 15, d = 5, what = "three-level pallet rack, partly loaded" },
	pipe_manifold = { w = 10, h = 7, d = 8, what = "valves and thick pipes" },
	pipe_stack = { w = 12, h = 6, d = 36, what = "pipes stacked on beams" },
	press_machine = { w = 10, h = 13, d = 9, what = "hydraulic press" },
	pump_set = { w = 12, h = 5, d = 6, what = "two pumps on a base" },
	smokestack = { w = 28, h = 170, d = 28, what = "brick chimney; landmark" },
	specimen_fridge = { w = 5, h = 7.6, d = 3, what = "lab fridge with glass door" },
	steel_stack = { w = 14, h = 4, d = 6, what = "steel bars and sheets on bearers" },
	storage_tank = { w = 26, h = 30, d = 26, what = "round steel tank with ladder" },
	switch_cabinet = { w = 8, h = 8, d = 3, what = "electrical cabinets" },
	vat = { w = 16, h = 26, d = 16, what = "steel reactor on short legs" },
	-- Rail yard
	boxcar = { w = 10.4, h = 14, d = 46, what = "closed goods wagon, doors open" },
	crate_wall = { w = 20, h = 10, d = 7, what = "big wooden crates stacked two high" },
	flat_wagon = { w = 10.4, h = 4.4, d = 44, what = "flat wagon with stakes" },
	locomotive = { w = 10.6, h = 15, d = 52, what = "diesel shunter, half taken apart" },
	meat_rack = { w = 16, h = 9, d = 4, what = "rail with hooks and hanging plastic" },
	parcel_cage = { w = 8, h = 7, d = 5, what = "roll cages with parcels" },
	tank_wagon = { w = 10.4, h = 14, d = 44, what = "tank wagon" },
	-- Docks
	boat_stand = { w = 9, h = 9, d = 28, what = "small boat on a cradle, hull open" },
	fish_boxes = { w = 8, h = 5, d = 5, what = "stacked plastic fish boxes" },
	motor_barge = { w = 64, h = 16, d = 20, what = "river barge with wheelhouse; the way out" },
	motor_boat = { w = 9, h = 10, d = 24, what = "moored work boat" },
	net_rack = { w = 14, h = 8, d = 3, what = "nets drying on a frame" },
	quay_crane = { w = 14, h = 46, d = 14, what = "quay crane on a portal; landmark" },
	sorting_table = { w = 14, h = 3.6, d = 6, what = "steel sorting table" },
	-- Sawmill and fields
	band_saw = { w = 20, h = 11, d = 8, what = "log band saw" },
	fuel_tank = { w = 12, h = 7, d = 6, what = "fuel tank on legs" },
	hedge = { w = 60, h = 6, d = 5, what = "overgrown hedge: hides you, stops nothing" },
	log_loader = { w = 10, h = 12, d = 20, what = "wheel loader with log grab" },
	log_stack = { w = 10, h = 9, d = 26, what = "big log pile between posts" },
	plank_stack = { w = 7, h = 6, d = 16, what = "sawn boards stacked to dry" },
	roller_table = { w = 30, h = 3.6, d = 5, what = "roller track for boards" },
	round_bale = { w = 5.4, h = 4.8, d = 4.6, what = "round straw bale" },
	stone_wall = { w = 40, h = 3.4, d = 2.4, what = "dry stone wall, part fallen" },
	tractor = { w = 8, h = 9, d = 14, what = "rusty tractor" },
	truck_logs = { w = 9, h = 12, d = 38, what = "log lorry, half loaded" },
	-- Radio hill and checkpoint
	barrier_arm = { w = 22, h = 4, d = 1.6, what = "red and white road barrier, raised at one end" },
	generator = { w = 10, h = 7, d = 5, what = "diesel generator" },
	radio_mast = { w = 10, h = 160, d = 10, what = "lattice mast with lamps; landmark" },
	radio_rack = { w = 14, h = 7.6, d = 2.6, what = "radio sets and recorders" },
	satellite_dish = { w = 12, h = 13, d = 8, what = "dish on a stand" },
}

return Wanted
