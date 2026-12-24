--!strict
-- Checks the areas that are laid out but not dressed yet, on every floor: can
-- people and enemies get everywhere, is there always a second way out, is there
-- cover, and does every system find its marks?
-- One area only: AREA="Town centre" lune run tests/run layout
local process = require("@lune/process")

local harness = require("./harness")
local Walk = require("./walk")
local Ground = harness.shared("Map/Ground")
local LootRoll = harness.shared("Inventory/LootRoll")
local Map = harness.shared("Map")
local Plan = harness.shared("Map/Plan")
local Props = harness.shared("Map/Props")
local Stories = harness.shared("Map/Stories")
local Surfaces = harness.shared("Map/Surfaces")
local Wanted = harness.shared("Map/Wanted")

local PLAYER, ENEMY = 0.9, 1.6 -- half widths; enemies' is the pathfinder's

-- The station is one floor and has its own checks (map.spec).
local AREAS = table.clone(Map.planned)
for _, area in Map.areas do
	if area.zone ~= "Gas station" then
		table.insert(AREAS, area)
	end
end

if process.env.AREA then
	for i = #AREAS, 1, -1 do
		if AREAS[i].zone ~= process.env.AREA then
			table.remove(AREAS, i)
		end
	end
end

local function locked(mark: any): boolean
	return mark.tag == "DoorPoint" and mark.attributes.Key ~= nil
end

-- A door's mark is its hinge; this is the middle of the doorway.
local function doorway(mark: any): { number }
	local a = math.rad(mark.turn)
	return { mark.at[1] + math.cos(a) * 2.2, mark.at[2], mark.at[3] - math.sin(a) * 2.2 }
end

local kept: { [any]: any } = {}
local function known(area: any): any
	if kept[area] == nil then
		local sketch = area.build()
		kept[area] = { sketch = sketch, blocks = Walk.blocks(sketch) }
	end
	return kept[area]
end

