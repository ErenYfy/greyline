--!strict
-- The player's own body from the keys to the camera, with the real client/Mover
-- in a world of boxes.
local Legs = require("./legs")
local harness = require("./harness")
local near = harness.near
local Vector3 = harness.Vector3
local Movement = harness.shared("Movement")
local Stamina = harness.shared("Stamina")

local FLOOR = Legs.box(-200, -1, -200, 400, 1, 400)
local AHEAD = Vector3.new(0, 0, -1)

-- Runs at a wall this high, 20 studs away, and presses jump just before it.
local function over(height: number, run: boolean, dt: number, load: number?): any
	local wall = Legs.box(-10, 0, -20.6, 20, height, 0.6)
	local legs = Legs.new({ FLOOR, wall }, { LoadShare = load })
	legs.controls.way, legs.held.sprint = AHEAD, run
	local before = legs.camera.CFrame
	legs.slowest, legs.climbs, legs.jerk = math.huge, 0, 0
	local pressed = false
	for i = 1, 6 / dt do
		if legs.root.Position.Z < (if run then -17.2 else -18.3) and not pressed then
			pressed = true
			legs.breath = legs.mover.stamina().legs
			legs.jump()
			legs.kind = legs.mover.climbing()
			legs.breath -= legs.mover.stamina().legs
		end
		local climbing = legs.mover.climbing()
		legs.step(dt)
		if climbing then
			legs.climbs += dt
			legs.slowest = math.min(legs.slowest, legs.speed)
		elseif pressed and legs.after == nil and legs.climbs > 0 then
			legs.after = legs.speed
		end
		local now = legs.camera.CFrame
		if i > 1 then
			local turned = math.acos(math.clamp(now.LookVector:Dot(before.LookVector), -1, 1))
			legs.jerk = math.max(legs.jerk, turned / dt)
		end
		before = now
	end
	return legs
end

