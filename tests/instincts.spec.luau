--!strict
-- What sort of person an enemy is: how it uses cover, goes round, searches, takes
-- a friend's death, loads, gives up and kills time.
local arena = require("./arena")
local harness = require("./harness")
local Characters = harness.shared("Ai/Characters")
local Cover = harness.shared("Ai/Cover")
local Kinds = harness.shared("Ai/Kinds")
local Memory = harness.shared("Ai/Memory")
local Mind = harness.shared("Ai/Mind")
local Rooms = harness.shared("Ai/Rooms")
local Squad = harness.shared("Ai/Squad")
local Vector3 = harness.Vector3

local EYE = Cover.EYE

local function box(x: number, z: number, w: number, d: number, height: number?): any
	return { x0 = x - w / 2, x1 = x + w / 2, z0 = z - d / 2, z1 = z + d / 2, height = height or 12 }
end

-- Somebody whose thoughts are asked for one at a time, in a world that stands
-- still. `change` is what is different about the body.
local function mind(a: any, at: any, character: string?, squad: any?, kind: string?): any
	local p = a:add({ side = "a", at = at, kind = kind, squad = squad })
	p.mind.character = Characters.get(character)
	local self: any = { m = p.mind, w = arena.world(a, p), p = p }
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
	self.w.now = 100
	function self.think(seconds: number?): any
		self.w.now += seconds or 0
		p.position = self.body.position
		return Mind.think(self.m, self.w, self.body)
	end
	-- Walks wherever it is told to until it stays, or `steps` thoughts have passed.
	function self.go(steps: number): any
		local order = self.think(0.2)
		for _ = 1, steps do
			if order.move then
				self.body.position = order.move
			end
			order = self.think(0.2)
		end
		return order
	end
	return self
end

local function sees(e: any, who: any, at: any)
	Memory.see(e.m.memory, who, at, Vector3.zero, 100, 1, e.w.now)
end

local function hides(e: any, who: any)
	Memory.unseen(e.m.memory, who, 0.2, e.w.now)
end

-- A wall between it and somebody far to the north.
local function behindWall(character: string?, seed: number?, squad: any?): (any, any, any)
	local walls = { box(0, -8, 12, 2), box(-30, 4, 12, 2), box(30, 4, 12, 2), box(0, 24, 12, 2) }
	local a = arena.new(walls, seed or 5, 400)
	local e = mind(a, Vector3.new(0, 0, -3), character, squad)
	local who, there = {}, Vector3.new(0, 0, -110)
	sees(e, who, there)
	e.think()
	Mind.hurt(e.m, e.w, who, there, e.body.position)
	e.m.shock = nil
	hides(e, who)
	for _ = 1, 60 do
		local order = e.think(0.2)
		if e.m.fight.spot and e.m.fight.phase ~= "go" then
			break
		end
		if order.move then
			e.body.position = order.move
		end
	end
	assert(e.m.fight.spot and e.m.fight.phase ~= "go", "found no cover")
	return e, who, there
end

local function pair(a: any, character: string?): (any, any, any)
	local squad = Squad.new()
	local one = mind(a, Vector3.zero, character, squad)
	local two = mind(a, Vector3.new(8, 0, 0), character, squad)
	return one, two, squad
end

