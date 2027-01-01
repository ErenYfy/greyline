--!strict
-- The enemies' senses, aim and decisions, up to whole fights in a made-up yard.
local arena = require("./arena")
local harness = require("./harness")
local CarryPose = harness.shared("View/CarryPose")
local Cover = harness.shared("Ai/Cover")
local Flight = harness.shared("Grenades/Flight")
local Grenades = harness.shared("Grenades")
local GunLoad = harness.shared("Inventory/GunLoad")
local GunState = harness.shared("Guns/GunState")
local Guns = harness.shared("Guns")
local Size = harness.shared("Guns/Size")
local Inventory = harness.shared("Inventory")
local Items = harness.shared("Items")
local Lamps = harness.shared("Guns/Lamps")
local Map = harness.shared("Map")
local Kinds = harness.shared("Ai/Kinds")
local Mind = harness.shared("Ai/Mind")
local Characters = harness.shared("Ai/Characters")
local Kit = harness.shared("Ai/Kit")
local Builds = harness.shared("Ai/Builds")
local Gunsmith = harness.shared("Gunsmith")
local Memory = harness.shared("Ai/Memory")
local Routes = harness.shared("Ai/Routes")
local Rules = harness.shared("Wear/Rules")
local Muffling = harness.shared("Muffling")
local WorldSounds = harness.shared("WorldSounds")
local GunSounds = harness.shared("Guns/Sounds")
local Senses = harness.shared("Ai/Senses")
local Stance = harness.shared("View/Stance")
local Shapes = harness.shared("Wear/Shapes")
local Throws = harness.shared("Ai/Throws")
local Waves = harness.shared("Ai/Waves")
local Worn = harness.shared("Wear/Worn")
local Vector3 = harness.Vector3
local CFrame = harness.CFrame

local EYES = Kinds.get("drifter").eyes
local EYE = Vector3.new(0, 4.6, 0)
local AHEAD = Vector3.new(0, 0, -1)

local function notice(at: any, changes: { [string]: any }?): number
	local seen: any = { position = at, speed = 0, crouched = false, light = 1 }
	for key, value in changes or {} do
		seen[key] = value
	end
	return Senses.notice(EYES, EYE, AHEAD, seen)
end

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

local function patrol(): { any }
	local points = {}
	for x = -100, 100, 40 do
		for z = -100, 100, 40 do
			table.insert(points, Vector3.new(x, 0, z))
		end
	end
	return points
end

-- Two squads meet in the yard.
local function battle(seed: number, grenades: { [string]: string }?): any
	local a = arena.new(YARD, seed, 260)
	for _, side in { { name = "a", at = -1 }, { name = "b", at = 1 } } do
		local squad = a:squad()
		for i = 1, 2 do
			a:add({
				name = `{side.name}{i}`,
				side = side.name,
				at = Vector3.new(side.at * (100 - i * 6), 0, side.at * 90),
				look = Vector3.new(-side.at, 0, -side.at),
				squad = squad,
				patrol = patrol(),
				grenades = grenades,
			})
		end
	end
	return a
end

-- One enemy and one target that only stands there. Seconds until it's hit dead.
local function duel(skill: string, distance: number, seeds: number): number
	local total = 0
	for seed = 1, seeds do
		local a = arena.new({}, seed, 900)
		a:add({ side = "a", at = Vector3.zero, look = AHEAD, skill = skill })
		a:add({ side = "b", at = Vector3.new(0, 0, -distance), brain = false })
		a:run(40, function()
			return a:left("b") == 0
		end)
		total += a.now
	end
	return total / seeds
end

