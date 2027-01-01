--!strict
-- How enemies use rooms, how hard they are, and whether gear counts.
local arena = require("./arena")
local fights = require("./fights")
local harness = require("./harness")
local Cover = harness.shared("Ai/Cover")
local Kinds = harness.shared("Ai/Kinds")
local Memory = harness.shared("Ai/Memory")
local Places = harness.shared("Ai/Places")
local Rooms = harness.shared("Ai/Rooms")
local Squad = harness.shared("Ai/Squad")
local Mind = harness.shared("Ai/Mind")
local Vector3 = harness.Vector3

local EYE = Vector3.new(0, 4.6, 0)

-- A room 40 by 30 with a door in the south wall and a window in the east one.
-- Boxes go up to 12 studs; the roof is made up.
local function room(): (any, any)
	local function box(x0: number, x1: number, z0: number, z1: number)
		return { x0 = x0, x1 = x1, z0 = z0, z1 = z1, height = 12 }
	end
	local a = arena.new({
		box(-21, 21, -16, -15),
		box(-21, -20, -15, 15),
		box(-21, -2.2, 15, 16),
		box(2.2, 21, 15, 16),
		box(20, 21, -15, -3),
		box(20, 21, 3, 15),
	}, 3, 400)
	local openings = {
		{ kind = "door", at = { 0, 0, 15.5 }, out = { 0, 1 }, wide = 4.4, low = 0, high = 8 },
		{ kind = "window", at = { 20.5, 0, 0 }, out = { 1, 0 }, wide = 6, low = 3, high = 9 },
	}
	Places.clear()
	Places.add(openings :: any)
	local world = arena.world(a, a:add({ side = "a", at = Vector3.zero }))
	world.places = Places.near
	local clear = world.clear
	world.clear = function(from: any, to: any): boolean
		return clear(from, to) and not (to.Y > 12 and math.abs(from.X) < 20 and math.abs(from.Z) < 15)
	end
	return a, world
end

local function won(kinds: { string }, size: number, gear: string, danger: number, times: number): number
	return fights.odds(kinds, size, "usual", gear, danger, times).won
end

local function standing(at: any): any
	return {
		position = at,
		look = Vector3.new(0, 0, 1),
		health = 1,
		bleeding = false,
		heals = 0,
		rounds = 30,
		magSize = 30,
		spares = true,
		reloading = false,
		healing = false,
		blind = false,
		grenades = {},
		stuck = false,
		armed = true,
	}
end

