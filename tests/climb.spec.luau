--!strict
-- Climbing over low walls, on boxes that lines are drawn through.
local Legs = require("./legs")
local harness = require("./harness")

local Climb = harness.shared("Climb")
local Movement = harness.shared("Movement")
local SpeedGuard = harness.shared("SpeedGuard")
local Stamina = harness.shared("Stamina")
local V = harness.Vector3

local box, caster = Legs.box, Legs.caster

local FLOOR = box(-50, -1, -50, 100, 1, 100)
local FEET, LOOK = V.new(0, 0.05, 0), V.new(1, 0, 0)

local function find(...: Legs.Box): any
	return Climb.find(caster({ FLOOR, ... }), FEET, LOOK)
end

-- A wall this high, come at with this speed and load.
local function over(height: number, speed: number, load: number?, x: number?): any
	local wall = box(x or 1.4, 0, -5, 0.6, height, 10)
	return assert(Climb.find(caster({ FLOOR, wall }), FEET, LOOK, speed, load), `{height} at {speed}`)
end

-- Everything someone may do: height, speed, load.
local function each(run: (way: any, name: string) -> ())
	for _, height in { 1.4, 2, 3, 3.6, 4.4, 5, 5.6 } do
		for _, speed in { 0, 4, Movement.WALK, 14, Movement.SPRINT } do
			for _, load in { 0, 0.5, 1 } do
				for _, x in { 0.9, 1.4, 1.95 } do
					run(over(height, speed, load, x), `{height} high at {speed} with {load} from {x}`)
				end
			end
		end
	end
end

