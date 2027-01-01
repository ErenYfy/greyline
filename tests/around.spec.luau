--!strict
-- Soldiers send one of them round to somebody's side, and that one can be heard
-- long before he shoots.
local harness = require("./harness")
local arena = require("./arena")
local fights = require("./fights")
local Kinds = harness.shared("Ai/Kinds")
local Squad = harness.shared("Ai/Squad")
local Vector3 = harness.Vector3

local YARD = {
	{ x0 = -12, x1 = 12, z0 = -1, z1 = 1, height = 9 },
	{ x0 = -46, x1 = -30, z0 = -46, z1 = -28, height = 9 },
	{ x0 = 30, x1 = 46, z0 = -46, z1 = -28, height = 9 },
	{ x0 = -20, x1 = -10, z0 = -62, z1 = -60, height = 9 },
	{ x0 = 8, x1 = 18, z0 = -66, z1 = -64, height = 9 },
}

local function group(seed: number, many: number, kind: string): (any, any, { any })
	local a = arena.new(YARD, seed, 300)
	local player = a:add({ side = "p", at = Vector3.new(16, 0, -2), brain = false })
	local squad, list = Squad.new(), {}
	for i = 1, many do
		table.insert(
			list,
			a:add({
				side = "enemy",
				kind = Kinds.get(kind),
				at = Vector3.new(i * 10 - 20, 0, -76),
				look = Vector3.new(0, 0, 1),
				squad = squad,
			})
		)
	end
	return a, player, list
end

return {
	["one soldier goes round, heard for a while, and his first round goes past"] = function()
		local went, arrived, warned = 0, 0, 0
		local step = arena.step
		local round: any, ran = nil, 0
		arena.step = function(a: any)
			step(a)
			for _, p in a.people do
				local now = if p.mind and p.side == "enemy" then p.mind.squad.round else nil
				if now and now ~= round then
					round, ran = now, 0
					went += 1
				end
				if round == nil or round.by ~= p.mind or not p.alive then
					continue
				elseif round.there == nil then
					ran += if p.velocity.Magnitude > 13 then 1 / 20 else 0
				elseif not round.counted then
					round.counted = true
					arrived += 1
					warned += if ran > 1.5 then 1 else 0
				end
				if now and p.order.target and p.gunner.on == 0 then
					assert(p.order.warns, "no warning round")
				end
			end
		end
		for seed = 1, 24 do
			fights.fight({ "cordon", "cordon", "cordon" }, 1, "usual", "middle", 0.6, seed)
		end
		arena.step = step
		assert(went >= 6, `went round in {went} of 24 fights`)
		assert(arrived >= 3, `got there in {arrived} of {went}`)
		assert(warned >= arrived * 0.8, `heard in time in {warned} of {arrived}`)
	end,
	["a round from there goes past first"] = function()
		local Gunner = harness.shared("Ai/Gunner")
		local g = Gunner.new(Vector3.new(0, 0, -1), 3)
		local at = Vector3.new(0, 3, -50)
		local target = { who = "x", point = at, velocity = Vector3.zero, visible = true }
		for _ = 1, 200 do
			local pull = Gunner.step(g, Kinds.skill(Kinds.get("cordon"), 0.5, arena.random(2)), {
				eye = Vector3.new(0, 3, 0),
				look = Vector3.new(0, 0, -1),
				target = target,
				speed = 0,
				shake = 0,
				bulletSpeed = 900,
				fight = true,
				unaware = true, -- as `warns` says
			}, 0.05, arena.random(2))
			if pull then
				local past = math.abs(g.direction.X / g.direction.Z) * 50
				assert(past > 1.5, `{past} studs past them`)
				return
			end
		end
		error("never shot")
	end,
	["nobody else does, and no soldier alone"] = function()
		for _, try in { { 1, "cordon" }, { 3, "drifter" } } do
			local a, player, list = group(4, try[1] :: number, try[2] :: string)
			for _ = 1, 20 * 45 do
				a:step()
				player.health = 1
				player.position = if a.now > 3 then Vector3.new(0, 0, 5) else player.position
				assert(list[1].mind.squad.round == nil, `{try[2]}: goes round`)
			end
		end
	end,
}