return {
	["they see ahead, not behind, and less the harder it gets"] = function()
		local plain = notice(Vector3.new(0, 4, -100))
		assert(plain > 0 and notice(Vector3.new(0, 4, 100)) == 0)
		assert(notice(Vector3.new(0, 4, 5)) > 0, "right behind it")
		assert(notice(Vector3.new(0, 4, -EYES.range)) == 0)
		assert(notice(Vector3.new(0, 4, -200)) < plain)
		assert(notice(Vector3.new(80, 4, -100)) < plain, "at the edge of view")
		assert(notice(Vector3.new(0, 4, -100), { crouched = true }) < plain)
		assert(notice(Vector3.new(0, 4, -100), { light = 0.2 }) < plain)
		assert(notice(Vector3.new(0, 4, -100), { speed = 18 }) > plain)
	end,
	["sounds fade with distance and walls"] = function()
		local heard = Senses.heard
		assert(heard(EYES, Senses.LOUDNESS.shot, 300, 0) > heard(EYES, Senses.LOUDNESS.shot, 300, 1))
		assert(heard(EYES, Senses.LOUDNESS.shot, 5000, 0) == 0)
		assert(Senses.steps(0, false) == nil)
		assert(Senses.landing(10) == nil)
		assert(Senses.landing(24) > Senses.steps(11, false) and Senses.landing(24) < Senses.steps(18, false))
		assert(Senses.landing(50) > Senses.steps(18, false))
		assert(Senses.landing(24, 1) > Senses.landing(24, 0))
		assert(Senses.steps(18, false) > Senses.steps(11, false))
		assert(Senses.steps(11, false) > Senses.steps(6, true))
		-- Creeping over stone isn't heard three steps away, over broken glass it is.
		local eyes = Kinds.get("drifter").eyes
		assert(Senses.heard(eyes, Senses.steps(6, true, 0, "concrete"), 9, 0) == 0)
		assert(Senses.heard(eyes, Senses.steps(6, true, 0, "glass"), 9, 0) > 0)
		assert(Senses.doubt(0.1, 300) > Senses.doubt(0.9, 20))
	end,
	["players and enemies hear the same noise, a player from twice as far"] = function()
		for _, ground in { "concrete", "metal", "carpet", "glass", "grass" } do
			for _, speed in { 11, 18 } do
				local volume, far = WorldSounds.step(speed, false, 0, ground)
				harness.near(far, 2 * Senses.steps(speed, false, 0, ground), 0.01, ground)
				-- The recordings are louder on some grounds already.
				harness.near(volume, (WorldSounds.step(speed, false, 0, "concrete")), 0.001, ground)
			end
		end
		local function steps(ground: string): number
			return Senses.steps(11, false, 0, ground)
		end
		assert(steps("carpet") < steps("grass") and steps("grass") < steps("concrete"))
		assert(steps("concrete") < steps("metal") and steps("metal") < steps("glass"))
		-- Hands are quieter than boots, a door is louder.
		local loud = Senses.LOUDNESS
		for _, name in { "treat", "search", "gear", "reload", "key", "drawer" } do
			assert(loud[name] > loud.crouch and loud[name] < loud.walk and loud[name] < loud.door, name)
		end
		-- A silencer: neither side knows it from as far as a run is worth hearing twice.
		for _, gun in { { "ar556", 0.29 }, { "pistol9", 0.3 } } do
			local _, _, plain = GunSounds.fired(gun[1], 1)
			local _, _, quiet = GunSounds.fired(gun[1], gun[2])
			assert(Senses.shot(quiet) < 0.4 * Senses.shot(plain) and Senses.shot(quiet) < quiet)
		end
		harness.near(Senses.shot((select(3, GunSounds.fired("ar556", 1)))), loud.shot, 5)
		-- A wall takes the same share from both.
		harness.near(Senses.heard(EYES, 100, 69, 1), 0.014, 0.01)
		assert(Senses.heard(EYES, 100, 71, 1) == 0 and Muffling.reach(1) == 0.7)
	end,
	["a bullet is only noticed where it passes"] = function()
		local passing = Senses.passing
		harness.near(passing(EYE, AHEAD, 500, Vector3.new(3, 4.6, -100)), 3, 1e-4)
		assert(passing(EYE, AHEAD, 50, Vector3.new(3, 4.6, -100)) == nil, "it hit something before")
		assert(passing(EYE, AHEAD, 500, Vector3.new(3, 4.6, 100)) == nil, "it flew the other way")
	end,
	["a glimpse fades, but someone it's sure of is remembered for a while"] = function()
		local memory, who = Memory.new(), {}
		Memory.see(memory, who, Vector3.zero, Vector3.zero, 0.5, 1, 0)
		assert(Memory.worst(memory, Vector3.zero) == nil and Memory.hunch(memory))
		for i = 1, 5 do
			Memory.unseen(memory, who, 1, i)
		end
		assert(Memory.hunch(memory) == nil)
		assert(Memory.see(memory, who, Vector3.zero, Vector3.zero, 2, 1, 10), "now it's sure")
		Memory.unseen(memory, who, 1, 40)
		assert(Memory.worst(memory, Vector3.zero))
		Memory.unseen(memory, who, 1, 11 + Memory.FORGET)
		assert(Memory.worst(memory, Vector3.zero) == nil)
	end,
	["it never learns where someone is without seeing or hearing them"] = function()
		local a = arena.new({ box(0, -40, 200, 4) }, 3, 300)
		local e = a:add({ side = "a", at = Vector3.zero, look = AHEAD })
		a:add({ side = "b", at = Vector3.new(0, 0, -80), brain = false })
		a:run(20)
		assert(next(e.mind.memory.contacts) == nil and e.shots == 0)
	end,
	["cover really stops bullets, and there's a way to shoot from it"] = function()
		local a = arena.new(YARD, 1, 260)
		local map = a:world(a:add({ side = "a", at = Vector3.zero }))
		local found = 0
		for x = -90, 90, 20 do
			local from, threat = Vector3.new(x, 0, 75), Vector3.new(-x / 2, 4.6, -85)
			local spot = Cover.find(map, from, threat, 38, false, 0, nil)
			if spot then
				found += 1
				assert(Cover.shields(map, spot, threat), "it can be hit there")
				assert((spot.position - from).Magnitude < 39)
				if spot.peek ~= spot.position then
					assert(Cover.shoots(map, spot, threat), "nothing to see from there")
				end
			end
		end
		assert(found >= 4, `{found} spots`)
		local open = arena.new({}, 1, 260)
		local none = open:world(open:add({ side = "a", at = Vector3.zero }))
		assert(Cover.find(none, Vector3.zero, Vector3.new(0, 4.6, -80), 38, false, 0, nil) == nil)
	end,
	["a pole or a thin tree is no cover"] = function()
		local threat = Vector3.new(0, 4.6, -70)
		local function behind(wide: number): any
			local a = arena.new({ box(0, -10, wide, wide) }, 1, 260)
			return a:world(a:add({ side = "a", at = Vector3.zero }))
		end
		local function hides(wide: number, x: number): boolean
			local spot: any = { position = Vector3.new(x, 0, -5), low = false, peek = Vector3.zero }
			return Cover.shields(behind(wide), spot, threat)
		end
		assert(not hides(0.44, 0), "a signpost")
		assert(not hides(1.2, 0) and not hides(1.2, 0.5), "a lamp post")
		assert(hides(4, 0) and hides(4, 1.7), "not even a shed will do")
		for turn = 0, 0.9, 0.1 do
			local spot = Cover.find(behind(0.44), Vector3.new(0, 0, -2), threat, 38, false, turn, nil)
			assert(spot == nil, "runs to a signpost")
		end
	end,
	["from low cover some stay down and lean round its end"] = function()
		local a = arena.new({ box(0, -10, 6, 1.5, 3.6) }, 1, 260)
		local map = a:world(a:add({ side = "a", at = Vector3.zero }))
		local threat = Vector3.new(0, 4.6, -70)
		local spot = Cover.find(map, Vector3.new(0, 0, 3), threat, 38, false, 0, nil)
		assert(spot and spot.low and spot.under, "no way round the end")
		local eye = Vector3.new(0, 2.9, 0) -- of somebody crouched
		assert(map.clear(spot.under.at + eye + spot.under.lean * Cover.LEAN, threat))
		assert(not map.clear(spot.position + eye, threat), "seen without coming out")
		-- Behind the middle of a long wall there's only over the top.
		local long = arena.new({ box(0, -10, 120, 1.5, 3.6) }, 1, 260)
		local other = long:world(long:add({ side = "a", at = Vector3.zero }))
		local over = Cover.find(other, Vector3.new(0, 0, 3), threat, 20, false, 0, nil)
		assert(over and over.low and over.under == nil)
	end,
	["friends don't pick the same cover"] = function()
		local a = arena.new(YARD, 1, 260)
		local map = a:world(a:add({ side = "a", at = Vector3.zero }))
		local from, threat = Vector3.new(0, 0, 25), Vector3.new(0, 4.6, -85)
		local first = Cover.find(map, from, threat, 38, false, 0, nil)
		local second = Cover.find(map, from, threat, 38, false, 0, { first.position })
		assert(second == nil or (second.position - first.position).Magnitude >= 5)
	end,
	["better shots kill sooner, but nobody kills at first sight"] = function()
		local rookie, veteran = duel("rookie", 70, 12), duel("veteran", 70, 12)
		assert(veteran < rookie, `veteran {veteran}, rookie {rookie}`)
		assert(veteran > 1, `a veteran needs {veteran} s`)
		assert(rookie > 3 and rookie < 20, `a rookie needs {rookie} s`)
	end,
	["whole fights end, use cover and flanking, and spare friends"] = function()
		local states, friendly, open = {}, 0, 0
		for seed = 1, 8 do
			local a = battle(seed)
			a:run(420, function()
				return a:left("a") == 0 or a:left("b") == 0
			end)
			open += if a:left("a") > 0 and a:left("b") > 0 then 1 else 0
			friendly += a.friendly or 0
			for _, p in a.people do
				for state, time in p.states do
					states[state] = (states[state] or 0) + time
				end
			end
		end
		assert(open <= 1, `{open} fights never ended`)
		assert(friendly <= 2, `{friendly} hits on friends`)
		for _, state in { "patrol", "follow", "shoot", "cover", "hold", "flank", "push", "retreat" } do
			assert((states[state] or 0) > 1, `nobody did {state}`)
		end
		assert(states.cover > states.shoot * 0.5, "they stand in the open")
	end,
	["soldiers talk with their hands, miners don't"] = function()
		local function signs(looks: string): { [string]: number }
			local said: { [string]: number } = {}
			for seed = 1, 8 do
				local a = battle(seed)
				for _, p in a.people do
					p.mind.character = Characters.get(looks)
				end
				local before: { [any]: string? } = {}
				for _ = 1, 240 do
					a:run(0.25)
					for _, p in a.people do
						local say = p.order and p.order.say
						if say and say ~= before[p] then
							said[say] = (said[say] or 0) + 1
						end
						before[p] = say
					end
				end
			end
			return said
		end
		local trained, clumsy = signs("trained"), signs("clumsy")
		assert((trained.there or 0) > 0, "nobody points at who he sees")
		assert((trained.go or 0) > 0, "nobody waves a friend on")
		assert(clumsy.there == nil and clumsy.go == nil, "miners know the signs")
	end,
	["a noise is looked into, then they go back to walking"] = function()
		local a = arena.new({ box(0, -40, 60, 4) }, 2, 300)
		local e = a:add({ side = "a", at = Vector3.zero, look = Vector3.zAxis, patrol = patrol() })
		local ghost = a:add({ side = "b", at = Vector3.new(0, 0, -140), brain = false })
		ghost.alive = false
		a:run(1)
		a:noise(ghost, Vector3.new(0, 0, -100), Senses.LOUDNESS.shot)
		a:run(60)
		assert((e.states.check or 0) > 3, "it didn't care")
		assert((e.states.search or 0) > 3, "it didn't look around")
		assert(e.order.state == "patrol", `still {e.order.state}`)
	end,
	["who sees you over a sill goes to where the gun is free too"] = function()
		-- Low enough for the eyes, too high for a gun at the shoulder.
		for seed = 1, 6 do
			local a = arena.new({ { x0 = -5, x1 = 5, z0 = -4, z1 = -3, height = 4.2 } }, seed, 1600)
			a.sills = true
			local e = a:add({ side = "a", kind = "guard", at = Vector3.zero, look = AHEAD })
			local other = a:add({ side = "b", at = Vector3.new(0, 0, -16), brain = false })
			other.health = 100
			local free = nil
			for i = 1, 60 do
				a:run(0.1)
				if math.abs(e.position.X) > 4.5 then
					free = free or i / 10
				end
			end
			assert(free and free < 5, `{seed}: stayed at {e.position}`)
		end
	end,
	["with an empty gun and nothing to load it runs or gives up"] = function()
		for seed = 1, 6 do
			local a = arena.new({}, seed, 1600)
			local e = a:add({ side = "a", at = Vector3.zero, look = AHEAD })
			a:add({ side = "b", at = Vector3.new(0, 0, -30), brain = false })
			e.state.mag, e.state.chambered, e.state.spares = 0, false, {}
			a:run(4)
			local state = e.order.state
			assert(state == "yield" or e.position.Magnitude > 10, `{state} at {e.position}`)
		end
	end,
	["guards don't let themselves be lured away"] = function()
		local a = arena.new({}, 4, 1600)
		local e = a:add({ side = "a", kind = "guard", at = Vector3.zero, look = AHEAD })
		-- Always just far enough to be seen, walking off.
		a:add({
			side = "b",
			at = Vector3.new(0, 0, -200),
			brain = false,
			walk = function(_: any, p: any, dt: number)
				p.health = 1
				p.velocity = Vector3.new(0, 0, -8)
				p.position += p.velocity * dt
			end,
		})
		local furthest = 0
		for _ = 1, 90 do
			a:run(1)
			furthest = math.max(furthest, e.position.Magnitude)
		end
		assert(furthest <= Kinds.get("guard").leash + 15, `went {furthest} studs`)
	end,
	["patrols visit everything before going anywhere twice"] = function()
		local points = {}
		for i = 1, 5 do
			table.insert(points, Vector3.new(i * 40, 0, 0))
		end
		local route, random = Routes.new(points), arena.random(9)
		local at, seen = Vector3.zero, {}
		for _ = 1, 12 do
			at = Routes.next(route, at, random)
			seen[at.X] = true
		end
		for _, point in points do
			assert(seen[point.X], `never went to {point.X}`)
		end
		assert(Routes.next(Routes.new({}), Vector3.zero, random) == nil)
	end,
	["a round leads onward, not back where they came from"] = function()
		-- A ring of eight: whoever walks along it has somewhere ahead every time.
		local points = {}
		for i = 1, 8 do
			local angle = i / 8 * 2 * math.pi
			points[i] = Vector3.new(math.cos(angle) * 60, 0, math.sin(angle) * 60)
		end
		local back, legs = 0, 0
		for seed = 1, 10 do
			local route, random = Routes.new(points), arena.random(seed)
			local at, came = points[1], nil :: any
			for _ = 1, 12 do
				local to = Routes.next(route, at, random, came)
				local way = (to - at).Unit
				if came then
					legs += 1
					back += if way:Dot(came) < -0.5 then 1 else 0
				end
				at, came = to, way
			end
		end
		assert(back < legs * 0.15, `{back} of {legs} times straight back`)
		-- With nowhere else to go, back it is.
		local route = Routes.new({ Vector3.zero, Vector3.new(0, 0, 50) })
		local to = Routes.next(route, Vector3.new(0, 0, 50), arena.random(1), Vector3.zAxis)
		assert(to and to.Z == 0, "stays in the dead end for ever")
	end,
	["every area has its drifters, more with more players, never too many"] = function()
		local random = arena.random(3)
		local zones, town = {}, {}
		for _, area in Map.areas do
			for _, mark in area.build().marks do
				if mark.tag == "EnemySpawn" and mark.attributes.Kind == nil then
					zones[mark.attributes.Zone] = (zones[mark.attributes.Zone] or 0) + 1
				end
			end
		end
		for _, mark in harness.shared("Map/Marks").list do
			if mark.tag == "EnemySpawn" and mark.attributes.Kind == nil then
				town[mark.attributes.Zone] = true
				zones[mark.attributes.Zone] = (zones[mark.attributes.Zone] or 0) + 1
			end
		end
		for zone, points in zones do
			local crowd = assert(Waves.areas[zone], `no numbers for {zone} in Ai/Waves`)
			assert(crowd.start <= crowd.most and crowd.most < crowd.raid, zone)
			assert(crowd.start <= points * 3, `{zone} has only {points} places`)
			local alone = Waves.crowd(zone, 1)
			assert(alone.most >= 1 and alone.raid <= crowd.raid / 2 + 1, zone)
		end
		for zone in Waves.areas do
			assert(zones[zone], `{zone} isn't on the map`)
		end
		-- A whole raid in which players keep killing them, in the old town and the new.
		for case, players in { 1, 16, 1, 16 } do
			local new = case > 2
			local limit = if new then Waves.SMALL.most else Waves.MOST
			local came, start, most = 0, 0, 0
			local there: { [string]: number }, so: { [string]: number } = {}, {}
			local nextAt: { [string]: number? } = {}
			for zone in zones do
				if (town[zone] == true) ~= new then
					continue
				end
				there[zone], so[zone], nextAt[zone] = 0, 0, 0
			end
			for time = 0, 35 * 60, 5 do
				local all = 0
				for _, count in there do
					all += count
				end
				for zone in there do
					local at = nextAt[zone]
					if at and time >= at then
						nextAt[zone] = Waves.again(time, random)
						local size = Waves.size(
							Waves.crowd(zone, players),
							time == 0,
							there[zone],
							so[zone],
							all,
							limit
						)
						there[zone] += size
						so[zone] += size
						all += size
						came += size
						start += if time == 0 then size else 0
					end
					if there[zone] > 0 and random() < 0.03 then
						there[zone] -= 1
					end
				end
				most = math.max(most, all)
			end
			assert(most <= limit, `{most} at once`)
			local low, high = if players == 1 then 10 else 20, if players == 1 then 16 else 24
			if new then
				low, high = low * 0.5, high * 0.6
			end
			assert(start >= low and start <= high, `{start} at the start with {players} players`)
			assert(came > start * 1.8 and came <= 92, `{came} in all with {players} players`)
		end
		for count = 0, 20 do
			local sum = 0
			for _, size in Waves.groups(count, random) do
				assert(size >= 1 and size <= 3)
				sum += size
			end
			assert(sum == count)
		end
	end,
	["groups keep away from players and out of sight"] = function()
		local points = {
			{ position = Vector3.new(50, 0, 0), zone = "near", danger = 0, kind = "drifter" },
			{ position = Vector3.new(300, 0, 0), zone = "seen", danger = 0, kind = "drifter" },
			{ position = Vector3.new(0, 0, 300), zone = "good", danger = 0, kind = "drifter" },
			{ position = Vector3.new(0, 0, 400), zone = "boss", danger = 0, kind = "foreman" },
		}
		local keep = { { position = Vector3.zero, distance = Waves.CLEAR } }
		local function seen(point: any): boolean
			return point.X == 300
		end
		for seed = 1, 20 do
			local place = Waves.place(points, "drifter", keep, {}, seen, arena.random(seed))
			assert(place.zone == "good")
		end
	end,
	["every enemy has a loaded gun and only things that fit"] = function()
		local uid = 0
		local function newUid(): string
			uid += 1
			return `u{uid}`
		end
		local carried: { [string]: boolean } = {}
		for _, kind in Kinds.all do
			for _, uniform in kind.uniforms do
				assert(Shapes.get(uniform), `no clothes {uniform}`)
			end
			for _, look in kind.looks or {} do
				assert(Stance.all[Kinds.stance(kind, look.uniform)], `no stance for {look.uniform}`)
			end
			assert(kind.stance == nil or Stance.all[kind.stance], `no stance {kind.stance}`)
		end
		for _, kind in Kinds.all do
			for seed = 1, 25 do
				local person, gun = Kit.make(kind, seed / 25, arena.random(seed), newUid)
				if gun then
					local real = Guns.get(gun.id)
					assert(person.parts[Items.get(gun.id).slots[1]] == gun)
					assert(GunState.rounds(GunLoad.state(real, person, gun, nil)) > 0, gun.id)
					local own = Inventory.copy(gun)
					Kit.refill(own, kind)
					assert(GunState.rounds(GunLoad.state(real, person, own, nil)) >= real.magSize, gun.id)
				else
					assert(kind.guns and #kind.guns == 0 and person.parts.melee, `{kind.id} has nothing`)
				end
				local worn = Worn.list(person)
				for i, id in worn do
					local others = table.clone(worn)
					table.remove(others, i)
					assert(Rules.clash(others, id) == nil, `{id} doesn't go with the rest`)
				end
				for _, sort in { "frag", "flash", "smoke" } do
					carried[sort] = carried[sort] or Kit.grenade(person, sort) ~= nil
				end
				assert(#Inventory.repair(Inventory.copy(person)) == 0, "something didn't fit")
			end
		end
		assert(carried.frag and carried.flash and carried.smoke, "somebody should carry each sort")
	end,
	["enemies have parts on their guns, and shoot with what is on them"] = function()
		local uid = 0
		local function newUid(): string
			uid += 1
			return `b{uid}`
		end
		local function parts(gun: any): { [string]: boolean }
			local ids = {}
			local function look(item: any)
				for _, part in item.parts or {} do
					ids[part.id] = true
					look(part)
				end
			end
			look(gun)
			return ids
		end
		local builds: { [string]: boolean } = {}
		local bare, all = 0, 0
		for _, kind in Kinds.all do
			if kind.builds == nil or (kind.guns and #kind.guns == 0) then
				continue
			end
			for seed = 1, 20 do
				local _, gun = Kit.make(kind, seed / 20, arena.random(seed), newUid)
				local own = Inventory.new(gun.id, newUid())
				Gunsmith.factory(own, newUid)
				local came, new, names = parts(own), 0, {}
				for id in parts(gun) do
					if not came[id] and not Items.get(id).magazine then
						new += 1
						table.insert(names, id)
					end
				end
				table.sort(names)
				builds[kind.id .. table.concat(names, " ")] = true
				all += 1
				bare += if new == 0 then 1 else 0
				assert(kind.id ~= "foreman" or new >= 9, `the Foreman has {table.concat(names, " ")}`)
				assert(kind.id ~= "guard" or new >= 4, `a guard has {table.concat(names, " ")}`)
			end
		end
		assert(bare / all < 0.05, `{bare} of {all} guns have nothing on them`)
		local many = 0
		for _ in builds do
			many += 1
		end
		assert(many > all / 3, `only {many} different guns among {all}`)
		local skill = Kinds.skills.regular
		local plain = Guns.get("vk47_bastion")
		assert(Builds.used(skill, plain, plain).kick == skill.kick)
	end,
	["enemies can carry any gun, loaded, and fill it up again"] = function()
		local made = 0
		local function uid(): string
			made += 1
			return `k{made}`
		end
		for _, gun in Guns.list do
			local kind = table.clone(Kinds.get("drifter"))
			kind.guns = { gun.id }
			local person, item = Kit.make(kind, 0.5, arena.random(3), uid)
			local state = GunLoad.state(gun, person, item, nil)
			assert(GunState.rounds(state) > 0, `{gun.id} is empty`)
			Kit.refill(item, kind)
			assert(GunState.rounds(GunLoad.state(gun, person, item, nil)) >= gun.magSize, gun.id)
		end
	end,
	["some drifters are miners, in the whole outfit"] = function()
		local made, miners = 0, 0
		local coats: { [string]: boolean } = {}
		for seed = 1, 200 do
			local person, _, uniform, head = Kit.make(
				Kinds.get("drifter"),
				0.5,
				arena.random(seed),
				function()
					made += 1
					return `m{made}`
				end
			)
			local worn = Worn.list(person)
			local dressed = string.sub(uniform, 1, 13) == "uniform_miner"
			miners += if dressed then 1 else 0
			if dressed then
				local all = table.concat(worn, " ")
				assert(string.find(all, "helmet_miner") and string.find(all, "rig_miner"), all)
				coats[uniform] = true
			end
			assert(not dressed or person.parts.armor == nil, "armor over the jacket")
			local coal = head ~= nil and string.find(head, "head_miner") ~= nil
			assert(coal == dressed, "only miners have coal on their face")
			assert(head == nil or Shapes.get(head), `no head {head}`)
		end
		assert(miners > 40 and miners < 100, `{miners} of 200 are miners`)
		assert(coats.uniform_miner_br and coats.uniform_miner_or, "all in the same colour")
	end,
	["who comes from behind is noticed, and nobody lets them stand on their boots"] = function()
		for seed = 1, 6 do
			local a = arena.new({}, seed, 260)
			local target = a:add({ side = "b", at = Vector3.new(0, 0, 5), brain = false })
			local e = a:add({ side = "a", at = Vector3.zero, look = -Vector3.zAxis })
			local seen: number? = nil
			for i = 1, 30 do
				target.health = 1
				a:run(0.1)
				local order = e.order
				seen = seen or if order and order.target then i / 10 else nil
			end
			assert(seen and seen <= 1.5, `{seed}: {seen}`)
			local far = (e.position - target.position).Magnitude
			assert(far > 6, `{seed}: stays {far} studs away`)
		end
	end,
	["who has no round left gets away instead of waiting in cover for ever"] = function()
		for seed = 1, 6 do
			local wall = { x0 = -3, x1 = 3, z0 = 48, z1 = 50, height = 4 }
			local house = { x0 = -30, x1 = 30, z0 = -12, z1 = -10, height = 12 }
			local a = arena.new({ wall, house }, seed, 260)
			local target = a:add({ side = "b", at = Vector3.zero, brain = false })
			local e = a:add({ side = "a", at = Vector3.new(0, 0, 60), look = -Vector3.zAxis })
			-- Nothing kills this one, so the gun runs dry.
			for i = 1, 160 do
				target.health = 1
				if i == 100 then
					target.position = Vector3.new(0, 0, -20)
				end
				a:run(1)
			end
			if e.order.state == "cover" then
				a:run(20) -- the last round may only just have gone
			end
			local doing = e.order.state
			assert(GunState.rounds(e.state) > 0 or doing == "patrol", `{seed}: still {doing}`)
		end
	end,
	["the cordon wears coat and hood and has a light on every gun"] = function()
		local made = 0
		for seed = 1, 40 do
			local person, item, uniform = Kit.make(Kinds.get("cordon"), 0.5, arena.random(seed), function()
				made += 1
				return `c{made}`
			end)
			local grey = if uniform == "uniform_cordon_coat_gy" then "_gy" else ""
			assert(uniform == `uniform_cordon_coat{grey}`, uniform)
			assert(table.find(Worn.list(person), `hat_cordon_hood{grey}`), "coat and hood don't match")
			assert((grey ~= "") == (table.find(Worn.list(person), "pack_decon") ~= nil), "who has the tank")
			assert(#Lamps.of(item, Guns.get(item.id)) > 0, `{item.id} without a light`)
		end
	end,
	["in the black night nobody without a light is seen from far off"] = function()
		local Senses = harness.shared("Ai/Senses")
		local function sees(eyes: any, far: number, light: number): boolean
			local seen = { position = Vector3.new(0, 0, -far), speed = 16, crouched = false, light = light }
			return Senses.notice(eyes, Vector3.zero, -Vector3.zAxis, seen) > 0
		end
		for id, kind in Kinds.all do
			assert(not sees(kind.eyes, 55, 0.02), `{id} sees somebody who is dark from 55 studs`)
			assert(sees(kind.eyes, 100, 0.75), `{id} misses somebody with a lamp at 100 studs`)
		end
	end,
	["both hands reach every gun, aimed, carried and reloading"] = function()
		local body = {
			leftShoulder = Vector3.new(-1, 0.56, 0),
			rightShoulder = Vector3.new(1, 0.56, 0),
			arm = 1.77,
		}
		for _, real in Guns.list do
			local gun = Size.gun(real)
			for _, how in { "aimed", "low", "reload" } do
				for _, pitch in { -0.9, 0, 0.9 } do
					local frame = CarryPose.gun(gun.rig, body, pitch, how)
					local left = frame * CarryPose.support(gun.rig, body, frame, how)
					local right = frame * CarryPose.trigger(gun.rig, how)
					local far =
						math.max((left - body.leftShoulder).Magnitude, (right - body.rightShoulder).Magnitude)
					assert(far <= body.arm, `{gun.id} {how}: {far} studs away`)
				end
			end
			-- Squatting, the gun lies level over the knees and not with its muzzle in the ground.
			for _, squat in { 0.5, 1 } do
				local frame = CarryPose.gun(gun.rig, body, 0, "low", false, nil, squat)
				local left = frame * CarryPose.support(gun.rig, body, frame, "low")
				local right = frame * CarryPose.trigger(gun.rig, "low")
				local far =
					math.max((left - body.leftShoulder).Magnitude, (right - body.rightShoulder).Magnitude)
				assert(far <= body.arm, `{gun.id} squatting: {far} studs away`)
			end
			local stands = CarryPose.gun(gun.rig, body, 0, "low")
			local squats = CarryPose.gun(gun.rig, body, 0, "low", false, nil, 1)
			local muzzle = Vector3.new(0, 0, gun.rig.min.Z)
			assert((squats * muzzle).Y > (stands * muzzle).Y + 0.5, `{gun.id}: muzzle in the ground`)
			-- Chest and gun together point exactly where the soldier looks.
			for _, pitch in { -0.6, 0, 0.6 } do
				local frame = CarryPose.waist(pitch, 0, false, CarryPose.turned(gun.rig, 1))
					* CarryPose.gun(gun.rig, body, pitch, "aimed")
				harness.near(math.asin(frame.LookVector.Y), pitch, 1e-3)
				harness.near(frame.LookVector.X, 0, 1e-3)
			end
		end
	end,
	["lying down and leaning, the gun still points where they look and both hands reach"] = function()
		local body = {
			leftShoulder = Vector3.new(-1, 0.56, 0),
			rightShoulder = Vector3.new(1, 0.56, 0),
			arm = 1.77,
		}
		for _, real in Guns.list do
			local gun = Size.gun(real)
			for _, pitch in { -0.2, 0, 0.5 } do
				local frame = CarryPose.gun(gun.rig, body, pitch, "aimed", true)
				local left = frame * CarryPose.support(gun.rig, body, frame, "aimed")
				local right = frame * CarryPose.trigger(gun.rig, "aimed")
				assert((left - body.leftShoulder).Magnitude <= body.arm, `{gun.id}: left hand`)
				assert((right - body.rightShoulder).Magnitude <= body.arm, `{gun.id}: right hand`)
				local hips = CarryPose.hips(3)
				local chest = hips * CarryPose.waist(pitch, 0, true) * CFrame.new(0, 1, 0)
				harness.near(math.asin((chest * frame).LookVector.Y), pitch, 1e-3)
				local height = 3 + (chest * frame).Position.Y
				assert(height > 0.4 and height < 2.2, `gun {height} studs up`)
			end
			for _, lean in { -0.35, 0.35 } do
				local frame = CarryPose.waist(0, lean, false, CarryPose.turned(gun.rig, 1))
					* CarryPose.gun(gun.rig, body, 0, "aimed")
				harness.near(frame.LookVector.Y, 0, 1e-3)
				assert((frame.UpVector.X > 0) == (lean > 0), "leans the wrong way")
			end
		end
	end,
	["crouched legs lower the hips by the right amount with flat feet"] = function()
		for _, drop in { 0, 0.4, 1, 1.5 } do
			local hip, knee, ankle = CarryPose.crouch(0.82, 0.93, drop)
			harness.near(0.82 * math.cos(hip) + 0.93 * math.cos(hip + knee), 1.75 - drop, 1e-3)
			harness.near(hip + knee + ankle, 0, 1e-6)
		end
	end,
	["a grenade goes off where it was meant to, or isn't thrown"] = function()
		local a = arena.new({}, 1, 600)
		local function open(): boolean
			return true
		end
		for _, id in { "grenade_frag", "grenade_flash" } do
			for _, distance in { 45, 60, 80, 95 } do
				local kind, target = Grenades.get(id), Vector3.new(0, 0, -distance)
				local plan = Throws.plan(kind, EYE, target, open)
				assert(plan, `{id} at {distance} studs`)
				local flight = Flight.new(EYE, plan.velocity)
				Flight.step(flight, kind.fuse, function(from: any, move: any): any
					return if from.Y + move.Y < 0
						then { Position = from - move * (from.Y / move.Y), Normal = Vector3.yAxis }
						else nil
				end)
				local off = (flight.position - target).Magnitude
				assert(off < (if id == "grenade_frag" then 10 else 25), `{id} lands {off} studs off`)
			end
		end
		local frag = Grenades.get("grenade_frag")
		assert(Throws.plan(frag, EYE, Vector3.new(0, 0, -300), open) == nil, "nobody throws that far")
		local roof = { x0 = -50, x1 = 50, z0 = -40, z1 = -20, height = 40 }
		a.boxes = { roof }
		assert(Throws.plan(frag, EYE, Vector3.new(0, 0, -48), function(from, to)
			return a:clear(from, to)
		end) == nil, "straight through a house")
	end,
	["no throw that would do is left out beforehand"] = function()
		local function open(): boolean
			return true
		end
		local function floor(from: any, move: any): any
			return if move.Y < 0
					and from.Y >= 0
					and from.Y + move.Y <= 0
				then { Position = from - move * (from.Y / move.Y), Normal = Vector3.yAxis }
				else nil
		end
		for _, id in { "grenade_frag", "grenade_flash" } do
			local kind = Grenades.get(id)
			for distance = 5, 125, 10 do
				local from, target = Vector3.new(0, 4.6 + distance % 3 * 4, 0), Vector3.new(0, 0, -distance)
				-- All of them, flown to the end: how far off, and a frag that leaves no
				-- time to run counts as further.
				local speeds = { Grenades.THROW }
				for _, hard in { { Grenades.TOSS, 32 }, { 32, 48 }, { 40, 69 }, { 50, 104 } } do
					if #speeds < 3 and hard[2] >= distance then
						table.insert(speeds, hard[1])
					end
				end
				local best, least = math.huge, math.huge
				for _, speed in speeds do
					for degrees = -10, 78, 4 do
						local angle = math.rad(degrees)
						local way = Vector3.new(0, math.sin(angle), -math.cos(angle))
						local flight = Flight.new(from, Grenades.velocity(way, speed <= 32).Unit * speed)
						local time, landed = 0, kind.fuse
						while time < kind.fuse - 1e-6 do
							local step = math.min(0.15, kind.fuse - time)
							time += step
							Flight.step(flight, step, floor)
							landed = if flight.bounces > 0 then math.min(landed, time) else landed
						end
						local off = (flight.position - target).Magnitude
						local late = if kind.kind == "frag"
							then math.max(0, 1.6 - (kind.fuse - landed))
							else 0
						least = math.min(least, off)
						if off <= (if kind.kind == "frag" then 9 else 24) and off + late * 8 < best then
							best = off + late * 8
						end
					end
				end
				local plan = Throws.plan(kind, from, target, open)
				if plan then
					local off = (plan.bang - target).Magnitude
					assert(off <= best + 0.7, `{id}, {distance} studs: {off} beside it, {best} is possible`)
				else
					assert(least > 8, `{id} could get within {least} studs of {distance}`)
				end
			end
		end
	end,
	["they run from a live grenade they see"] = function()
		for seed = 1, 6 do
			local a = arena.new({}, seed, 400)
			local e = a:add({ side = "a", at = Vector3.zero, look = AHEAD })
			local other = a:add({ side = "b", at = Vector3.new(0, 0, 190), brain = false })
			other.alive = false
			a:throw(other, "grenade_frag", Vector3.new(0, 3, -12), Vector3.new(0, 0, 4))
			a:run(3.9)
			assert(e.position.Magnitude > 28, `only {e.position.Magnitude} studs away`)
			assert((e.states.dodge or 0) > 2)
			a:run(8)
			assert(e.order.state ~= "dodge", "it never stops running")
		end
	end,
	["a flash blinds them and smoke hides people"] = function()
		local a = arena.new({}, 2, 400)
		local e = a:add({ side = "a", at = Vector3.zero, look = AHEAD })
		local other = a:add({ side = "b", at = Vector3.new(0, 0, 60), brain = false })
		a:throw(other, "grenade_flash", Vector3.new(0, 4, -25), Vector3.zero)
		a:run(2.5)
		assert(e.order.state == "blind" and e.blindTill > a.now + 2)
		a:run(8)
		assert(e.order.state ~= "blind")

		local fog = arena.new({}, 2, 400)
		local eye = fog:add({ side = "a", at = Vector3.zero, look = AHEAD })
		local hidden = fog:add({ side = "b", at = Vector3.new(0, 0, -70), brain = false })
		hidden.alive = false
		fog:throw(hidden, "grenade_smoke", Vector3.new(0, 1, -35), Vector3.zero)
		fog:run(7)
		hidden.alive = true
		fog:run(6)
		assert(eye.shots == 0 and next(eye.mind.memory.contacts) == nil, "it sees through smoke")
	end,
	["badly hurt, some give up or run, and never shoot while they do"] = function()
		local drifter = Kinds.get("drifter")
		local usual = drifter.breaks
		local function hurt(distance: number, breaks: number, shotAgain: boolean?): (any, any, { string })
			drifter.breaks = breaks
			local a = arena.new({ box(30, 30, 20, 4), box(-40, -60, 4, 20) }, 6, 900)
			local e = a:add({ side = "a", at = Vector3.zero, look = Vector3.new(0, 0, -1) })
			local foe = a:add({ side = "b", at = Vector3.new(0, 0, -distance), brain = false })
			e.gun = table.clone(e.gun)
			local said, before, shots = {}, "", 0
			local furthest = 0
			local function run(seconds: number)
				for _ = 1, seconds * 5 do
					a:run(0.2)
					foe.health = 1
					local now = e.order.state
					if (now == "yield" or now == "flee") and now == before then
						assert(e.shots == shots, "it shot at them")
					end
					before, shots = now, e.shots
					furthest = math.max(furthest, (e.position - foe.position).Magnitude)
					if e.order.say then
						table.insert(said, e.order.say)
					end
				end
			end
			run(1)
			e.health = 0.2
			run(3)
			if shotAgain then
				Mind.hurt(e.mind, a:world(e), foe, foe.position, e.position)
			end
			run(1)
			local state = e.order.state
			run(40)
			drifter.breaks = usual
			assert(breaks == 0 or furthest > 100, "it stayed")
			return e, state, said
		end
		local near, state, said = hurt(20, 1)
		assert(
			state == "yield" and string.find(table.concat(said, " "), "surrender flee"),
			table.concat(said, " ")
		)
		assert(near.order.state ~= "flee" and near.order.state ~= "yield", `still {near.order.state}`)
		_, state, said = hurt(20, 1, true)
		assert(
			state == "flee" and string.find(table.concat(said, " "), "surrender flee"),
			"hands up while being shot"
		)
		_, state, said = hurt(120, 1)
		assert(state == "flee" and table.find(said, "flee") and not table.find(said, "surrender"), state)
		near, state = hurt(20, 0)
		assert(near.states.yield == nil and near.states.flee == nil)
		for _, kind in { "guard", "foreman" } do
			assert(Kinds.get(kind).breaks == 0)
		end
	end,
	["they use every sort of grenade, and hardly ever on themselves"] = function()
		local thrown, own, blasted, open = {}, 0, 0, 0
		for seed = 1, 10 do
			local a =
				battle(seed + 40, { frag = "grenade_frag", flash = "grenade_flash", smoke = "grenade_smoke" })
			a:run(420, function()
				return a:left("a") == 0 or a:left("b") == 0
			end)
			open += if a:left("a") > 0 and a:left("b") > 0 then 1 else 0
			own += a.own or 0
			blasted += a.blasted or 0
			for sort, count in a.thrown do
				thrown[sort] = (thrown[sort] or 0) + count
			end
		end
		local told =
			`frag {thrown.frag}, flash {thrown.flash}, smoke {thrown.smoke}, own {own}, hit {blasted}`
		assert(open <= 1, `{open} fights never ended`)
		assert((thrown.frag or 0) >= 4 and (thrown.flash or 0) >= 1 and (thrown.smoke or 0) >= 1, told)
		assert(own <= blasted / 2, told)
	end,
}
