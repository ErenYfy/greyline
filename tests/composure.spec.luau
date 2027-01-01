--!strict
-- In a whole fight nobody stands there wanting to go somewhere, changes his mind
-- again and again, or runs to cover that is no good once he is there.
local arena = require("./arena")
local fights = require("./fights")
local harness = require("./harness")
local Cover = harness.shared("Ai/Cover")
local Vector3 = harness.Vector3

-- Runs fights and calls `look` for every enemy who still lives after each step.
local function watch(kind: string, seeds: number, look: (p: any, now: number) -> ())
	local step = arena.step
	arena.step = function(self: any)
		step(self)
		for _, p in self.people do
			if p.side == "enemy" and p.alive and p.order then
				look(p, self.now)
			end
		end
	end
	local ok, problem = pcall(function()
		for seed = 1, seeds do
			fights.fight({ kind, kind, kind }, 2, "usual", "middle", 0.6, seed)
		end
	end)
	arena.step = step
	assert(ok, problem)
end

return {
	["nobody stands still on the way to somewhere"] = function()
		local since: { [any]: number }, stood = {}, 0
		watch("cordon", 7, function(p, now)
			local waits = p.order.move ~= nil and p.velocity.Magnitude < 1 and not p.healTill and not p.pulled
			if not waits then
				since[p] = nil
			elseif since[p] == nil then
				since[p] = now
			elseif now - since[p] > 2 then
				stood += 1
				since[p] = math.huge -- counted
			end
		end)
		assert(stood <= 1, `{stood} times`)
	end,
	["nobody changes his mind over and over"] = function()
		local minds: { [any]: { last: string, at: { number } } }, lost = {}, 0
		watch("drifter", 6, function(p, now)
			local mind = minds[p] or { last = "", at = {} }
			minds[p] = mind
			if p.order.state ~= mind.last then
				mind.last = p.order.state
				table.insert(mind.at, now)
				if #mind.at > 7 then
					table.remove(mind.at, 1)
					if now - mind.at[1] < 4 then
						lost += 1
						mind.at = {}
					end
				end
			end
		end)
		assert(lost <= 2, `{lost} times`)
	end,
	["cover still hides them after the other one took a step"] = function()
		local wall = { x0 = -5, x1 = 5, z0 = -1, z1 = 1, height = 9 }
		local a = arena.new({ wall }, 3, 300)
		local w = arena.world(a, a:add({ side = "a", at = Vector3.new(0, 0, -20), brain = false }))
		local good = 0
		for try = 1, 20 do
			local threat = Vector3.new(0, 0, 60) + Cover.EYE
			local spot = Cover.find(w, Vector3.new(-14, 0, -10), threat, 38, false, try / 20)
			assert(spot, "no cover behind a wall")
			local left = Cover.shields(w, spot, threat - Vector3.new(6, 0, 0))
			local right = Cover.shields(w, spot, threat + Vector3.new(6, 0, 0))
			good += if left and right then 1 else 0
		end
		assert(good >= 18, `{good} of 20`)
	end,
}
