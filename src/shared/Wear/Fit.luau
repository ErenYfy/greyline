--!strict
-- The one rule that puts gear on a soldier. There are no numbers per item here:
-- everything comes from the models through Shapes/.
--
--  * Every model is made around the centre of the body part it is worn on, so
--    on a bare body it simply goes there.
--  * On the torso, gear is worn in layers: uniform, armor, rig, pack. Each layer
--    moves out until it lies on the ones below. Front and back pieces only move,
--    the straps between them get longer.
--  * Helmet parts sit where their own model says for that helmet, and hinged
--    ones swing around their own hinge.
local Pressed = require("./Pressed")
local Shapes = require("./Shapes")
local Surface = require("./Surface")
local Types = require("./Types")

type Shape = Types.Shape
type Placed = Types.Placed

export type Pose = {
	packEmptied: number?, -- of a dead one that was searched: 1 is half of it, 2 all
	visorDown: boolean?,
	nightVisionDown: boolean?,
	lying: boolean?,
}

local Fit = {}

-- Pieces between these planes are straps that stretch (CUT in tools/wear/gear.py).
local MIDDLE = 0.36
-- How far an armband stands off an arm guard.
local BAND = 0.02
-- A mask with a piece bigger than this every way goes over the head, and a cap that much
-- bigger clears every hood there is.
local HOOD, OVER = 1.2, 1.06
-- Lying down the head is far back, where the top of a bag was: it slides down the back.
local SLIDES_DOWN = 0.4
local LAYERS: { [string]: number } = { uniform = 0, armor = 1, carrier = 1, rig = 2, pack = 3 }

local function layer(id: string): number?
	local shape = Shapes.get(id)
	return if shape then LAYERS[shape.kind] else nil
end

local function place(list: { Placed }, id: string, shape: Shape, move: (Types.Piece) -> (CFrame, Vector3))
	for _, piece in shape.pieces do
		local offset, size = move(piece)
		table.insert(list, { item = id, name = piece.name, body = piece.body, offset = offset, size = size })
	end
end

local function torso(list: { Placed }, ids: { string }, lying: boolean)
	local worn: { [Surface.Face]: Surface.Map } = { front = {}, back = {}, top = {} }
	table.sort(ids, function(a, b)
		return (layer(a) :: number) < (layer(b) :: number)
	end)
	for _, id in ids do
		local shape = Shapes.get(id) :: Shape
		local surface: { [string]: string } = shape.surface or {}
		local function push(face: Surface.Face, up: number): number
			local inside = surface[face .. "In"]
			local straps = shape.kind == "pack" and face == "front"
			return if inside then Surface.push(face, worn[face], Surface.read(inside), up, straps) else 0
		end
		local up = push("top", 0)
		local front, back = push("front", up), push("back", up)
		local function depth(z: number): number
			local share = math.clamp((z + MIDDLE) / (2 * MIDDLE), 0, 1)
			return z - front + share * (front + back)
		end
		place(list, id, shape, function(piece)
			local centre, size = piece.centre, piece.size
			if piece.body ~= "UpperTorso" then
				return CFrame.new(centre), size
			end
			local near, far = depth(centre.Z - size.Z / 2), depth(centre.Z + size.Z / 2)
			local down = if lying and shape.kind == "pack" and centre.Z > MIDDLE then SLIDES_DOWN else 0
			return CFrame.new(centre.X, centre.Y + up - down, (near + far) / 2),
				Vector3.new(size.X, size.Y, far - near)
		end)
		local function add(face: Surface.Face, out: number)
			local outside = surface[face .. "Out"]
			if outside then
				Surface.add(face, worn[face], Surface.read(outside), out, up)
			end
		end
		add("front", front)
		add("back", back)
		add("top", up)
	end
end

-- The box around some pieces.
local function box(pieces: { Types.Piece }): (Vector3, Vector3)
	local low, high = Vector3.one * math.huge, -Vector3.one * math.huge
	for _, piece in pieces do
		low = low:Min(piece.centre - piece.size / 2)
		high = high:Max(piece.centre + piece.size / 2)
	end
	return low, high
end

