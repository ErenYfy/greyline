--!strict
-- Places on the map where a quest wants something left. The map marks each one
-- with an invisible part tagged QuestSpot whose attribute Id is one of these.
export type Spot = {
	id: string,
	name: string, -- as in "Leave it in the pharmacy"
	built: boolean, -- false until the map has it; its quests aren't offered yet
}

local list: { Spot } = {
	{ id = "gas_shop", name = "behind the gas station counter", built = true },
	{ id = "gas_garage", name = "on the workbench in the gas station garage", built = true },
	{ id = "pharmacy", name = "in the pharmacy in the town centre", built = true },
	{ id = "water_tower", name = "at the foot of the water tower", built = true },
	{ id = "sawmill", name = "in the sawmill office", built = false },
	{ id = "docks", name = "in the boat shed at the docks", built = false },
	{ id = "apartments", name = "on the top floor of the apartment blocks", built = true },
	{ id = "warehouse", name = "in the warehouse at the rail yard", built = true },
	{ id = "engine_shed", name = "on the workbench in the engine shed", built = true },
	{ id = "depot", name = "in the dispatch office of the goods depot", built = true },
	{ id = "town_hall", name = "on the mayor's desk in the town hall", built = true },
	{ id = "police", name = "on the chief's desk upstairs at the police station", built = true },
	{ id = "hotel", name = "at the hotel reception", built = true },
	{ id = "factory_office", name = "in the Foreman's office", built = false },
	{ id = "radio_hill", name = "in the hut on Radio Hill", built = false },
	{ id = "canal_bridge", name = "under the canal bridge", built = false },
}

local Spots = {}

Spots.REACH = 7 -- studs from the body's middle
Spots.TIME = 5 -- seconds to hide something
Spots.PHOTO = 2 -- to take a picture

Spots.list = list

function Spots.get(id: string): Spot?
	for _, spot in list do
		if spot.id == id then
			return spot
		end
	end
	return nil
end

return Spots
