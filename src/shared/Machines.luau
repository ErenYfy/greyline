--!strict
-- How loud each machine runs, and how many studs it can be heard over. The
-- names are files in sounds/world/parts/hideout.
export type Machine = {
	volume: number,
	carries: number,
	near: number?, -- studs from the middle within which it doesn't get louder
	file: string?, -- when it isn't in hideout/
}

local Machines = {}

Machines.list = {
	generator = { volume = 0.5, carries = 70 },
	water = { volume = 0.4, carries = 40 },
	server = { volume = 0.35, carries = 40 },
	vent = { volume = 0.25, carries = 35 },
	heater = { volume = 0.4, carries = 30 },
	lamp = { volume = 0.12, carries = 16 },
	workbench = { volume = 0.15, carries = 20 },
	fan = { volume = 0.35, carries = 45 },
	scrubber = { volume = 0.3, carries = 35 },
	battery = { volume = 0.25, carries = 22 },
	still = { volume = 0.35, carries = 25 },
	washer = { volume = 0.4, carries = 35 },
	fridge = { volume = 0.25, carries = 20 },
	clock = { volume = 0.3, carries = 14 },
	fire = { volume = 0.5, carries = 70, file = "places/fire" },
	mains = { volume = 0.35, carries = 40, file = "power/hum" },
	weir = { volume = 0.9, carries = 260, near = 24, file = "places/weir" },
} :: { [string]: Machine }

return Machines
