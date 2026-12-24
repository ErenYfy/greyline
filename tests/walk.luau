--!strict
--!native
-- Walks through an area on every floor at once: up stairs, over decks, down
-- drops and up ladders. A grid of 1 stud squares, each with the heights
-- someone can stand at.
local harness = require("./harness")
local Ground = harness.shared("Map/Ground")
local Props = harness.shared("Map/Props")
local Wanted = harness.shared("Map/Wanted")
local CFrame, Vector3 = harness.CFrame, harness.Vector3

local TALL = 5.3 -- standing height
local STEP = 1.7 -- walked up without jumping
local DROP = 9 -- jumped down without thinking

-- Open in the middle, so their box would lie: only what stands on the floor counts.
local OPEN = {
	tunnel_portal = true,
	car_lift = true,
	price_sign = true,
	guard_tower = true,
	water_tower = true,
	quay_crane = true,
	hedge = true,
	swing_set = true,
	play_tower = true,
	army_tent = true,
	barrier_arm = true,
	motor_barge = true,
	hunting_stand = true,
	tarp_shelter = true,
	monument = false,
}

export type Block = {
	x: number,
	y: number,
	z: number,
	hx: number,
	hy: number,
	hz: number,
	c: number,
	s: number,
	id: string,
	solid: boolean,
}

local Walk = {}

-- Everything that stops a player, as boxes turned round Y.
function Walk.blocks(sketch: any): { Block }
	local found = {}
	for _, piece in sketch.pieces do
		if piece.kind == "box" and piece.solid then
			local pitched = math.abs(piece.turn[1]) > 0.01 or math.abs(piece.turn[3]) > 0.01
			if pitched then
				continue -- boards over windows and sloping roads
			end
			local a = math.rad(piece.turn[2])
			table.insert(found, {
				x = piece.at[1],
				y = piece.at[2],
				z = piece.at[3],
				hx = piece.size[1] / 2,
				hy = piece.size[2] / 2,
				hz = piece.size[3] / 2,
				c = math.cos(a),
				s = math.sin(a),
				id = piece.id,
				solid = piece.clear < 0.2,
			})
		elseif piece.kind == "prop" and not OPEN[piece.id] then
			local prop, wanted = Props[piece.id], Wanted[piece.id]
			if prop and (prop.collide == "none" or prop.collide == "window") then -- sills are too high to step on
				continue
			end
			local low, high
			if prop then
				low, high = Vector3.new(table.unpack(prop.low)), Vector3.new(table.unpack(prop.high))
			else
				low, high =
					Vector3.new(-wanted.w / 2, 0, -wanted.d / 2),
					Vector3.new(wanted.w / 2, wanted.h, wanted.d / 2)
			end
			low, high = low * piece.size[1], high * piece.size[1]
			local a = math.rad(piece.turn[2])
			local at = (
				CFrame.new(piece.at[1], piece.at[2], piece.at[3])
				* CFrame.Angles(0, a, 0)
				* CFrame.new((low + high) / 2)
			).Position
			local half = (high - low) / 2
			table.insert(found, {
				x = at.X,
				y = at.Y,
				z = at.Z,
				hx = half.X,
				hy = half.Y,
				hz = half.Z,
				c = math.cos(a),
				s = math.sin(a),
				id = piece.id,
				solid = true,
			})
		end
	end
	return found
end

-- Is a point, `out` studs grown sideways, inside a block seen from above?
local function over(b: Block, x: number, z: number, out: number): boolean
	local dx, dz = x - b.x, z - b.z
	return math.abs(dx * b.c - dz * b.s) <= b.hx + out and math.abs(dx * b.s + dz * b.c) <= b.hz + out
end
Walk.over = over

export type Grid = {
	x0: number,
	z0: number,
	w: number,
	d: number,
	-- Every place to stand has a number, square by square. first[i] is where
	-- square i starts; its last one comes just before first[i + 1].
	first: { number },
	high: { number }, -- how high each place is
	square: { number }, -- which square it is in
	solid: { { number } }, -- per square, low and high of everything in it
	climbs: { { number } }, -- x, z, bottom, top
}

