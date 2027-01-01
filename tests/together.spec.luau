--!strict
-- Walking together and standing about while nothing is wrong, without the silly
-- moves one only sees when one watches them for a while.
local arena = require("./arena")
local harness = require("./harness")
local Cover = harness.shared("Ai/Cover")
local Idle = harness.shared("Ai/Idle")
local Kinds = harness.shared("Ai/Kinds")
local Mind = harness.shared("Ai/Mind")
local Rooms = harness.shared("Ai/Rooms")
local Squad = harness.shared("Ai/Squad")
local Vector3 = harness.Vector3

return {
	["they come along the way the leader took, not across the corner"] = function()
		local squad, minds = Squad.new(), {}
		for i = 1, 4 do
			minds[i] = Mind.new(Kinds.get("drifter"), Vector3.zero, squad)
		end
		-- North along x = 0, then east along z = -40.
		for z = 0, -40, -1 do
			Squad.update(squad, minds[1], Vector3.new(0, 0, z), 0)
		end
		for x = 1, 12 do
			Squad.update(squad, minds[1], Vector3.new(x, 0, -40), 0)
		end
		for i = 2, 4 do
			local place, on = Squad.place(squad, minds[i])
			assert(place, "no place")
			assert(math.abs(on.X) < 2 or math.abs(on.Z + 40) < 2, `{i} walks through the house: {on}`)
			assert((place - on).Magnitude < 12, "too far to the side")
		end
		local _, last = Squad.place(squad, minds[4])
		assert(last.X < 0.1 and last.Z > -40, `the last one is still before the corner: {last}`)
		-- And how far they are from there is counted along that way.
		Squad.update(squad, minds[2], Vector3.new(0, 0, -10), 0)
		assert(Squad.behind(squad, minds[2]) > 25, "far behind")
		Squad.update(squad, minds[2], Vector3.new(14, 0, -42), 0)
		assert(Squad.behind(squad, minds[2]) < 0, "ahead of the leader")
	end,
	["walking together they don't stop and start all the time"] = function()
		local stops, walked = 0, 0
		for seed = 1, 4 do
			local a = arena.new({}, seed, 400)
			local squad, people = arena.squad(a), {}
			local corners =
				{ Vector3.new(0, 0, 90), Vector3.new(90, 0, 90), Vector3.new(90, 0, 0), Vector3.zero }
			for i = 1, 3 do
				people[i] = a:add({ side = "b", at = Vector3.new(4 * i, 0, 0), squad = squad })
				people[i].route = harness.shared("Ai/Routes").new(corners)
			end
			local rest: { [number]: number } = {}
			a:run(60, function()
				for i = 2, 3 do
					local p = people[i]
					if people[1].velocity.Magnitude < 1 then
						rest[i] = nil -- he has stopped himself
					elseif p.velocity.Magnitude > 1 then
						walked += 1 / 20
						if rest[i] and rest[i] > 0.1 and rest[i] < 1 then
							stops += 1
						end
						rest[i] = 0
					elseif rest[i] then
						rest[i] += 1 / 20
					end
				end
				return false
			end)
		end
		assert(walked > 60, `they walk only {walked} s`)
		assert(stops < walked / 15, `{stops} short stops in {walked} s`)
	end,
	["on watch outside nobody stares at a wall"] = function()
		local wall = { x0 = -30, x1 = 30, z0 = 9, z1 = 10, height = 12 }
		local a = arena.new({ wall }, 1, 300)
		local w = arena.world(a, a:add({ side = "a", at = Vector3.zero, brain = false }))
		for _ = 1, 60 do
			local post = Rooms.post(w, Vector3.zero, {})
			assert(post, "nowhere to stand")
			local eye = post.at + Cover.EYE
			local way = ((post.look - post.at) * Vector3.new(1, 0, 1)).Unit
			assert(w.clear(eye, eye + way * 8), `a wall in front of {post.at}`)
		end
	end,
	["they let a leader who comes back their way pass before they go along"] = function()
		local met, back = 0, 0
		for seed = 1, 6 do
			local a = arena.new({}, seed, 400)
			local squad = arena.squad(a)
			local first = a:add({ side = "b", at = Vector3.new(0, 0, 60), squad = squad })
			local second = a:add({ side = "b", at = Vector3.new(4, 0, 72), squad = squad })
			first.route = harness.shared("Ai/Routes").new({ Vector3.zero, Vector3.new(0, 0, 90) })
			local turned = false
			a:run(60, function()
				turned = turned or first.position.Z < 8
				if turned and first.velocity.Z > 1 and first.position.Z < second.position.Z - 2 then
					met += 1
					back += if second.velocity.Z < -1 then 1 else 0
				end
				return turned and first.position.Z > 60
			end)
			assert(second.position.Z > 25, `stayed behind at {second.position}`)
		end
		assert(met > 20, `they never met: {met}`)
		assert(back <= met / 12, `walked towards the leader {back} of {met} times`)
	end,
	["somebody who has walked on doesn't go back to lean on the wall they left"] = function()
		local a = arena.new({}, 3, 300)
		local p = a:add({ side = "a", at = Vector3.zero, brain = false })
		local w = arena.world(a, p)
		local m = Mind.new(Kinds.get("drifter"), Vector3.zero, Squad.new())
		local body: any = { position = Vector3.zero, look = Vector3.zAxis, armed = true }
		m.idleAt, m.nextPause = w.now, math.huge
		m.pause = { what = "lean", at = Vector3.zero, look = Vector3.zAxis, till = w.now + 60 }
		assert(Idle.step(m, w, body), "leaves the wall at once")
		m.idleAt = w.now - 5
		body.position = Vector3.new(30, 0, 0)
		assert(Idle.step(m, w, body) == nil, "goes all the way back")
	end,
}