return {
	["a thin wall is gone over, a crate is stood on"] = function()
		local wall = find(box(1.4, 0, -5, 0.6, 3.5, 10))
		assert(wall and wall.to.X > 3 and math.abs(wall.top.Y - 3.65) < 0.01, "wall")
		local crate = find(box(1.4, 0, -5, 6, 3, 10))
		assert(crate and crate.to.X > 3 and crate.to.Y >= 3 and crate.to.Y < 3.3, "crate")
	end,
	["not too low, too high, too far or into a wall"] = function()
		assert(find() == nil)
		assert(find(box(1.4, 0, -5, 1, 1, 10)) == nil, "a jump does it")
		assert(find(box(1.4, 0, -5, 1, 6, 10)) == nil, "high")
		assert(find(box(1.4, 0, -5, 1, 20, 10)) == nil, "very high")
		assert(find(box(3, 0, -5, 1, 3, 10)) == nil, "far")
		assert(find(box(1.4, 0, -5, 2, 3, 10), box(3.4, 0, -5, 1, 12, 10)) == nil, "wall behind")
		assert(find(box(1.4, 0, -5, 1, 3, 10), box(-1, 6, -5, 1.5, 1, 10)) == nil, "ceiling")
		assert(find(box(1.4, 0, -5, 1, 5, 10), box(-1, 8, -5, 1.5, 1, 10)) == nil, "ceiling, higher up")
	end,
	["not over a rail with a deep drop behind it"] = function()
		local roof, rail = box(-50, -1, -5, 51.8, 1, 10), box(1.4, 0, -5, 0.4, 3.5, 10)
		for depth, ok in { [6] = true, [30] = false } do
			local ground = box(-50, -depth - 1, -50, 100, 1, 100)
			assert((Climb.find(caster({ roof, rail, ground }), FEET, LOOK) ~= nil) == ok, tostring(depth))
		end
	end,
	["through a window, but not a narrow one"] = function()
		local sill = box(1.4, 0, -5, 0.6, 3, 10)
		assert(find(sill, box(1.4, 6.5, -5, 0.6, 6, 10)), "open")
		assert(find(sill, box(1.4, 5, -5, 0.6, 6, 10)) == nil, "narrow")
	end,
	["the way goes up before it goes across and never through the wall"] = function()
		local way = find(box(1.4, 0, -5, 0.6, 3.5, 10))
		local before = Climb.at(way, 0)
		assert((before - way.from).Magnitude < 0.001)
		for i = 1, 60 do
			local now = Climb.at(way, i / 60)
			assert(now.X >= before.X and now.Y >= before.Y)
			-- The front of the body, half a stud ahead, only once the feet are over.
			if now.X + 0.5 > 1.4 then
				assert(now.Y > 3.5, `{now.X} {now.Y}`)
			end
			before = now
		end
		assert((before * V.new(1, 0, 1) - way.to * V.new(1, 0, 1)).Magnitude < 0.001)
	end,
	["nobody goes back, down or through the wall, at any speed"] = function()
		each(function(way, name)
			local face = way.lead + 0.55
			local before = Climb.at(way, 0)
			assert((before - way.from).Magnitude < 1e-3, name)
			for i = 1, 200 do
				local now = Climb.at(way, i / 200)
				assert(now.X >= before.X - 1e-3 and now.Y >= before.Y - 1e-3, `{name}: back at {i}`)
				assert(now.X + 0.5 <= face or now.Y > way.height, `{name}: into it at {i}`)
				before = now
			end
			assert((before - way.to).Magnitude < 0.02, name)
		end)
	end,
	["a run goes over in one go and goes on behind it, a walk nearly stops"] = function()
		local run, walk, still = over(3, Movement.SPRINT), over(3, Movement.WALK), over(3, 0)
		assert(run.kind == "vault" and walk.kind == "climb" and still.kind == "climb")
		assert(run.time < 0.65 and walk.time > 0.75 and still.time > walk.time * 1.2)
		assert(run.leave > Movement.WALK and walk.leave < 6 and still.leave == 0)
		assert(
			over(3, Movement.SPRINT, 1).time > run.time * 1.4
				and over(3, Movement.SPRINT, 1).leave < run.leave
		)
		assert(over(4, Movement.SPRINT).kind == "climb", "too high for one go")
		-- Nowhere slower than a walk on the way, when there's room to come at it.
		local clear = over(2, Movement.SPRINT, 0, 3.2)
		local slowest = math.huge
		for i = 1, 60 do
			local far = Climb.at(clear, i / 60).X - Climb.at(clear, (i - 1) / 60).X
			slowest = math.min(slowest, far / (clear.time / 60))
		end
		assert(slowest > Movement.WALK * 0.6, `{slowest} studs a second`)
		-- Only a run sees it from further away.
		assert(Climb.find(caster({ FLOOR, box(3.2, 0, -5, 0.6, 3, 10) }), FEET, LOOK, Movement.WALK) == nil)
	end,
	["what is as high as the head is pulled up on, slowly and with a lot of breath"] = function()
		local chest, head = over(4.4, Movement.WALK), over(5.4, Movement.WALK)
		assert(chest.kind == "climb" and head.kind == "pull")
		assert(head.time > 1.8 and head.time < 2.6 and head.leave == 0, `{head.time}`)
		assert(over(5.6, 0, 1).time < 4.5)
		assert(Climb.breath(head) > 1.6 * Climb.breath(chest))
		assert(Climb.breath(chest) > Climb.breath(over(2, 0)))
		local s = Stamina.new()
		assert(Stamina.can(s, Climb.breath(head), 1, 1), "fresh legs always do it")
		s.legs = 20
		assert(not Stamina.can(s, Climb.breath(head), 0, 1) and Stamina.can(s, Climb.breath(chest), 0, 1))
		assert(not Stamina.can(s, Climb.breath(chest), 1, 1), "but not with a full load")
	end,
	["under something low they stay crouched on top, or don't get up there"] = function()
		local crate = box(1.4, 0, -5, 6, 3, 10)
		assert(find(crate, box(2.5, 7.2, -5, 6, 1, 10)).crouch)
		assert(not find(crate, box(2.5, 9, -5, 6, 1, 10)).crouch)
		assert(find(crate, box(2.5, 6.2, -5, 6, 1, 10)) == nil)
	end,
	["the head ducks for a window and never jerks"] = function()
		local sill, lintel = box(1.4, 0, -5, 0.6, 3, 10), box(1.4, 6.5, -5, 0.6, 6, 10)
		for _, speed in { 0, Movement.SPRINT } do
			local way = assert(Climb.find(caster({ FLOOR, sill, lintel }), FEET, LOOK, speed))
			assert(way.low)
			for i = 0, 100 do
				local feet, head = Climb.at(way, i / 100), Climb.head(way, i / 100)
				-- The eyes are 4.5 studs up, and there must be some skull above.
				if feet.X > 1.1 and feet.X < 2.3 then
					assert(feet.Y + 4.5 + head.down + 0.2 < 6.5, `{speed}: {feet.Y + 4.5 + head.down} at {i}`)
				end
			end
		end
		each(function(way, name)
			local before = Climb.head(way, 0)
			assert(math.abs(before.down) + math.abs(before.pitch) + math.abs(before.roll) < 1e-6)
			local steps = math.ceil(way.time * 120)
			for i = 1, steps do
				local now = Climb.head(way, i / steps)
				local dt = way.time / steps
				assert(math.abs(now.pitch - before.pitch) / dt < math.rad(65), `{name}: nods`)
				assert(math.abs(now.roll - before.roll) / dt < math.rad(40), `{name}: rolls`)
				assert(math.abs(now.down - before.down) / dt < 9, `{name}: drops`)
				before = now
			end
			assert(math.abs(before.pitch) + math.abs(before.roll) < 1e-3 and before.down < -0.3)
		end)
	end,
	["the server never puts somebody back for climbing"] = function()
		for _, every in { 0.05, 0.25, 0.4 } do
			each(function(way, name)
				local guard = SpeedGuard.new()
				local last = way.from + V.new(0, 3, 0)
				for i = 0, 12 do -- they come running, or stand there
					local at = last - LOOK * (way.begin * (12 - i) * every)
					assert(SpeedGuard.check(guard, at, i * every, Movement.SPRINT) == nil, name)
				end
				local start, ends = 12 * every, way.time
				local t = every
				while t < ends + 1 do
					local at = Climb.at(way, t / ends) + V.new(0, 3, 0)
					local past = t - ends
					if past > 0 then
						at = V.new(at.X + way.leave * past, math.max(3, at.Y - 98 * past * past), at.Z)
					end
					assert(SpeedGuard.check(guard, at, start + t, Movement.WALK) == nil, `{name}: too fast`)
					-- What Characters looks for: something not far under the feet.
					local ground = at.Y < 6 or (at.X > way.lead - 1.1 and at.X < way.lead + 2.8)
					assert(SpeedGuard.air(guard, at, start + t, ground) == nil, `{name}: in the air`)
					t += every
				end
			end)
		end
	end,
	["every way over is heard once, a quick one further, stairs and jumps not"] = function()
		local function heard(at: (number) -> any, time: number, dt: number): ({ number }, number)
			local rise, found, last, t = Climb.rise(), {}, at(0), 0
			while t < time do
				t += dt
				local now = at(t)
				local way = now - last
				last = now
				local loud = Climb.noise(rise, way.Y, math.abs(way.X), dt)
				if loud then
					table.insert(found, loud)
				end
			end
			return found, #found
		end
		for _, dt in { 1 / 144, 1 / 60, 0.1 } do
			local function of(way: any): number
				local found, count = heard(function(t)
					return Climb.at(way, t / way.time)
				end, way.time + 0.3, dt)
				assert(count == 1, `{way.kind} over {way.height} at {way.begin}: {count} times each {dt}`)
				return found[1]
			end
			for _, height in { 1.8, 2.5, 3, 3.6, 4.4, 5.6 } do
				for _, speed in { 0, Movement.WALK, Movement.SPRINT } do
					for _, load in { 0, 1 } do
						of(over(height, speed, load))
					end
				end
			end
			local run, walk, still = of(over(3, Movement.SPRINT)), of(over(3, Movement.WALK)), of(over(3, 0))
			assert(run > walk and walk > still, `{run} {walk} {still}`)
			assert(run > 24 and still < 22, `{run} {still}`)
			for _, speed in { 3, Movement.WALK, Movement.SPRINT } do
				local _, stairs = heard(function(t)
					return V.new(speed * t, speed * t / 1.3, 0)
				end, 2, dt)
				assert(stairs == 0, `stairs at {speed}`)
			end
			local _, jump = heard(function(t)
				return V.new(0, math.max(0, Movement.JUMP * t - 98.1 * t * t), 0)
			end, 1, dt)
			assert(jump == 0, "a jump")
		end
	end,
	["coming down is heard once, from anything higher than a step"] = function()
		for _, dt in { 1 / 144, 1 / 60, 0.05 } do
			local function drop(studs: number): (number, number)
				local rise, last, count, fastest = Climb.rise(), studs, 0, 0
				for i = 1, math.round(2 / dt) do
					local t = i * dt
					local now = math.max(0, studs - 98.1 * t * t)
					local fell = Climb.landed(rise, now - last, dt)
					last = now
					if fell then
						count, fastest = count + 1, fell
					end
				end
				return count, fastest
			end
			assert(drop(0.5) == 0, "a kerb")
			local once, low = drop(3)
			local again, high = drop(8)
			assert(once == 1 and again == 1 and high > low, `{once} {again} {low} {high}`)
			local rise = Climb.rise()
			for _ = 1, 100 do
				assert(Climb.landed(rise, -Movement.SPRINT / 1.3 * dt, dt) == nil, "stairs")
			end
			assert(Climb.landed(rise, 0, dt) == nil, "the end of the stairs")
		end
	end,
	["what a client says about a climb is checked"] = function()
		local here = V.new(10, 3, 10)
		local edge = V.new(9.5, 3.2, 8)
		local told = Climb.read(Climb.write(edge, "vault", 0.3, 0.5, here))
		assert(
			told.kind == "vault"
				and (told.edge - edge).Magnitude < 0.02
				and told.up == 0.3
				and told.time == 0.5
		)
		assert(Climb.write(V.new(99, 0, 0), "vault", 0.3, 0.5, here) == nil, "far away")
		assert(Climb.write(edge, "fly", 0.3, 0.5, here) == nil)
		assert(Climb.write(edge, "vault", 0.6, 0.5, here) == nil)
		assert(Climb.write(edge, "vault", 0.3, 500, here) == nil)
		assert(Climb.write(edge, "vault", 0 / 0, 0.5, here) == nil)
		assert(Climb.write("x", "vault", 0.3, 0.5, here) == nil)
		assert(Climb.read(nil) == nil and Climb.read("vault 1 2") == nil)
	end,
}