-- The height of the ground in every square, row by row. Worked out for every
-- second square; the ones between are halfway.
function Walk.ground(bounds: any): { number }
	local rows: { [number]: { number } } = {}
	local w = bounds.x1 - bounds.x0 + 1
	local function row(z: number): { number }
		if rows[z] == nil then
			local heights = table.create(w + 1)
			for x = 0, w, 2 do
				heights[x + 1] = Ground.height(x + bounds.x0, z + bounds.z0)
			end
			for x = 1, w - 1, 2 do
				heights[x + 1] = (heights[x] + (heights[x + 2] or heights[x])) / 2
			end
			rows[z] = heights
		end
		return rows[z]
	end
	local all = {}
	for z = 0, bounds.z1 - bounds.z0 do
		local near, far = row(z // 2 * 2), row((z + 1) // 2 * 2)
		for x = 1, w do
			table.insert(all, (near[x] + far[x]) / 2)
		end
	end
	return all
end

local NONE: { number } = table.freeze({}) :: any

function Walk.grid(bounds: any, sketch: any, blocks: { Block }, floor: { number }, body: number): Grid
	body -= 1e-4 -- just touching a wall is fine
	local x0, z0 = bounds.x0, bounds.z0
	local w, d = bounds.x1 - x0 + 1, bounds.z1 - z0 + 1
	local tops: { { number } } = table.create(w * d)
	local lows: { { number } } = table.create(w * d) -- low, high, low, high ...
	for i = 1, w * d do
		tops[i], lows[i] = NONE, NONE -- most squares are empty, so they share one
	end
	for _, b in blocks do
		local straight = math.abs(b.c * b.s) < 1e-6
		local top, bottom = b.y + b.hy, b.y - b.hy
		local reach = math.abs(b.hx * b.c) + math.abs(b.hz * b.s) + body
		local deep = math.abs(b.hx * b.s) + math.abs(b.hz * b.c) + body
		for x = math.max(math.ceil(b.x - reach), x0), math.min(math.floor(b.x + reach), bounds.x1) do
			for z = math.max(math.ceil(b.z - deep), z0), math.min(math.floor(b.z + deep), bounds.z1) do
				if straight or over(b, x, z, body) then
					local i = (z - z0) * w + (x - x0) + 1
					local solid = lows[i]
					if solid == NONE then
						lows[i] = { bottom, top }
					else
						table.insert(solid, bottom)
						table.insert(solid, top)
					end
					if over(b, x, z, 0.3) then
						if tops[i] == NONE then
							tops[i] = { top }
						else
							table.insert(tops[i], top)
						end
					end
				end
			end
		end
	end
	local first, places, square = table.create(w * d + 1), {}, {}
	for i = 1, w * d do
		first[i] = #places + 1
		local ground, solid, heights = floor[i], lows[i], tops[i]
		if ground > Ground.WATER - 1 then
			if heights == NONE then
				heights = { ground }
			else
				table.insert(heights, ground)
			end
		end
		for _, y in heights do
			local free = y >= ground - 0.3
			for k = 1, #solid, 2 do
				if solid[k] < y + TALL and solid[k + 1] > y + STEP then
					free = false
					break
				end
			end
			for k = first[i], #places do
				if math.abs(places[k] - y) < 0.05 then
					free = false
				end
			end
			if free then
				table.insert(places, y)
				table.insert(square, i)
			end
		end
	end
	first[w * d + 1] = #places + 1
	local climbs = {}
	for _, piece in sketch.pieces do
		if piece.kind == "climb" then
			local half = piece.size[2] / 2
			table.insert(climbs, { piece.at[1], piece.at[3], piece.at[2] - half, piece.at[2] + half })
		end
	end
	return {
		x0 = x0,
		z0 = z0,
		w = w,
		d = d,
		first = first,
		high = places,
		square = square,
		solid = lows,
		climbs = climbs,
	}
end

-- Can someone get between two heights in one square without a floor in between?
local function open(solid: { number }, y: number, other: number): boolean
	if math.abs(y - other) <= STEP then
		return true
	end
	local low, high = math.min(y, other), math.max(y, other)
	for k = 1, #solid, 2 do
		if
			solid[k + 1] > low + 0.1 and solid[k] < high + TALL and solid[k + 1] > high + 0.1
			or solid[k] > low + 0.1 and solid[k] < high
		then
			return false
		end
	end
	return true
end

Walk.open = open

-- Every place that can be reached from the starting points, by number. With
-- `back`, every place the starting points can be reached from. `shut` lists
-- doorways nobody gets through, with how far they reach along x and z.
function Walk.reach(g: Grid, starts: { { number } }, back: boolean?, shut: { { number } }?): { boolean }
	local first, high, square, solid = g.first, g.high, g.square, g.solid
	local w, d = g.w, g.d
	local seen: { boolean } = table.create(#high, false)
	local closed: { number } = {}
	for _, door in shut or {} do
		local wide, deep = door[4] or 3.5, door[5] or 3.5
		for x = math.max(math.ceil(door[1] - wide) - g.x0, 0), math.min(math.floor(door[1] + wide) - g.x0, w - 1) do
			for z = math.max(math.ceil(door[3] - deep) - g.z0, 0), math.min(math.floor(door[3] + deep) - g.z0, d - 1) do
				local i = z * w + x + 1
				for id = first[i], first[i + 1] - 1 do
					if math.abs(high[id] - door[2]) < 5 then
						seen[id] = true -- counted as seen, so nobody walks through
						table.insert(closed, id)
					end
				end
			end
		end
	end
	local queue: { number } = {}
	local function enter(x: number, z: number, y: number, up: number, down: number)
		if x < 0 or z < 0 or x >= w or z >= d then
			return
		end
		local i = z * w + x + 1
		for id = first[i], first[i + 1] - 1 do
			local rise = high[id] - y
			if not seen[id] and rise <= up and rise >= -down then
				seen[id] = true
				table.insert(queue, id)
			end
		end
	end
	for _, s in starts do
		enter(math.round(s[1]) - g.x0, math.round(s[3]) - g.z0, s[2], 1.5, 1.5)
	end
	local up, down = if back then DROP else STEP, if back then STEP else DROP
	local head = 1
	while queue[head] do
		local id = queue[head]
		head += 1
		local y, i = high[id], square[id]
		local x, z = (i - 1) % w, (i - 1) // w
		for side = 1, 4 do
			local n = if side == 1 then i + 1 elseif side == 2 then i - 1 elseif side == 3 then i + w else i - w
			if
				side == 1 and x == w - 1
				or side == 2 and x == 0
				or side == 3 and z == d - 1
				or side == 4 and z == 0
			then
				continue
			end
			for other = first[n], first[n + 1] - 1 do
				if not seen[other] then
					local there = high[other]
					local rise = there - y
					if rise <= up and rise >= -down and open(solid[n], there, y) then
						seen[other] = true
						table.insert(queue, other)
					end
				end
			end
		end
		for _, c in g.climbs do
			local cx, cz = c[1] - g.x0, c[2] - g.z0
			if math.abs(cx - x) <= 3 and math.abs(cz - z) <= 3 and y > c[3] - 2 and y < c[4] + 2 then
				for dx = -4, 4 do
					for dz = -4, 4 do
						enter(math.round(cx) + dx, math.round(cz) + dz, c[4], 1, 3)
						enter(math.round(cx) + dx, math.round(cz) + dz, c[3], 2, 2)
					end
				end
			end
		end
	end
	for _, id in closed do
		seen[id] = false
	end
	return seen
end

-- Is there a reached place within `reach` studs of a point, at about its height?
function Walk.near(
	g: Grid,
	seen: { boolean },
	x: number,
	y: number,
	z: number,
	reach: number,
	above: number,
	below: number
): boolean
	local cx, cz = math.round(x) - g.x0, math.round(z) - g.z0
	for dx = -reach, reach do
		for dz = -reach, reach do
			local gx, gz = cx + dx, cz + dz
			if dx * dx + dz * dz > reach * reach or gx < 0 or gz < 0 or gx >= g.w or gz >= g.d then
				continue
			end
			local i = gz * g.w + gx + 1
			for id = g.first[i], g.first[i + 1] - 1 do
				if seen[id] and g.high[id] <= y + above and g.high[id] >= y - below then
					return true
				end
			end
		end
	end
	return false
end

return Walk
