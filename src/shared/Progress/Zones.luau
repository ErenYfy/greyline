--!strict
-- The parts of the map quests talk about, and which enemies live only there.
-- `area` is the zone of one in Map/Areas.
export type Zone = {
	id: string,
	area: string,
	name: string, -- as in "in the town centre"
	built: boolean, -- false until the map has it; its quests aren't offered yet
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

-- Whether the map has the place this enemy lives in.
function Zones.lives(kind: string): boolean
	local zone = Zones.home(kind)
	return zone == nil or zone.built
end

return Zones
