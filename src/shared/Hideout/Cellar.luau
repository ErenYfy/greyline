--!strict
-- Rooms of the hideout that were drawn as one, floor and ceiling and all: each
-- level is two models on the shelf Props, and here is what comes with them. A
-- game without these models shows the room of Stations instead.
local CellarRooms = require("./CellarRooms")
local Draw = require("./Draw")
local Spots = require("./Spots")

local Cellar = {}

-- Where one stands to look at them, beside the page on the right: studs to the
-- right, deep and high, then degrees to the right and the field of view.
local VIEW = { x = 3, deep = -1.4, high = 6.2, turn = 7, down = 5, field = 56 }

local function prop(id: string, level: number): string
	return `cellar_{id}_{level}`
end

-- The models it takes, or nil when nobody has drawn this room.
function Cellar.needs(id: string, level: number): { string }?
	local looks = CellarRooms[id]
	local look = looks and looks[level + 1]
	if look == nil or #look.lamps == 0 then -- some stations never stand at level 0
		return nil
	end
	return { `Props/{prop(id, level)}`, `Props/{prop(id, level)}_lid` }
end

function Cellar.dress(room: Draw.Room, level: number)
	local spot = room.spot
	local look = CellarRooms[spot.id][level + 1]
	local x, z = Spots.at(spot, 0, 0)
	room.part.main:prop(prop(spot.id, level), x, spot.y, z, spot.turn)
	room.part.lid:prop(`{prop(spot.id, level)}_lid`, x, spot.y, z, spot.turn)
	for _, lamp in look.lamps do
		local lx, lz = Spots.at(spot, lamp.at[1], lamp.at[2])
		local layer = if lamp.fire then room.part.fire else room.part.main
		layer:light(lx, spot.y + lamp.at[3], lz, lamp.range, lamp.bright, lamp.colour)
	end
	for _, solid in look.solids do
		local ax, az = Spots.at(spot, solid[1][1], solid[1][2])
		local bx, bz = Spots.at(spot, solid[2][1], solid[2][2])
		room.part.main:box(
			"concrete",
			Draw.RAW,
			{ math.min(ax, bx), spot.y + solid[1][3], math.min(az, bz) },
			{ math.max(ax, bx), spot.y + solid[2][3], math.max(az, bz) },
			{ clear = 1 }
		)
	end
end

-- Things of the game that lie about in it: where the middle of the underside is,
-- in the world. What hangs on a wall has its side to it: it lies there as on a
-- floor that stands upright, long side level and its top up.
local HANGS = CFrame.Angles(-math.pi / 2, 0, 0) * CFrame.Angles(0, math.pi / 2, 0)

function Cellar.items(id: string, level: number): { { id: string, at: CFrame } }
	local spot, list = Spots.spot(id), {}
	for _, item in CellarRooms[id][level + 1].items do
		local x, z = Spots.at(spot, item.at[1], item.at[2])
		table.insert(list, {
			id = item.id,
			at = CFrame.new(x, spot.y + item.at[3], z)
				* CFrame.Angles(0, math.rad(item.turn + spot.turn), 0)
				* (if item.hangs then HANGS else CFrame.identity),
		})
	end
	return list
end

-- The look into it with the page open, and how wide.
function Cellar.view(id: string): (CFrame, number)
	local spot = Spots.spot(id)
	local x, z = Spots.at(spot, VIEW.x, VIEW.deep)
	return CFrame.new(x, spot.y + VIEW.high, z)
		* CFrame.Angles(0, math.rad(spot.turn - VIEW.turn), 0)
		* CFrame.Angles(math.rad(-VIEW.down), 0, 0),
		VIEW.field
end

return Cellar
