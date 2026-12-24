--!strict
-- The hideout as a place: everything it is made of exists, and a person can walk
-- to every station at every level.
local harness = require("./harness")

local GunState = harness.shared("Guns/GunState")
local Gunsmith = harness.shared("Gunsmith")
local Hideout = harness.shared("Hideout")
local Inventory = harness.shared("Inventory")
local Items = harness.shared("Items")
local LootRoll = harness.shared("Inventory/LootRoll")
local Place = harness.shared("Hideout/Place")
local Practice = harness.shared("Hideout/Practice")
local Props = harness.shared("Map/Props")
local Surfaces = harness.shared("Map/Surfaces")
local Walk = harness.shared("Hideout/Walk")

local function each(parts: { any }, visit: (piece: any) -> ())
	for _, part in parts do
		for _, sketch in { part.main, part.lid, part.near, part.fire } do
			for _, piece in sketch.pieces do
				visit(piece)
			end
		end
	end
end

local function hideout(levels: { [string]: number }): { any }
	local parts = { Place.shell(Place.stage(levels)) }
	for _, room in Hideout.list do
		table.insert(parts, Place.room(room.id, levels[room.id] or 0))
	end
	return parts
end

-- Every point a person can get to, in steps of half a stud.
local function reach(solids: any): { [string]: boolean }
	local start = Walk.START
	local seen, queue = {}, { { math.floor(start.x * 2), math.floor(start.z * 2) } }
	assert(Walk.free(solids, start.x, start.z), "stuck at the start")
	local at = 1
	while queue[at] do
		local x, z = queue[at][1], queue[at][2]
		at += 1
		for _, way in { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } } do
			local nx, nz = x + way[1], z + way[2]
			local key = `{nx},{nz}`
			if seen[key] then
				continue
			end
			-- A real step: up stairs, but never up or down an edge.
			local sx, sz = Walk.step(solids, x / 2, z / 2, way[1] / 2, way[2] / 2)
			if math.abs(sx - nx / 2) + math.abs(sz - nz / 2) < 0.01 then
				seen[key] = true
				table.insert(queue, { nx, nz })
			end
		end
		assert(at < 60000, "out of the hideout")
	end
	return seen
end

return {
	["every level of every room is there, made of things that exist"] = function()
		for _, room in Hideout.list do
			assert(#Place.levels[room.id] == #room.steps, room.id)
			for level = 0, #room.steps do
				each({ Place.room(room.id, level), Place.site(room.id) }, function(piece)
					if piece.kind == "prop" then
						assert(Props[piece.id], `{room.id} {level}: no prop {piece.id}`)
					elseif piece.kind == "box" then
						assert(Surfaces[piece.id], `{room.id} {level}: no surface {piece.id}`)
					end
				end)
			end
		end
		for stage = 0, 2 do
			each({ Place.shell(stage) }, function(piece)
				assert(piece.kind ~= "prop" or Props[piece.id], piece.id)
			end)
		end
	end,
	["you can walk to every station at every level, up its stairs, and to the range"] = function()
		for level = 0, 4 do
			local levels = {}
			for _, room in Hideout.list do
				levels[room.id] = math.min(level, #room.steps)
			end
			local parts = hideout(levels)
			for _, room in Hideout.list do
				if level < #room.steps then
					table.insert(parts, Place.site(room.id))
				end
			end
			local seen = reach(Walk.solids(parts))
			for _, spot in Place.spots do
				local deep = 0
				for key in seen do
					local x, z = string.match(key, "^(.-),(.*)$")
					if Place.inside(tonumber(x) :: number / 2, tonumber(z) :: number / 2) == spot.id then
						deep += 1
					end
				end
				assert(deep / 4 > 70, `{spot.id} at level {level}: only {deep / 4} square studs to walk on`)
			end
			assert(seen["88,0"], `level {level}: no way to the range`)
		end
	end,
	["walking stops at walls, slides along them and never goes through"] = function()
		local solids = Walk.solids(hideout({}))
		local x, z = Walk.step(solids, 0, 8, 3, 300)
		assert(z > 20 and z < 30 and Walk.free(solids, x - 0.01, z - 0.01), `{x} {z}`)
		-- The edge of the platform stops you, up and down, and you slide along it.
		x, z = Walk.step(solids, -14, 0, 6, -40)
		assert(z > -8.1 and x > -14 and Place.floor(x, z) < 1, `{x} {z}`)
		x, z = Walk.step(solids, -14, -20, 0, 40)
		assert(z < -7 and Place.floor(x, z) == Place.spot("workbench").y, `{x} {z}`)
		local seed = 7
		x, z = Walk.START.x, Walk.START.z
		for _ = 1, 4000 do
			seed = (seed * 1103515245 + 12345) % 2147483648
			local a = seed / 2147483648 * math.pi * 2
			x, z = Walk.step(solids, x, z, math.cos(a) * 6, math.sin(a) * 6)
			assert(z > -36 and z < 30 and x > -48 and x < Place.RANGE.to, `out at {x} {z}`)
		end
	end,
	["the room you use is the one you are in, stand before or click on"] = function()
		assert(Walk.near(-12, -20) == "workbench" and Walk.near(12, -20) == "server")
		assert(Walk.near(36, -11) == "generator" and Walk.near(-26, 18) == "stash")
		assert(Walk.near(0, 10) == nil and Walk.near(60, 0) == nil)
		assert(Walk.near(24.5, 10) == nil, "the pit from the floor above it")
		assert(Walk.pointed({ -12, 90, 40 }, { 0, -87.6, -60 }) == "workbench")
		assert(Walk.pointed({ 36, 90, 18 }, { 0, -1, 0 }) == "water")
		assert(Walk.pointed({ 0, 90, 40 }, { 0, 1, 0 }) == nil)
	end,
	["on the range every gun fires for ever, and yours stays as it was"] = function()
		local made = 0
		local function uid(): string
			made += 1
			return `p{made}`
		end
		local tried = 0
		for _, def in Items.list do
			if def.gun == nil then
				continue
			end
			local mine = LootRoll.make(def, uid, math.random)
			mine.durability = 12
			local rounds = mine.rounds and #mine.rounds
			local stash = Inventory.new("@stash", uid())
			assert(Inventory.add(stash, mine) == nil, def.id)
			local list = Practice.guns(nil, stash)
			assert(#list == 1 and list[1] == mine, `{def.id} can't be tried`)
			local copy = Practice.copy(mine, uid)
			local gun = Gunsmith.gun(copy)
			local state, now, shots = GunState.new(gun, 0), 1, 0
			for _ = 1, 4000 do
				now += 0.1
				Practice.refill(gun, state)
				if state.reload then
					GunState.finishReload(gun, state, now)
				elseif GunState.fire(gun, state, now) then
					shots += 1
				elseif state.mag == 0 and not state.chambered then
					assert(GunState.startReload(gun, state, now), `{def.id} can't be loaded again`)
				end
				if shots > 150 then
					break
				end
			end
			assert(shots > 150, `{def.id} stopped after {shots}`)
			assert(mine.durability == 12 and (mine.rounds and #mine.rounds) == rounds)
			tried += 1
		end
		assert(tried > 10)
		assert(Practice.at(54, 0) and not Practice.at(40, 0) and not Practice.at(90, 0))
	end,
}
