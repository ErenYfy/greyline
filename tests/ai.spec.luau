--!strict
-- The enemies' senses, aim and decisions, up to whole fights in a made-up yard.
local arena = require("./arena")
local harness = require("./harness")
local CarryPose = harness.shared("View/CarryPose")
local Cover = harness.shared("Ai/Cover")
local GunLoad = harness.shared("Inventory/GunLoad")
local Guns = harness.shared("Guns")
local Inventory = harness.shared("Inventory")
local Kinds = harness.shared("Ai/Kinds")
local Kit = harness.shared("Ai/Kit")
local Memory = harness.shared("Ai/Memory")
local Routes = harness.shared("Ai/Routes")
local Senses = harness.shared("Ai/Senses")
local Waves = harness.shared("Ai/Waves")
local Vector3 = harness.Vector3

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
local function battle(seed: number): any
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
		assert(Senses.steps(18, false) > Senses.steps(11, false))
		assert(Senses.steps(11, false) > Senses.steps(6, true))
		assert(Senses.doubt(0.1, 300) > Senses.doubt(0.9, 20))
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
					assert(map.clear(spot.peek + Cover.EYE, threat), "nothing to see from there")
				end
			end
		end
		assert(found >= 4, `{found} spots`)
		local open = arena.new({}, 1, 260)
		local none = open:world(open:add({ side = "a", at = Vector3.zero }))
		assert(Cover.find(none, Vector3.zero, Vector3.new(0, 4.6, -80), 38, false, 0, nil) == nil)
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
	["waves grow with players but never past the limit"] = function()
		assert(Waves.size(1, 8, 0) > Waves.size(1, 1, 0))
		assert(Waves.size(1, 16, 0) <= Waves.MOST and Waves.size(3, 16, Waves.MOST) == 0)
		local random = arena.random(3)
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
		for _, kind in Kinds.all do
			for seed = 1, 25 do
				local person, gun = Kit.make(kind, seed / 25, arena.random(seed), newUid)
				assert(person.parts.primary == gun)
				local state = GunLoad.state(Guns.get("ar556_sentry"), person, gun, nil)
				assert(state.chambered and state.mag > 10)
				assert(#Inventory.repair(Inventory.copy(person)) == 0, "something didn't fit")
				gun.parts.magazine.rounds = {}
				Kit.refill(gun)
				assert(#gun.parts.magazine.rounds == 30)
			end
		end
	end,
	["both hands reach every gun, aimed, carried and reloading"] = function()
		local body = {
			leftShoulder = Vector3.new(-1, 0.56, 0),
			rightShoulder = Vector3.new(1, 0.56, 0),
			arm = 1.77,
		}
		for _, gun in Guns.list do
			for _, how in { "aimed", "low", "reload" } do
				for _, pitch in { -0.9, 0, 0.9 } do
					local frame = CarryPose.gun(gun.rig, body, pitch, how)
					local left = frame * CarryPose.support(gun.rig, body, frame, how)
					local right = frame * CarryPose.trigger(gun.rig)
					local far =
						math.max((left - body.leftShoulder).Magnitude, (right - body.rightShoulder).Magnitude)
					assert(far <= body.arm, `{gun.id} {how}: {far} studs away`)
				end
			end
			-- Chest and gun together point exactly where the soldier looks.
			for _, pitch in { -0.6, 0, 0.6 } do
				local frame = CarryPose.waist(pitch) * CarryPose.gun(gun.rig, body, pitch, "aimed")
				harness.near(math.asin(frame.LookVector.Y), pitch, 1e-3)
				harness.near(frame.LookVector.X, 0, 1e-3)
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
}
