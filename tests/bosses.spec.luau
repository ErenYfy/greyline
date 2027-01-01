--!strict
-- Bosses, their guards and the special enemies: how each of them fights, what
-- they carry, where they turn up, and enemies that search the dead.
local arena = require("./arena")
local field = require("./field")
local harness = require("./harness")
local instances = require("./instances")
local Bosses = harness.shared("Ai/Bosses")
local Newcomer = harness.shared("Raid/Newcomer")
local Inventory = harness.shared("Inventory")
local Items = harness.shared("Items")
local Kinds = harness.shared("Ai/Kinds")
local Kit = harness.shared("Ai/Kit")
local Map = harness.shared("Map")
local Rollcall = harness.shared("Ai/Rollcall")
local Vector3 = harness.Vector3
local CFrame = harness.CFrame

local TROPHIES = {
	foreman = "foreman_watch",
	dispatcher = "dispatcher_log",
	arvid = "brother_tags",
	ferryman = "ferry_token",
	undertaker = "burial_ledger",
}

local function box(x: number, z: number, w: number, d: number, height: number?): any
	return { x0 = x - w / 2, x1 = x + w / 2, z0 = z - d / 2, z1 = z + d / 2, height = height or 12 }
end

local YARD = {
	box(0, 0, 30, 20),
	box(-50, 20, 24, 14),
	box(45, -25, 14, 30),
	box(20, 40, 10, 4, 3.6),
	box(-25, -30, 10, 4, 3.6),
	box(-60, -40, 20, 20),
	box(60, 35, 20, 10),
	box(0, -55, 6, 3, 3.6),
	box(0, 60, 12, 3, 3.6),
	box(30, 5, 4, 10, 3.6),
}

-- A party at home, and three trained soldiers who come for it. Returns what the
-- party did and shouted, in seconds and times.
local function siege(id: string, seeds: number, grenades: any?): ({ [string]: number }, { [string]: number })
	local did, said = {}, {}
	for seed = 1, seeds do
		local a = arena.new(YARD, seed, 260)
		local party, raiders = a:squad(), a:squad()
		for i, kind in Bosses.get(id).kinds do
			a:add({
				name = kind,
				kind = kind,
				side = "home",
				at = Vector3.new(-40 + i * 8, 0, -70),
				look = Vector3.zAxis,
				squad = party,
				skill = "veteran",
				patrol = { Vector3.new(-40, 0, -70), Vector3.new(20, 0, -70) },
				grenades = grenades,
			})
		end
		for i = 1, 3 do
			a:add({
				side = "raiders",
				kind = "cordon",
				at = Vector3.new(-30 + i * 10, 0, 100),
				squad = raiders,
				skill = "regular",
				patrol = { Vector3.new(0, 0, -70), Vector3.new(-30, 0, -80) },
			})
		end
		a:run(150, function()
			return a:left("home") == 0 or a:left("raiders") == 0
		end)
		for _, p in a.people do
			if p.side == "home" then
				for state, time in p.states do
					did[state] = (did[state] or 0) + time
				end
				for word, times in p.said do
					said[word] = (said[word] or 0) + times
				end
			end
		end
	end
	return did, said
end

-- The Foreman and his guards on their round, nobody else there yet.
local function shift(seed: number): (any, { any })
	local a = arena.new(YARD, seed, 260)
	local squad, party = a:squad(), {}
	for i, kind in Bosses.get("foreman").kinds do
		table.insert(
			party,
			a:add({
				name = `{kind}{i}`,
				kind = kind,
				side = "home",
				at = Vector3.new(-30 + i * 6, 0, -70),
				look = Vector3.zAxis,
				squad = squad,
				skill = "veteran",
				patrol = { Vector3.new(-30, 0, -70), Vector3.new(20, 0, -75) },
			})
		)
	end
	return a, party
end

local function enemies(a: any)
	local squad = a:squad()
	for i = 1, 3 do
		a:add({
			side = "raiders",
			kind = "cordon",
			at = Vector3.new(-20 + i * 10, 0, 30),
			squad = squad,
			skill = "regular",
			patrol = { Vector3.new(0, 0, -70) },
		})
	end
