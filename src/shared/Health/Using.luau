--!strict
-- How each medical item, food, drink and quest tool is used: the move of the
-- hands (View/UsePose), the pieces of the model that come off or turn, what is
-- taken out of it or wound round the arm, and the sound others hear.
export type Move =
	"wrap" -- round the left forearm
	| "strap" -- a loop over the forearm, tightened
	| "splint" -- pressed along the limb and tied on
	| "inject" -- into the forearm
	| "taste" -- opened and brought to the mouth
	| "share" -- one piece after another out of the pack and to the mouth
	| "kit" -- a bag on the left arm, the right hand takes a roll out of it and puts it on
	| "sew" -- out of a case, stitched one by one, a bandage over it
	| "set" -- put down and switched on
	| "photo" -- held up to the eyes

-- What a bit of it looks like once it's off its roll or out of its foil.
-- Colours in client/ItemView.
export type Cloth =
	"gauze"
	| "olive"
	| "elastic"
	| "foam"
	| "black"
	| "tan"
	| "red"
	| "thread"
	| "steel"
	| "stew"
	| "fish"
	| "oat"
	| "tablet"
	| "coated"

export type Use = {
	move: Move,
	sound: string,
	opens: ("cap" | "tab" | "opener" | "wrap" | "rod" | "ratchet")?, -- how `piece` is worked
	piece: string?, -- the mesh the other hand works or takes
	pouch: string?, -- the mesh that's thrown away first
	takes: boolean?, -- `piece` is eaten
	cloth: Cloth?, -- what goes round the arm, or the pill
	tip: Cloth?, -- the loose end of a strap
	flat: string?, -- the mesh of a strap that lies folded; on the arm it's a loop of cloth instead
	gives: { string }?, -- items that come out of it: one after the other, or the roll that's put on
	mouth: number?, -- where a bag opens, share of its height without a handle
	feel: ("tin" | "can" | "soft" | "hard")?, -- how it opens and what a bite sounds like
	inside: Cloth?, -- what a tin is full of, or what shows where a bar is torn open
}

local uses: { [string]: Use } = {
	bandage = {
		move = "wrap",
		sound = "bandage",
		piece = "Item_Roll",
		pouch = "Item_Pouch",
		cloth = "olive",
	},
	bandage_elastic = { move = "wrap", sound = "bandage", cloth = "elastic" },
	gauze_clotweave = {
		move = "wrap",
		sound = "bandage",
		piece = "Item_Gauze",
		pouch = "Item_Pouch",
		cloth = "gauze",
	},
	tourniquet = {
		move = "strap",
		sound = "tourniquet",
		opens = "rod",
		piece = "Item_Rod",
		flat = "Item_Strap",
		cloth = "black",
		tip = "red",
	},
	tourniquet_ratchet = {
		move = "strap",
		sound = "tourniquet",
		opens = "ratchet",
		piece = "Item_Ratchet",
		flat = "Item_Strap",
		cloth = "tan",
		tip = "tan",
	},
	splint = { move = "wrap", sound = "splint", cloth = "foam" },
	splint_alu = { move = "splint", sound = "splint", gives = { "bandage_elastic" } },
	painkillers = { move = "share", sound = "pills", piece = "Item_Blister", cloth = "tablet" },
	painkiller_calmex = { move = "share", sound = "pills", piece = "Item_Blister", cloth = "coated" },
	painkiller_numbra = { move = "inject", sound = "injector" },
	medkit_pocket = { move = "kit", sound = "medkit", gives = { "gauze_clotweave" } },
	medkit_car = { move = "kit", sound = "kit", gives = { "bandage_elastic" } },
	medkit_field = { move = "kit", sound = "medkit", mouth = 0.9, gives = { "bandage" } },
	medkit_ward = {
		mouth = 1.04,
		move = "kit",
		sound = "kit",
		gives = { "bandage_elastic" },
	},
	surgery_suture = { move = "sew", sound = "surgery", piece = "Item_Packs", gives = { "bandage" } },
	surgery_kit = { move = "sew", sound = "surgery", gives = { "bandage" } },
	ration_can = { move = "taste", sound = "tin", opens = "opener", piece = "Item_Opener", feel = "tin" },
	stew_can = { move = "taste", sound = "tin", opens = "tab", piece = "Item_Tab", feel = "tin" },
	sprats_tin = {
		move = "taste",
		sound = "tin",
		opens = "tab",
		piece = "Item_Tab",
		feel = "tin",
		inside = "fish",
	},
	crackers = { move = "share", sound = "wrapper", piece = "Item_Crackers", takes = true, feel = "hard" },
	chocolate_bar = {
		move = "taste",
		sound = "wrapper",
		opens = "wrap",
		piece = "Item_Wrap",
		feel = "hard",
	},
	energy_bar = { move = "taste", sound = "wrapper", opens = "wrap", feel = "soft", inside = "oat" },
	ration_frp2 = {
		move = "share",
		sound = "wrapper",
		gives = { "crackers", "chocolate_bar", "energy_bar" },
		feel = "hard",
	},
	water_bottle = { move = "taste", sound = "bottle", opens = "cap", piece = "Item_Cap" },
	juice_carton = { move = "taste", sound = "carton", opens = "cap", piece = "Item_Cap" },
	energy_voltra = { move = "taste", sound = "can", opens = "tab", piece = "Item_Tab", feel = "can" },
	coffee_can = { move = "taste", sound = "can", opens = "tab", piece = "Item_Tab", feel = "can" },
	-- Quest tools.
	signal_beacon = { move = "set", sound = "device" },
	trail_camera = { move = "set", sound = "device" },
	field_camera = { move = "photo", sound = "device" },
}

local Using = {}

-- Our fists are a bit wider than real ones, and next to them small things looked
-- like toys. In your own hands these are drawn larger, like pistols and knives.
Using.LARGER = 1.2
local SMALL: { [Move]: boolean } = { taste = true, share = true, photo = true }
-- Big enough to fill the view as they are.
local BIG: { [string]: boolean } = { juice_carton = true, ration_frp2 = true }

-- How many times as large as it lies about it is in your own hands.
function Using.size(id: string): number
	local use = uses[id]
	return if use and SMALL[use.move] and not BIG[id] then Using.LARGER else 1
end

-- What a quest wants set down may be anything; everything else is a bag.
function Using.get(id: string, placed: boolean?): Use
	return uses[id] or { move = if placed then "set" else "kit", sound = "kit" }
end

-- The one mesh of it that matters once it's out of its pack: the roll without
-- its pouch, the crackers without the bag. Nil for all of it.
function Using.core(id: string): string?
	local use = uses[id]
	return if use and (use.pouch or use.takes) then use.piece else nil
end

function Using.known(id: string): boolean
	return uses[id] ~= nil
end

return Using
