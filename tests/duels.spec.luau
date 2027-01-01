--!strict
-- Being found by a drifter is bad, but there is always time to do something.
local arena = require("./arena")
local fights = require("./fights")
local harness = require("./harness")
local Cover = harness.shared("Ai/Cover")
local Gunner = harness.shared("Ai/Gunner")
local Kinds = harness.shared("Ai/Kinds")
local Vector3 = harness.Vector3

local TIMES = 40

return {
	["a drifter lets a second go by, and his first round never hits"] = function()
		for _, danger in { 0.2, 0.9 } do
			for seed = 1, TIMES do
				local duel = fights.duel("drifter", danger, 45, 0, seed)
				assert(duel.warned > 1, `{duel.gun} after {duel.warned}s`)
				assert(duel.missed > 0.5, `{duel.gun} hit {duel.missed}s after its first round`)
			end
		end
	end,
	["hardly anyone is dead within a second, but standing there does kill"] = function()
		for _, danger in { 0.2, 0.5, 0.9 } do
			local quick, alive = 0, 0
			for seed = 1, TIMES do
				local duel = fights.duel("drifter", danger, 45, 0, seed)
				quick += if not duel.alive and duel.survived < 1 then 1 else 0
				alive += if duel.alive then 1 else 0
			end
			assert(quick <= TIMES * 0.15, `{quick} of {TIMES} within a second`)
			assert(alive <= TIMES * 0.3, `{alive} of {TIMES} never fell`)
		end
	end,
	["hardly anyone who just stands there dies of a shot in the head"] = function()
		local heads = 0
		for seed = 1, TIMES do
			local taken = fights.duel("drifter", 0.5, 45, 0, seed).taken
			heads += if string.find(taken[#taken], "head") then 1 else 0
		end
		assert(heads <= TIMES * 0.15, `{heads} of {TIMES}`)
	end,
	["a friend on another floor isn't in the line of fire"] = function()
		local origin, ahead = Vector3.new(0, 4, 0), Vector3.new(0, 0, -1)
		assert(Gunner.inTheWay({ Vector3.new(0, 3, -20) }, origin, ahead, 60))
		assert(not Gunner.inTheWay({ Vector3.new(0, 17, -20) }, origin, ahead, 60))
		assert(not Gunner.inTheWay({ Vector3.new(0, -160, -20) }, origin, ahead, 60))
	end,
	["who knows of nothing gets the first round past them, even from a marksman in a fight"] = function()
		for _, kind in { "lookout", "guard", "foreman", "cordon", "drifter" } do
			for seed = 1, TIMES do
				local random = arena.random(seed)
				local skill = Kinds.skill(Kinds.get(kind), 0.9, random)
				local g = Gunner.new(Vector3.xAxis, seed)
				local chest, who, shots = Vector3.new(0, 0, -60), {}, {}
				for k = 1, 200 do
					local input = {
						eye = Vector3.zero,
						look = Vector3.xAxis,
						target = {
							who = who,
							point = chest,
							head = chest + Vector3.yAxis * 1.5,
							velocity = Vector3.zero,
							visible = true,
						},
						speed = 0,
						shake = 0,
						bulletSpeed = 2800,
						fight = true,
						unaware = k == 1,
					}
					if Gunner.step(g, skill, input, 0.05, random) then
						while Gunner.ready(g) do
							local off = chest - g.direction * chest:Dot(g.direction)
							table.insert(shots, { at = k * 0.05, off = off.Magnitude })
							Gunner.fired(g, skill, 60, random)
						end
					end
				end
				assert(#shots > 1, `{kind} never shot`)
				assert(shots[1].off > 1.6, `{kind}'s first round is {shots[1].off} studs off`)
				assert(
					shots[2].at - shots[1].at > 0.85,
					`{kind} shot again after {shots[2].at - shots[1].at}s`
				)
			end
		end
	end,
	["someone with the gun in a wall steps back, or sideways when something is behind"] = function()
		local ahead = Vector3.new(0, 0, -1)
		local function out(walled: (any) -> boolean, try: number): any
			return Cover.out({
				clear = function(_, to)
					return not walled(to)
				end,
				ground = function(at)
					return at
				end,
			}, Vector3.zero, ahead, try)
		end
		local back = out(function(to)
			return to.Z < -1
		end, 0)
		assert(back and back.Z > 4, "straight back")
		local side = out(function(to)
			return math.abs(to.Z) > 1
		end, 0)
		assert(side and math.abs(side.X) > 4, "to the side")
		local again = out(function()
			return false
		end, 1)
		assert(math.abs(again.X) > 1, "another way the next time")
		assert(out(function()
			return true
		end, 0) == nil)
	end,
}
