--!strict
-- How enemies use rooms, how hard they are, and what lamps and noises do.
local arena = require("./arena")
local field = require("./field")
local fights = require("./fights")
local harness = require("./harness")
local instances = require("./instances")
local Cover = harness.shared("Ai/Cover")
local Kinds = harness.shared("Ai/Kinds")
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
	["friends walk and stand apart, never in a row"] = function()
		local a, w = room()
		local squad = Squad.new()
		local minds = {}
		for i = 1, 4 do
			minds[i] = Mind.new(Kinds.get("drifter"), Vector3.zero, squad)
		end
		local spots = { Vector3.zero }
		for i = 2, 4 do
			table.insert(spots, Squad.place(squad, minds[i]))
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
	["gear counts, a Drifter is beatable and a boss is not"] = function()
		assert(won({ "drifter" }, 1, "start", 0.2, 12) >= 0.75, "a lone drifter is too hard")
		assert(won({ "drifter" }, 1, "start", 0.8, 14) >= 0.45, "a good drifter is too hard")
		local boss = won(fights.party("foreman"), 1, "start", 1, 5) + won({ "undertaker" }, 1, "start", 1, 5)
		assert(boss <= 0.6, `a free kit beats {boss * 5} of 10 bosses`)
		assert(won(fights.party("brandt"), 3, "top", 1, 6) >= 0.5, "a well armed squad can't win")
	end,
	["a lamp that is shot goes out, is heard, and leaves the dark"] = function()
		local world = field.new({}, 4)
		local at = Vector3.new(60, 12, 0)
		field.marker(world, "MapLamp", at, { Night = true })
		local part = world.workspace:FindFirstChild("MapLamp")
		local light = instances.new("PointLight", "Light", part)
		light.Range = 40
		world.boot({ Range = { build = function() end, hit = function() end } })
		local lamps = world.load("Lamps")
		world.workspace:SetAttribute("Dark", false)
		assert(lamps.light(Vector3.new(60, 0, 0)) == 0, "on by day")
		world.workspace:SetAttribute("Dark", true)
		assert(lamps.light(Vector3.new(60, 0, 0)) > 0.7 and lamps.light(Vector3.new(60, 0, 60)) == 0)
		local out = 0
		lamps.onOut(function(position)
			assert((position - at).Magnitude < 0.1)
			out += 1
		end)
		lamps.pass(Vector3.new(0, 5, 0), Vector3.new(120, 5, 0), {})
		assert(out == 0 and part:HasTag("MapLamp"), "missed it, and still broke it")
		lamps.pass(Vector3.new(0, 12, 0), Vector3.new(59, 12, 0), {})
		assert(out == 1 and not part:HasTag("MapLamp") and part:GetAttribute("Broken"))
		assert(lamps.light(Vector3.new(60, 0, 0)) == 0, "still bright")
	end,
}
