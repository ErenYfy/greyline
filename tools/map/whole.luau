--!strict
--!native
-- Looks at the finished map as one piece: walks all of it on foot from every
-- spawn and names places nobody gets to or out of, things of two areas that
-- stand in each other, and faces that would flicker.
--   lune run tools/map/whole
local harness = require("../../tests/harness")
local Walk = require("../../tests/walk")
local Ground = harness.shared("Map/Ground")
local Map = harness.shared("Map")
local Plan = harness.shared("Map/Plan")
local Props = harness.shared("Map/Props")

local BOUNDS = { x0 = -1000, z0 = -1000, x1 = 1000, z1 = 1000 }
local PLAYER = 0.9

local t0 = os.clock()
local function say(text: string)
	print(`[{math.floor(os.clock() - t0)} s] {text}`)
end

local all = table.clone(Map.areas)
table.move(Map.between, 1, #Map.between, #all + 1, all)
local whole = { pieces = {}, marks = {} } :: any
local parts: { any } = {}
for _, area in all do
	local sketch = area.build()
	table.insert(parts, { zone = area.zone, sketch = sketch, blocks = Walk.blocks(sketch) })
	table.move(sketch.pieces, 1, #sketch.pieces, #whole.pieces + 1, whole.pieces)
	table.move(sketch.marks, 1, #sketch.marks, #whole.marks + 1, whole.marks)
end
say(`{#whole.pieces} pieces, {#whole.marks} marks`)

-- Things of one area in things of another.
local cells: { [number]: { any } } = {}
for _, part in parts do
	for _, b in part.blocks do
		b.zone = part.zone
		local far = math.sqrt(b.hx * b.hx + b.hz * b.hz)
		for x = (b.x - far) // 40, (b.x + far) // 40 do
			for z = (b.z - far) // 40, (b.z + far) // 40 do
				local key = x * 1000 + z
				cells[key] = cells[key] or {}
				table.insert(cells[key], b)
			end
		end
	end
end
local told: { [string]: boolean } = {}
for _, near in cells do
	for i, a in near do
		for k, b in near do
			if a.zone == b.zone or b.y - b.hy > a.y + a.hy - 0.3 or b.y + b.hy < a.y - a.hy + 0.5 then
				continue
			end
			if
				math.abs(a.x - b.x) > a.hx + a.hz + b.hx + b.hz
				or math.abs(a.z - b.z) > a.hx + a.hz + b.hx + b.hz
			then
				continue
			end
			local hit = false
			for u = -4, 4 do
				for v = -4, 4 do
					local x, z = u / 4 * math.max(a.hx - 0.3, 0), v / 4 * math.max(a.hz - 0.3, 0)
					hit = hit or Walk.over(b, a.x + x * a.c + z * a.s, a.z - x * a.s + z * a.c, 0)
				end
			end
			if hit then
				local text =
					`IN EACH OTHER {a.zone}: {a.id} at {a.x // 1}, {a.y // 1}, {a.z // 1} and {b.zone}: {b.id}`
				if not told[text] then
					told[text] = true
					say(text)
				end
			end
		end
	end
end

-- Two faces at the same height in the same place flicker. Tops of boxes only.
local function flat(b: any): boolean
	return math.abs(b.c * b.s) < 1e-6
end
local flicker: { [string]: { n: number, text: string } } = {}
for key, near in cells do
	for i = 1, #near do
		for k = i + 1, #near do
			local a, b = near[i], near[k]
			if
				Props[a.id]
				or Props[b.id]
				or not a.solid
				or not b.solid
				or math.abs(a.y + a.hy - b.y - b.hy) > 0.012
			then
				continue
			end
			local n, x0, z0 = 0, 0, 0
			for u = -6, 6 do
				for v = -6, 6 do
					local x, z = u / 6 * math.max(a.hx - 0.1, 0), v / 6 * math.max(a.hz - 0.1, 0)
					local px, pz = a.x + x * a.c + z * a.s, a.z - x * a.s + z * a.c
					if px // 40 * 1000 + pz // 40 ~= key or not Walk.over(b, px, pz, -0.05) then
						continue
					end
					local top, hidden = a.y + a.hy, false
					for _, c in near do -- a wall or floor on top of both
						hidden = hidden
							or c.y + c.hy > top + 0.2
								and c.y - c.hy < top + 0.05
								and Walk.over(c, px, pz, 0.01)
					end
					if not hidden then
						n += 1
						x0, z0 = px, pz
					end
				end
			end
			if n > 0 then
				local pair = `{a.zone} {a.id} / {b.zone} {b.id} {(a.y + a.hy) // 0.01 / 100}`
				flicker[pair] = flicker[pair] or { n = 0, text = `at {x0 // 1}, {z0 // 1}` }
				flicker[pair].n += n
			end
		end
	end
end
for pair, f in flicker do
	say(`SAME HEIGHT {pair} {f.text} ({f.n})`)
end

local blocks = {}
for _, part in parts do
	table.move(part.blocks, 1, #part.blocks, #blocks + 1, blocks)
end
local floor = Walk.ground(BOUNDS)
say("ground done")
local g = Walk.grid(BOUNDS, whole, blocks, floor, PLAYER)
say(`{#g.high} places to stand`)

local function zoneOf(x: number, z: number): string
	for _, area in Map.areas do
		local b = area.bounds
		if x >= b.x0 and x <= b.x1 and z >= b.z0 and z <= b.z1 then
			return area.zone
		end
	end
	return "open"
end

local function at(x: number, z: number): { number }
	return { x, Ground.height(x, z), z }
end
local spawns, outs = {}, {}
for _, p in Plan.spawns do
	table.insert(spawns, at(p[1], p[2]))
end
for _, p in Plan.extracts do
	for dx = -10, 10, 5 do
		for dz = -10, 10, 5 do
			table.insert(outs, at(p.x + dx, p.z + dz))
		end
	end
end
local there = Walk.reach(g, spawns)
local home = Walk.reach(g, outs, true)
say("walked there and back")

-- Groups of neighbouring places that fail a test.
local function groups(title: string, bad: (id: number) -> boolean, least: number)
	local seen = {}
	local found = {}
	for id = 1, #g.high do
		if seen[id] or not bad(id) then
			continue
		end
		local queue, head = { id }, 1
		seen[id] = true
		while queue[head] do
			local i = g.square[queue[head]]
			local y = g.high[queue[head]]
			head += 1
			for _, n in { i + 1, i - 1, i + g.w, i - g.w } do
				if n >= 1 and n <= g.w * g.d then
					for o = g.first[n], g.first[n + 1] - 1 do
						if not seen[o] and math.abs(g.high[o] - y) < 1.8 and bad(o) then
							seen[o] = true
							table.insert(queue, o)
						end
					end
				end
			end
		end
		if #queue >= least then
			local i = g.square[id] - 1
			local x, z = i % g.w + g.x0, i // g.w + g.z0
			table.insert(
				found,
				{
					n = #queue,
					text = `{title}: {#queue} squares from {x}, {math.floor(g.high[id] * 10) / 10}, {z} ({zoneOf(
						x,
						z
					)})`,
				}
			)
		end
	end
	table.sort(found, function(a, b)
		return a.n > b.n
	end)
	say(`{title}: {#found} groups`)
	for i = 1, math.min(#found, 45) do
		print("   " .. found[i].text)
	end
end
groups("TRAP", function(id)
	return there[id] and not home[id]
end, 1)
groups("NOT REACHED on the ground", function(id)
	return not there[id] and math.abs(g.high[id] - floor[g.square[id]]) < 0.1
end, 40)
