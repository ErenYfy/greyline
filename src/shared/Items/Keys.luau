--!strict
-- Keys to locked doors. A door's mark on the map names its key; the freight
-- gate's own key is in Items/Raid.
local Here = require("../Map/Here")
local Types = require("./Types")

local function key(
	id: string,
	name: string,
	short: string,
	uses: number,
	price: number,
	part: string?
): Types.Def
	return {
		id = id,
		name = name,
		short = short,
		size = { w = 1, h = 1 },
		weight = 0.02,
		price = price,
		stack = 1,
		slots = {},
		key = { uses = uses, part = part or Here.OLD },
	}
end

return {
	key("key_factory_lab", "Factory cold lab key", "Lab key", 6, 120000),
	key("key_pharmacy_back", "Pharmacy back room key", "Pharmacy", 10, 62000),
	key("key_depot_desk", "Rail depot dispatcher's key", "Depot", 10, 48000),
	key("key_apartment_3b", "Apartment 3B key", "Apt 3B", 12, 38000),
	key("key_dock_cage", "Dock cage key", "Dock cage", 12, 34000),
	key("key_town_archive", "Town archive key", "Archive", 12, 32000),
	key("key_yard_office", "Rail yard office key", "Yard office", 15, 26000),
	key("key_garage_locker", "Petrol station garage key", "Garage", 15, 20000),
	key("key_flat_1_right", "Miners' flats key, first floor right", "Flat 1R", 10, 34000, "miners_flats"),
	key("key_n9_workroom", "Station Street 9 work room key", "No. 9", 12, 30000, "station_street"),
	key("key_sawmill_shed", "Sawmill shed key", "Shed", 20, 15000),
}
