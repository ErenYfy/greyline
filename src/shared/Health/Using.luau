--!strict
-- How each medical item, food and drink is used: the move of the hands and the
-- sound that goes with it.
export type Move =
	"wrap" -- round the left forearm
	| "swallow" -- to the mouth
	| "inject" -- against the left forearm
	| "kit" -- held in the left hand, the right one takes things out

export type Use = { move: Move, sound: string }

local uses: { [string]: Use } = {
	bandage = { move = "wrap", sound = "bandage" },
	bandage_elastic = { move = "wrap", sound = "bandage" },
	gauze_clotweave = { move = "wrap", sound = "bandage" },
	tourniquet = { move = "wrap", sound = "tourniquet" },
	tourniquet_ratchet = { move = "wrap", sound = "tourniquet" },
	splint = { move = "wrap", sound = "splint" },
	splint_alu = { move = "wrap", sound = "splint" },
	painkillers = { move = "swallow", sound = "pills" },
	painkiller_calmex = { move = "swallow", sound = "pills" },
	painkiller_numbra = { move = "inject", sound = "injector" },
	medkit_pocket = { move = "kit", sound = "kit" },
	medkit_car = { move = "kit", sound = "kit" },
	medkit_field = { move = "kit", sound = "kit" },
	medkit_ward = { move = "kit", sound = "kit" },
	surgery_suture = { move = "kit", sound = "kit" },
	surgery_kit = { move = "kit", sound = "kit" },
	ration_can = { move = "swallow", sound = "wrapper" },
	stew_can = { move = "swallow", sound = "wrapper" },
	sprats_tin = { move = "swallow", sound = "wrapper" },
	crackers = { move = "swallow", sound = "wrapper" },
	chocolate_bar = { move = "swallow", sound = "wrapper" },
	energy_bar = { move = "swallow", sound = "wrapper" },
	ration_frp2 = { move = "swallow", sound = "wrapper" },
	water_bottle = { move = "swallow", sound = "bottle" },
	juice_carton = { move = "swallow", sound = "bottle" },
	energy_voltra = { move = "swallow", sound = "bottle" },
	coffee_can = { move = "swallow", sound = "bottle" },
}

local Using = {}

function Using.get(id: string): Use
	return uses[id] or { move = "kit", sound = "kit" }
end

function Using.known(id: string): boolean
	return uses[id] ~= nil
end

return Using