-- An armband goes around the arm, and around an arm guard if there is one.
local function band(list: { Placed }, id: string, shape: Shape, layers: { string })
	local guards: { Types.Piece } = {}
	for _, other in layers do
		local over = Shapes.get(other) :: Shape
		if over.kind ~= "uniform" then
			for _, piece in over.pieces do
				if piece.body == shape.pieces[1].body then
					table.insert(guards, piece)
				end
			end
		end
	end
	-- The strap itself must clear the guard, not only the tab on it.
	local strap = shape.pieces[1]
	for _, piece in shape.pieces do
		if piece.size.Magnitude > strap.size.Magnitude then
			strap = piece
		end
	end
	local low, high = box({ strap })
	local margin = Vector3.new(BAND, 0, BAND)
	local guardLow, guardHigh = box(guards)
	local newLow, newHigh = low:Min(guardLow - margin), high:Max(guardHigh + margin)
	local wider = (newHigh - newLow) / (high - low)
	local scale = Vector3.new(wider.X, 1, wider.Z)
	local shift = Vector3.new((newLow + newHigh).X - (low + high).X, 0, (newLow + newHigh).Z - (low + high).Z)
		/ 2
	local middle = (low + high) / 2
	place(list, id, shape, function(piece)
		return CFrame.new(middle + shift + (piece.centre - middle) * scale), piece.size * scale
	end)
end

-- Things on the head: helmet parts on their seat, and anything with a hinge.
local function head(
	list: { Placed },
	id: string,
	shape: Shape,
	seat: Types.Seat?,
	down: boolean,
	slide: number,
	reach: number -- studs the arm of a mount is pulled out, to keep hold of what slides on it
)
	local move = if seat
		then CFrame.Angles(math.rad(seat.turn or 0), 0, 0) * CFrame.new(seat.move)
		else CFrame.identity
	local scale = seat and seat.scale or Vector3.one
	local hinge = shape.hinge
	place(list, id, shape, function(piece)
		local offset, size = CFrame.new(piece.centre * scale), piece.size * scale
		if hinge and table.find(hinge.moving, piece.name) then
			local up = CFrame.Angles(math.rad(hinge.up), 0, 0)
			-- Slides along the arm, which points up with the rest of the mount.
			if shape.mount or (shape.slides and table.find(shape.slides, piece.name)) then
				offset += up:VectorToWorldSpace(Vector3.new(0, 0, -slide))
			elseif shape.slides and reach > 0 then
				local pivot = hinge.pivot * scale
				local longer = 1 + reach / (piece.size * scale).Y
				offset = CFrame.new(pivot + (offset.Position - pivot) * Vector3.new(1, longer, longer))
				size *= Vector3.new(1, longer, longer)
			end
			if down then
				local pivot = CFrame.new(hinge.pivot * scale)
				offset = pivot * up:Inverse() * pivot:Inverse() * offset
			end
		end
		return move * offset, size
	end)
end

-- A cap over a mask that is a hood around the whole head has to go around it.
local function around(mask: Shape?): Types.Seat?
	for _, piece in if mask then mask.pieces else {} do
		if math.min(piece.size.X, piece.size.Y, piece.size.Z) > HOOD then
			return { move = Vector3.zero, scale = Vector3.one * OVER }
		end
	end
	return nil
end

-- A scarf around the head gives way to the cap over it: in, and down around the neck.
local function pressed(cap: string?, id: string, shape: Shape): Types.Seat?
	local one = cap and Shapes.get(cap)
	local by = cap and (Pressed.masks[cap] or (one and one.colourOf and Pressed.masks[one.colourOf]))
	local press = by and by[id]
	if press == nil then
		return nil
	end
	local low = box(shape.pieces)
	return {
		move = Vector3.new(0, low.Y * (1 - press.high) + press.up, 0),
		scale = Vector3.new(press.wide, press.high, press.wide),
		turn = press.turn,
	}
end

-- A hat over a hood, and over goggles or a headband that push it up.
local function lifted(hat: string, worn: { string }, mask: Shape?): Types.Seat?
	local seat = around(mask)
	local by = 0
	for other, up in Pressed.lifts[hat] or {} do
		if table.find(worn, other) then
			by = math.max(by, up)
		end
	end
	return if by > 0 then { move = Vector3.new(0, by, 0), scale = seat and seat.scale } else seat
