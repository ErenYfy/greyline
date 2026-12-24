--!strict
--!native
-- A real area of the map for the whole raid server: its walls stop rays and
-- people, its doors are the game's own, and everybody walks on whichever floor
-- they are on. Paths know what Roblox's know: no ladders, nothing locked, and
-- room for the pathfinder's idea of a body.
local arena = require("./arena")
local field = require("./field")
local harness = require("./harness")
local instances = require("./instances")
local Server = require("./server")
local Walk = require("./walk")
local Ground = harness.shared("Map/Ground")
local Places = harness.shared("Ai/Places")
local CFrame, Vector3 = harness.CFrame, harness.Vector3

local buildings = {}

local BODY, AGENT = 1, 1.6 -- half widths: what bumps into walls, and the pathfinder's
local HIP = 3 -- from the feet to the middle
local STEP, DROP = 1.7, 9
local MARGIN = 40 -- studs of open ground round the area
local CELL = 16 -- studs, for finding the walls near a ray
local FLAT = Vector3.new(1, 0, 1)

-- Share of the way at which a line enters a box turned round Y, and whether
-- that is its top.
local function enter(
	b: any,
	ox: number,
	oy: number,
	oz: number,
	dx: number,
	dy: number,
	dz: number
): (number?, boolean)
	local rx, rz = ox - b.x, oz - b.z
	local lx, lz = rx * b.c - rz * b.s, rx * b.s + rz * b.c
	local mx, mz = dx * b.c - dz * b.s, dx * b.s + dz * b.c
	local first, last, top = 0, 1, false
	for axis = 1, 3 do
		local o = if axis == 1 then lx elseif axis == 2 then oy - b.y else lz
		local d = if axis == 1 then mx elseif axis == 2 then dy else mz
		local h = if axis == 1 then b.hx elseif axis == 2 then b.hy else b.hz
		if math.abs(d) < 1e-9 then
			if math.abs(o) > h then
				return nil, false
			end
		else
			local t0, t1 = (-h - o) / d, (h - o) / d
			if t0 > t1 then
				t0, t1 = t1, t0
			end
			if t0 > first then
				first, top = t0, axis == 2 and d < 0
			end
			last = math.min(last, t1)
			if first > last then
				return nil, false
			end
		end
	end
	return if first > 0 then first else nil, top
end

