--!strict
-- Models the planned areas need that nobody has made yet, with the size each
-- one takes up in the layout: `w` across, `h` high, `d` front to back, in studs
-- (3.57 to a metre). The origin is on the floor in the middle, front to +Z.
-- When a model exists it moves to Props.luau, with the same name.

export type Wanted = { w: number, h: number, d: number, lift: number?, what: string }

local Wanted: { [string]: Wanted } = {
	-- Streets and yards
	-- Apartment blocks
	-- Shops, offices, public rooms
	-- Containers with loot
	-- Factory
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