return {
	["a window gives cover beside it and a shot out of it"] = function()
		local _, w = room()
		local threat = Vector3.new(90, 0, 10) + EYE
		local spot = Rooms.window(w, Vector3.new(5, 0, 0), threat, 40, {})
		assert(spot, "no use for the window")
		assert(not w.clear(threat, spot.position + EYE), "not hidden beside it")
		assert(w.clear(spot.peek + EYE, threat), "can't shoot out of it")
		assert((spot.peek - spot.position).Magnitude < 5, "too far a step")
		assert(Rooms.window(w, Vector3.new(5, 0, 0), Vector3.new(-90, 0, 0) + EYE, 40, {}) == nil)
	end,
	["they wait in a corner that sees the door, not in line with it"] = function()
		local _, w = room()
		local taken = {}
		for _ = 1, 2 do
			local post = Rooms.ambush(w, Vector3.new(0, 0, -5), Vector3.new(0, 0, 80), taken)
			assert(post and post.place.kind == "door", "no ambush")
			assert(w.clear(post.at + EYE, post.look), "can't see the door")
			assert(math.abs(post.at.X) > 5, `in line with the door: {post.at}`)
			for _, other in taken do
				assert((other - post.at).Magnitude >= 7, "two in one corner")
			end
			table.insert(taken, post.at)
		end
		assert(Rooms.ambush(w, Vector3.new(80, 0, 80), Vector3.new(0, 0, 0), {}) == nil, "outside")
	end,
	["they look for someone where he was, where he ran, and out of sight"] = function()
		local _, w = room()
		local at = Vector3.new(0, 0, 0)
		local places = Rooms.hiding(w, at, Vector3.new(0, 0, 14), {}, 5)
		assert((places[1] - at).Magnitude < 1 and places[2].Z > 10, `{places[1]}, {places[2]}`)
		assert(#places >= 4, `{#places} places`)
		local unseen = 0
		for i, place in places do
			unseen += if w.clear(at + EYE, place + Cover.CHEST) then 0 else 1
			for j = 1, i - 1 do
				assert((places[j] - place).Magnitude >= 7, "looks twice in one spot")
			end
		end
		assert(unseen >= 2, "only looks where it sees anyway")
		for _, place in Rooms.hiding(w, at, Vector3.zero, places, 5) do
			for _, other in places do
				assert((other - place).Magnitude >= 10, "searches where a friend does")
			end
		end
	end,
	["on the way to someone they don't turn round halfway"] = function()
		local a = arena.new({}, 4, 400)
		local e = a:add({ side = "a", at = Vector3.zero })
		local m, w, who = e.mind, arena.world(a, e), {}
		m.lane = Vector3.new(7, 0, 0)
		local at = Vector3.new(0, 0, -40)
		local body = {
			position = Vector3.zero,
			look = Vector3.new(0, 0, -1),
			health = 1,
			bleeding = false,
			heals = 0,
			rounds = 30,
			magSize = 30,
			spares = true,
			reloading = false,
			healing = false,
			blind = false,
			grenades = {},
			stuck = false,
			armed = true,
		}
		w.now = 100
		Memory.told(m.memory, who, at, w.now)
		Mind.think(m, w, body)
		local ways = {}
		for _, z in { -5, -9, -11, -9, -11 } do
			m.fight.role, m.fight.roleTill, m.fight.spot = "push", w.now + 25, nil
			body.position = Vector3.new(0, 0, z)
			local order = Mind.think(m, w, body)
			table.insert(ways, order.move and order.move.X)
		end
		assert(#ways == 5 and ways[1] == 7, "left its lane at once")
		assert(ways[3] == 0 and ways[4] == 0 and ways[5] == 0, table.concat(ways, " "))
	end,
	["one of them shoots through a thin door at somebody who just slipped behind it"] = function()
		local function rounds(thin: boolean, since: number): (number, boolean)
			local _, w = room()
			local squad, who = Squad.new(), {}
			local minds, shots, both = {}, 0, false
			for i = 1, 2 do
				local m = Mind.new(Kinds.get("drifter"), Vector3.zero, squad)
				Memory.told(m.memory, who, Vector3.new(0, 0, 25), 100)
				minds[i] = m
			end
			w.thin = function()
				return thin
			end
			for tick = 0, 9 do
				w.now = 100 + since + tick * 0.2
				local now = 0
				for i, m in minds do
					local body = standing(Vector3.new(4 * i - 6, 0, 0))
					if m.fight then
						m.fight.role, m.fight.roleTill = "hold", w.now + 5
					end
					local order = Mind.think(m, w, body)
					if order.target and order.blind and not m.fight.post then
						now += 1
					end
				end
				shots += now
				both = both or now > 1
			end
			return shots, both
		end
		local shots, both = rounds(true, 0)
		assert(shots > 0 and shots < 8 and not both, `{shots} thoughts with the finger on the trigger`)
		assert(rounds(false, 0) == 0, "through a wall")
		assert(rounds(true, 8) == 0, "at nobody any more")
	end,
	["who has a gun doesn't press up against somebody they see"] = function()
		for turn = 1, 6 do
			local a, squad = arena.new({}, turn, 300), Squad.new()
			local you = a:add({ side = "a", at = Vector3.zero, brain = false })
			for i = 1, 2 do
				local angle = turn + i * 0.4
				local at = Vector3.new(math.cos(angle), 0, math.sin(angle)) * (if i == 1 then 4 else 60)
				a:add({ side = "b", at = at, look = -at, squad = squad })
			end
			a:run(25, function()
				you.health = 1
				for _, p in a.people do
					local least = if a.now < 2.5 then 3.5 elseif p.name == "p2" then 7.5 else 11
					local away = (p.position - you.position).Magnitude
					assert(p == you or away > least, `{p.name} {away} away after {a.now} s, {p.lastState}`)
				end
				return false
			end)
		end
	end,
	["friends walk and stand apart, never in a row"] = function()
		local a, w = room()
		local squad = Squad.new()
		local minds = {}
		for i = 1, 4 do
			minds[i] = Mind.new(Kinds.get("drifter"), Vector3.zero, squad)
		end
		local spots = { Vector3.zero }
		for i = 2, 4 do
			table.insert(spots, (Squad.place(squad, minds[i])))
		end
		for i = 2, 4 do
			for j = i + 1, 4 do
				local one, two = spots[i], spots[j]
				assert((one - two).Magnitude > 7, "too close")
				assert(math.abs(one.X - two.X) > 1.5, "one behind the other")
			end
		end
		-- Settled in the room, everyone watches something else or stands apart.
		squad.holds = true
		local seen: { [any]: boolean } = {}
		for i = 1, 3 do
			local order = Mind.think(minds[i], w, {
				position = Vector3.new(i, 0, 0),
				look = Vector3.new(0, 0, 1),
				health = 1,
				bleeding = false,
				heals = 1,
				rounds = 30,
				magSize = 30,
				spares = true,
				reloading = false,
				healing = false,
				blind = false,
				grenades = {},
				stuck = false,
				armed = true,
			})
			assert(order.state == "post", order.state)
			local place = minds[i].post.place
			assert(place == nil or not seen[place], "two watch the same door")
			if place then
				seen[place] = true
			end
		end
		assert(a ~= nil)
	end,
	["the cordon crosses open ground one at a time, the others cover"] = function()
		local wall = { x0 = -30, x1 = 30, z0 = 6, z1 = 8, height = 12 }
		local a = arena.new({ wall }, 5, 260)
		local hidden = a:add({ side = "b", at = Vector3.zero })
		hidden.mind = nil
		local squad, minds = a:squad(), {}
		for i = 1, 4 do
			local e = a:add({
				side = "a",
				kind = "cordon",
				at = Vector3.new(-15 + i * 6, 0, 120 + i * 3),
				look = -Vector3.zAxis,
				squad = squad,
			})
			Memory.told(e.mind.memory, hidden, Vector3.zero, 0)
			table.insert(minds, e)
		end
		local last, turns, covered = nil, 0, 0
		local before = minds[4].position.Z
		for _ = 1, 100 do
			a:run(0.1)
			local running, watching = nil, 0
			for _, e in minds do
				if e.order and e.order.state == "bound" then
					assert(running == nil, "two run at once")
					running = e
				elseif e.order and e.order.state == "overwatch" then
					watching += 1
				end
			end
			if running and running ~= last then
				last, turns = running, turns + 1
			end
			covered += if running and watching == 3 then 1 else 0
		end
		assert(turns >= 4, `only {turns} runs`)
		assert(covered > 30, "nobody covers who runs")
		assert(before - minds[4].position.Z > 25, "no ground won")
	end,
	["nobody fires shot across the yard, they hide or come closer"] = function()
		local Fights, Gunner = harness.shared("Ai/Fights"), harness.shared("Ai/Gunner")
		assert(Gunner.reach("12") and not Gunner.reach("556"), "the wrong guns")
		for _, far in { 60, 160 } do
			local a = arena.new({ { x0 = 6, x1 = 14, z0 = -3, z1 = 3, height = 8 } }, 3, 400)
			local p, other =
				a:add({ side = "b", at = Vector3.zero }), a:add({ side = "a", at = Vector3.new(far, 0, 9) })
			local w = arena.world(a, p)
			local contact = {
				who = other,
				position = other.position,
				velocity = Vector3.zero,
				seenAt = 0,
				knownAt = 0,
				visible = true,
				awareness = 1,
			}
			local fired = 0
			for i = 1, 60 do
				w.now = i / 5
				contact.seenAt, contact.knownAt = w.now, w.now
				local order = Fights.fighting(p.mind, w, {
					position = Vector3.zero,
					look = Vector3.new(1, 0, 0),
					health = 1,
					bleeding = false,
					heals = 0,
					rounds = 6,
					magSize = 8,
					spares = true,
					reloading = false,
					healing = false,
					blind = false,
					grenades = {},
					stuck = false,
					armed = true,
					reach = Gunner.reach("12"),
				}, contact)
				fired += if order.target then 1 else 0
			end
			assert((fired > 0) == (far == 60), `{fired} times at {far} studs`)
		end
	end,
	["shot at by somebody they can't see, they hide and come closer from cover to cover"] = function()
		local boxes = {}
		for i = 0, 6 do
			local x, z = (i % 2) * 24 - 12, 12 + i * 20
			table.insert(boxes, { x0 = x - 5, x1 = x + 5, z0 = z - 1.5, z1 = z + 1.5, height = 8 })
		end
		local from = Vector3.new(0, 0, 170)
		local open, hid, nearer = 0, 0, 0
		for seed = 1, 6 do
			local a = arena.new(boxes, seed, 400)
			local who = a:add({ side = "b", at = from, brain = false })
			local p = a:add({ side = "a", at = Vector3.zero, kind = Kinds.get("drifter") })
			p.mind.character = table.clone(p.mind.character)
			p.mind.character.freezes = 0
			local eyes = table.clone(p.kind.eyes)
			eyes.range = 5
			p.kind = table.clone(p.kind)
			p.kind.eyes, p.mind.kind = eyes, p.kind
			local since = 0
			a:run(1)
			for _ = 1, 20 do
				if a:clear(from + EYE, p.position + EYE) then
					Mind.nearMiss(p.mind, arena.world(a, p), who, from, p.position)
				end
				a:run(0.5)
				since += 0.5
				if
					since > 4 and a:clear(from + EYE, p.position + (if p.crouched then Cover.LOW else EYE))
				then
					open += 1
				end
			end
			hid += if p.mind.pinned then 1 else 0
			local before = (p.position - from).Magnitude
			a:run(25)
			nearer += before - (p.position - from).Magnitude
		end
		assert(hid >= 4, `{hid} of 6 knew they were under fire`)
		assert(open <= 15, `{open} of 72 looks found them in the open`)
		assert(nearer / 6 > 25, `{nearer / 6} studs nearer`)
	end,
	["whoever is cornered keeps moving and shooting"] = function()
		local function box(x0: number, x1: number, z0: number, z1: number)
			return { x0 = x0, x1 = x1, z0 = z0, z1 = z1, height = 12 }
		end
		-- A closed room of 12 by 12, nothing to hide behind.
		local walls = { box(-7, 7, -8, -7), box(-7, 7, 7, 8), box(-8, -7, -8, 8), box(7, 8, -8, 8) }
		for _, health in { 1, 0.2 } do
			local a = arena.new(walls, 5, 100)
			local p = a:add({ side = "b", kind = "dispatcher", at = Vector3.new(4.6, 0, 0) })
			local other = a:add({ side = "a", at = Vector3.zero })
			local w = arena.world(a, p)
			local at, moved, fired = Vector3.new(4.6, 0, 0), 0, 0
			for i = 1, 60 do
				w.now = i / 5
				p.mind.memory.contacts = {
					[other] = {
						who = other,
						position = other.position,
						velocity = Vector3.zero,
						seenAt = w.now,
						knownAt = w.now,
						visible = true,
						level = 1,
						awareness = 1,
					},
				}
				local order = Mind.think(p.mind, w, {
					position = at,
					look = Vector3.new(-1, 0, 0),
					health = health,
					bleeding = false,
					heals = 0,
					rounds = 20,
					magSize = 30,
					spares = true,
					reloading = false,
					healing = false,
					blind = false,
					grenades = {},
					stuck = false,
					armed = true,
				})
				fired += if order.target then 1 else 0
				if order.move then
					local step = (order.move - at) * Vector3.new(1, 0, 1)
					step = if step.Magnitude > 2 then step.Unit * 2 else step
					at += step
					moved += step.Magnitude
				end
			end
			assert(moved > 3, `moved {moved} studs at {health}`)
			assert(fired > 30, `shot {fired} of 60 at {health}`)
		end
	end,
	["gear counts, a Drifter is beatable and a boss is not"] = function()
		assert(won({ "drifter" }, 1, "start", 0.2, 12) >= 0.75, "a lone drifter is too hard")
		assert(won({ "drifter" }, 1, "start", 0.8, 14) >= 0.45, "a good drifter is too hard")
		local boss = won(fights.party("foreman"), 1, "start", 1, 12)
			+ won({ "undertaker" }, 1, "start", 1, 12)
		assert(boss / 2 < 0.35, `a free kit beats {boss * 50} of 100 bosses`)
		assert(won(fights.party("brandt"), 3, "top", 1, 6) >= 0.5, "a well armed squad can't win")
	end,
}
