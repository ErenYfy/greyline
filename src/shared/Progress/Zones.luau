--!strict
-- The places quests talk about, and which enemies live only there. Each is a box
-- in studs, as that part of the map was made (see Map/Here).
local Here = require("../Map/Here")

export type Box = { x: { number }, z: { number }, y: { number }? } -- from, to

export type Zone = {
	id: string,
	name: string, -- as in "on Station Street"
	part: string, -- of the map
	box: Box,
}

local list: { Zone } = {
	{
		id = "street",
		name = "on Station Street",
		part = "station_street",
		box = { x = { -84, 156 }, z = { -90, 70 } },
	},
	{
		id = "number_9",
		name = "in number 9",
		part = "station_street",
		box = { x = { 0, 38 }, z = { -32, 0 } },
	},
	{
		id = "miners_flats",
		name = "in the miners' flats",
		part = "miners_flats",
		box = { x = { -20, 100 }, z = { -106, 46 } },
	},
	{
		id = "station",
		name = "at the railway station",
		part = "station",
		box = { x = { -84, 142 }, z = { -123, 40 } },
	},
	{
		id = "station_house",
		name = "in the station building",
		part = "station",
		box = { x = { -26, 59 }, z = { -46, -17 } },
	},
	{
		id = "goods_yard",
		name = "in the goods yard",
		part = "station",
		box = { x = { 74, 142 }, z = { -51, 20 } },
	},
	{
		id = "square",
		name = "on the station square",
		part = "station",
		box = { x = { -52, 74 }, z = { -18, 40 } },
	},
	{
		id = "upper_street",
		name = "in the upper street",
		part = "station",
		box = { x = { -84, 72 }, z = { 40, 223 } },
	},
	{
		id = "flats_way",
		name = "on the way down to the flats",
		part = "station",
		box = { x = { 142, 229 }, z = { -60, 60 } },
	},
	{
		id = "goods_loft",
		name = "in the loft of the goods shed",
		part = "station",
		box = { x = { 108, 123 }, z = { -45, -19 }, y = { 11, 24 } },
	},
}

-- Enemies that are only met in one place.
local homes: { [string]: string } = {
	foreman = "goods_yard",
	guard = "goods_yard",
	dispatcher = "station_house",
	signalman = "station_house",
	nils = "miners_flats",
	arvid = "miners_flats",
	ferryman = "flats_way",
	deckhand = "flats_way",
}

-- The rest walk around, but not in every part of the map.
local roams: { [string]: { string } } = {
	drifter = { "halvard", "station_street", "miners_flats", "station" },
	miner = { "station_street", "miners_flats", "station" }, -- a drifter in the mine's clothes
	cutter = { "halvard", "station" },
	lookout = { "halvard", "station" },
	cordon = { "halvard", "station" },
	undertaker = { "halvard", "station" },
}

local Zones = {}

Zones.list = list

function Zones.get(id: string): Zone?
	for _, zone in list do
		if zone.id == id then
			return zone
		end
	end
	return nil
end

-- The only place this enemy is met in, if there is one.
function Zones.home(kind: string): Zone?
	local home = homes[kind]
	return if home then Zones.get(home) else nil
end

-- Whether the map has this place now.
function Zones.here(zone: Zone): boolean
	return Here.has(zone.part)
end

-- Whether something happened there.
function Zones.holds(zone: Zone, at: Vector3?): boolean
	local box = zone.box
	if at == nil or not Zones.here(zone) then
		return false
	end
	local p = Here.at(zone.part):Inverse() * at
	return p.X >= box.x[1]
		and p.X <= box.x[2]
		and p.Z >= box.z[1]
		and p.Z <= box.z[2]
		and (box.y == nil or (p.Y >= box.y[1] and p.Y <= box.y[2]))
end

-- Whether this enemy is met on the map there is now.
function Zones.lives(kind: string): boolean
	if Here.foe(kind) then
		return true
	end
	local home = homes[kind] and Zones.get(homes[kind])
	if home then
		return Zones.here(home)
	end
	for _, part in roams[kind] or {} do
		if Here.has(part) then
			return true
		end
	end
	return false
end

return Zones
