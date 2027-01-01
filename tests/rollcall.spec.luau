--!strict
-- The Foreman counts his men: three strokes on a hanging rail, an answer from
-- every guard, and what happens when one is missing. And how his gun is used.
local arena = require("./arena")
local field = require("./field")
local harness = require("./harness")
local instances = require("./instances")
local Server = require("./server")
local Newcomer = harness.shared("Raid/Newcomer")
local Bosses = harness.shared("Ai/Bosses")
local Here = harness.shared("Map/Here")
local Iron = harness.shared("Map/Iron")
local Kinds = harness.shared("Ai/Kinds")
local Marks = harness.shared("Map/Marks")
local Mind = harness.shared("Ai/Mind")
local Rollcall = harness.shared("Ai/Rollcall")
local Squad = harness.shared("Ai/Squad")
local CFrame, Vector3 = harness.CFrame, harness.Vector3

local WALL = { x0 = -20, x1 = 20, z0 = -16, z1 = -14, height = 14 }

local function night(seed: number, guards: number?): (any, { any }, any)
	local a = arena.new({ WALL }, seed, 260)
	local iron = { kind = "iron", at = Vector3.new(0, 0, -9), way = Vector3.zAxis, high = 4.3 }
	a.haunts = { iron }
	local squad, party = a:squad(), {}
	for i, kind in Bosses.get("foreman").kinds do
		if i <= (guards or 3) + 1 then
			table.insert(
				party,
				a:add({
					name = `{kind}{i}`,
					kind = kind,
					side = "home",
					at = Vector3.new(-12 + i * 5, 0, 12),
					look = Vector3.zAxis,
					squad = squad,
					patrol = { Vector3.new(-15, 0, 10), Vector3.new(20, 0, 14) },
				})
			)
		end
	end
	return a, party, iron
end

local function said(party: { any }, word: string): number
	local count = 0
	for _, p in party do
		count += p.said[word] or 0
	end
	return count
end

local function drop(p: any)
	p.alive = false
	harness.shared("Ai/Mind").leave(p.mind)
end

