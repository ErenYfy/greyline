--!strict
-- Sound ids for grenades, melee, hits on people and healing. The names are the
-- files in sounds/combat/parts (project folder), without _1, _2 for the takes.
-- An empty list is silent until its files are on Roblox. All recordings are dry.
local Sounds = require("./Sounds")

local function combat(name: string): { string }
	return Sounds.takes(`combat/{name}`)
end

local sounds = {
	pin = combat("pin"),
	lever = combat("lever"),
	bounce = combat("bounce"),
	frag = combat("frag"),
	frag_far = combat("frag_far"),
	flash = combat("flash"),
	smoke_pop = combat("smoke_pop"),
	smoke_hiss = combat("smoke_hiss"), -- loops
	flare_light = combat("flare_light"),
	flare_burn = combat("flare_burn"), -- loops
	stick_crack = combat("stick_crack"),
	ringing = combat("ringing"), -- loops
	swing_light = combat("swing_light"),
	swing_heavy = combat("swing_heavy"),
	stab = combat("stab"), -- a blade into someone
	clang = combat("clang"), -- a blade against something hard
	iron = Sounds.either("combat/iron", "combat/clang"), -- a hammer on a hanging rail
	flesh = combat("flesh"), -- a bullet into someone
	stagger = combat("stagger"), -- right after it
	plate = combat("plate"), -- anything against body armor
	helmet = combat("helmet"),
	bandage = combat("bandage"),
	tourniquet = combat("tourniquet"),
	splint = combat("splint"),
	medkit = combat("medkit"), -- a soft pouch
	surgery = combat("surgery"),
	tin = combat("tin"), -- opened and emptied
	can = combat("can"), -- a drink
	carton = combat("carton"),
	device = combat("device"), -- a camera or beacon
	pills = combat("pills"),
	injector = combat("injector"),
	kit = combat("kit"),
	wrapper = combat("wrapper"),
	bottle = combat("bottle"),
}

return sounds