return {
	["miners, soldiers and bosses are different people"] = function()
		local drifter = Kinds.get("drifter")
		assert(Kinds.character(drifter, "uniform_miner_or") == Characters.all.clumsy, "no miner")
		assert(Kinds.character(drifter, "uniform_drifter_hoodie") == Characters.all.ordinary)
		assert(Kinds.character(Kinds.get("cordon"), "uniform_cordon_coat_gy") == Characters.all.trained)
		assert(Kinds.character(Kinds.get("foreman"), "uniform_foreman") == Characters.all.firm)
		local slow = Kinds.tuned(Kinds.skills.regular, Characters.all.clumsy)
		assert(slow.reaction > Kinds.skills.regular.reaction and slow.wild > Kinds.skills.regular.wild)
		assert(Kinds.tuned(Kinds.skills.marksman, Characters.all.trained).burst == 1, "no shot at all")
		for id, c in Characters.all do
			assert(c.runs + c.raves + c.hides <= 1, `{id} does more than one thing`)
			assert(next(c.idles) ~= nil, `{id} has nothing to do`)
		end
	end,
	["where it was hit twice it doesn't stay, nor come back to"] = function()
		local e, who, there = behindWall()
		local spot = e.m.fight.spot.position
		e.m.fight.phase = "peek"
		Mind.hurt(e.m, e.w, who, there, e.body.position)
		e.m.shock = nil
		e.think(0.2)
		assert(e.m.fight.spot and e.m.fight.spot.position == spot, "one hit is no reason")
		e.m.fight.phase = "peek"
		Mind.hurt(e.m, e.w, who, there, e.body.position)
		e.think(0.2)
		local new = e.m.fight.spot
		assert(new == nil or (new.position - spot).Magnitude >= 5, "stays where they know it is")
		assert((e.m.fight.bad[1] - spot).Magnitude < 0.1, "forgets where that was")
	end,
	["somebody comes round: behind the wall is no longer cover"] = function()
		local e, who = behindWall()
		local spot = e.m.fight.spot.position
		e.m.fight.phase, e.m.fight.till = "hide", e.w.now + 5
		local side = Vector3.new(60, 0, spot.Z)
		assert(not Cover.shields(e.w, e.m.fight.spot, side + EYE), "the test's fault")
		sees(e, who, side)
		e.think(0.2)
		local new = e.m.fight.spot
		assert(new == nil or Cover.shields(e.w, new, side + EYE), "hides on the wrong side")
	end,
	["a wall has two ends, a low box more than one place"] = function()
		local a = arena.new({ box(0, -8, 8, 2), box(60, -8, 16, 2, 3.6) }, 3, 400)
		local w = mind(a, Vector3.zero).w
		for _, x in { 0, 60 } do
			local threat = Vector3.new(x, 4.6, -100)
			local spot = Cover.find(w, Vector3.new(x, 0, -2), threat, 11, false, 0.1)
			assert(spot, "no cover")
			local other = Cover.other(w, spot, threat, 1)
			assert(other, `only one way at {x}`)
			assert((other.peek - spot.peek).Magnitude > 3.4, "the same head in the same place")
			assert(Cover.shields(w, other, threat) and Cover.shoots(w, other, threat), "no cover any more")
		end
	end,
	["miners come up in the same place every time, soldiers don't"] = function()
		local function places(character: string): number
			local count, last = 0, nil
			for seed = 1, 6 do
				local e, who, there = behindWall(character, seed)
				last = e.m.fight.spot.peek
				for _ = 1, 150 do
					-- In sight whenever it is up.
					if e.m.fight and e.m.fight.phase == "peek" then
						sees(e, who, there)
					else
						hides(e, who)
						Memory.told(e.m.memory, who, there, e.w.now)
					end
					local order = e.think(0.2)
					if order.move then
						e.body.position = order.move
					end
					local spot = e.m.fight and e.m.fight.phase == "peek" and e.m.fight.spot
					if spot and (spot.peek - last).Magnitude > 3 then
						count, last = count + 1, spot.peek
					end
				end
			end
			return count
		end
		local clumsy, trained = places("clumsy"), places("trained")
		assert(clumsy == 0, `a miner changed places {clumsy} times`)
		assert(trained >= 6, `soldiers only {trained} times`)
	end,
	["whoever goes round takes the hidden way, and waits for a friend to shoot"] = function()
		-- A long wall covers the way on the right, nothing the one on the left.
		local a = arena.new({ box(45, -20, 4, 110) }, 3, 500)
		local w = mind(a, Vector3.zero).w
		for _ = 1, 6 do
			local way = Rooms.round(w, Vector3.new(0, 0, 40), Vector3.new(0, 0, -60), 70)
			assert(way and way[#way].X > 0, "runs across the open side")
		end

		local open = arena.new({}, 3, 500)
		local one, two = pair(open)
		local who, there = {}, Vector3.new(0, 0, -80)
		Memory.told(one.m.memory, who, there, 100)
		one.w.now = 104
		one.think()
		for _ = 1, 10 do
			one.m.fight.role, one.m.fight.spot = nil, nil
			one.m.squad.nextFlank = 0
			one.think(0.2)
			if one.m.fight.role == "flank" then
				break
			end
		end
		assert(one.m.fight.role == "flank", `{one.m.fight.role}`)
		local order = one.think(0.2)
		assert(order.state == "flank" and order.move == nil, "off without anybody shooting")
		two.m.firedAt = one.w.now
		order = one.think(0.2)
		assert(order.move and order.pace == "run", "doesn't use it")
	end,
	["the gun points at the corner they would come round, not at the wall"] = function()
		local a = arena.new({ box(0, -20, 16, 2) }, 3, 400)
		local w = mind(a, Vector3.zero).w
		local at = Vector3.new(4, 0, -30)
		local aim = Rooms.edge(w, Vector3.zero, at)
		assert(w.clear(EYE, aim), "stares at the wall")
		assert((aim - at).Magnitude < 20, `looks somewhere else: {aim}`)
	end,
	["two search together, the third somewhere else, and they don't give up soon"] = function()
		local a = arena.new({ box(0, -20, 16, 2), box(20, -40, 2, 16) }, 7, 500)
		local squad = Squad.new()
		local list = {}
		for i = 1, 3 do
			local e = mind(a, Vector3.new(i * 7, 0, 0), nil, squad)
			table.insert(list, e)
		end
		local who, there = {}, Vector3.new(0, 0, -40)
		local with, longest = 0, 0
		for i, e in list do
			Memory.told(e.m.memory, who, there, 100)
			e.think()
			e.m.fight.role, e.m.fight.roleTill = "push", 101
			e.body.stuck = true
			e.think(4)
			e.body.stuck = false
			assert(e.m.search, `{i} doesn't search`)
			with += if e.m.search.with then 1 else 0
		end
		assert(with == 1, `{with} go with somebody`)
		local two = list[2]
		assert(two.m.search.with == list[1].m, "with the wrong one")
		local order
		for _ = 1, 600 do
			for i, e in list do
				order = e.think(0.2)
				if order.move then
					local way = order.move - e.body.position
					e.body.position += way.Unit * math.min(way.Magnitude, 2)
				end
				longest = if e.m.search then e.w.now else longest
				if i == 2 and e.m.search and e.m.search.with and e.w.now > 125 then
					local apart = (e.body.position - list[1].body.position).Magnitude
					assert(apart < 24, `left alone, {apart} studs away`)
				end
			end
		end
		assert(longest > 130, `gave up after {longest - 104} seconds`)
		assert(two.m.search == nil, "searches for ever")
		assert(two.m.wary > longest + 30, "forgets it at once")
	end,
	["a friend drops dead: a moment of nothing, then everybody in his own way"] = function()
		local function after(character: string): { [string]: number }
			local ways = { broken = 0, fury = 0, low = 0, startled = 0 }
			for seed = 1, 40 do
				local one, two = pair(arena.new({}, seed, 500), character)
				local who, there = {}, Vector3.new(0, 0, -90)
				sees(one, who, there)
				one.think()
				one.m.left = true -- this is about the other thing
				Mind.leave(two.m)
				local order = one.think(0.2)
				if order.state == "startled" then
					ways.startled += 1
					assert(order.say == "down" and order.target == nil, "no word about it")
				end
				one.think(2.5)
				ways.broken += if one.m.broken then 1 else 0
				ways.fury += if one.m.fury > one.w.now then 1 else 0
				ways.low += if one.m.low > one.w.now then 1 else 0
			end
			return ways
		end
		local miners, drifters, soldiers = after("clumsy"), after("ordinary"), after("trained")
		assert(miners.startled == 40 and drifters.startled == 40, "nobody cared")
		assert(miners.broken > drifters.broken and drifters.broken > 0, `{miners.broken}, {drifters.broken}`)
		assert(miners.fury > 0 and drifters.fury > 0 and drifters.low > 0, "all the same")
		assert(soldiers.broken == 0 and soldiers.fury == 0, "soldiers lose their heads")
		assert(after("firm").startled == 0, "a guard stops to look")
	end,
	["nobody sees him die: they find him later and look for who did it"] = function()
		local a = arena.new({ box(0, -40, 200, 2) }, 3, 600)
		local one, two = pair(a)
		two.body.position = Vector3.new(0, 0, -60)
		two.think()
		Mind.leave(two.m)
		local order = one.think(0.2)
		assert(order.state ~= "startled", "sees through a wall")
		one.body.position = Vector3.new(0, 0, -80)
		order = one.think(5)
		assert(order.state == "startled" and order.say == "down", `walks past: {order.state}`)
		order = one.think(3)
		assert(order.state == "check" or order.state == "search", order.state)
		assert(one.m.wary > one.w.now + 30, "not on edge")
		assert(#one.m.squad.dead == 0, "finds him again")
	end,
	["shot at for the first time, a miner may freeze, a soldier never"] = function()
		local function frozen(character: string): number
			local count = 0
			for seed = 1, 60 do
				local e = mind(arena.new({}, seed, 500), Vector3.zero, character)
				Mind.nearMiss(e.m, e.w, {}, Vector3.new(0, 0, -90), Vector3.zero)
				count += if e.think(0.2).state == "startled" then 1 else 0
				-- Not a second time right away.
				local before = e.m.shock
				Mind.nearMiss(e.m, e.w, {}, Vector3.new(0, 0, -90), Vector3.zero)
				assert(e.m.shock == before, "freezes again")
			end
			return count
		end
		local miners, drifters = frozen("clumsy"), frozen("ordinary")
		assert(miners > 10 and miners < 40 and drifters < miners, `{miners} and {drifters} of 60`)
		assert(frozen("trained") == 0 and frozen("firm") == 0, "a soldier freezes")
	end,
	["a new magazine behind cover, one at a time. A miner forgets"] = function()
		local function asks(character: string, friend: boolean): boolean
			local squad = Squad.new()
			local other = mind(arena.new({}, 2, 500), Vector3.new(0, 0, 60), character, squad)
			local e = behindWall(character, 5, squad)
			other.m.loads = friend
			e.m.fight.phase, e.m.fight.till = "hide", e.w.now + 5
			e.body.rounds = 14
			return e.think(0.2).reload
		end
		assert(asks("ordinary", false), "goes on with half a magazine")
		assert(not asks("ordinary", true), "both at once")
		assert(not asks("clumsy", false), "a miner thinks of it")

		local e = behindWall()
		e.body.rounds, e.m.fight.phase = 0, "go"
		e.body.position = e.m.fight.spot.position + Vector3.new(6, 0, 0)
		assert(not e.think(0.2).reload, "stops in the open two steps from cover")
		e.body.position = e.m.fight.spot.position
		e.think(0.2)
		assert(e.think(0.2).reload, "never loads")
	end,
	["friends keep heads down for whoever loads or patches himself up"] = function()
		local one, two, squad = pair(arena.new({}, 2, 500))
		assert(not Squad.busy(squad, one.m, 100), "for nobody")
		two.body.reloading = true
		two.think()
		assert(two.m.loads and Squad.busy(squad, one.m, two.w.now), "leaves him alone")
		assert(not Squad.busy(squad, two.m, two.w.now), "covers himself")
	end,
	["the last one of a group sometimes goes home, a soldier doesn't"] = function()
		local function left(character: string): number
			local count = 0
			for seed = 1, 40 do
				local one, two = pair(arena.new({}, seed, 500), character)
				Mind.leave(two.m)
				one.m.fallen = nil
				sees(one, {}, Vector3.new(0, 0, -90))
				local order = one.think()
				count += if order.state == "flee" and order.say == "flee" then 1 else 0
			end
			return count
		end
		local drifters = left("ordinary")
		assert(drifters > 4 and drifters < 28, `{drifters} of 40`)
		assert(left("trained") == 0 and left("firm") == 0, "a soldier goes home")
		local alone = mind(arena.new({}, 2, 500), Vector3.zero, "clumsy")
		sees(alone, {}, Vector3.new(0, 0, -90))
		assert(alone.think().state ~= "flee", "was never with anybody")
	end,
	["while they wait they lean, talk and look over their guns"] = function()
		local a, list
		local seen, talks = {}, 0
		for time = 0, 1199 do
			if time % 400 == 0 then -- three times, since each of them has its own ways
				a = arena.new({ box(8, -2, 40, 2), box(-14, 10, 2, 20) }, 8 + time // 400, 600)
				list = {}
				local squad = Squad.new()
				for i = 1, 3 do
					table.insert(list, a:add({ side = "a", at = Vector3.new(i * 5, 0, 5), squad = squad }))
				end
			end
			a:run(0.2)
			for i, p in list do
				local idle = p.order and p.order.idle
				if idle == nil then
					continue
				end
				seen[idle] = (seen[idle] or 0) + 1
				assert(p.order.move == nil and p.order.look, `walks while it does {idle}`)
				if idle == "lean" then
					local back = (p.position - p.order.look) * Vector3.new(1, 0, 1)
					local eye = p.position + EYE
					assert(not a:clear(eye, eye + back.Unit * 3), "leans on nothing")
				elseif idle == "wall" then
					local ahead = ((p.order.look - p.position) * Vector3.new(1, 0, 1)).Unit
					local eye = p.position + EYE
					local left = Vector3.yAxis:Cross(ahead)
					assert(not a:clear(eye, eye + left * 4), "no wall on the left")
					assert(a:clear(eye, eye + ahead * 8), "looks into a wall")
				elseif idle == "talk" then
					for j, other in list do
						if i ~= j and other.order.idle == "talk" then
							talks += 1
							local look = (p.order.look - p.position) * Vector3.new(1, 0, 1)
							local way = other.position - p.position
							assert(way.Magnitude < 9, `shouts across {way.Magnitude} studs`)
							assert(look.Unit:Dot(way.Unit) > 0.7, "talks to the wall")
						end
					end
				end
			end
		end
		for _, word in { "look", "lean", "wall", "talk", "gun", "road" } do
			assert(seen[word], `nobody did {word}`)
		end
		assert(talks > 20, `{talks} looks at each other`)
	end,
	["nobody leans on a wall once there is trouble"] = function()
		local e = mind(arena.new({}, 2, 500), Vector3.zero)
		for _ = 1, 100 do
			if e.think(0.5).idle then
				break
			end
		end
		assert(e.m.pause, "always busy")
		sees(e, {}, Vector3.new(0, 0, -60))
		local order = e.think(0.2)
		assert(order.idle == nil and e.m.pause == nil, `still does {order.idle}`)
	end,
}
