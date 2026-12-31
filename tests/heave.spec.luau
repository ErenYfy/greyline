--!strict
-- The weight of the body in the view: every move ends where it should, nothing
-- jumps when one breaks into another, and the view always finds back.
local harness = require("./harness")
local Heave = harness.shared("View/Heave")
local Movement = harness.shared("Movement")
local Vector3 = harness.Vector3
local near = harness.near

local FRAME = 1 / 60
local QUIET = { weight = 0, side = 0, pace = 0 }

local function going(changes: { [string]: any }?): any
	local all: { [string]: any } = {
		velocity = Vector3.zero,
		grounded = true,
		stance = "stand",
		sprinting = false,
		lean = 0,
		load = 0,
	}
	for name, value in changes or {} do
		all[name] = value
	end
	return all
end

local function pass(self: any, seconds: number, now: any?, each: ((any) -> ())?)
	for _ = 1, math.round(seconds / FRAME) do
		Heave.step(self, FRAME, now or going(), QUIET)
		if each then
			each(Heave.head(self, 0, 1, QUIET))
		end
	end
end

local function level(self: any, what: string)
	local head = Heave.head(self, 0, 1, QUIET)
	near(math.deg(head.pitch), 0, 0.05, `{what}: pitch`)
	near(math.deg(head.roll), 0, 0.05, `{what}: roll`)
	near(head.offset.X, 0, 0.01, `{what}: aside`)
	near(Heave.gun(self, 0).Position.Magnitude, 0, 0.01, `{what}: gun`)
end

local WAYS = {
	{ "stand", "crouch" },
	{ "crouch", "stand" },
	{ "stand", "prone" },
	{ "crouch", "prone" },
	{ "prone", "crouch" },
	{ "prone", "stand" },
}

return {
	["every move ends at its height with a level view"] = function()
		for _, way in WAYS do
			local from, to = way[1], way[2]
			local self = Heave.new()
			Heave.place(self, Movement.eye(from))
			Heave.change(self, from, to, Movement.eye(to), 1)
			pass(self, 1.3, going({ stance = to }))
			near(self.height, Movement.eye(to), 1e-6, `{from} to {to}`)
			level(self, `{from} to {to}`)
		end
	end,
	["breaking off a move never makes the view jump"] = function()
		for frame = 2, 60, 7 do
			local self = Heave.new()
			Heave.change(self, "stand", "prone", Movement.PRONE_EYE, 1)
			local last: any = nil
			local function smooth(head: any)
				if last then
					assert((head.offset - last.offset).Magnitude < 0.32, `the eyes jump after {frame} frames`)
					assert(
						math.abs(math.deg(head.pitch - last.pitch)) < 2.5,
						`the view jumps after {frame} frames`
					)
				end
				last = head
			end
			pass(self, frame * FRAME, nil, smooth)
			Heave.change(self, "prone", "stand", 0, 1)
			pass(self, 0.2, nil, smooth)
			Heave.change(self, "stand", "crouch", Movement.CROUCH_EYE, 1)
			pass(self, 2, nil, smooth)
			near(self.height, Movement.CROUCH_EYE, 1e-6)
			level(self, "after all of it")
		end
	end,
	["nobody shoots with a hand on the ground, but everybody from a crouch"] = function()
		local self = Heave.new()
		Heave.change(self, "stand", "prone", Movement.PRONE_EYE, 1)
		local without = 0
		pass(self, 1.2, going({ stance = "prone" }), function()
			without += if Heave.firm(self) then 0 else FRAME
		end)
		assert(without > 0.4 and without < 0.9, `{without} s`)
		assert(Heave.firm(self) and Heave.plants(self) == nil)
		Heave.place(self, 0)
		Heave.change(self, "stand", "crouch", Movement.CROUCH_EYE, 1)
		pass(self, 0.6, nil, function()
			assert(Heave.firm(self), "the gun is gone while they duck")
		end)
	end,
	["crawling goes in pulls and is no faster than before"] = function()
		local self = Heave.new()
		Heave.place(self, Movement.PRONE_EYE)
		local now = going({ stance = "prone", velocity = Vector3.new(0, 0, -Movement.PRONE) })
		local sum, frames, most, planted, was = 0, 0, 0, 0, false
		pass(self, 2.6 * 5, now, function()
			local surge = Heave.surge(self)
			sum, frames, most = sum + surge, frames + 1, math.max(most, surge)
			local on = Heave.plants(self) ~= nil
			planted += if on and not was then 1 else 0
			was = on
		end)
		near(sum / frames, 1, 0.01, "on average")
		assert(most > 1.4 and planted == 5, `{most}, {planted} times the left hand`)
		pass(self, 2, going({ stance = "prone" }))
		level(self, "lying still")
	end,
	["stopping a run throws the head forward, more with a full bag, and it comes back"] = function()
		local function stop(load: number, speed: number): number
			local self = Heave.new()
			pass(self, 1.5, going({ velocity = Vector3.new(0, 0, -speed), load = load }))
			local deepest = 0
			for i = 1, 90 do
				local left = math.max(0, speed - 38 * (1 - Movement.LADEN * load) * i * FRAME)
				pass(self, FRAME, going({ velocity = Vector3.new(0, 0, -left), load = load }), function(head)
					deepest = math.min(deepest, math.deg(head.pitch))
				end)
			end
			pass(self, 2.5, going({ load = load }))
			level(self, `after a stop with {load}`)
			return -deepest
		end
		local light, full, walk = stop(0, Movement.SPRINT), stop(1, Movement.SPRINT), stop(0, Movement.WALK)
		assert(light > 2 and full > light + 1 and full < 9, `{light} and {full} degrees`)
		assert(walk < 1.2, `a walk: {walk} degrees`)
	end,
	["a jump is felt, a deep drop takes them to a knee"] = function()
		local function drop(fell: number): number
			local self = Heave.new()
			Heave.land(self, fell, 0.2)
			local lowest = 0
			pass(self, 1.2, nil, function(head)
				lowest = math.min(lowest, head.offset.Y)
			end)
			pass(self, 1.5)
			level(self, `after {fell}`)
			return -lowest
		end
		assert(drop(10) == 0 and drop(24) < 0.1 and drop(46) > 1, `{drop(24)} and {drop(46)} studs`)
	end,
	["who wants no bobbing keeps a level view"] = function()
		local self = Heave.new()
		Heave.land(self, 50, 1)
		Heave.change(self, "stand", "prone", Movement.PRONE_EYE, 1.6)
		for _ = 1, 120 do
			Heave.step(self, FRAME, going({ load = 1 }), QUIET)
			local head = Heave.head(self, 0, 0, QUIET)
			assert(head.pitch == 0 and head.roll == 0 and head.offset.X == 0)
		end
	end,
}