end

local function newUid(): () -> string
	local made = 0
	return function()
		made += 1
		return `b{made}`
	end
end

local function boot(world: any)
	field.veterans(world)
	world.boot({ Range = { build = function() end, hit = function() end } })
end

local function living(world: any): { [string]: { any } }
	local folder = world.workspace:FindFirstChild("Enemies")
	local list: { [string]: { any } } = {}
	for _, model in if folder then folder:GetChildren() else {} do
		if world.load("Health").alive(model) then
			local kind = model:GetAttribute("Enemy")
			list[kind] = list[kind] or {}
			table.insert(list[kind], model)
		end
	end
	return list
end

local function spot(world: any, at: any, kind: string?)
	local zone = kind or "Yard"
	field.marker(world, "EnemySpawn", at, { Zone = zone, Danger = 0.9, Kind = kind })
	for _, off in { { 30, 0 }, { 0, 30 }, { -30, 0 }, { 0, -30 } } do
		field.marker(world, "EnemyPatrol", at + Vector3.new(off[1], 0, off[2]), { Zone = zone })
	end
end

-- Everyone who has a place comes for certain while `play` runs.
local function certain(play: () -> ())
	local chances, lookout = {}, Bosses.LOOKOUT
	for i, party in Bosses.list do
		chances[i] = party.chance
		party.chance = 1
	end
	Bosses.LOOKOUT = 1
	local new = Newcomer.RAIDS
	Newcomer.RAIDS = 0 -- and everybody has been here often enough for a boss
	local ok, problem = pcall(play)
	Newcomer.RAIDS = new
	for i, party in Bosses.list do
		party.chance = chances[i]
	end
	Bosses.LOOKOUT = lookout
	assert(ok, problem)
end

