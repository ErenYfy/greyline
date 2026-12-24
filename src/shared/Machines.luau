--!strict
-- How loud each machine runs, and how many studs it can be heard over. The
-- names are files in sounds/world/parts/hideout.
export type Machine = { volume: number, carries: number }

local Machines = {}

Machines.list = {
	generator = { volume = 0.5, carries = 70 },
	water = { volume = 0.4, carries = 40 },
	server = { volume = 0.35, carries = 40 },
	vent = { volume = 0.25, carries = 35 },
	heater = { volume = 0.4, carries = 30 },
	lamp = { volume = 0.12, carries = 16 },
	workbench = { volume = 0.15, carries = 20 },
} :: { [string]: Machine }

return Machines
