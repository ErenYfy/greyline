--!strict
-- How each medical item, food, drink and quest tool is used: the move of the
-- hands (View/UsePose), the pieces of the model that come off or turn, and the
-- sound that goes with it.
export type Move =
	"wrap" -- round the left forearm
	| "strap" -- laid on the forearm and tightened
	| "splint" -- pressed along the forearm
	| "inject" -- into the forearm
	| "taste" -- opened and brought to the mouth
	| "share" -- one piece after another out of the pack and to the mouth
	| "kit" -- a bag in the left hand, the right one takes things out
	| "sew" -- an open case in front, needle and thread on the forearm
	| "set" -- put down and switched on
	| "photo" -- held up to the eyes

export type Use = {
	move: Move,
	sound: string,
	opens: ("cap" | "tab" | "opener" | "wrap" | "rod" | "ratchet")?, -- how `piece` is worked
	piece: string?, -- the mesh the other hand works or takes
	pouch: string?, -- the mesh that's thrown away first
	takes: boolean?, -- `piece` is eaten
}

local uses: { [string]: Use } = {
	bandage = { move = "wrap", sound = "bandage", piece = "Item_Roll", pouch = "Item_Pouch" },
	bandage_elastic = { move = "wrap", sound = "bandage" },
	gauze_clotweave = { move = "wrap", sound = "bandage", piece = "Item_Gauze", pouch = "Item_Pouch" },
	tourniquet = { move = "strap", sound = "tourniquet", opens = "rod", piece = "Item_Rod" },
	tourniquet_ratchet = { move = "strap", sound = "tourniquet", opens = "ratchet", piece = "Item_Ratchet" },
	splint = { move = "wrap", sound = "splint" },
	splint_alu = { move = "splint", sound = "splint" },
	painkillers = { move = "share", sound = "pills", piece = "Item_Blister" },
	painkiller_calmex = { move = "share", sound = "pills", piece = "Item_Blister" },
	painkiller_numbra = { move = "inject", sound = "injector" },
	medkit_pocket = { move = "kit", sound = "medkit" },
	medkit_car = { move = "kit", sound = "kit" },
	medkit_field = { move = "kit", sound = "medkit" },
	medkit_ward = { move = "kit", sound = "kit" },
	surgery_suture = { move = "sew", sound = "surgery", piece = "Item_Packs" },
	surgery_kit = { move = "sew", sound = "surgery" },
	ration_can = { move = "taste", sound = "tin", opens = "opener", piece = "Item_Opener" },
	stew_can = { move = "taste", sound = "tin", opens = "tab", piece = "Item_Tab" },
	sprats_tin = { move = "taste", sound = "tin", opens = "tab", piece = "Item_Tab" },
	crackers = { move = "share", sound = "wrapper", piece = "Item_Crackers", takes = true },
	chocolate_bar = { move = "taste", sound = "wrapper", opens = "wrap", piece = "Item_Wrap" },
	energy_bar = { move = "taste", sound = "wrapper", opens = "wrap" },
	ration_frp2 = { move = "share", sound = "wrapper" },
	water_bottle = { move = "taste", sound = "bottle", opens = "cap", piece = "Item_Cap" },
	juice_carton = { move = "taste", sound = "carton", opens = "cap", piece = "Item_Cap" },
	energy_voltra = { move = "taste", sound = "can", opens = "tab", piece = "Item_Tab" },
	coffee_can = { move = "taste", sound = "can", opens = "tab", piece = "Item_Tab" },
	-- Quest tools.
	signal_beacon = { move = "set", sound = "device" },
	trail_camera = { move = "set", sound = "device" },
	field_camera = { move = "photo", sound = "device" },
}

local Using = {}

-- What a quest wants set down may be anything; everything else is a bag.
function Using.get(id: string, placed: boolean?): Use
	return uses[id] or { move = if placed then "set" else "kit", sound = "kit" }
end

function Using.known(id: string): boolean
	return uses[id] ~= nil
end

return Using
