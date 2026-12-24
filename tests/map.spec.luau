--!strict
-- Walks through the map without Roblox: is everything there, does nothing float
-- or block a doorway, and can a player reach every room and every loot spot?
local harness = require("./harness")
local Ground = harness.shared("Map/Ground")
local Map = harness.shared("Map")
local Plan = harness.shared("Map/Plan")
local Props = harness.shared("Map/Props")
local Scatter = harness.shared("Map/Scatter")
local Surfaces = harness.shared("Map/Surfaces")
local CFrame, Vector3 = harness.CFrame, harness.Vector3

local TREES =
	{ spruce_tall = true, spruce_mid = true, spruce_small = true, birch_tall = true, birch_mid = true }
local LOOT = {
	shelf = true,
	kitchen = true,
	medical = true,
	tools = true,
	clothes = true,
	weapon = true,
	crate = true,
	medbox = true,
	gunbox = true,
	safe = true,
}

-- Containers are marked at the middle of their front, so just off the surface.
local FRONT = { crate = true, medbox = true, gunbox = true, safe = true }

local built: { [any]: any } = {}
local function each(run: (area: any, sketch: any) -> ())
	for _, area in Map.areas do
		if area.zone ~= "Gas station" then
			continue -- buildings with stairs are checked floor by floor in layout.spec
		end
		built[area] = built[area] or area.build()
		local ok, problem = pcall(run, area, built[area])
		if not ok then
			error(`{area.zone}: {problem}`, 0)
		end
	end
end

-- What stops a player: { CFrame, half size } in world space.
local function solids(sketch: any): { any }
	local found = {}
	for _, piece in sketch.pieces do
		local at = CFrame.new(piece.at[1], piece.at[2], piece.at[3])
			* CFrame.fromOrientation(
				math.rad(piece.turn[1]),
				math.rad(piece.turn[2]),
				math.rad(piece.turn[3])
			)
		if piece.kind == "box" and piece.solid then
			table.insert(found, {
				at = at,
				half = Vector3.new(piece.size[1], piece.size[2], piece.size[3]) / 2,
				id = piece.id,
			})
		elseif piece.kind == "prop" and Props[piece.id].collide ~= "none" then
			local p, s = Props[piece.id], piece.size[1]
			local low = Vector3.new(p.low[1], p.low[2], p.low[3]) * s
			local high = Vector3.new(p.high[1], p.high[2], p.high[3]) * s
			table.insert(
				found,
				{ at = at * CFrame.new((low + high) / 2), half = (high - low) / 2, id = piece.id }
			)
		end
	end
	return found
end

local BODY = 0.85 -- a little less than a player's half width
local STEP = 1

-- Every 1 stud square of the area a standing player can walk to from a point.
local function walk(area: any, blocks: { any }, fromX: number, fromZ: number): { [string]: boolean }
	local b = area.bounds
	local blocked: { [string]: boolean } = {}
	for _, block in blocks do
		if block.id == "car_lift" or block.id == "price_sign" then
			continue -- open in the middle; their posts are small
		end
		local reach = block.half.Magnitude + 1
		local p = block.at.Position
		-- Only what is between knee and head height gets in the way.
		if p.Y + reach < 1.7 or p.Y - reach > 6 then
			continue
		end
		for x = math.floor(p.X - reach), math.ceil(p.X + reach), STEP do
			for z = math.floor(p.Z - reach), math.ceil(p.Z + reach), STEP do
				for _, y in { 1.9, 3.5, 5.4 } do
					local l = block.at:PointToObjectSpace(Vector3.new(x, y, z))
					local h = block.half
					if math.abs(l.X) < h.X + BODY and math.abs(l.Z) < h.Z + BODY and math.abs(l.Y) < h.Y then
						blocked[`{x},{z}`] = true
						break
					end
				end
			end
		end
	end
	local start = { math.round(fromX), math.round(fromZ) }
	local seen: { [string]: boolean } = { [`{start[1]},{start[2]}`] = true }
	local queue, head = { start }, 1
	while queue[head] do
		local x, z = queue[head][1], queue[head][2]
		head += 1
		for _, d in { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } } do
			local nx, nz = x + d[1], z + d[2]
			local key = `{nx},{nz}`
			if not seen[key] and not blocked[key] and nx > b.x0 and nx < b.x1 and nz > b.z0 and nz < b.z1 then
				seen[key] = true
				table.insert(queue, { nx, nz })
			end
		end
	end
	return seen
end

local function near(seen: { [string]: boolean }, x: number, z: number, reach: number): boolean
	for dx = -reach, reach do
		for dz = -reach, reach do
			if dx * dx + dz * dz <= reach * reach and seen[`{math.round(x) + dx},{math.round(z) + dz}`] then
				return true
			end
		end
	end
	return false
end