function buildings.new(area: any, seed: number): any
	local world = Server.new()
	world.dice = arena.random(seed)
	local sketch = area.build()
	Places.clear()
	Places.add(sketch.openings)
	local blocks = Walk.blocks(sketch)
	local b = area.bounds
	local bounds = {
		x0 = math.floor(b.x0) - MARGIN,
		z0 = math.floor(b.z0) - MARGIN,
		x1 = math.ceil(b.x1) + MARGIN,
		z1 = math.ceil(b.z1) + MARGIN,
	}
	local floor = Walk.ground(bounds)
	local near, wide =
		Walk.grid(bounds, sketch, blocks, floor, BODY), Walk.grid(bounds, sketch, blocks, floor, AGENT)
	local w, d = near.w, near.d

	local solid, soil = instances.new("Part", "Wall"), instances.new("Part", "Ground")
	solid.Transparency, soil.Transparency = 0, 0
	local cells: { [number]: { any } } = {}
	for _, block in blocks do
		local reach = math.sqrt(block.hx ^ 2 + block.hz ^ 2)
		for x = (block.x - reach) // CELL, (block.x + reach) // CELL do
			for z = (block.z - reach) // CELL, (block.z + reach) // CELL do
				local key = x * 4096 + z
				cells[key] = cells[key] or {}
				table.insert(cells[key], block)
			end
		end
	end
	local function ground(x: number, z: number): number
		return floor[(math.clamp(math.round(z), bounds.z0, bounds.z1) - bounds.z0) * w + math.clamp(
			math.round(x),
			bounds.x0,
			bounds.x1
		) - bounds.x0 + 1]
	end

	local leaves: { any } = {}
	local function doors(): { any }
		local folder = world.workspace:FindFirstChild("Doors")
		if #leaves == 0 and folder then
			for _, model in folder:GetChildren() do
				table.insert(leaves, { leaf = model:FindFirstChild("Leaf"), model = model })
			end
		end
		for _, door in leaves do
			local at = door.leaf.CFrame
			if door.at ~= at then
				door.at = at
				local p, x, size = at.Position, at.RightVector, door.leaf.Size
				door.block = {
					x = p.X,
					y = p.Y,
					z = p.Z,
					hx = size.X / 2,
					hy = size.Y / 2,
					hz = size.Z / 2,
					c = x.X,
					s = -x.Z,
				}
			end
		end
		return leaves
	end

	world.workspace.Terrain = soil
	-- One part for each block, made when something first hits it.
	local parts: { [any]: any } = {}
	local function partOf(block: any): any
		local part = parts[block]
		if part == nil then
			part = instances.new("Part", if block.solid then "Wall" else "Glass")
			part.Transparency = if block.solid then 0 else 0.8
			part.Size = Vector3.new(block.hx * 2, block.hy * 2, block.hz * 2)
			part.CFrame = CFrame.new(block.x, block.y, block.z)
				* CFrame.Angles(0, math.atan2(block.s, block.c), 0)
			parts[block] = part
		end
		return part
	end
	world.wall = function(from: any, move: any, params: any)
		local ox, oy, oz, dx, dy, dz = from.X, from.Y, from.Z, move.X, move.Y, move.Z
		local best, thing, up = 1.001, nil, false
		local seen: { [any]: boolean } = {}
		local steps = math.max(1, math.ceil(math.sqrt(dx * dx + dz * dz) / (CELL / 3)))
		local before = nil
		for i = 0, steps do
			local t = i / steps
			if t > best + 1 / steps then
				break
			end
			local x, z = ox + dx * t, oz + dz * t
			local key = (x // CELL) * 4096 + z // CELL
			if key ~= before then
				before = key
				for _, block in cells[key] or {} do
					if not seen[block] then
						seen[block] = true
						local at, top = enter(block, ox, oy, oz, dx, dy, dz)
						if at and at < best then
							local part = partOf(block)
							local skip = false
							for _, one in params and params.FilterDescendantsInstances or {} do
								skip = skip or one == part
							end
							if not skip then
								best, thing, up = at, part, top
							end
						end
					end
				end
			end
			if oy + dy * t < ground(x, z) and t < best then
				local low, high = math.max(0, (i - 1) / steps), t
				for _ = 1, 8 do
					local middle = (low + high) / 2
					if oy + dy * middle < ground(ox + dx * middle, oz + dz * middle) then
						high = middle
					else
						low = middle
					end
				end
				if high < best and oy >= ground(ox, oz) then
					best, thing, up = high, soil, true
				end
			end
		end
		for _, door in doors() do
			local at = enter(door.block, ox, oy, oz, dx, dy, dz)
			if at and at < best then
				best, thing, up = at, door.leaf, false
			end
		end
		if not (params and params.CollisionGroup == "Debris") then
			for _, character in field.characters(world) do
				local middle = character.PrimaryPart.Position
				local along = math.clamp((middle - from):Dot(move) / math.max(move:Dot(move), 1e-6), 0, 1)
				if (from + move * along - middle).Magnitude < 4 then
					local skip = false
					for _, one in params and params.FilterDescendantsInstances or {} do
						skip = skip or character == one or character:IsDescendantOf(one)
					end
					for _, part in if skip then {} else character:GetChildren() do
						if part.ClassName == "Part" and part.Size and part.Name ~= "HeldGun" then
							local p, size = part.Position, part.Size
							local at = enter({
								x = p.X,
								y = p.Y,
								z = p.Z,
								hx = size.X / 2,
								hy = size.Y / 2,
								hz = size.Z / 2,
								c = 1,
								s = 0,
							}, ox, oy, oz, dx, dy, dz)
							if at and at < best then
								best, thing, up = at, part, false
							end
						end
					end
				end
			end
		end
		if thing == nil then
			return nil
		end
		return {
			Instance = thing,
			Position = from + move * best,
			Normal = if up then Vector3.yAxis else Vector3.xAxis,
			Material = nil,
		}
	end
	world.room = function(at: any, size: any)
		local p, half = at.Position, size / 2
		for _, block in cells[(p.X // CELL) * 4096 + p.Z // CELL] or {} do
			if math.abs(p.Y - block.y) < half.Y + block.hy and Walk.over(block, p.X, p.Z, half.X) then
				return { solid }
			end
		end
		return {}
	end

	-- The place to stand in this square that is closest to this height.
	local function place(g: any, x: number, z: number, y: number, up: number, down: number): number?
		local cx, cz = math.round(x) - g.x0, math.round(z) - g.z0
		if cx < 0 or cz < 0 or cx >= w or cz >= d then
			return nil
		end
		local i = cz * w + cx + 1
		local best, off = nil, math.huge
		for id = g.first[i], g.first[i + 1] - 1 do
			local rise = g.high[id] - y
			if
				rise <= up
				and rise >= -down
				and math.abs(rise) < off
				and (rise >= -STEP or Walk.open(g.solid[i], g.high[id], y))
			then
				best, off = id, math.abs(rise)
			end
		end
		return best
	end
	local function around(g: any, at: any, reach: number): number?
		local best, off = nil, math.huge
		for dx = -reach, reach do
			for dz = -reach, reach do
				local id = place(g, at.X + dx, at.Z + dz, at.Y, 3, 6)
				local far = dx * dx + dz * dz
				if id and far < off then
					best, off = id, far
				end
			end
		end
		return best
	end
	buildings.around = around

	-- Squares the leaf of a door stands on, for doors nobody plans through.
	local function shut(): { [number]: boolean }
		local found: { [number]: boolean } = {}
		for _, door in doors() do
			local pass = door.leaf:FindFirstChildOfClass("PathfindingModifier")
			if pass == nil or not pass.PassThrough then
				local block = door.block
				for x = math.floor(block.x - 4), math.ceil(block.x + 4) do
					for z = math.floor(block.z - 4), math.ceil(block.z + 4) do
						if Walk.over(block, x, z, AGENT) then
							local i = (z - wide.z0) * w + (x - wide.x0) + 1
							for id = wide.first[i], wide.first[i + 1] - 1 do
								if math.abs(wide.high[id] + 4 - block.y) < 4 then
									found[id] = true
								end
							end
						end
					end
				end
			end
		end
		return found
	end
	world.path = function(from: any, to: any): { any }?
		local g = wide
		local start, goal = around(g, from - Vector3.new(0, HIP, 0), 3), around(g, to, 2)
		if start == nil or goal == nil then
			return nil
		end
		local closed = shut()
		local came: { number } = table.create(#g.high, 0)
		local queue, head = { start }, 1
		came[start] = -1
		while queue[head] and came[goal] == 0 do
			local id = queue[head]
			head += 1
			local y, i = g.high[id], g.square[id]
			local x = (i - 1) % w
			for side = 1, 4 do
				local n = if side == 1
					then i + 1
					elseif side == 2 then i - 1
					elseif side == 3 then i + w
					else i - w
				if side == 1 and x == w - 1 or side == 2 and x == 0 or n < 1 or n > w * d then
					continue
				end
				for other = g.first[n], g.first[n + 1] - 1 do
					local rise = g.high[other] - y
					if
						came[other] == 0
						and not closed[other]
						and rise <= STEP
						and rise >= -DROP
						and Walk.open(g.solid[n], g.high[other], y)
					then
						came[other] = id
						table.insert(queue, other)
					end
				end
			end
		end
		if came[goal] == 0 then
			return nil
		end
		local points: { any } = {}
		local id, n = goal, 0
		while id ~= -1 do
			if n % 4 == 0 then
				local i = g.square[id]
				table.insert(points, 1, Vector3.new((i - 1) % w + g.x0, g.high[id], (i - 1) // w + g.z0))
			end
			id, n = came[id], n + 1
		end
		return points
	end

	-- Where someone gets to from here. Walls and shut doors stop them.
	local function free(x: number, z: number, feet: number, enemy: boolean?): number?
		for _, door in doors() do
			local block = door.block
			local stops = not (enemy and door.leaf.CollisionGroup == "Doors")
			if stops and math.abs(block.y - feet - 4) < 5 and Walk.over(block, x, z, 0.8) then
				return nil
			end
		end
		local id = place(near, x, z, feet, STEP, DROP)
		return if id then near.high[id] else nil
	end
	world.free = free
	world.physics = function(dt: number)
		for _, character in field.characters(world) do
			local humanoid = character:FindFirstChildOfClass("Humanoid")
			local root = humanoid.Health > 0 and character:FindFirstChild("HumanoidRootPart")
			if not root then
				continue
			end
			local at = root.Position
			local offset = if humanoid.goal then (humanoid.goal - at) * FLAT else Vector3.zero
			local reach = humanoid.WalkSpeed * dt
			local move = if offset.Magnitude > reach then offset.Unit * reach else offset
			local feet = at.Y - HIP
			local to = at
			for _, way in { move, Vector3.new(move.X, 0, 0), Vector3.new(0, 0, move.Z) } do
				local x, z = at.X + way.X, at.Z + way.Z
				local high = free(x, z, feet, character:GetAttribute("Enemy") ~= nil)
				if high then
					to = Vector3.new(x, high + HIP, z)
					break
				end
			end
			local turn = root:FindFirstChildOfClass("AlignOrientation")
			local facing = if turn and turn.Enabled then turn.CFrame else root.CFrame.Rotation
			instances.move(character, CFrame.new(to) * facing)
			root.AssemblyLinearVelocity = (to - at) / dt
		end
	end

	for _, mark in sketch.marks do
		local part = instances.new("Part", mark.tag, world.workspace)
		part.CFrame = CFrame.new(mark.at[1], mark.at[2], mark.at[3])
			* CFrame.Angles(0, math.rad(mark.turn), 0)
		part.Position = part.CFrame.Position
		part.Size = Vector3.new(mark.size[1], mark.size[2], mark.size[3])
		part:AddTag(mark.tag)
		for name, value in mark.attributes do
			part:SetAttribute(name, value)
		end
	end
	world.sketch, world.bounds = sketch, bounds
	world.ground = ground
	return world
end

return buildings
