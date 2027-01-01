--!strict
-- Rooms of the hideout that were drawn as one, floor and ceiling and all: each
-- level is two models on the shelf Props, and here is what comes with them. A
-- game without these models shows the room of Stations instead.
local CellarRooms = require("./CellarRooms")
local Draw = require("./Draw")
local Props = require("../Map/Props")
local Renewed = require("../Map/Renewed")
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

-- What stands in it stops feet.
local function stops(part: Draw.Part, spot: Spots.Spot, solids: { { { number } } })
	for _, solid in solids do
		local ax, az = Spots.at(spot, solid[1][1], solid[1][2])
		local bx, bz = Spots.at(spot, solid[2][1], solid[2][2])
		part.main:box(
			"concrete",
			Draw.RAW,
			{ math.min(ax, bx), spot.y + solid[1][3], math.min(az, bz) },
			{ math.max(ax, bx), spot.y + solid[2][3], math.max(az, bz) },
			{ clear = 1 }
		)
	end
end

-- The same for the hall between the rooms, by how far the whole shelter is.
local HALL: Spots.Spot = { id = "hall", x = 0, z = 0, turn = 0, y = 0 }

-- `wing` is the bare walls, floors and vaults of the rooms behind the east wall.
function Cellar.shell(stage: number): { string }
	local names = {}
	for _, id in { "hall", "wing" } do
		local name = `Props/{prop(id, stage)}`
		table.insert(names, name)
		table.insert(names, `{name}_lid`)
		table.insert(names, `{name}_near`)
	end
	return names
end

function Cellar.hall(part: Draw.Part, stage: number)
	for _, id in { "hall", "wing" } do
		local name = prop(id, stage)
		part.main:prop(name, 0, 0, 0)
		part.lid:prop(`{name}_lid`, 0, 0, 0)
		part.near:prop(`{name}_near`, 0, 0, 0)
	end
	local look = CellarRooms.hall[stage + 1]
	stops(part, HALL, look.solids)
	for _, lamp in look.lamps do
		part.fire:light(lamp.at[1], lamp.at[3], -lamp.at[2], lamp.range, lamp.bright, lamp.colour)
	end
end

-- The furniture of the small corners in the same look, and the paint, tiles and
-- floors of the rooms behind the east wall: all of it or none.
local renewed: { [string]: string } = {}
for _, id in Renewed do
	renewed[id] = `cellar_thing_{id}`
end

function Cellar.things(): { string }
	local names = {}
	for _, id in Renewed do
		table.insert(names, `Props/{renewed[id]}`)
	end
	for id in Props do
		if string.sub(id, 1, 12) == "cellar_coat_" then
			table.insert(names, `Props/{id}`)
		end
	end
	return names
end

-- What somebody with nothing has put together before the stations are built. Each
-- is one model; while any of them is missing, the old heaps lie there.
local CAMP = {
	"ashes",
	"cleaning",
	"clothes",
	"cooking",
	"drips",
	"keepsakes",
	"lifting",
	"pantry",
	"planning",
	"reading",
	"sweeping",
	"washing",
}

function Cellar.camp(): { string }
	local names = {}
	for _, id in CAMP do
		table.insert(names, `Props/cellar_thing_camp_{id}`)
	end
	return names
end

-- Of things that stand in for each other, leaves those there are models of.
function Cellar.settle(part: Draw.Part, camp: boolean): Draw.Part
	for _, sketch in { part.main, part.lid, part.near, part.fire } do
		for i = #sketch.pieces, 1, -1 do
			local only = sketch.pieces[i].camp
			if only ~= nil and only ~= camp then
				table.remove(sketch.pieces, i)
			end
		end
	end
	return part
end

-- Puts the drawn things into a part. With `id` it is that station at `level`, and
-- its paint goes for the drawn one; the drawn floors have their own dirt.
function Cellar.renew(part: Draw.Part, id: string?, level: number?): Draw.Part
	for _, sketch in { part.main, part.lid, part.near, part.fire } do
		for i = #sketch.pieces, 1, -1 do
			local piece = sketch.pieces[i]
			if piece.kind == "prop" then
				piece.id = renewed[piece.id] or piece.id
			elseif id and (piece.coat or piece.kind == "overlay") then
				table.remove(sketch.pieces, i)
			end
		end
	end
	local name = `cellar_coat_{id}_{level}`
	if id and Props[name] then
		local spot = Spots.spot(id)
		-- The range's pads are drawn where they are, its front isn't their middle.
		local x, y, z, turn = spot.x, spot.y, spot.z, spot.turn
		if id == "range" then
			x, y, z, turn = 0, 0, 0, 0
		end
		part.main:prop(name, x, y, z, turn)
		if Props[`{name}_near`] then
			part.near:prop(`{name}_near`, x, y, z, turn)
		end
	end
	return part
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
	stops(room.part, spot, look.solids)
end

-- Things of the game that lie about in it: where the middle of the underside is,
-- in the world. What hangs on a wall has its side to it: it lies there as on a
-- floor that stands upright, long side level and its top up.
local HANGS = CFrame.Angles(-math.pi / 2, 0, 0) * CFrame.Angles(0, math.pi / 2, 0)

function Cellar.items(
	id: string,
	level: number
): { { id: string, look: string?, at: CFrame, along: boolean?, upright: boolean? } }
	local spot = Spots.spot(id)
	local list: { { id: string, look: string?, at: CFrame, along: boolean?, upright: boolean? } } = {}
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