return {
	["the foreman charges and his guards hold and keep shooting"] = function()
		local did, said = siege("foreman", 3)
		assert((did.charge or 0) > 5 and (said.charge or 0) >= 2, "he never charged")
		assert((did.shoot or 0) + (did.hold or 0) + (did.cover or 0) > 20, "the guards did nothing")
	end,
	["the night shift puts its lamps out, and the Foreman's comes on before he does"] = function()
		local charges, shielded, watched = 0, 0, 0
		for seed = 1, 9 do
			local a, party = shift(seed)
			local boss = party[1]
			a:run(4)
			for _, p in party do
				assert(p.order.dark == false, `{p.name}'s lamp is out in peace`)
				local away = (p.position - boss.position).Magnitude
				local alone = Rollcall.alone(p.mind.squad, p.mind)
				assert(away < 18 or alone, `{p.name} is {away} studs from him`)
			end
			enemies(a)
			local lit: number? = nil
			local known, was, before = nil, nil, 0
			while a.now < 70 and boss.alive and a:left("home") > 1 and a:left("raiders") > 0 do
				a:step()
				for _, p in party do
					known = known or (if p.order.target then a.now else nil)
				end
				if not harness.shared("Ai/Squad").alarmed(boss.mind.squad, a.now) then
					known = nil -- it went quiet, they light up again
				end
				if known == nil or a.now < known + 0.6 then
					continue
				end
				if a.now < known + 3 then
					for _, p in party do
						assert(not p.alive or p.order.dark, `{p.name}'s lamp is on in a fight`)
					end
				end
				for i = 2, #party do
					assert(not party[i].alive or party[i].order.dark, "a guard's lamp is on")
				end
				lit = if boss.order.dark then nil else lit or a.now
				if boss.order.state == "charge" then
					assert(lit, "he comes in the dark")
					if was ~= "charge" and a.now - before > 1.5 then
						assert(a.now - lit >= 1, `his lamp was on for {a.now - lit} s`)
						charges += 1
					end
					before = a.now
				end
				was = boss.order.state
				if a.now > known + 3 then
					watched += 1
					for i = 2, #party do
						local p = party[i]
						if
							p.alive
							and p.order.state == "shield"
							and (p.position - boss.position).Magnitude < 12
						then
							shielded += 1
							break
						end
					end
				end
			end
		end
		assert(charges >= 4, `{charges} times`)
		assert(shielded / watched > 0.6, `a shield in {shielded} of {watched} moments`)
	end,
	["where there is no way to them the Foreman doesn't start over and over"] = function()
		local pen =
			{ box(0, -9, 20, 2, 3.6), box(0, 9, 20, 2, 3.6), box(-9, 0, 2, 20, 3.6), box(9, 0, 2, 20, 3.6) }
		for seed = 1, 3 do
			local a = arena.new(pen, seed, 260)
			local squad = a:squad()
			local boss = a:add({
				name = "foreman",
				kind = "foreman",
				side = "home",
				at = Vector3.zero,
				look = Vector3.zAxis,
				squad = squad,
				skill = "veteran",
			})
			a:add({
				name = "guard",
				kind = "guard",
				side = "home",
				at = Vector3.new(4, 0, 0),
				look = Vector3.zAxis,
				squad = squad,
				skill = "regular",
			})
			local target = a:add({ side = "raiders", at = Vector3.new(0, 0, 50), brain = false })
			target.health = math.huge
			local was, starts = "", 0
			while a.now < 40 do
				a:step()
				local state = boss.order and boss.order.state or ""
				starts += if state == "charge" and was ~= "charge" then 1 else 0
				was = state
			end
			assert(starts >= 1 and starts <= 9, `{starts} times`)
		end
	end,
	["when the guard in front of the Foreman dies the next one steps in"] = function()
		local a, party = shift(11)
		a:run(3)
		-- Someone who can't be hurt and doesn't shoot, in plain sight.
		local target = a:add({ side = "raiders", at = Vector3.new(0, 0, -20), brain = false })
		target.health = math.huge
		local function shield(): any?
			local found = nil
			for i = 2, #party do
				if party[i].alive and party[i].order.state == "shield" then
					assert(found == nil, "two of them")
					found = party[i]
				end
			end
			return found
		end
		-- Close to him, on the side they come from.
		local function between(p: any): boolean
			local boss = party[1].position
			return (p.position - boss).Magnitude <= 11 and (p.position - boss):Dot(target.position - boss) > 0
		end
		a:run(30, function()
			return party[1].order.dark
		end)
		for left = 3, 1, -1 do
			a:run(0.5)
			a:run(9, function()
				local now = shield()
				return now ~= nil and between(now)
			end)
			local now = shield()
			assert(now and between(now), `nobody in front of him with {left} guards`)
			now.alive = false
			harness.shared("Ai/Mind").leave(now.mind)
		end
		a:run(3)
		assert(shield() == nil and not party[1].order.dark, "alone and in the dark")
	end,
	["the lamps on their hats follow what they were told"] = function()
		certain(function()
			local world = field.new({}, 8)
			spot(world, Vector3.new(300, 0, 0), "foreman")
			boot(world)
			local player = world.join(1, Vector3.new(-520, 3, 0))
			world.pass(8)
			local boss = living(world).foreman[1]
			assert(boss:GetAttribute("HeadLight") == "helmet_mine4", "no lamp in peace")
			local wound = { damage = 1, penetration = 60, armorDamage = 0, by = player.Character }
			world.load("Health").damage(boss, "leftArm", wound)
			world.pass(1)
			assert(boss:GetAttribute("HeadLight") == nil, "his lamp is on in a fight")
		end)
	end,
	["the dispatcher keeps away and calls for help, twice at most"] = function()
		local _, said = siege("dispatcher", 3)
		assert((said.call or 0) >= 2 and said.call <= 6, `{said.call} calls`)
	end,
	["a brother goes mad when the other one dies"] = function()
		local a = arena.new({}, 3, 260)
		local pair = a:squad()
		local nils = a:add({ kind = "nils", side = "home", at = Vector3.new(4, 0, 0), squad = pair })
		local arvid = a:add({ kind = "arvid", side = "home", at = Vector3.new(-4, 0, 0), squad = pair })
		-- Someone who can't be hurt and doesn't shoot.
		local target = a:add({ side = "raiders", at = Vector3.new(0, 0, -80), brain = false })
		target.health = math.huge
		a:run(6)
		assert((arvid.said.rage or 0) == 0, "mad for no reason")
		nils.alive = false
		harness.shared("Ai/Mind").leave(nils.mind)
		a:run(6)
		assert(arvid.said.rage == 1 and (arvid.states.charge or 0) > 1, `{arvid.said.rage}`)
	end,
	["the ferryman slips away and shows up somewhere else"] = function()
		local did = siege("ferryman", 3, { smoke = "grenade_smoke" })
		assert((did.slip or 0) > 1 and (did.lurk or 0) > 1, `{did.slip} slipping, {did.lurk} lurking`)
	end,
	["the undertaker waits near the dead for whoever comes"] = function()
		local a = arena.new({}, 5, 500)
		local e = a:add({ side = "a", kind = "undertaker", at = Vector3.zero, patrol = {} })
		a:run(1)
		harness.shared("Ai/Mind").toll(e.mind, Vector3.new(150, 0, 0))
		a:run(60)
		local away = (e.position - Vector3.new(150, 0, 0)).Magnitude
		assert(e.order.state == "vigil" and away > 20 and away < 55, `{e.order.state}, {away} studs away`)
		a:run(120)
		assert(e.order.state ~= "vigil", "he waits forever")
	end,
	["a lookout stays in its place and a cutter runs at people"] = function()
		local a = arena.new({}, 6, 700)
		local e =
			a:add({ side = "a", kind = "lookout", at = Vector3.zero, patrol = { Vector3.new(80, 0, 0) } })
		a:add({ side = "b", at = Vector3.new(0, 0, -220), brain = false })
		a:run(40)
		assert(e.position.Magnitude < 4 and (e.states.shoot or 0) > 1, `{e.position}`)
		-- Right in front of him: he shoots and doesn't stay where he is, but near it.
		local c = arena.new({ { x0 = 5, x1 = 9, z0 = -4, z1 = 2, height = 8 } }, 6, 300)
		local near = c:add({ side = "a", kind = "lookout", at = Vector3.zero })
		c:add({ side = "b", at = Vector3.new(0, 0, -28), brain = false })
		local most = 0
		c:run(12, function()
			most = math.max(most, near.position.Magnitude)
			return false
		end)
		assert(near.shots > 0, "he only watches")
		assert(most > 2 and most < 24, `{most} studs from his place`)
		local b = arena.new({}, 7, 300)
		local cutter = b:add({ side = "a", kind = "cutter", at = Vector3.zero })
		b:add({ side = "b", at = Vector3.new(0, 0, -45), brain = false })
		b:run(25, function()
			return b:left("b") == 0
		end)
		assert(b:left("b") == 0 and cutter.shots == 0, "the cutter didn't cut")
	end,
	["somebody with a blade stays at arm's length, steps back after a blow and goes round"] = function()
		local a = arena.new({}, 9, 300)
		local cutter = a:add({ side = "a", kind = "cutter", at = Vector3.zero })
		local other = a:add({ side = "b", at = Vector3.new(0, 0, -30), brain = false })
		local nearest, out, there, ways = math.huge, 0, 0, {}
		a:run(25, function()
			other.health = 1 -- takes it all, so that it goes on
			local offset = cutter.position - other.position
			local distance = offset.Magnitude
			nearest = math.min(nearest, distance)
			if distance < 7 then
				there += 1
				out += if distance > 4.4 then 1 else 0
				ways[math.round(math.atan2(offset.X, offset.Z) * 2)] = true
			end
			return false
		end)
		local many = 0
		for _ in ways do
			many += 1
		end
		assert(nearest > 2.6, `as close as {nearest}`)
		assert(cutter.hits >= 8 and cutter.hits < 24, `{cutter.hits} blows`)
		assert(out / there > 0.2 and out / there < 0.8, `{out} of {there} looks out of reach`)
		assert(many >= 3, "never goes round")
	end,
	["bosses carry their trophy, which is nowhere else"] = function()
		for kind, trophy in TROPHIES do
			assert(Items.get(trophy).trophy, trophy)
			for seed = 1, 6 do
				local person = Kit.make(Kinds.get(kind), 1, arena.random(seed), newUid())
				local found = 0
				Inventory.walk(person, function(item)
					found += if item.id == trophy then 1 else 0
					return false
				end)
				assert(found == 1, `{kind} has {found} of {trophy}`)
			end
		end
		for _, id in { "drifter", "cordon", "lookout" } do
			for seed = 1, 60 do
				Inventory.walk(Kit.make(Kinds.get(id), 1, arena.random(seed), newUid()), function(item)
					local def = Items.get(item.id)
					assert(def == nil or not def.trophy, `{id} has {item.id}`)
					return false
				end)
			end
		end
	end,
	["a boss counts as built when the map has the place"] = function()
		local there: { [string]: boolean } = {}
		for _, area in Map.areas do
			for _, mark in area.build().marks do
				if mark.tag == "EnemySpawn" then
					local kind = mark.attributes.Kind or "drifter"
					there[kind] = true
					local known = kind == "drifter" or kind == "lookout"
					for _, party in Bosses.list do
						known = known or party.place == kind
					end
					assert(known, `nobody comes to a place for {kind}`)
				end
			end
		end
		for _, party in Bosses.list do
			assert(party.built == (there[party.place] == true), `set built for {party.id} in Ai/Bosses`)
		end
		assert(there.lookout)
	end,
	["parties come with everyone, only where the map wants them"] = function()
		certain(function()
			local world = field.new({}, 3)
			spot(world, Vector3.new(300, 0, 0), "dispatcher")
			spot(world, Vector3.new(300, 0, 300), "brandt")
			spot(world, Vector3.new(0, 0, 420))
			field.marker(world, "EnemySpawn", Vector3.new(420, 0, 150), {
				Zone = "brandt",
				Danger = 0.5,
				Kind = "lookout",
			})
			boot(world)
			world.join(1, Vector3.new(-520, 3, 0))
			world.pass(20)
			local all = living(world)
			assert(#all.dispatcher == 1 and #all.signalman == 2 and #all.nils == 1 and #all.arvid == 1)
			assert(all.foreman == nil and all.ferryman == nil, "they have no place here")
			assert(all.lookout == nil, "a lookout is there too early")
			world.pass(45)
			assert(#living(world).lookout == 1, "no lookout")
		end)
	end,
	["the cordon's gun lights come on when they know of someone, and go out with them"] = function()
		certain(function()
			local party = Bosses.get("cordon")
			local at = party.at
			party.at = { 0, 0 }
			local world = field.new({}, 6)
			spot(world, Vector3.new(300, 0, 0))
			-- By night some walk their round with it on.
			world.workspace:SetAttribute("SkyHour", 12)
			world.workspace:SetAttribute("SkyKind", "cloudy")
			boot(world)
			local player = world.join(1, Vector3.new(-520, 3, 0))
			world.pass(25)
			party.at = at
			local group = living(world).cordon
			assert(group and #group == 4, `{group and #group} came`)
			for _, soldier in group do
				assert(soldier:GetAttribute("Lamps") == nil, "a light before they know anything")
			end
			local hit = group[1]
			local wound = { damage = 1, penetration = 60, armorDamage = 0, by = player.Character }
			-- By day hardly anybody needs it.
			world.workspace:SetAttribute("SkyHour", 1)
			world.load("Health").damage(hit, "leftArm", wound)
			world.pass(2)
			assert(hit:GetAttribute("Lamps") == "light", `dark while {hit:GetAttribute("Doing")}`)
			for _ = 1, 20 do
				wound.damage = 90
				world.load("Health").damage(hit, "thorax", wound)
			end
			world.pass(1)
			assert(hit:GetAttribute("Lamps") == nil, "a dead one's light is on")
		end)
	end,
	["a call for help brings more men, who go to the fight"] = function()
		certain(function()
			local world =
				field.new({ field.block("Wall", Vector3.new(148, 0, -150), Vector3.new(152, 30, 150)) }, 4)
			spot(world, Vector3.new(300, 0, 0), "dispatcher")
			spot(world, Vector3.new(560, 0, 60))
			boot(world)
			local player = world.join(1, Vector3.new(0, 3, 0))
			world.pass(8)
			local boss = living(world).dispatcher[1]
			assert(#living(world).signalman == 2)
			for _ = 1, 40 do
				-- Stays in his sight and doesn't die.
				player.humanoid.Health = 100
				world.load("Health").damage(boss, "leftArm", {
					damage = 1,
					penetration = 60,
					armorDamage = 0,
					by = player.Character,
				})
				world.pass(0.5)
			end
			assert(string.find(tostring(boss:GetAttribute("Voice")), "%a") and #living(world).signalman > 2)
		end)
	end,
	["enemies take the best from the dead, never next to a player"] = function()
		local world = field.new({}, 5)
		spot(world, Vector3.new(300, 0, 0))
		boot(world)
		local player = world.join(1, Vector3.new(-500, 3, 0))
		world.pass(4)
		local server, bodies = world.load("InventoryServer"), world.load("Ai/Bodies")
		local taker = living(world).drifter[1]
		local at = taker.PrimaryPart.Position
		local dead = Inventory.new("@person", "dead")
		dead.parts = {
			helmet = Inventory.new("helmet_steelpot", "pot"),
			backpack = Inventory.new("pack_hollowmere_sling", "pack"),
		}
		local own = Inventory.new("@person", "own")
		server.open(dead, function()
			return at
		end)
		bodies.add("dead", function()
			return at
		end)
		local function put(where: any)
			instances.move(player.Character, CFrame.new(where))
			world.load("Characters").moved(player, where)
		end
		put(at + Vector3.new(20, 0, 0))
		assert(bodies.near(taker, at) == nil and not bodies.take(taker, at), "a player stands there")
		put(Vector3.new(-500, 3, 0))
		assert(bodies.near(taker, at) and bodies.take(taker, at) and not bodies.take(taker, at))
		bodies.empty(taker, own)
		assert(Inventory.contains(own, "pot") and not Inventory.contains(dead, "pot"), "took nothing")
		assert(bodies.near(taker, at) == nil, "searched twice")
	end,
	["a patrol of the cordon runs into drifters, and they fight"] = function()
		local Clashes = harness.shared("Ai/Clashes")
		local plan, chances = Clashes.plan, {}
		Clashes.plan = function()
			return { { at = 12 } }
		end
		for i, party in Bosses.list do
			chances[i], party.chance = party.chance, 0
		end
		local ok, problem = pcall(function()
			local wall = field.block("Wall", Vector3.new(98, 0, -400), Vector3.new(102, 30, 400))
			local world = field.new({ wall }, 9)
			for i, x in { 200, 330, 560 } do
				local at = Vector3.new(x, 0, 0)
				field.marker(world, "EnemySpawn", at, { Zone = `Yard {i}`, Danger = 0.9 })
				field.marker(world, "EnemyPatrol", at, { Zone = `Yard {i}` })
			end
			boot(world)
			world.join(1, Vector3.new(0, 3, 0))
			local most, dead = 0, 0
			world.load("Health").onDeath(function(model)
				dead += if model:GetAttribute("Enemy") then 1 else 0
			end)
			for _ = 1, 180 do
				world.pass(1)
				local soldiers = living(world).cordon or {}
				most = math.max(most, #soldiers)
			end
			assert(most == 2 or most == 3, `{most} soldiers came`)
			assert(dead > 0, "they passed each other by")
		end)
		Clashes.plan = plan
		for i, party in Bosses.list do
			party.chance = chances[i]
		end
		assert(ok, problem)
	end,
}