return {
	["caught by surprise, one of them still runs to the iron, once"] = function()
		local struck, late, guards = 0, 0, 0
		for seed = 1, 12 do
			local a, party, iron = night(seed)
			-- There from the first second, and doesn't shoot.
			local at = Vector3.new(if seed % 2 == 0 then -45 else 45, 0, 40)
			local other = a:add({ side = "raiders", at = at, brain = false })
			a:run(40, function()
				other.health, other.alive = 100, true
				return #(a.struck or {}) >= 5
			end)
			if #(a.struck or {}) >= 5 then
				struck += 1
				late = math.max(late, a.struck[1])
				for i, p in party do
					if (p.position - iron.at).Magnitude < 5 and i > 1 then
						guards += 1
						break
					end
				end
			end
			a:run(40, function()
				other.health, other.alive = 100, true
				return false
			end)
			assert(#(a.struck or {}) <= 5, `{#(a.struck or {})} strokes`)
		end
		assert(struck == 12, `only {struck} of 12`)
		assert(late < 25, `not before {late} s`)
		assert(guards >= 6, `a guard only {guards} times`)
	end,
	["he strikes three times, every guard answers, and again a good minute later"] = function()
		for seed = 1, 4 do
			local a, party, iron = night(seed)
			a:run(60, function()
				return #(a.struck or {}) == 3
			end)
			assert(#(a.struck or {}) == 3, `{#(a.struck or {})} strokes`)
			assert((party[1].position - iron.at).Magnitude < 5, "nowhere near the iron")
			assert(party[1].look:Dot((iron.at - party[1].position).Unit) > 0.5, "doesn't look at it")
			local first = a.struck[3]
			a:run(12)
			assert(#a.struck == 3 and said(party, "here") == 3, `{said(party, "here")} answers`)
			assert(a.struck[3] - a.struck[1] < 4, "too slow to be one signal")
			a:run(170, function()
				return #a.struck == 6
			end)
			assert(#a.struck == 6 and a.now - first > 60, "not again, or too soon")
		end
	end,
	["one guard walks alone and the others stay with him"] = function()
		local out, watched, places = 0, 0, {}
		for seed = 1, 3 do
			local a, party = night(seed)
			a:run(10)
			for _ = 1, 24 do
				a:run(5)
				for i = 2, 3 do
					local away = (party[i].position - party[1].position).Magnitude
					assert(away < 25, `guard {i} is {away} studs away`)
				end
				local lone = party[4].position
				watched += 1
				out += if (lone - party[1].position).Magnitude > 30 then 1 else 0
				places[`{lone.X // 40} {lone.Z // 40}`] = true
			end
		end
		assert(out / watched > 0.7, `alone in {out} of {watched} moments`)
		local count = 0
		for _ in places do
			count += 1
		end
		assert(count >= 5, `only ever in {count} places`)
	end,
	["whoever takes the lone one quietly has until the next strokes"] = function()
		local came = 0
		for seed = 1, 6 do
			local a, party = night(seed)
			a:run(60, function()
				return #(a.struck or {}) == 3
			end)
			a:run(10)
			local lone = party[4]
			local at = lone.position
			-- Behind a wall, or one of them would see him lie there.
			if a:sees(party[1].position + Vector3.new(0, 4, 0), at + Vector3.new(0, 2, 0)) then
				a.boxes = { WALL, { x0 = at.X - 4, x1 = at.X + 4, z0 = at.Z - 4, z1 = at.Z + 4, height = 9 } }
			end
			drop(lone)
			lone.mind.squad.members[1].mind.fallen = nil
			local dead = a.now
			a:run(140, function()
				return Squad.alarmed(party[1].mind.squad, a.now)
			end)
			assert(Squad.alarmed(party[1].mind.squad, a.now), "nobody misses him")
			if #a.struck < 11 then
				continue -- found him on the way
			end
			assert(a.now - dead > 40, `missed after {a.now - dead} s`)
			a:run(1)
			for i = 1, 3 do
				assert(party[i].order.dark, `{party[i].name}'s lamp is still on`)
			end
			came += 1
			local nearest = math.huge
			a:run(25, function()
				for i = 2, 3 do
					nearest = math.min(nearest, (party[i].position - at).Magnitude)
				end
				return nearest < 25
			end)
			assert(nearest < 30, `nobody came closer than {nearest}`)
			assert(not Rollcall.alone(party[1].mind.squad, party[3].mind), "the next one goes alone")
		end
		assert(came >= 3, `{came} times`)
	end,
	["all by himself he still strikes, and nobody answers"] = function()
		local a, party = night(3, 0)
		a:run(60, function()
			return #(a.struck or {}) == 3
		end)
		a:run(12)
		assert(#a.struck == 3 and said(party, "here") == 0)
	end,
	["a shot ends it, and there is nothing to strike without an iron"] = function()
		local a, party = night(2)
		a:run(60, function()
			return #(a.struck or {}) == 1
		end)
		a:noise(
			{ side = "raiders", name = "shot" },
			Vector3.new(60, 0, 60),
			harness.shared("Ai/Senses").LOUDNESS.shot
		)
		a:run(20)
		assert(#a.struck == 1, "goes on striking")
		a:run(25)
		assert(#a.struck == 1, "goes on where he was")
		local b = night(2)
		b.haunts = nil
		b:run(60)
		assert(b.struck == nil)
	end,
	["he holds his fire from far, and his guards don't"] = function()
		local reach = Kinds.get("foreman").reach
		assert(reach and reach < 120)
		local boss, guards = 0, 0
		for seed = 1, 6 do
			local a, party = night(seed)
			local target = a:add({
				side = "raiders",
				at = Vector3.new(0, 0, 125),
				brain = false,
			})
			target.health = 1e6
			a:run(14, function()
				local away = (party[1].position - target.position).Magnitude
				local order = party[1].order
				if away > reach + 5 then
					assert(not (order and order.target), `aims at someone {away} studs away`)
					boss = math.max(boss, party[1].shots)
				end
				return false
			end)
			for i = 2, 4 do
				guards += party[i].shots
			end
		end
		assert(boss == 0, "wastes his shells")
		assert(guards > 30, `the guards shot {guards} times`)
	end,
	["he really comes, and stops an arm's length and a half away"] = function()
		local got = 0
		for seed = 1, 6 do
			local a, party = night(seed)
			local target = a:add({ side = "raiders", at = Vector3.new(30, 0, 110), brain = false })
			target.health = 1e6
			local nearest = math.huge
			a:run(30, function()
				nearest = math.min(nearest, (party[1].position - target.position).Magnitude)
				return false
			end)
			assert(nearest > 5, `{nearest} studs: walks into them`)
			got += if nearest < 30 then 1 else 0
		end
		assert(got >= 5, `came close {got} of 6 times`)
	end,
	["he goes out of sight until he comes"] = function()
		local hidden, waited = 0, 0
		for seed = 1, 6 do
			local a, party = night(seed)
			local target = a:add({ side = "raiders", at = Vector3.new(20, 0, 120), brain = false })
			target.health = 1e6
			a:run(9, function()
				local p = party[1]
				if p.order and p.order.state == "wait" and p.order.move == nil then
					waited += 1
					local eye = p.position + Vector3.new(0, 2.7, 0)
					hidden += if a:sees(eye, target.position + Vector3.new(0, 4.6, 0)) then 0 else 1
				end
				return false
			end)
		end
		assert(waited > 0 and hidden / waited > 0.8, `out of sight {hidden} of {waited}`)
	end,
	["struck by somebody else, the guard out there knocks, and he comes with only one of them"] = function()
		local came, looked, knocked = 0, 0, 0
		for seed = 1, 6 do
			local a, party, iron = night(seed)
			local boss = party[1]
			a:run(100, function()
				return #(a.struck or {}) == 3
			end)
			a:run(25) -- his own round is over
			local function ring(): (boolean, boolean)
				Mind.struck(boss.mind, a:world(boss), boss.position, iron.at)
				local he, they = false, false
				a:run(45, function()
					he = he or (boss.position - iron.at).Magnitude < 5
					for i = 2, 4 do
						they = they or (party[i].position - iron.at).Magnitude < 12
					end
					return false
				end)
				return he, they
			end
			local heard = said(party, "here")
			came += if ring() then 1 else 0
			knocked += said(party, "here") - heard
			assert(#a.struck == 3, "strikes it himself in the middle of that")
			local roll = boss.mind.squad.roll
			assert(roll.tricks == 1 and roll.lure == nil, "never done with it")
			local _, they = ring()
			looked += if they then 1 else 0
			assert(roll.tricks == 2)
			ring()
			assert(roll.tricks == 3 and roll.lure == nil, "falls for it a third time")
		end
		assert(came == 6, `he came {came} times`)
		assert(looked == 6, `they looked {looked} times`)
		assert(knocked >= 3 and knocked <= 6, `{knocked} knocks`)
	end,
	["a way through the rail meets it, one beside it doesn't"] = function()
		local at = CFrame.new(10, 7, 20)
		local function meets(x: number, y: number, wide: number, far: number?): boolean
			return Iron.crossed(at, Vector3.new(x, y, 14), Vector3.new(x, y, far or 26), wide)
		end
		assert(meets(10, 7, 0.05) and meets(11.2, 7.3, 0.05))
		assert(not meets(11.6, 7, 0.05) and meets(11.6, 7, 0.35))
		assert(not meets(10, 7.6, 0.05) and not meets(10, 7, 0.35, 19))
	end,
	["the iron hangs in the goods yard, close to where he starts"] = function()
		Here.set(function(name)
			return if name == "Places" then "station_street,miners_flats,station" else nil
		end)
		local iron, near = nil, 0
		for _, mark in Marks.now() do
			iron = if mark.tag == "Iron" then mark else iron
		end
		assert(iron, "no iron in the town")
		for _, mark in Marks.now() do
			if mark.attributes.Kind == "foreman" then
				near += 1
				assert((mark.at - iron.at).Magnitude < 60, "too far for him")
			end
		end
		assert(near == 2)
		Here.set(function()
			return nil
		end)
		local pieces = Iron.pieces(1.6)
		assert(#pieces > 10 and #pieces < 60)
		assert(math.abs(Iron.swing(0)) < 1e-6 and math.abs(Iron.swing(6)) < 0.01, "never hangs still")
	end,
	["the server finds the iron and tells everybody about each stroke"] = function()
		local world = Server.new()
		local part = instances.new("Part", "Iron", world.workspace)
		part.CFrame = CFrame.new(10, 7.3, 20)
		part.Position = Vector3.new(10, 7.3, 20)
		part:SetAttribute("High", 4.3)
		part:AddTag("Iron")
		world.boot({ Range = { build = function() end, hit = function() end } })
		local list = world.load("Ai/Haunts").near(Vector3.new(0, 3, 0), 60)
		assert(#list == 1 and list[1].kind == "iron")
		assert((list[1].at - Vector3.new(10, 3, 20)).Magnitude < 0.01, tostring(list[1].at))
		assert(list[1].way.Z > 0.9)
	end,
	["a blade or a bullet makes it ring, but not twice at once"] = function()
		local world = Server.new()
		local part = instances.new("Part", "Iron", world.workspace)
		part.CFrame = CFrame.new(10, 7, 20)
		part.Position = Vector3.new(10, 7, 20)
		part:SetAttribute("High", 3.7)
		part:AddTag("Iron")
		world.boot({ Range = { build = function() end, hit = function() end } })
		local path: any = nil
		world.load("GunServer").onPath = function(listener: any)
			path = listener
		end
		world.load("Irons").start()
		local player = world.join(1, Vector3.new(0, 3, 0))
		path(Vector3.new(10, 9, 0), Vector3.new(10, 9, 40))
		assert(world.last(player, "IronStruck") == nil, "rang although it went over it")
		path(Vector3.new(10, 7, 0), Vector3.new(10, 7, 40))
		local at = world.last(player, "IronStruck")
		assert(at and (at[1] - part.Position).Magnitude < 0.01, "didn't ring")
		local count = #world.sent
		path(Vector3.new(10, 7, 0), Vector3.new(10, 7, 40))
		assert(#world.sent == count, "rang twice at once")
	end,
	["in a raid players hear every stroke, and see him swing"] = function()
		local list = Bosses.list
		local chance = {}
		for _, party in list do
			chance[party.id] = party.chance
			party.chance = if party.id == "foreman" then 1 else 0
		end
		local is = Newcomer.is -- they never meet a boss
		Newcomer.is = function()
			return false
		end
		local world = field.new({}, 5)
		field.marker(
			world,
			"EnemySpawn",
			Vector3.new(300, 0, 0),
			{ Zone = "foreman", Kind = "foreman", Danger = 0.9 }
		)
		field.marker(world, "Iron", Vector3.new(320, 4.3, 0), { High = 4.3 })
		field.veterans(world)
		world.boot({ Range = { build = function() end, hit = function() end } })
		local player = world.join(1, Vector3.new(-520, 3, 0))
		local swung = false
		for _ = 1, 160 do
			world.pass(0.5)
			local folder = world.workspace:FindFirstChild("Enemies")
			for _, model in if folder then folder:GetChildren() else {} do
				local act = model:GetAttribute("Act")
				if model:GetAttribute("Enemy") == "foreman" and act then
					swung = swung or string.sub(act, 1, 3) == "rap"
				end
			end
			if swung and world.last(player, "IronStruck") then
				break
			end
		end
		for _, party in list do
			party.chance = chance[party.id]
		end
		Newcomer.is = is
		local at = world.last(player, "IronStruck")
		assert(at and (at[1] - Vector3.new(320, 0, 0)).Magnitude < 5, `struck at {at and at[1]}`)
		assert(swung, "nobody saw him swing")
	end,
}
