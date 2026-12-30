--!strict
-- Places on the map where a quest wants something left, photographed or found.
-- The old town marks each one with an invisible part tagged QuestSpot whose
-- attribute Id is one of these. For the newer parts of the map the server makes
-- that part itself, from `at`.
local Here = require("../Map/Here")

export type Spot = {
	id: string,
	area: string?, -- the zone in Map/Areas it is in
	name: string, -- as in "Leave it in the pharmacy"
	built: boolean, -- false until the map has it; its quests aren't offered yet
	part: string?, -- of the map; the old town when left out
	at: Vector3?, -- in studs, as that part was made (see Map/Here)
	inside: boolean?, -- in the furniture that stands there, which has to be open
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

local function add(part: string, id: string, name: string, x: number, y: number, z: number, inside: boolean?)
	table.insert(
		list,
		{ id = id, name = name, built = true, part = part, at = Vector3.new(x, y, z), inside = inside }
	)
end

local STREET, FLATS, STATION = "station_street", "miners_flats", "station"
add(STREET, "n9_kitchen", "at the kitchen table in number 9", 29.2, 6.2, -22.6)
add(STREET, "n9_attic", "at the chimney in the attic of number 9", 12.2, 27, -14.2)
add(STREET, "n9_drawers", "in the chest of drawers in the front room of number 9", 8.2, 3.6, -14.8, true)
add(STREET, "n9_trunk", "in the trunk in the parents' bedroom of number 9", 29.9, 13.6, -6.4, true)
add(STREET, "market", "on the counter of Dagmar's Market", 70.4, 6.2, -12.2)
add(STREET, "bus_shelter", "in the bus shelter", 105, 4.5, 35)
add(STREET, "roadblock", "at the army radio near the roadblock", -39.6, 0, 13.8)
add(STREET, "burnt_house", "in the burnt house in Station Street", 62, 5, 48)
add(FLATS, "flat_clock", "on the dresser in the old woman's flat, ground floor left", 13.5, 7.6, -7.4)
add(FLATS, "flat_radio", "on the table with the radio, first floor right", 28, 17.8, -4.6)
add(FLATS, "flat_balcony", "on the balcony of the lookout, third floor right", 30.6, 38.4, -36)
add(STATION, "telegraph", "at the telegraph, upstairs in the railway station", 14.2, 17.6, -29.4)
add(STATION, "ticket_safe", "at the safe in the ticket office of the railway station", 30.2, 2.6, -29)
add(STATION, "left_luggage", "on the table in the luggage office of the railway station", 33.6, 3.8, -42.8)
add(STATION, "signal_box", "at the desk up in the signal box", -56.6, 14.2, -47.9)
add(STATION, "night_train", "in the second compartment of the train at the platform", 30.2, 3.7, -63.2)
add(STATION, "goods_loft", "in the loft of the goods shed", 115, 12.2, -30)
add(STATION, "post_archive", "on the table in the archive, upstairs in the post office", -18.2, 12.4, 143)

local Spots = {}

Spots.REACH = 7 -- studs from the body's middle
Spots.TIME = 5 -- seconds to hide something
Spots.PHOTO = 2 -- to take a picture

Spots.list = list

-- Whether the map has this place now.
function Spots.here(spot: Spot): boolean
	return spot.built and Here.has(spot.part or Here.OLD)
end

-- Where it is, when the map doesn't mark it by itself.
function Spots.at(spot: Spot): Vector3?
	return if spot.at then Here.at(spot.part or Here.OLD) * spot.at else nil
end

function Spots.get(id: string): Spot?
	for _, spot in list do
		if spot.id == id then
			return spot
		end
	end
	return nil
end

return Spots
