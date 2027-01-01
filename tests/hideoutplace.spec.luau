--!strict
-- The hideout as a place: everything it is made of exists, and a person can walk
-- to every station at every level.
local harness = require("./harness")

local Cellar = harness.shared("Hideout/Cellar")
local Extras = harness.shared("Hideout/Extras")
local GunState = harness.shared("Guns/GunState")
local Gunsmith = harness.shared("Gunsmith")
local Hideout = harness.shared("Hideout")
local Homecoming = harness.shared("Hideout/Homecoming")
local Inventory = harness.shared("Inventory")
local Items = harness.shared("Items")
local LootRoll = harness.shared("Inventory/LootRoll")
local Pegs = harness.shared("Hideout/Pegs")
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

local function hideout(levels: { [string]: number }, whole: boolean?): { any }
	local parts = { Place.shell(Place.stage(levels), whole) }
	for _, room in Hideout.list do
		local level = levels[room.id] or 0
		local drawn = whole and Cellar.needs(room.id, level) ~= nil
		table.insert(parts, Cellar.settle(Place.room(room.id, level, nil, drawn), whole == true))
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
		for id, looks in harness.shared("Hideout/CellarRooms") do
			if id == "hall" then
				continue
			end
			assert(#looks == #Place.levels[id] + 1, id)
			for i in looks do
				if Cellar.needs(id, i - 1) == nil then
					assert(i == 1 and #looks > 4, `{id} {i} is missing`) -- the stash is there from the start
					continue
				end
				each({ Place.room(id, i - 1, nil, true) }, function(piece)
					assert(piece.kind ~= "prop" or Props[piece.id], piece.id)
				end)
				for _, item in Cellar.items(id, i - 1) do
					assert(Items.get(item.id), item.id)
				end
			end
		end
		for _, list in { Cellar.things(), Cellar.camp() } do
			for _, name in list do
				assert(Props[string.sub(name, 7)], name)
			end
		end
		-- Where the walls come drawn, so does the paint on them.
		for _, room in Hideout.list do
			for level = 0, #room.steps do
				local painted, drawn = false, false
				each({ Place.room(room.id, level) }, function(piece)
					painted = painted or piece.coat == true
				end)
				each({ Cellar.renew(Place.room(room.id, level), room.id, level) }, function(piece)
					assert(not piece.coat and piece.kind ~= "overlay", `{room.id} {level}: old paint`)
					assert(piece.kind ~= "prop" or Props[piece.id], piece.id)
					drawn = drawn or string.find(piece.id, "cellar_coat_") ~= nil
				end)
				assert(painted == drawn, `{room.id} {level}: painted {painted}, drawn {drawn}`)
			end
		end
		for stage = 0, 2 do
			for _, drawn in { false, true } do
				each({ Cellar.renew(Place.shell(stage, drawn)) }, function(piece)
					assert(piece.kind ~= "prop" or Props[piece.id], piece.id)
				end)
			end
		end
	end,
	["you can walk to every station at every level, up its stairs, and to the range"] = function()
		for round = 0, 10 do
			-- The second time with the rooms that were drawn as one.
			local level, whole = round % 7, round > 6
			local levels = {}
			for _, room in Hideout.list do
				levels[room.id] = math.min(level, #room.steps)
			end
			local parts = hideout(levels, whole)
			table.insert(parts, Homecoming.of(nil).part)
			for _, room in Hideout.list do
				if level < #room.steps then
					table.insert(parts, Place.site(room.id))
				end
			end
			local seen = reach(Walk.solids(parts))
			local near = {}
			for key in seen do
				local x, z = string.match(key, "^(.-),(.*)$")
				local id = Walk.near(tonumber(x) :: number / 2, tonumber(z) :: number / 2)
				if id then
					near[id] = (near[id] or 0) + 1
				end
			end
			for _, spot in Place.spots do
				if spot.wide then -- a small one: you stand before it
					local known = Place.known(spot.id, levels)
					local places = (near[spot.id] or 0) / 4
					assert(known == (places > 0), `{spot.id} at level {level}: known {known}, {places}`)
					assert(not known or places > 8, `{spot.id} at level {level}: only {places} square studs`)
					continue
				end
				local deep = 0
				for key in seen do
					local x, z = string.match(key, "^(.-),(.*)$")
					if Place.inside(tonumber(x) :: number / 2, tonumber(z) :: number / 2) == spot.id then
						deep += 1
					end
				end
				assert(deep / 4 > 70, `{spot.id} at level {level}: only {deep / 4} square studs to walk on`)
			end
			assert(level > 0 or not seen["130,0"], "the old range is still blocked")
			assert(seen["104,0"], `level {level}: no way to the range`)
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
		assert(Walk.near(10, 10) == nil and Walk.near(60, 0) == nil)
		assert(Walk.near(24.5, 10) == nil, "the pit from the floor above it")
		-- Looking into it from the steps it is the one you mean.
		for back = 0, 14, 2 do
			assert(
				Walk.near(26 - back, 18, math.pi / 2) == "water",
				`the water room from {back} studs before it`
			)
		end
		-- Nothing is used through the wall behind the hall.
		assert(Walk.near(50, -14, -math.pi / 2) ~= "generator")
		-- Close by and turned away from it: no name for what is behind one's back.
		assert(Walk.near(-12, -11, math.pi) == "workbench", "looking at it")
		assert(Walk.near(-12, -11, 0) ~= "workbench", "looking away")
		assert(Walk.pointed({ -12, 90, 40 }, { 0, -87.6, -60 }, {}) == "workbench")
		assert(Walk.pointed({ 36, 90, 18 }, { 0, -1, 0 }, {}) == "water")
		assert(Walk.pointed({ 58, 90, -30 }, { 0, -1, 0 }, {}) == nil, "nobody knows of the tunnel yet")
		assert(Walk.pointed({ 58, 90, -30 }, { 0, -1, 0 }, { wall = 4 }) == "gym")
		assert(Walk.near(-42, 0) == "door" and Walk.near(2, 14) == "heat" and Walk.near(-34, 0) == "runner")
		assert(Walk.pointed({ 0, 90, 40 }, { 0, 1, 0 }, {}) == nil)
	end,
	["there is a peg for every gun and trophy, before the wall it hangs on"] = function()
		for level = 0, 3 do
			local state = Hideout.new()
			state.rooms = { guns = level, trophies = level }
			for id, list in
				{
					guns = { Pegs.guns(level), Extras.pegs(state) },
					trophies = { Pegs.trophies(level), Extras.hangs(state) },
				}
			do
				assert(#list[1] == list[2], `{id} {level}: {#list[1]} pegs for {list[2]}`)
				for _, peg in list[1] do
					assert(Place.inside(peg.at[1], peg.at[3]) == id, `{id} {level}: a peg outside`)
					assert(peg.at[2] > 1.5 and peg.at[2] < Place.HIGH, `{id} {level}: {peg.at[2]} high`)
				end
			end
		end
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
