--!strict
-- The places quests talk about, and which enemies live only there. In the old
-- town `area` is the zone of one in Map/Areas. Places of the newer parts of the
-- map have a box instead, in studs as that part was made (see Map/Here).
local Here = require("../Map/Here")

export type Box = { x: { number }, z: { number }, y: { number }? } -- from, to

export type Zone = {
	id: string,
	area: string?,
	name: string, -- as in "in the town centre"
	built: boolean, -- false until the map has it; its quests aren't offered yet
	part: string?, -- of the map; the old town when left out
	box: Box?,
}

local list: { Zone } = {
	{ id = "gas", area = "Gas station", name = "at the gas station", built = true },
	{ id = "town", area = "Town centre", name = "in the town centre", built = true },
	{ id = "apartments", area = "Apartment blocks", name = "in the apartment blocks", built = true },
	{ id = "yard", area = "Rail yard", name = "in the rail yard", built = true },
	{ id = "sawmill", area = "Sawmill", name = "at the sawmill", built = true },
	{ id = "radio", area = "Radio hill", name = "on Radio Hill", built = true },
	{ id = "factory", area = "Factory", name = "in the factory", built = true },
	{ id = "docks", area = "Docks", name = "at the docks", built = true },
	{
		id = "street",
		name = "on Station Street",
		built = true,
		part = "station_street",
		box = { x = { -84, 156 }, z = { -90, 70 } },
	},
	{
		id = "number_9",
		name = "in number 9",
		built = true,
		part = "station_street",
		box = { x = { 0, 38 }, z = { -32, 0 } },
	},
	{
		id = "miners_flats",
		name = "in the miners' flats",
		built = true,
		part = "miners_flats",
		box = { x = { 0, 40 }, z = { -34, 0 } },
	},
	{
		id = "station",
		name = "at the railway station",
		built = true,
		part = "station",
		box = { x = { -84, 142 }, z = { -123, 40 } },
	},
}

-- Enemies that are only met in one place.
local homes: { [string]: string } = {
	foreman = "factory",
	guard = "factory",
	dispatcher = "yard",
	signalman = "yard",
	nils = "apartments",
	arvid = "apartments",
	ferryman = "docks",
	deckhand = "docks",
}

-- The rest walk around, but not in every part of the map.
local roams: { [string]: { string } } = {
	drifter = { "halvard", "station_street", "miners_flats", "station" },
	miner = { "station_street", "miners_flats", "station" }, -- a drifter in the mine's clothes
	cutter = { "halvard" },
	lookout = { "halvard" },
	cordon = { "halvard" },
	undertaker = { "halvard" },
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
	return zone.built and Here.has(zone.part or Here.OLD)
end

-- Whether something happened there. `area` is where in the old town it was.
function Zones.holds(zone: Zone, area: string?, at: Vector3?): boolean
	local box = zone.box
	if box == nil then
		return zone.area == area
	elseif at == nil or not Zones.here(zone) then
		return false
	end
	local p = Here.at(zone.part or Here.OLD):Inverse() * at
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