return {
	["a run goes over a wall and on, a walk takes its time"] = function()
		for _, dt in { 1 / 30, 1 / 60, 1 / 144 } do
			local run, walk = over(3, true, dt), over(3, false, dt)
			assert(run.kind and walk.kind, "never got over")
			assert(run.root.Position.Z < -30 and walk.root.Position.Z < -23, "on the other side")
			assert(run.root.Position.Y < 3.1 and walk.root.Position.Y < 3.1, "on the ground again")
			assert(run.climbs < 0.65 and walk.climbs > run.climbs * 1.2, `{run.climbs} {walk.climbs}`)
			assert(run.slowest > 4.5, `{run.slowest} studs a second on the way`)
			assert(run.after > 8 and walk.after < 7, `{run.after} {walk.after} studs a second behind it`)
			assert(run.jerk < math.rad(120), `turned the view at {math.deg(run.jerk)} degrees a second`)
			assert(run.reached[1].kind == "brace" and not run.reached[1].still(), "the hand let go")
			local heard = 0
			for _, sound in run.heard do
				heard += if sound.what == "climb" then 1 else 0
			end
			assert(heard == 1)
		end
	end,
	["a full load makes it slow, and a wall as high as the head slower"] = function()
		local light, heavy, high = over(3, true, 1 / 60), over(3, true, 1 / 60, 1), over(5.4, false, 1 / 60)
		assert(heavy.climbs > light.climbs * 1.25 and high.climbs > 1.8, `{heavy.climbs} {high.climbs}`)
		assert(high.root.Position.Z < -23)
		assert(not over(6, false, 1 / 60).kind, "too high")
	end,
	["the wheel creeps and a run puts it back"] = function()
		local legs = Legs.new({ FLOOR })
		legs.controls.way = AHEAD
		legs.go(1)
		near(legs.speed, Movement.WALK, 0.05)
		for _ = 1, 9 do
			legs.wheel(-1)
		end
		legs.go(1)
		near(legs.speed, Movement.WALK * Movement.PACE_LEAST, 0.05)
		legs.held.sprint = true
		legs.go(2)
		near(legs.speed, Movement.SPRINT, 0.05)
		legs.held.sprint = false
		legs.go(1)
		near(legs.speed, Movement.WALK, 0.05)
		assert(legs.mover.pace() == 1)
		-- With the crouch key it is the height, as before.
		legs.press("crouch")
		legs.wheel(1)
		assert(legs.mover.pace() == 1 and legs.sent[#legs.sent][3] == 0.75)
	end,
	["nobody stands up under a table, they come up as far as it goes"] = function()
		local legs = Legs.new({ FLOOR, Legs.box(-5, 4.6, -5, 10, 1, 10) })
		legs.press("crouch")
		legs.go(0.5)
		legs.press("crouch")
		legs.go(0.5)
		assert(legs.mover.stance() == "crouch")
		assert(legs.camera.CFrame.Position.Y < 4.5, `eyes at {legs.camera.CFrame.Position.Y}`)
		legs.controls.way, legs.held.sprint = AHEAD, true
		legs.go(2)
		assert(legs.mover.stance() == "stand", "out from under it they run")
	end,
	["crouching in the air waits for the ground"] = function()
		local legs = Legs.new({ FLOOR })
		legs.go(0.1)
		legs.jump()
		legs.go(0.05)
		legs.press("crouch")
		assert(legs.mover.stance() == "stand")
		legs.go(0.5)
		assert(legs.mover.stance() == "crouch")
	end,
	["a jump out of a run costs speed for a moment"] = function()
		local legs = Legs.new({ FLOOR })
		legs.controls.way, legs.held.sprint = AHEAD, true
		legs.go(2)
		legs.jump()
		local slowest = math.huge
		legs.go(0.6, nil, function()
			slowest = math.min(slowest, legs.speed)
		end)
		assert(slowest < 16.5 and slowest > 12, `{slowest}`)
		legs.go(1)
		near(legs.speed, Movement.SPRINT, 0.05)
	end,
	["leaning and getting down take longer with a load"] = function()
		local function time(load: number, action: string): number
			local legs = Legs.new({ FLOOR }, { LoadShare = load })
			legs.go(0.1)
			local from, took = legs.camera.CFrame.Position, 0
			if action == "crouch" then
				legs.press("crouch")
			else
				legs.held[action] = true
			end
			while (legs.camera.CFrame.Position - from).Magnitude < 0.75 do
				legs.step(1 / 120)
				took += 1 / 120
				assert(took < 2, action)
			end
			return took
		end
		for _, action in { "crouch", "leanLeft" } do
			assert(time(1, action) > time(0, action) * 1.35, action)
		end
	end,
	["a bad leg makes every second step short, slow and low"] = function()
		for _, side in { -1, 1 } do
			local legs = Legs.new({ FLOOR }, { Limp = side, HurtSpeed = 0.82, HurtNoSprint = true })
			legs.controls.way, legs.held.sprint = AHEAD, true
			legs.go(2)
			local from, low = legs.root.Position.Z, { [true] = 9, [false] = 9 }
			local time, slowest, tipped = { [true] = 0, [false] = 0 }, 99, 0
			legs.go(6, 1 / 120, function()
				local tread = legs.mover.tread()
				local right = math.floor(tread.phase) % 2 == 0
				low[right] = math.min(low[right], legs.camera.CFrame.Position.Y)
				time[right] += 1 / 120
				slowest = math.min(slowest, legs.speed)
				tipped = math.max(tipped, math.abs(legs.camera.CFrame.RightVector.Y))
			end)
			local bad = side > 0
			assert(time[bad] < time[not bad] * 0.75, `{time[bad]} {time[not bad]} seconds on each`)
			assert(low[bad] < low[not bad] - 0.1, `{low[bad]} {low[not bad]}`)
			local speed = (from - legs.root.Position.Z) / 6
			assert(speed > 7 and speed < Movement.WALK * 0.82, `{speed} studs a second`)
			assert(slowest > 4 and tipped < math.sin(math.rad(5)), `{slowest} {tipped}`)
			legs.jump()
			assert(legs.body.JumpPower == 0, "jumped off it")
		end
	end,
	["a leg that breaks gives way once, a painkiller that wears off doesn't"] = function()
		local legs = Legs.new({ FLOOR })
		legs.controls.way = AHEAD
		legs.go(1)
		local eyes = legs.camera.CFrame.Position.Y
		local function worst(limp: number): (number, number)
			local low, slow = 99, 99
			legs.attributes.Limp = limp
			legs.go(2, nil, function()
				low = math.min(low, legs.camera.CFrame.Position.Y)
				slow = math.min(slow, legs.speed)
			end)
			return eyes - low, slow
		end
		local low, slow = worst(-0.75)
		assert(low > 0.7 and low < 1.8 and slow < 6, `{low} {slow}`)
		worst(-0.5)
		low, slow = worst(-1)
		assert(low < 0.7 and slow > 6, `{low} {slow}`)
		-- Who comes into the raid with it doesn't fall over at the start.
		local late = Legs.new({ FLOOR }, { Limp = 1 })
		late.go(1, nil, function()
			assert(late.camera.CFrame.Position.Y > 4.2)
		end)
	end,
	["what people carry home is felt, heavy armor clearly, and nobody's walk wears them out"] = function()
		local function raid(kilos: number): any
			local load = Stamina.load(kilos, 1)
			local legs = Legs.new({ FLOOR }, { LoadShare = load.share, LoadSpeed = load.speed })
			local found: any = { starts = 0, stops = 0, runs = 0 }
			legs.controls.way, legs.held.sprint = AHEAD, true
			repeat
				legs.step(1 / 60)
				found.starts += 1 / 60
			until legs.speed > 17 * load.speed or found.starts > 9
			legs.controls.way, legs.held.sprint = Vector3.zero, false
			repeat
				legs.step(1 / 60)
				found.stops += 1 / 60
			until legs.speed < 0.5
			legs = Legs.new({ FLOOR }, { LoadShare = load.share, LoadSpeed = load.speed })
			legs.controls.way, legs.held.sprint = AHEAD, true
			repeat
				legs.step(1 / 30)
				found.runs += 1 / 30
			until not legs.mover.sprinting()
			legs.held.sprint = false
			legs.go(20)
			found.walk, found.breath = legs.speed, legs.mover.stamina().legs
			return found
		end
		-- The free kit, a good bag home with it, and the plates of heavy armor.
		local kit, home, heavy = raid(11.9), raid(15.5), raid(28)
		near(kit.walk, Movement.WALK, 0.01)
		assert(home.walk > kit.walk * 0.95, `{home.walk}`)
		assert(home.runs > kit.runs * 0.85 and home.starts < kit.starts * 1.15, `{home.runs} {home.starts}`)
		assert(heavy.runs < kit.runs * 0.75, `{kit.runs} {heavy.runs}`)
		assert(
			heavy.starts > kit.starts * 1.05 and heavy.stops > kit.stops * 1.1,
			`{heavy.starts} {heavy.stops}`
		)
		assert(heavy.walk > kit.walk * 0.84 and heavy.breath > 60, `{heavy.walk} {heavy.breath}`)
	end,
	["with Alt the side keys lean by degrees, it stays, and Q, E or a run end it"] = function()
		local RIGHT = Vector3.new(1, 0, 0)
		for _, dt in { 1 / 30, 1 / 144 } do
			local legs = Legs.new({ FLOOR })
			legs.held.aside, legs.controls.way = true, RIGHT
			legs.go(0.6, dt)
			legs.held.aside, legs.controls.way = false, Vector3.zero
			legs.go(0.5, dt)
			local part = legs.mover.lean()
			assert(part > 0.25 and part < 0.6, `{part}`)
			assert(math.abs(legs.root.Position.X) < 0.01, "walked off")
			assert(#legs.sent <= 6 and math.abs(legs.sent[#legs.sent][2] - part) < 0.07, `{#legs.sent} told`)
			legs.controls.way = AHEAD
			legs.go(1, dt)
			near(legs.mover.lean(), part, 1e-3, "walking")
			legs.controls.way = Vector3.zero
			legs.held.leanLeft = true
			legs.go(0.5, dt)
			assert(legs.mover.lean() == -1)
			legs.held.leanLeft = false
			legs.go(0.5, dt)
			assert(legs.mover.lean() == 0, "the key for all of it ends the other")
			legs.held.aside, legs.controls.way = true, RIGHT
			legs.go(3, dt)
			assert(legs.mover.lean() == 1)
			legs.held.aside, legs.controls.way, legs.held.sprint = false, AHEAD, true
			legs.go(1, dt)
			assert(legs.mover.lean() == 0 and legs.speed > Movement.WALK)
		end
	end,
	["leaning by degrees stops at a wall and comes back at once"] = function()
		local legs = Legs.new({ FLOOR, Legs.box(0.8, 0, -5, 1, 8, 10) })
		legs.held.aside, legs.controls.way = true, Vector3.new(1, 0, 0)
		legs.go(3)
		local most = legs.mover.lean()
		assert(most < 0.95, `{most}`)
		legs.controls.way = Vector3.new(-1, 0, 0)
		legs.go(0.4)
		assert(legs.mover.lean() < most - 0.1, `{most} {legs.mover.lean()}`)
	end,
}
