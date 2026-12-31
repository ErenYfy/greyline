--!strict
-- The Moles: silent, from behind, and gone when somebody looks.
local arena = require("./arena")
local fights = require("./fights")
local harness = require("./harness")
local Bosses = harness.shared("Ai/Bosses")
local Kinds = harness.shared("Ai/Kinds")
local Memory = harness.shared("Ai/Memory")
local Stalk = harness.shared("Ai/Stalk")
local Vector3 = harness.Vector3

local WALL = { x0 = -34, x1 = -26, z0 = -8, z1 = 8, height = 12 }

-- A Mole at `at` and somebody in the middle, whose looks the test decides on.
local function hunt(at: any): any
	local a = arena.new({ WALL }, 5, 300)
	local p = a:add({ side = "a", at = at, kind = Kinds.get("mole") })
	local self: any = { who = {}, sight = { look = Vector3.new(0, 0, 1), busy = false, lamp = false } }
	local w = arena.world(a, p)
	w.now = 100
	w.sight = function()
		return self.sight
	end
	self.body = {
		position = at,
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
	function self.think(seconds: number): any
		local order
		for _ = 1, math.max(1, math.round(seconds / 0.2)) do
			w.now += 0.2
			Memory.see(p.mind.memory, self.who, Vector3.zero, Vector3.zero, 100, 1, w.now)
			local c = Memory.worst(p.mind.memory, self.body.position)
			order = Stalk.fight(p.mind, w, self.body, c)
			if order == nil then
				return nil
			end
		end
		return order
	end
	return self
end

-- Looks at whoever is over there.
local function at(position: any): any
	return (position * Vector3.new(1, 0, 1)).Unit
end

return {
	["stands still while somebody looks, then slips out of sight"] = function()
		local h = hunt(Vector3.new(-20, 0, 12))
		h.sight.look = at(h.body.position)
		local order = h.think(0.4)
		assert(order.state == "still" and order.move == nil and order.target == nil, order.state)
		order = h.think(1.4)
		assert(order.state == "slip" and order.pace == "run" and order.target == nil, order.state)
	end,
	["comes up behind a back and shoots only there"] = function()
		local h = hunt(Vector3.new(0, 0, -50))
		local order = h.think(1)
		assert(order.state == "creep" and order.target == nil, order.state)
		assert(order.move.Z < -3, "walks in front of them")
		h.body.position = Vector3.new(0, 0, -14)
		order = h.think(2)
		assert(order.state == "strike" and order.target, order.state)
	end,
	["busy hands are enough from further off"] = function()
		local h = hunt(Vector3.new(0, 0, -27))
		assert(h.think(2).state == "creep")
		h.sight.busy = true
		assert(h.think(0.2).state == "strike")
	end,
	["a lamp in the face sends them running at once"] = function()
		local h = hunt(Vector3.new(-20, 0, 12))
		h.sight.look, h.sight.lamp = at(h.body.position), true
		assert(h.think(0.2).state == "slip")
	end,
	["gives way only so often"] = function()
		local h = hunt(Vector3.new(-20, 0, 12))
		h.sight.look = at(h.body.position)
		local fought = false
		for _ = 1, 400 do
			fought = fought or h.think(0.2) == nil
		end
		assert(fought, "runs forever")
	end,
	["alone against two of them there is a fair chance, a lamp doesn't hurt"] = function()
		local lived = { 0, 0 }
		for seed = 1, 14 do
			for way, careful in { false, true } do
				lived[way] += if fights.hunt(2, "new", "start", seed, careful).alive then 1 else 0
			end
		end
		assert(lived[1] >= 9 and lived[2] >= 9, `{lived[1]} and {lived[2]} of 14 lived`)
	end,
	["they stay away until the map has a way down to them"] = function()
		assert(Bosses.of("mole") and not Bosses.there("mole"))
	end,
}
