--!strict
-- Models the planned areas need that nobody has made yet, with the size each
-- one takes up in the layout: `w` across, `h` high, `d` front to back, in studs
-- (3.57 to a metre). The origin is on the floor in the middle, front to +Z.
-- When a model exists it moves to Props.luau, with the same name.

export type Wanted = { w: number, h: number, d: number, lift: number?, what: string }

local Wanted: { [string]: Wanted } = {
	-- Streets and yards
	army_tent = { w = 16, h = 9, d = 12, what = "olive ridge tent, one side rolled up" },
	bench = { w = 6, h = 3, d = 2, what = "wood and iron park bench" },
	brick_wall = { w = 24, h = 6, d = 1, what = "yard wall, coping on top, one broken end" },
	bus_stop = { w = 12, h = 9, d = 5, what = "shelter with cracked glass" },
	bus_wreck = { w = 9, h = 11, d = 40, what = "city bus, burnt out, doors open" },
	garages_row = { w = 42, h = 9, d = 18, what = "three lock-up garages" },
	garden_shed = { w = 9, h = 8, d = 8, what = "small wooden shed" },
	kiosk = { w = 10, h = 9, d = 7, what = "newspaper kiosk, shutter half down" },
	monument = { w = 12, h = 20, d = 12, what = "stone plinth with a worker's statue" },
	phone_box = { w = 3.4, h = 8.4, d = 3.4, what = "phone box" },
	police_car = { w = 7.2, h = 5.6, d = 16.4, what = "patrol car, own livery" },
	sandbags = { w = 12, h = 3.4, d = 3, what = "sandbag wall" },
	street_lamp = { w = 1.2, h = 22, d = 1.2, what = "town street lamp" },
	substation = { w = 16, h = 10, d = 12, what = "transformer hut" },
	water_tower = { w = 30, h = 120, d = 30, what = "steel water tower on six legs; landmark" },
	-- Apartment blocks
	bed = { w = 6, h = 2.6, d = 9, what = "single bed, mattress pulled off" },
	play_tower = { w = 12, h = 12, d = 9, what = "rusty climbing frame with slide" },
	sand_pit = { w = 12, h = 1, d = 12, what = "concrete-edged sand pit" },
	sofa = { w = 8, h = 3.4, d = 3.4, what = "worn sofa" },
	swing_set = { w = 14, h = 9, d = 5, what = "two swings, one hanging" },
	wardrobe = { w = 5, h = 7.6, d = 2, what = "wardrobe, one door off" },
	-- Shops, offices, public rooms
	archive_shelf = { w = 14, h = 8, d = 3, what = "rolling archive shelf with files" },
	bar_counter = { w = 20, h = 4, d = 3.4, what = "bar with taps and stools" },
	boss_desk = { w = 9, h = 3.4, d = 4.4, what = "large old desk" },
	bunk_bed = { w = 4, h = 6.4, d = 8, what = "steel bunk bed" },
	coat_rack = { w = 6, h = 6.4, d = 1.4, what = "coat rail with jackets" },
	hospital_bed = { w = 4, h = 4, d = 8.4, what = "clinic bed on wheels" },
	kitchen_counter = { w = 12, h = 3.6, d = 3, what = "steel prep counter" },
	kitchen_range = { w = 10, h = 7.4, d = 3, what = "cooker, sink and cupboards in one run" },
	medicine_cabinet = { w = 5, h = 7.4, d = 1.8, what = "glass-fronted medicine cabinet" },
	meeting_table = { w = 20, h = 3, d = 8, what = "long table with chairs" },
	reception_desk = { w = 14, h = 4.2, d = 5, what = "curved front desk" },
	shop_counter = { w = 12, h = 3.8, d = 4, what = "till counter" },
	washing_machines = { w = 12, h = 4, d = 3.2, what = "row of laundrette machines" },
	-- Containers with loot
	weapon_rack = { w = 8, h = 6, d = 1.6, what = "wall rack for rifles" },
	-- Factory
	boiler = { w = 14, h = 13, d = 24, what = "horizontal boiler with pipes" },
	filling_machine = { w = 9, h = 10, d = 9, what = "drum filling station" },
	fume_hood = { w = 8, h = 8.6, d = 3.4, what = "lab fume hood" },
	guard_tower = { w = 8, h = 20, d = 8, what = "steel watch tower, platform at 13, open below" },
	lab_bench = { w = 12, h = 3.6, d = 5, what = "lab bench with glassware" },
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