return {
	["every surface and prop exists"] = function()
		each(function(_, sketch)
			for _, piece in sketch.pieces do
				if piece.kind == "box" then
					assert(Surfaces[piece.id], `no surface called {piece.id}`)
				elseif piece.kind == "prop" then
					assert(Props[piece.id], `no prop called {piece.id}`)
				end
			end
		end)
	end,

	["roads and yards are level, and the ground is never above a road"] = function()
		for _, road in Plan.roads do
			for _, p in road.points do
				if math.abs(p[1]) < 700 and Ground.toPath(Plan.canal, p[1], p[2]) > 70 then
					harness.near(Ground.height(p[1], p[2]), Ground.LEVEL + (p[3] or 0), 0.01, "road height")
				end
			end
		end
		for _, pad in Plan.pads do
			for x = pad.x0, pad.x1, 8 do
				for z = pad.z0, pad.z1, 8 do
					harness.near(Ground.height(x, z), Ground.LEVEL + (pad.y or 0), 0.01, "yard height")
				end
			end
		end
	end,

	["trees and grass keep off roads and yards, and come out the same twice"] = function()
		each(function(area, sketch)
			for _, piece in sketch.pieces do
				if TREES[piece.id] then
					assert(Ground.offRoad(piece.at[1], piece.at[3]) > 10, "a tree is by the road")
					assert(Ground.offPad(piece.at[1], piece.at[3]) > 5, "a tree is in the yard")
				end
			end
			local b, count = area.bounds, 0
			for cx = math.floor(b.x0 / Scatter.CELL), math.floor(b.x1 / Scatter.CELL) do
				for cz = math.floor(b.z0 / Scatter.CELL), math.floor(b.z1 / Scatter.CELL) do
					local one, two = Scatter.grass(cx, cz), Scatter.grass(cx, cz)
					assert((one == nil) == (two == nil) and (one == nil or one.x == two.x), "grass changed")
					if one then
						count += 1
						assert(
							Ground.offRoad(one.x, one.z) > 0 and Ground.offPad(one.x, one.z) > 0,
							"grass on a road"
						)
					end
				end
			end
			assert(count > 500, `only {count} grass patches`)
		end)
	end,

	["every room, patrol point and loot spot can be reached on foot"] = function()
		each(function(area, sketch)
			local blocks = solids(sketch)
			local start = nil
			for _, mark in sketch.marks do
				if mark.tag == "EnemySpawn" then
					start = mark
				end
			end
			assert(start, "no enemy spawn")
			local seen = walk(area, blocks, start.at[1], start.at[3])
			local lost = {}
			for _, mark in sketch.marks do
				local reach = if mark.tag == "LootPoint" or mark.tag == "QuestSpot"
					then 5
					elseif mark.tag == "DoorPoint" or mark.tag == "Fire" then 3 -- the hinge; the drum itself
					elseif mark.tag == "EnemyPatrol" then 1
					else 0
				local onRoof = mark.at[2] > 10
				if not onRoof and not near(seen, mark.at[1], mark.at[3], reach) then
					table.insert(
						lost,
						`{mark.tag} {mark.attributes.Kind or ""} at {mark.at[1] - area.middle[1]}, {mark.at[3] - area.middle[2]}`
					)
				end
			end
			assert(#lost == 0, `can't walk to: {table.concat(lost, "; ")}`)
		end)
	end,

	["loot lies on something, not inside it or in the air"] = function()
		each(function(area, sketch)
			local blocks = solids(sketch)
			for _, mark in sketch.marks do
				if mark.tag ~= "LootPoint" then
					continue
				end
				assert(LOOT[mark.attributes.Kind], `unknown kind of loot: {mark.attributes.Kind}`)
				local p = Vector3.new(mark.at[1], mark.at[2], mark.at[3])
				local slack = if FRONT[mark.attributes.Kind] then 0.9 else 0
				local held = p.Y - Ground.height(p.X, p.Z) < 0.5
				for _, block in blocks do
					for drop = 0, 1.5, 0.1 do
						local l = block.at:PointToObjectSpace(p - Vector3.new(0, drop, 0))
						local h = block.half + Vector3.new(slack, 0, slack)
						if math.abs(l.X) <= h.X and math.abs(l.Y) <= h.Y and math.abs(l.Z) <= h.Z then
							held = true
						end
					end
				end
				assert(
					held,
					`{mark.attributes.Kind} floats at {p.X - area.middle[1]}, {p.Y}, {p.Z - area.middle[2]}`
				)
			end
		end)
	end,

	["enemies get room to appear, and every zone has patrols"] = function()
		each(function(_, sketch)
			local blocks, patrols = solids(sketch), 0
			for _, mark in sketch.marks do
				if mark.tag == "EnemyPatrol" then
					patrols += 1
				elseif mark.tag == "EnemySpawn" then
					for _, block in blocks do
						local l = block.at:PointToObjectSpace(Vector3.new(mark.at[1], 3, mark.at[3]))
						local gap = Vector3.new(
							math.max(math.abs(l.X) - block.half.X, 0),
							math.max(math.abs(l.Y) - block.half.Y, 0),
							math.max(math.abs(l.Z) - block.half.Z, 0)
						).Magnitude
						assert(gap > 2.4, `{block.id} is {gap} studs from an enemy spawn`)
					end
				end
			end
			assert(patrols >= 8, "too few patrol points")
		end)
	end,

	["the ground is the same asked in one go or in two"] = function()
		for x = -1100, 1100, 110 do
			for z = -1100, 1100, 110 do
				local height, surface = Ground.at(x, z)
				assert(height == Ground.height(x, z) and surface == Ground.surface(x, z))
			end
		end
	end,

	["the map has its 8 spawns and 7 extracts, all on dry land"] = function()
		local count: { [string]: number } = {}
		for _, mark in Map.edges().marks do
			count[mark.tag] = (count[mark.tag] or 0) + 1
			assert(Ground.height(mark.at[1], mark.at[3]) > Ground.WATER + 1, `{mark.tag} is under water`)
		end
		assert(count.PlayerSpawn == 8 and count.Extract == 7, "wrong number of spawns or extracts")
	end,
}
