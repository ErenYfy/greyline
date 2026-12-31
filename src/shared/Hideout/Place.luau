--!strict
-- The hideout as a place: an old shelter under Halvard. One big hall, open from
-- end to end, with the stations round it on floors of different heights, and
-- more behind its east wall. All plain data (see Map/Sketch), so the game, the
-- specs and the offline pictures show the same.
--
-- Where everything is: Spots. What stands there: Stations (the big ones),
-- Corners (the small ones) and Shell (the shelter itself), written with Draw.
local Cellar = require("./Cellar")
local Corners = require("./Corners")
local Draw = require("./Draw")
local Shell = require("./Shell")
local Spots = require("./Spots")
local Stations = require("./Stations")

export type Part = Draw.Part
export type Spot = Spots.Spot
export type Floor = Spots.Floor

local Place = {}

-- The look from above, with room for a row of tiles below (Hideout/HideoutLayout).
Place.above = { eye = Vector3.new(15, 124, 108), at = Vector3.new(15, 0, 2), field = 36 }

Place.HIGH, Place.TOP = Spots.HIGH, Spots.TOP
Place.HALL, Place.RANGE = Spots.HALL, Spots.RANGE
Place.WING, Place.BREACH = Spots.WING, Spots.BREACH
Place.spots, Place.floors = Spots.spots, Spots.floors
Place.spot, Place.size, Place.at = Spots.spot, Spots.size, Spots.at
Place.inside, Place.floor = Spots.inside, Spots.floor

local levels = table.clone(Stations)
for id, looks in Corners.levels do
	levels[id] = looks
end
Place.levels = levels

-- How far the whole shelter has come, from the levels of all stations: 0 as it
-- was found, 1 cleaned up, 2 finished.
function Place.stage(done: { [string]: number }): number
	local sum = 0
	for _, spot in Place.spots do
		sum += (done[spot.id] or 0) - (if spot.id == "stash" then 1 else 0)
	end
	return if sum >= 36 then 2 elseif sum >= 8 then 1 else 0
end

-- Whether anybody knows of a station yet: some lie behind another one.
function Place.known(id: string, done: { [string]: number }): boolean
	local behind = Place.spot(id).behind
	return behind == nil or (done[behind] or 0) >= #levels[behind]
end

-- One station at a level, 0 for one nobody has touched. `worn` are the gear
-- stands that have something on them. `drawn` takes the room as it was drawn in
-- one piece, where there is one (Cellar).
function Place.room(id: string, level: number, worn: { [number]: boolean }?, drawn: boolean?): Part
	local room = { spot = Place.spot(id), part = Draw.part(), worn = worn }
	if drawn then
		Cellar.dress(room, level)
		return room.part
	end
	local dress = if level > 0 then levels[id][level] else Corners.bare[id] or Draw.abandoned
	assert(dress, `{id} has no level {level}`)(room)
	return room.part
end

-- What stands before a station while its next level is being built.
function Place.site(id: string): Part
	local spot = Place.spot(id)
	local room: Draw.Room = { spot = spot, part = Draw.part() }
	if spot.wide then
		local x = spot.wide - 0.6
		Draw.put(room, "cone", -x, 0.4, 10, 0, 0.8)
		Draw.put(room, "cone", x, 0.4, 50, 0, 0.8)
		return room.part
	end
	Draw.put(room, "pallet", -8.4, 2.6, 5)
	Draw.put(room, "carton_pile", -8.4, 2.6, 20, 0.62)
	Draw.put(room, "cone", -5, 1.2, 10)
	Draw.put(room, "cone", 5, 1.2, 50)
	Draw.put(room, "wood_crate", 8.4, 2.6, 6)
	return room.part
end

-- Everything that isn't a station, at a stage.
Place.shell = Shell

return Place
