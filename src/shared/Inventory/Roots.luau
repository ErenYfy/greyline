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
local SIDE_POCKET = { w = 1, h = 2 }
local WIDE = { w = 4, h = 2 } -- a drawer as wide as its chest
local FLAT = { w = 3, h = 1 } -- a drawer for flat things
local DRAWER = { w = 2, h = 2 }
local SHELVES = { w = 2, h = 3 } -- behind one door of the cabinet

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
	["@linen"] = {
		slots = {},
		grids = { { w = 3, h = 1 }, { w = 3, h = 1 }, { w = 3, h = 3 }, { w = 3, h = 2 } },
		across = 2,
	},
	["@dresser"] = { slots = {}, grids = { DRAWER, DRAWER, DRAWER }, across = 3 },
	["@chest"] = { slots = {}, grids = { { w = 5, h = 3 } } },
	["@longbox"] = { slots = {}, grids = { { w = 6, h = 3 } } },
	["@larder"] = { slots = {}, grids = { { w = 4, h = 1 }, { w = 3, h = 2 } }, across = 1 },
	["@cabinet"] = { slots = {}, grids = { SHELVES, SHELVES }, across = 2 },
	["@stove"] = { slots = {}, grids = { { w = 3, h = 2 }, { w = 3, h = 1 } }, across = 1 },
	-- The half with the handle, and the one that falls to the front.
	["@suitcase"] = { slots = {}, grids = { { w = 4, h = 2 }, { w = 4, h = 2 } }, across = 1 },
	["@flatcase"] = { slots = {}, grids = { { w = 4, h = 2 } } },
	-- A long crate for weapons, and one for what they fire.
	["@gunbox"] = { slots = {}, grids = { { w = 6, h = 3 } } },
	["@ammobox"] = { slots = {}, grids = { { w = 3, h = 2 } } },
	["@stowage"] = { slots = {}, grids = { { w = 6, h = 3 } } },
	["@medbox"] = { slots = {}, grids = { { w = 4, h = 2 } } },
	["@medbag"] = { slots = {}, grids = { { w = 4, h = 2 } } },
	["@toolbox"] = { slots = {}, grids = { { w = 4, h = 2 } } },
	-- Three flat drawers, one over the other.
	["@toolchest"] = { slots = {}, grids = { FLAT, FLAT, FLAT }, across = 1 },
	["@desk"] = { slots = {}, grids = { DRAWER, DRAWER, DRAWER }, across = 1 },
	["@commode"] = { slots = {}, grids = { WIDE, WIDE, WIDE }, across = 1 },
	["@nightstand"] = { slots = {}, grids = { { w = 3, h = 2 } } },
	["@register"] = { slots = {}, grids = { FLAT } },
	["@bin"] = { slots = {}, grids = { { w = 3, h = 2 } } },
	-- Over and under its shelf.
	["@safe"] = { slots = {}, grids = { { w = 3, h = 2 }, { w = 3, h = 2 } }, across = 1 },
	-- Its two side pockets and the one inside.
	["@jacket"] = { slots = {}, grids = { SIDE_POCKET, SIDE_POCKET, POCKET }, across = 3 },
	-- What somebody hid under a board or behind a wall. Not a player's own stash.
	["@stash_ground"] = { slots = {}, grids = { { w = 5, h = 3 } } },
	-- One item lying on the ground. Big enough for anything.
	["@ground"] = { slots = {}, grids = { { w = 8, h = 8 } } },
}

return roots
