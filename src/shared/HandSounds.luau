--!strict
-- Sound ids for grenades, melee, hits on people and healing. The names are the
-- files in sounds/combat/parts (project folder), without _1, _2 for the takes.
-- An empty list is silent until its files are on Roblox. All recordings are dry.
local sounds = {
	pin = {} :: { string },
	lever = {} :: { string },
	bounce = {} :: { string },
	frag = {} :: { string },
	frag_far = {} :: { string },
	flash = {} :: { string },
	smoke_pop = {} :: { string },
	smoke_hiss = {} :: { string }, -- loops
	ringing = {} :: { string }, -- loops
	swing_light = {} :: { string },
	swing_heavy = {} :: { string },
	stab = {} :: { string }, -- a blade into someone
	clang = {} :: { string }, -- a blade against something hard
	flesh = {} :: { string }, -- a bullet into someone
	plate = {} :: { string }, -- anything against body armor
	helmet = {} :: { string },
	bandage = {} :: { string },
	tourniquet = {} :: { string },
	splint = {} :: { string },
	pills = {} :: { string },
	injector = {} :: { string },
	kit = {} :: { string },
	wrapper = {} :: { string },
	bottle = {} :: { string },
}

return sounds
