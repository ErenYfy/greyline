--!strict
-- Places on the map where a quest wants something left, photographed or found.
-- The server lays an invisible part tagged QuestSpot at each, whose attribute Id
-- is one of these.
local Here = require("../Map/Here")

export type Spot = {
	id: string,
	name: string, -- as in "Leave it in the pharmacy"
	part: string, -- of the map
	at: Vector3, -- in studs, as that part was made (see Map/Here)
	town: Vector3?, -- where it is in the joined town instead, as the station was made
	inside: boolean?, -- in the furniture that stands there, which has to be open
}

local list: { Spot } = {}

local function add(part: string, id: string, name: string, x: number, y: number, z: number, inside: boolean?)
	table.insert(list, { id = id, name = name, part = part, at = Vector3.new(x, y, z), inside = inside })
end

local STREET, FLATS, STATION = "station_street", "miners_flats", "station"
add(STREET, "n9_kitchen", "at the kitchen table in number 9", 29.2, 6.2, -22.6)
add(STREET, "n9_attic", "at the chimney in the attic of number 9", 12.2, 27, -14.2)
add(STREET, "n9_drawers", "in the chest of drawers in the front room of number 9", 8.2, 3.6, -14.8, true)
add(STREET, "n9_trunk", "in the trunk in the parents' bedroom of number 9", 29.9, 13.6, -6.4, true)
add(STREET, "n9_safe", "in the safe in the locked workroom of number 9", 3.8, 2.4, -2.3, true)
add(STREET, "market", "on the counter of Dagmar's Market", 70.4, 6.2, -12.2)
add(STREET, "bus_shelter", "in the bus shelter", 105, 4.5, 35)
list[#list].town = Vector3.new(360, -11.5, 12.5) -- the bus stops at the flats there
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
add(STATION, "waiting_room", "by the stove in the waiting room", -1.4, 2.6, -30)
add(
	STATION,
	"master_desk",
	"on the station master's desk, upstairs in the railway station",
	16.3,
	17.6,
	-43.4
)
add(
	STATION,
	"master_flat",
	"in the station master's flat, upstairs in the railway station",
	28.9,
	18.3,
	-29.6
)
add(STATION, "goods_office", "on the clerk's desk in the goods shed", 87.2, 6.4, -22.7)
add(STATION, "goods_family", "under the stairs in the goods shed", 106, 3.6, -26.5)
add(STATION, "supplies", "at the crates with the medicine in the goods shed", 103.8, 6, -38.4)
add(STATION, "lockup", "in the lock-up of the goods shed", 115.4, 5, -37.4)
add(STATION, "army_lorry", "at the army lorry in the goods yard", 107.4, 3.4, -2.2)
add(STATION, "weigh_hut", "on the scales in the weighbridge hut", 85.4, 3.7, 9.2)
add(STATION, "coal_hut", "on the bench in the coal man's hut", -56.8, 3.1, -21.8)
add(STATION, "water_tower", "at the iron door of the water tower", -77.4, 2, -46.8)
add(STATION, "locomotive", "at the engine in front of the night train", 98, -0.5, -61.6)
add(STATION, "footbridge", "on the footbridge over the tracks", -42, 14, -74)
add(STATION, "bridge_stairs", "under the stairs of the footbridge", -32.6, 1.4, -58)
add(STATION, "line_hut", "on the table in the hut across the line", 66.7, 3.1, -103.6)
add(STATION, "tent_lists", "at the typewriter in the army tent on the square", 41.7, 2.9, 5.5)
add(STATION, "medical_tent", "on the table in the medical tent on the square", -0.7, 2.9, 19)
add(STATION, "generator", "at the generator behind the tents on the square", 43.4, 2.4, -7.6)
add(STATION, "wheel", "at the big wheel on the square", -34.4, 2, 8.2)
add(STATION, "kiosk", "in the newspaper kiosk on the square", -17.4, 3.6, -3.8)
add(STATION, "garden_hut", "on the crate in the second hut of the allotments", 211.6, -6.4, -22.4)
add(STATION, "road_house", "in the ruined house on the road to the flats", 136.6, 3.7, 54.4)

local Spots = {}

Spots.REACH = 7 -- studs from the body's middle
Spots.TIME = 5 -- seconds to hide something
Spots.PHOTO = 2 -- to take a picture

Spots.list = list

-- Whether the map has this place now.
function Spots.here(spot: Spot): boolean
	return Here.has(spot.part)
end

function Spots.at(spot: Spot): Vector3
	if spot.town and Here.has(STATION) then
		return Here.at(STATION) * spot.town
	end
	return Here.at(spot.part) * spot.at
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
