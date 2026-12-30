--!strict
-- Places on the map where a quest wants something left. The map marks each one
-- with an invisible part tagged QuestSpot whose attribute Id is one of these.
export type Spot = {
	id: string,
	area: string, -- the zone in Map/Areas it is in
	name: string, -- as in "Leave it in the pharmacy"
	built: boolean, -- false until the map has it; its quests aren't offered yet
}

local list: { Spot } = {
	{ id = "gas_shop", area = "Gas station", name = "behind the gas station counter", built = true },
	{
		id = "gas_garage",
		area = "Gas station",
		name = "on the workbench in the gas station garage",
		built = true,
	},
	{ id = "pharmacy", area = "Town centre", name = "in the pharmacy in the town centre", built = true },
	{ id = "water_tower", area = "Town centre", name = "at the foot of the water tower", built = true },
	{ id = "sawmill", area = "Sawmill", name = "in the sawmill office", built = true },
	{ id = "docks", area = "Docks", name = "in the boat shed at the docks", built = true },
	{
		id = "apartments",
		area = "Apartment blocks",
		name = "on the top floor of the apartment blocks",
		built = true,
	},
	{ id = "warehouse", area = "Rail yard", name = "in the warehouse at the rail yard", built = true },
	{ id = "engine_shed", area = "Rail yard", name = "on the workbench in the engine shed", built = true },
	{ id = "depot", area = "Rail yard", name = "in the dispatch office of the goods depot", built = true },
	{ id = "town_hall", area = "Town centre", name = "on the mayor's desk in the town hall", built = true },
	{
		id = "police",
		area = "Town centre",
		name = "on the chief's desk upstairs at the police station",
		built = true,
	},
	{ id = "hotel", area = "Town centre", name = "at the hotel reception", built = true },
	{ id = "factory_office", area = "Factory", name = "in the Foreman's office", built = true },
	{ id = "radio_hill", area = "Radio hill", name = "in the hut on Radio Hill", built = true },
	{ id = "canal_bridge", area = "Canal bridge", name = "under the canal bridge", built = true },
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