-- Runs a check on every planned area and names all that is wrong at once.
local function each(list: { any }, run: (area: any, about: any, wrong: (string) -> ()) -> ())
	local problems = {}
	for _, area in list do
		run(area, known(area), function(text: string)
			table.insert(problems, `{area.zone}: {text}`)
		end)
	end
	assert(#problems == 0, `{#problems} problems\n      {table.concat(problems, "\n      ")}`)
end

local function name(mark: any): string
	local a = mark.attributes
	return `{mark.tag} {a.Kind or a.Id or a.Key or ""} at {math.floor(mark.at[1])}, {math.floor(mark.at[2])}, {math.floor(
		mark.at[3]
	)}`
end

local function grid(area: any, about: any, body: number): any
	local key = `grid{body}`
	about.floor = about.floor or Walk.ground(area.bounds)
	about[key] = about[key] or Walk.grid(area.bounds, about.sketch, about.blocks, about.floor, body)
	return about[key]
end

-- Points on the area's edge, one list for each side.
local function edges(area: any): { { { number } } }
	local b = area.bounds
	local sides = { {}, {}, {}, {} } :: { { { number } } }
	for x = b.x0 + 2, b.x1 - 2, 6 do
		table.insert(sides[1], { x, Ground.height(x, b.z0 + 1), b.z0 + 1 })
		table.insert(sides[2], { x, Ground.height(x, b.z1 - 1), b.z1 - 1 })
	end
	for z = b.z0 + 2, b.z1 - 2, 6 do
		table.insert(sides[3], { b.x0 + 1, Ground.height(b.x0 + 1, z), z })
		table.insert(sides[4], { b.x1 - 1, Ground.height(b.x1 - 1, z), z })
	end
	return sides
end

local around: { [any]: { { number } } } = {}
local function outside(area: any): { { number } }
	if around[area] then
		return around[area]
	end
	local all = {}
	for _, side in edges(area) do
		table.move(side, 1, #side, #all + 1, all)
	end
	around[area] = all
	return all
end

return {
	["planned areas use surfaces that exist and models that are made or on the list"] = function()
		local used = {}
		each(AREAS, function(_, about, wrong)
			for _, piece in about.sketch.pieces do
				if piece.kind == "box" and not Surfaces[piece.id] then
					wrong(`no surface called {piece.id}`)
				elseif piece.kind == "prop" then
					used[piece.id] = true
					if not Props[piece.id] and not Wanted[piece.id] then
						wrong(`no model called {piece.id}`)
					end
				end
			end
		end)
		for _, area in Map.between do
			for _, piece in known(area).sketch.pieces do
				used[piece.id] = true
			end
		end
		for id in Wanted do
			assert(used[id], `nothing uses {id}, take it off the list`)
			assert(Props[id] == nil, `{id} is made, take it off the list`)
		end
	end,

	["players can reach every loot and quest spot from outside, and get back out"] = function()
		each(AREAS, function(area, about, wrong)
			local g = grid(area, about, PLAYER)
			local from = outside(area)
			local inside, back = Walk.reach(g, from), Walk.reach(g, from, true)
			for i, there in inside do
				inside[i] = there and back[i]
			end
			for _, mark in about.sketch.marks do
				local y = mark.at[2]
				local at = if locked(mark) then doorway(mark) else mark.at
				local ok = if mark.tag == "LootPoint" or mark.tag == "QuestSpot"
					then Walk.near(g, inside, mark.at[1], y, mark.at[3], 5, 0.6, 5)
					elseif locked(mark) then Walk.near(g, inside, at[1], y, at[3], 1, 1, 1)
					else true
				if not ok then
					wrong(`can't reach {name(mark)}`)
				end
			end
		end)
	end,

	["locked rooms hold loot that nobody gets without the key"] = function()
		each(AREAS, function(area, about, wrong)
			local keys: { [string]: { any } } = {}
			for _, mark in about.sketch.marks do
				if locked(mark) then
					keys[mark.attributes.Key] = keys[mark.attributes.Key] or {}
					table.insert(keys[mark.attributes.Key], mark)
				end
			end
			local g = grid(area, about, PLAYER)
			for key, doors in keys do
				local shut = {}
				for _, door in doors do
					table.insert(shut, doorway(door))
				end
				local seen = Walk.reach(g, outside(area), false, shut)
				local kept = 0
				for _, mark in about.sketch.marks do
					local dear = mark.attributes.Kind == "gunbox" or mark.attributes.Kind == "safe"
					if mark.tag == "LootPoint" and dear then
						if not Walk.near(g, seen, mark.at[1], mark.at[2], mark.at[3], 3, 0.6, 5) then
							kept += 1
						end
					end
				end
				if kept == 0 then
					wrong(`{key} guards nothing`)
				end
			end
		end)
	end,

	["enemies can walk to every patrol point and have room to appear"] = function()
		each(AREAS, function(area, about, wrong)
			local g = grid(area, about, ENEMY)
			local from = outside(area)
			local reached, back = Walk.reach(g, from), Walk.reach(g, from, true)
			local zones: { [string]: { spawns: number, patrols: number } } = {}
			for _, mark in about.sketch.marks do
				local zone = zones[mark.attributes.Zone or ""] or { spawns = 0, patrols = 0 }
				if mark.tag == "EnemyPatrol" or mark.tag == "EnemySpawn" then
					zones[mark.attributes.Zone] = zone
					local x, y, z = mark.at[1], mark.at[2], mark.at[3]
					if
						not Walk.near(g, reached, x, y, z, 1, 1, 1)
						or not Walk.near(g, back, x, y, z, 1, 1, 1)
					then
						wrong(`can't walk to {name(mark)}`)
					end
				end
				if mark.tag == "EnemyPatrol" then
					zone.patrols += 1
				elseif mark.tag == "EnemySpawn" then
					zone.spawns += 1
					if not Walk.near(g, reached, mark.at[1], mark.at[2], mark.at[3], 0, 1, 1) then
						wrong(`something stands on {name(mark)}`)
					end
					-- A group stands 7 studs round the point.
					local free = 0
					for k = 1, 8 do
						local a = k / 8 * 2 * math.pi
						local x, z = mark.at[1] + math.cos(a) * 7, mark.at[3] + math.sin(a) * 7
						if Walk.near(g, reached, x, mark.at[2], z, 1, 1, 1) then
							free += 1
						end
					end
					-- A lookout stands alone.
					if free < 6 and mark.attributes.Kind ~= "lookout" then
						wrong(`only {free} of 8 places are free round {name(mark)}`)
					end
				end
			end
			for zone, count in zones do
				if count.spawns == 0 or count.patrols < 8 then
					wrong(`{zone} has {count.spawns} enemy spawns and {count.patrols} patrol points`)
				end
			end
		end)
	end,

	["every area can be entered from at least three sides"] = function()
		each(AREAS, function(area, about, wrong)
			-- Enemies can walk between all patrol points, so one of them stands for all.
			local goal = nil
			for _, mark in about.sketch.marks do
				goal = goal or mark.tag == "EnemyPatrol" and mark.at or nil
			end
			if goal == nil then
				return
			end
			local g = grid(area, about, PLAYER)
			local from = Walk.reach(g, { goal }, true)
			local open = 0
			for _, side in edges(area) do
				for _, p in side do
					if Walk.near(g, from, p[1], p[2], p[3], 1, 1.5, 1.5) then
						open += 1
						break
					end
				end
			end
			if open < 3 then
				wrong(`only {open} sides lead in`)
			end
		end)
	end,

	["loot is of a known kind and lies on something"] = function()
		each(AREAS, function(_, about, wrong)
			for _, mark in about.sketch.marks do
				if mark.tag ~= "LootPoint" then
					continue
				end
				if LootRoll.places[mark.attributes.Kind] == nil then
					wrong(`unknown kind: {name(mark)}`)
				end
				local x, y, z = mark.at[1], mark.at[2], mark.at[3]
				local held = y - Ground.height(x, z) < 0.6
				for _, b in about.blocks do
					if Walk.over(b, x, z, 0.4) and b.y - b.hy < y and b.y + b.hy > y - 0.8 then
						held = true
						break
					end
				end
				if not held then
					wrong(`{name(mark)} is in the air`)
				end
			end
		end)
	end,

	["models don't stand in walls or in each other"] = function()
		each(AREAS, function(_, about, wrong)
			local walls, things = {}, {}
			for _, b in about.blocks do
				table.insert(if Props[b.id] or Wanted[b.id] then things else walls, b)
			end
			for i, a in things do
				-- Points all over it, a little inside its edges.
				local points = {}
				local across, deep = math.ceil(a.hx / 0.8), math.ceil(a.hz / 0.8)
				for u = -across, across do
					for v = -deep, deep do
						local x, z = u / across * (a.hx - 0.35), v / deep * (a.hz - 0.35)
						table.insert(points, { a.x + x * a.c + z * a.s, a.z - x * a.s + z * a.c })
					end
				end
				local function hits(b: any): boolean
					local far = a.hx + a.hz + b.hx + b.hz
					if math.abs(a.x - b.x) > far or math.abs(a.z - b.z) > far then
						return false
					end
					if b.y - b.hy > a.y + a.hy - 0.3 or b.y + b.hy < a.y - a.hy + 0.5 then
						return false
					end
					for _, p in points do
						if Walk.over(b, p[1], p[2], 0) then
							return true
						end
					end
					return false
				end
				for _, b in walls do
					if hits(b) then
						wrong(
							`{a.id} at {math.floor(a.x)}, {math.floor(a.y)}, {math.floor(a.z)} is in a {b.id} wall or floor`
						)
						break
					end
				end
				for k = 1, #things do
					if k ~= i and hits(things[k]) then
						wrong(
							`{a.id} at {math.floor(a.x)}, {math.floor(a.y)}, {math.floor(a.z)} is in a {things[k].id}`
						)
						break
					end
				end
			end
		end)
	end,

	["nobody has to cross a yard for more than 80 studs without cover"] = function()
		each(AREAS, function(area, about, wrong)
			local g = grid(area, about, PLAYER)
			local seen = Walk.reach(g, outside(area))
			local cover = {}
			for _, b in about.blocks do
				if b.solid and b.y + b.hy > Ground.LEVEL + 2.8 and b.y - b.hy < Ground.LEVEL + 1.5 then
					table.insert(cover, b)
				end
			end
			for _, pad in Plan.pads do
				local inside = pad.x0 >= area.bounds.x0 - 1 and pad.x1 <= area.bounds.x1 + 1
				if not inside or pad.z0 < area.bounds.z0 - 1 or pad.z1 > area.bounds.z1 + 1 or pad.y then
					continue
				end
				for x = pad.x0 + 5, pad.x1 - 5, 10 do
					for z = pad.z0 + 5, pad.z1 - 5, 10 do
						if not Walk.near(g, seen, x, Ground.LEVEL, z, 2, 1, 1) then
							continue
						end
						local covered = false
						for _, b in cover do
							if Walk.over(b, x, z, 40) then
								covered = true
								break
							end
						end
						if not covered then
							wrong(`no cover near {x}, {z}`)
						end
					end
				end
			end
		end)
	end,

	["posters, notes and painted words hang on a wall, and not over a window or a lamp"] = function()
		local problems: { [string]: boolean } = {}
		for _, area in Map.areas do
			if Stories.list[area.zone] == nil then
				continue
			end
			local pieces = known(area).sketch.pieces
			for _, p in Stories.list[area.zone] do
				local prop, a = Props[p[1]], math.rad(p[5])
				-- Whether something is there, so far along the wall and so far out from it.
				local function at(u: number, y: number, out: number, kind: string): boolean
					local x = p[2] + math.cos(a) * u + math.sin(a) * out
					local z = p[4] - math.sin(a) * u + math.cos(a) * out
					for _, piece in pieces do
						if piece.kind ~= kind or piece.id == p[1] or math.abs(piece.at[1] - x) > 200 then
							continue
						end
						local low, high
						if kind == "prop" then
							if Props[piece.id] == nil then
								continue
							end
							low, high = Props[piece.id].low, Props[piece.id].high
						else
							low = { -piece.size[1] / 2, -piece.size[2] / 2, -piece.size[3] / 2 }
							high = { piece.size[1] / 2, piece.size[2] / 2, piece.size[3] / 2 }
						end
						local b = math.rad(piece.turn[2])
						local dx, dz = x - piece.at[1], z - piece.at[3]
						local v, w, h =
							dx * math.cos(b) - dz * math.sin(b),
							dx * math.sin(b) + dz * math.cos(b),
							y - piece.at[2]
						if
							v > low[1]
							and v < high[1]
							and w > low[3] - 0.1
							and w < high[3] + 0.1
							and h > low[2]
							and h < high[2]
						then
							return true
						end
					end
					return false
				end
				for i = 0, 4 do
					for k = 0, 2 do
						local u = prop.low[1] + (prop.high[1] - prop.low[1]) * i / 4
						local y = p[3] + prop.low[2] + (prop.high[2] - prop.low[2]) * k / 2
						if not at(u, y, -0.12, "box") or at(u, y, 0.3, "box") or at(u, y, 0.3, "prop") then
							problems[`{area.zone}: {p[1]} at {p[2]}, {p[4]}`] = true
						end
					end
				end
			end
		end
		local names = {}
		for problem in problems do
			table.insert(names, problem)
		end
		assert(#names == 0, table.concat(names, "\n      "))
	end,

	["quest spots, keys and ways out are all there"] = function()
		local ids: { [string]: number } = {}
		for _, list in { Map.areas, Map.planned } do
			for _, area in list do
				for _, mark in known(area).sketch.marks do
					local id = if mark.tag == "QuestSpot"
						then mark.attributes.Id
						elseif locked(mark) then mark.attributes.Key
						else nil
					if id then
						ids[id] = (ids[id] or 0) + 1
					end
				end
			end
		end
		for _, id in
			{
				"pharmacy",
				"water_tower",
				"sawmill",
				"docks",
				"apartments",
				"warehouse",
				"factory_office",
				"radio_hill",
				"canal_bridge",
			}
		do
			assert(ids[id] == 1, `quest spot {id}: {ids[id] or 0}`)
		end
		for _, id in
			{
				"key_apartment_3b",
				"key_depot_desk",
				"key_dock_cage",
				"key_factory_lab",
				"key_pharmacy_back",
				"key_sawmill_shed",
				"key_town_archive",
				"key_yard_office",
			}
		do
			assert(ids[id], `no door for {id}`)
		end
		-- People and pickups need level, empty ground.
		for _, area in AREAS do
			for _, extract in Plan.extracts do
				local b = area.bounds
				if extract.x > b.x0 and extract.x < b.x1 and extract.z > b.z0 and extract.z < b.z1 then
					local g = grid(area, known(area), PLAYER)
					local seen = Walk.reach(g, outside(area))
					assert(
						Walk.near(
							g,
							seen,
							extract.x,
							Ground.height(extract.x, extract.z),
							extract.z,
							3,
							1.5,
							1.5
						),
						`can't walk to {extract.id}`
					)
				end
			end
		end
	end,

	["one foreman, in his own building, and nobody appears next to a player"] = function()
		local bosses = 0
		for _, area in AREAS do
			for _, mark in known(area).sketch.marks do
				if mark.tag == "EnemySpawn" then
					if mark.attributes.Kind == "foreman" then
						bosses += 1
						assert(mark.attributes.Zone == "Foreman's building")
					end
					for _, p in Plan.spawns do
						local away = math.sqrt((mark.at[1] - p[1]) ^ 2 + (mark.at[3] - p[2]) ^ 2)
						assert(away > 90, `{name(mark)} is {away} studs from a player spawn`)
					end
				end
			end
		end
		assert(bosses == 1, `{bosses} foremen`)
	end,

	["what stands in the fields doesn't stand in anything else there"] = function()
		local all = {}
		for _, area in Map.between do
			for _, b in if area.zone == "Roads" then {} else known(area).blocks do
				table.insert(all, b)
			end
		end
		local wrong = {}
		for i, a in all do
			for k = i + 1, #all do
				local b = all[k]
				local far = a.hx + a.hz + b.hx + b.hz
				if math.abs(a.x - b.x) > far or math.abs(a.z - b.z) > far or a.id == b.id then
					continue
				end
				-- Buildings are many boxes that touch; only things made elsewhere count.
				if (Props[a.id] or Wanted[a.id]) and Walk.over(b, a.x, a.z, math.min(a.hx, a.hz) - 0.5) then
					if a.y - a.hy < b.y + b.hy - 0.8 and a.y + a.hy > b.y - b.hy + 0.8 then
						table.insert(wrong, `{a.id} at {a.x // 1}, {a.z // 1} is in a {b.id}`)
					end
				end
			end
		end
		assert(#wrong == 0, `{#wrong}: {table.concat(wrong, "\n      ")}`)
	end,

	["people can get at the loot in the barns and camps"] = function()
		local about = known(Map.fields)
		for _, mark in about.sketch.marks do
			if mark.tag ~= "LootPoint" then
				continue
			end
			local x, y, z = mark.at[1], mark.at[2], mark.at[3]
			local bounds = { x0 = x // 1 - 44, z0 = z // 1 - 44, x1 = x // 1 + 44, z1 = z // 1 + 44 }
			local near = {}
			for _, b in about.blocks do
				if math.abs(b.x - x) < 80 and math.abs(b.z - z) < 80 then
					table.insert(near, b)
				end
			end
			local g = Walk.grid(bounds, about.sketch, near, Walk.ground(bounds), PLAYER)
			local from = Walk.reach(g, outside({ bounds = bounds }))
			local back = Walk.reach(g, outside({ bounds = bounds }), true)
			assert(Walk.near(g, from, x, y, z, 5, 0.6, 5), `can't reach {name(mark)}`)
			assert(Walk.near(g, back, x, y, z, 5, 0.6, 5), `can't get back from {name(mark)}`)
		end
	end,

	["forests and hedges keep off roads, yards, spawns and ways out"] = function()
		for _, area in Map.between do
			for _, piece in
				if area.zone == "Roads" or area.zone == "Border" then {} else known(area).sketch.pieces
			do
				if piece.kind ~= "prop" or piece.id == "jersey_barrier" or piece.id == "truck_logs" then
					continue
				end
				local x, z = piece.at[1], piece.at[3]
				assert(Ground.offRoad(x, z) > 4 and Ground.offPad(x, z) > 4, `{piece.id} at {x}, {z}`)
				for _, p in Plan.spawns do
					assert((x - p[1]) ^ 2 + (z - p[2]) ^ 2 > 100, `{piece.id} on a player spawn`)
				end
			end
		end
	end,
}
