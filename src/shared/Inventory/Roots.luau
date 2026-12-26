--!strict
-- Things that hold items but aren't items themselves: a person, a stash, a
-- crate. They are saved and handled exactly like a bag, so there is one set of
-- rules for everything that has space inside.
local Types = require("../Items/Types")

export type Space = {
	slots: { Types.Slot },
	grids: { { w: number, h: number } },
	across: number?, -- grids next to each other on the screen; nil fills the row
}

local POCKET = { w = 1, h = 1 }

local roots: { [string]: Space } = {
	["@person"] = {
		slots = {
			"primary",
			"secondary",
			"holster",
			"melee",
			"helmet",
			"headset",
			"eyes",
			"face",
			"armor",
			"rig",
			"backpack",
			"armband",
			"secure",
			"special1",
			"special2",
			"special3",
			"tag",
		},
		grids = { POCKET, POCKET, POCKET, POCKET },
	},
	["@stash"] = { slots = {}, grids = { { w = 10, h = 30 } } },
	["@stash_2"] = { slots = {}, grids = { { w = 10, h = 44 } } },
	["@stash_3"] = { slots = {}, grids = { { w = 10, h = 56 } } },
	["@stash_4"] = { slots = {}, grids = { { w = 10, h = 70 } } },
	["@crate"] = { slots = {}, grids = { { w = 5, h = 5 } } },
	-- Furniture (Map/Containers): the two drawers, and below them what is behind the doors.
	["@cupboard"] = {
		slots = {},
		grids = { { w = 3, h = 1 }, { w = 3, h = 1 }, { w = 3, h = 3 }, { w = 3, h = 2 } },
		across = 2,
	},
	-- One item lying on the ground. Big enough for anything.
	["@ground"] = { slots = {}, grids = { { w = 8, h = 8 } } },
}

return roots
