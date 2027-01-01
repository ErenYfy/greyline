--!strict
-- What a player can learn about miners and drifters, who have the same guns and
-- shoot equally well: the ones come all at once after a signal, the others give way
-- to whoever walks up to them and creep round whoever hides.
local harness = require("./harness")
local arena = require("./arena")
local Kinds = harness.shared("Ai/Kinds")
local Kit = harness.shared("Ai/Kit")
local Squad = harness.shared("Ai/Squad")
local Vector3 = harness.Vector3

local NOTHING = { state = "patrol" } :: any -- before they thought for the first time

local YARD = {
	{ x0 = -12, x1 = 12, z0 = -1, z1 = 1, height = 9 },
	{ x0 = -40, x1 = -30, z0 = -30, z1 = -28, height = 9 },
	{ x0 = 28, x1 = 38, z0 = -34, z1 = -32, height = 9 },
	{ x0 = -20, x1 = -10, z0 = -62, z1 = -60, height = 9 },
	{ x0 = 8, x1 = 18, z0 = -66, z1 = -64, height = 9 },
	{ x0 = -6, x1 = 4, z0 = -92, z1 = -90, height = 9 },
}

local function group(seed: number, many: number, uniform: string?): (any, any, { any })
	local a = arena.new(YARD, seed, 300)
	local player = a:add({ side = "p", at = Vector3.new(16, 0, -2), brain = false })
	local squad, list = Squad.new(), {}
	for i = 1, many do
		table.insert(
			list,
			a:add({
				side = "enemy",
				kind = Kinds.get("drifter"),
				uniform = uniform,
				at = Vector3.new(i * 10 - 20, 0, -76),
				look = Vector3.new(0, 0, 1),
				squad = squad,
			})
		)
	end
	return a, player, list
end

return {
	["miners knock, and only then all of them come at once"] = function()
		local came = 0
		for seed = 1, 6 do
			local a, player, list = group(seed, 3, "uniform_miner")
			local ready: number?, last = nil, nil
			for _ = 1, 20 * 45 do
				a:step()
				player.health = 1
				if a.now > 3 then
					player.position = Vector3.new(0, 0, 5)
				end
				local coming = 0
				for _, e in list do
					e.health = 1
					if (e.order or NOTHING).say == "ready" and e.order ~= last then
						last, ready = e.order, a.now
					end
					coming += if (e.order or NOTHING).state == "charge" then 1 else 0
				end
				if coming > 0 then
					assert(ready, "nobody was warned")
					if coming >= 2 then
						assert(a.now - ready > 2, "no time to get ready")
						came += 1
						break
					end
				end
			end
		end
		assert(came >= 4, `came together in {came} of 6 fights`)
	end,
	["one miner stays and shoots while the others run"] = function()
		local rushes, covered = 0, 0
		for seed = 1, 8 do
			local a, player, list = group(seed, 3, "uniform_miner")
			local shots, began = nil, 0
			for _ = 1, 20 * 45 do
				a:step()
				player.health = 1
				player.position = if a.now > 3 then Vector3.new(0, 0, 5) else player.position
				local rush, fired = list[1].mind.squad.rush, 0
				for _, e in list do
					e.health = 1
					fired += e.shots
				end
				if rush and a.now >= rush.go then
					if shots == nil then
						shots, began = fired, a.now
					elseif a.now - began > 3 then
						rushes += 1
						covered += if fired > shots then 1 else 0
						break
					end
				end
			end
		end
		assert(rushes >= 5, `{rushes} rushes`)
		assert(covered >= rushes * 0.7, `somebody shot in {covered} of {rushes}`)
	end,
	["friends keep shooting while one of them creeps closer"] = function()
		local squad, one, other = Squad.new(), { needs = 0 } :: any, { needs = 0 } :: any
		one.home, other.home = Vector3.zero, Vector3.zero
		Squad.join(squad, one)
		Squad.join(squad, other)
		assert(not Squad.busy(squad, one, 1), "nobody is out there")
		other.gives = { spot = Vector3.zero, till = 5, back = false }
		assert(Squad.busy(squad, one, 1), "left alone on the way")
		assert(not Squad.busy(squad, one, 6), "still shooting for nobody")
		other.gives.back = true
		assert(not Squad.busy(squad, one, 1), "covers somebody who falls back")
	end,
	["a miner alone stays where he is"] = function()
		local a, player, list = group(3, 1, "uniform_miner")
		for _ = 1, 20 * 40 do
			a:step()
			player.health = 1
			player.position = if a.now > 3 then Vector3.new(0, 0, 5) else player.position
			assert((list[1].order or NOTHING).say ~= "ready", "knocks for nobody")
		end
	end,
	["drifters fall back from whoever walks up to them, then run"] = function()
		local back, ran = 0, 0
		for seed = 1, 8 do
			local a, player, list = group(seed, 1, nil)
			local e, gave, fled = list[1], false, false
			for _ = 1, 20 * 40 do
				a:step()
				player.health, e.health = 1, 1
				local way = (e.position - player.position) * Vector3.new(1, 0, 1)
				if a.now > 2 and way.Magnitude > 14 then
					player.velocity = way.Unit * 12
					player.position += player.velocity / 20
				else
					player.velocity = Vector3.zero
				end
				gave = gave or e.mind.gives ~= nil and e.mind.gives.back
				fled = fled or (e.order or NOTHING).say == "flee"
			end
			back += if gave then 1 else 0
			ran += if fled then 1 else 0
		end
		assert(back >= 5 and ran >= 5, `{back} gave way and {ran} ran, of 8`)
	end,
	["drifters creep round whoever hides, one at a time"] = function()
		local crept = 0
		for seed = 1, 6 do
			local a, player, list = group(seed, 3, nil)
			local once = false
			for _ = 1, 20 * 30 do
				a:step()
				player.health = 1
				player.position = if a.now > 3 then Vector3.new(0, 0, 5) else player.position
				local now = 0
				for _, e in list do
					now += if e.mind.gives and not e.mind.gives.back then 1 else 0
					local order = e.order or NOTHING
					assert(order.state ~= "charge" and order.say ~= "ready", "fights like a miner")
				end
				assert(now <= 1, "all at once")
				once = once or now == 1
			end
			crept += if once then 1 else 0
		end
		assert(crept >= 4, `crept closer in {crept} of 6 fights`)
	end,
	["a group is all miners or has none"] = function()
		local count, miners = 0, 0
		local function uid(): string
			count += 1
			return tostring(count)
		end
		local random = arena.random(5)
		for _ = 1, 200 do
			local sort, first = random(), nil
			for i = 1, 3 do
				local _, _, uniform = Kit.make(Kinds.get("drifter"), 0.5, random, uid, false, sort)
				local miner = string.sub(uniform, 1, 13) == "uniform_miner"
				if i == 1 then
					first = miner
					miners += if miner then 1 else 0
				end
				assert(miner == first, "mixed")
			end
		end
		assert(miners > 50 and miners < 90, `{miners} of 200 groups are miners`)
	end,
}