end

-- How much further forward the arm of a mount has to be, so what hangs on it stands
-- in front of the goggles or the mask and not in them.
local FACE, SOFT = 0.6, 0.04 -- an eyecup is rubber and gives a little
local function forward(helmet: string, worn: { string }, slide: number): number
	local deep, ahead = 0, math.huge
	for _, id in worn do
		deep = math.max(deep, Pressed.deep[id] or 0)
		local final, shape, seat = Pressed.ends[id], Shapes.get(id), Shapes.seat(helmet, id)
		local hinge = shape and shape.hinge
		if final == nil or shape == nil or seat == nil or hinge == nil then
			continue
		end
		local scale = seat.scale or Vector3.one
		for _, piece in shape.pieces do
			if piece.name == final.mesh then
				local pivot = CFrame.new(hinge.pivot * scale)
				local swing = pivot * CFrame.Angles(math.rad(-hinge.up), 0, 0) * pivot:Inverse()
				local at = swing * ((piece.centre + piece.size * final.at) * scale) + seat.move
				ahead = -at.Z + slide - FACE
			end
		end
	end
	return if deep > 0 then math.max(0, deep - SOFT - ahead) else 0
end

-- A pack with little in it lies flatter: what stands out behind the cut comes in towards it.
local FLATTER = { 0.75, 0.5 }
local function slacken(list: { Placed }, flatter: number)
	local bag: { Placed } = {}
	local cut = math.huge
	for _, placed in list do
		local shape = Shapes.get(placed.item)
		if shape and shape.kind == "pack" and placed.body == "UpperTorso" and placed.offset.Z > MIDDLE then
			table.insert(bag, placed)
			cut = math.min(cut, placed.offset.Z - placed.size.Z / 2)
		end
	end
	for _, placed in bag do
		placed.offset += Vector3.new(0, 0, (placed.offset.Z - cut) * (flatter - 1))
		placed.size *= Vector3.new(1, 1, flatter)
	end
end

-- Where every mesh of the worn items goes. Items with no model are left out.
function Fit.solve(worn: { string }, posed: Pose?): { Placed }
	local pose: Pose = posed or {}
	local list: { Placed } = {}
	local layers: { string } = {}
	local bands: { string } = {}
	local helmet: string? = nil
	local hat: string? = nil
	local mask: Shape? = nil
	local slide, reach = 0, 0
	for _, id in worn do
		local shape = Shapes.get(id)
		if shape and shape.kind == "helmet" then
			helmet = id
		elseif shape and shape.kind == "hat" then
			hat = id
		elseif shape and shape.kind == "face" then
			mask = shape
		end
	end
	for _, id in worn do
		local shape = Shapes.get(id)
		if helmet and shape and shape.mount then
			local seat = Shapes.seat(helmet, id)
			slide = (seat and seat.slide) or 0
			reach = forward(helmet, worn, slide)
			slide += reach
		end
	end
	for _, id in worn do
		local shape = Shapes.get(id)
		if shape == nil then
			continue
		elseif LAYERS[shape.kind] then
			table.insert(layers, id)
			continue
		elseif shape.kind == "armband" then
			table.insert(bands, id)
			continue
		end
		local seat = if shape.kind == "face"
			then pressed(helmet or hat, id, shape)
			elseif helmet then Shapes.seat(helmet, id)
			elseif shape.kind == "hat" then lifted(id, worn, mask)
			else nil
		if seat or shape.fits == nil then
			local nightVision = shape.mount ~= nil or shape.slides ~= nil
			local down = if nightVision then pose.nightVisionDown else pose.visorDown
			head(list, id, shape, seat, down == true, slide, reach)
		end
	end
	torso(list, layers, pose.lying == true)
	for _, id in bands do
		band(list, id, Shapes.get(id) :: Shape, layers)
	end
	if pose.packEmptied then
		slacken(list, FLATTER[pose.packEmptied] or 1)
	end
	return list
end

return Fit
