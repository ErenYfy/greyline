--!strict
-- The doors, windows and stairs of every building, found quickly by place. The
-- map fills it once; enemies ask it when they hold a room or hide in one.
local Sketch = require("../Map/Sketch")

export type Place = {
	kind: "window" | "door" | "stairs",
	at: Vector3, -- the middle of it, on the floor
	out: Vector3, -- flat; outside for an outer wall, away from stairs
	side: Vector3, -- flat, along the wall
	wide: number,
	low: number, -- from the floor
	high: number,
}

local Places = {}

local CELL = 32 -- studs
local FLOOR = 5 -- higher or lower than this is another floor

local cells: { [number]: { Place } } = {}

local function key(x: number, z: number): number
	return x * 4096 + z
end

function Places.clear()
	table.clear(cells)
end

function Places.add(openings: { Sketch.Opening })
	for _, opening in openings do
		local out = Vector3.new(opening.out[1], 0, opening.out[2])
		local at = Vector3.new(opening.at[1], opening.at[2], opening.at[3])
		local place: Place = {
			kind = opening.kind,
			at = at,
			out = out,
			side = Vector3.new(-out.Z, 0, out.X),
			wide = opening.wide,
			low = opening.low,
			high = opening.high,
		}
		local cell = key(at.X // CELL, at.Z // CELL)
		cells[cell] = cells[cell] or {}
		table.insert(cells[cell], place)
	end
end

-- Everything on this floor within `reach`, nearest first.
function Places.near(at: Vector3, reach: number): { Place }
	local found: { { place: Place, away: number } } = {}
	for x = (at.X - reach) // CELL, (at.X + reach) // CELL do
		for z = (at.Z - reach) // CELL, (at.Z + reach) // CELL do
			for _, place in cells[key(x, z)] or {} do
				local offset = place.at - at
				local away = math.sqrt(offset.X ^ 2 + offset.Z ^ 2)
				if away <= reach and math.abs(offset.Y) < FLOOR then
					table.insert(found, { place = place, away = away })
				end
			end
		end
	end
	table.sort(found, function(a: { place: Place, away: number }, b: { place: Place, away: number })
		return a.away < b.away
	end)
	local list: { Place } = {}
	for i, one in found do
		list[i] = one.place
	end
	return list
end

return Places
