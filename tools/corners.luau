--!native
--!optimize 2
-- A corner, two players: one waits with the gun on it, the other comes round.
-- Who dies, how long after the first shot, and could they do anything?
--   lune run tools/corners [trials]
--
-- Both are people: they need time to see, more for what they don't expect, the
-- first shot is hurried, sights swim, and a hit knocks their gun about exactly as
-- in the game (View/Struck). Times to react are from studies of people, not from us.
local process = require("@lune/process")
local harness = require("../tests/harness")
local Items, Guns, Ball = harness.shared("Items"), harness.shared("Guns"), harness.shared("Guns/Ballistics")
local Armor, Body = harness.shared("Health/Armor"), harness.shared("Health/Body")
local Recoil, Struck = harness.shared("View/Recoil"), harness.shared("View/Struck")
local Vector3 = harness.Vector3
local Movement = harness.shared("Movement")

local TRIALS = tonumber(process.args[1]) or 600
local PART = tonumber(process.args[2]) -- 1 to 3: only that part, to run them side by side
local STUN = process.args[3] ~= "calm" -- "calm": as if hits didn't knock the gun about
local STEP = 0.01
local LIMIT = 8
local STUDS = 3.57
local WIRE = 0.16 -- seconds later than whoever moves is seen: the way there and back, and the drawing
local SIGHT, SPREADS = 0.3, 0.08 -- seconds to react to what one waits for
local SURPRISE, LOST = 0.62, 0.2 -- to find somebody who stands still and isn't expected
local SHOT = 0.32 -- to understand where a shot came from that close
local OUT = 0.22 -- seconds the gun needs after a run
local TURNS = 0.45 -- seconds to stop and be on the way back

local random = math.random
local function gauss(): number
	return math.sqrt(-2 * math.log(1 - random())) * math.cos(2 * math.pi * random())
end

local KITS = {
	none = {},
	cheap = { "vest_soft", "helmet_steelpot" },
	middle = { "armor_pi4", "helmet_ashby_cs" },
	good = { "armor_pi5s", "helmet_kordava_k63", "hp_k63_visor" },
	best = { "armor_rampart", "helmet_anvil", "hp_anvil_visor" },
}

-- From the front; `lean`: only the head, a shoulder and the gun are out.
local function zone(x: number, y: number, lean: boolean): (string?, string?)
	local wide = math.abs(x)
	if lean and (x < -0.3 or y < 2.4) then
		return nil, nil
	end
	if y > 4 and y < 5.2 and wide < 0.6 then
		return "head", if y > 4.9 then "top" elseif y > 4.45 then "face" else "jaw"
	elseif y >= 2 and y <= 4 then
		if wide < 1 then
			return if y > 2.4 then "thorax" else "stomach", "front"
		elseif wide < 2 then
			return if x > 0 then "leftArm" else "rightArm", nil
		end
	elseif y >= 0 and y < 2 and wide < 1 then
		return if x > 0 then "leftLeg" else "rightLeg", nil
	end
	return nil, nil
end

local known: { [string]: any } = {}
local function kicksOf(g: any): any
	local kicks = known[g.id]
	if kicks == nil then
		kicks = {}
		for n = 1, 40 do
			local kick = Recoil.shot(g.recoil, n, 1, "stand")
			kicks[n] = { math.deg(kick.climb), math.deg(kick.side) }
		end
		known[g.id] = kicks
	end
	return kicks
end

local function person(gun: string, ammo: string, kit: string): any
	local pieces = {}
	for _, id in KITS[kit] do
		table.insert(pieces, { armor = Items.get(id).armor, item = {} })
	end
	local g = Guns.get(gun)
	local skill = math.exp(gauss() * 0.3) -- how good they are at all of it
	return {
		skill = skill,
		stepped = 0,
		look = Vector3.zero,
		gun = g,
		ammo = Items.get(ammo).ammo,
		pieces = pieces,
		body = Body.new(),
		struck = Struck.new(),
		kicks = kicksOf(g),
		ready = math.huge, -- when the gun is up and they have understood
		next = 0,
		burst = 0,
		up = 0,
		side = 0,
		handX = gauss(),
		handY = gauss(),
		dodge = gauss(),
		bob = gauss(),
		hurry = 1, -- how hurried the first shot is
		moves = 0, -- studs per second
		lean = false,
		hidden = false,
		shots = 0,
		hits = 0,
	}
end

local function settle(me: any, now: number)
	if STUN then
		me.look = Struck.step(me.struck, now - me.stepped).look
	end
	me.stepped = now
end

local function shoot(me: any, you: any, away: number, now: number)
	local gun, ammo = me.gun, me.ammo
	local least = 60 / gun.rpm
	local auto = table.find(gun.modes, "auto") ~= nil
	local gap = if auto
		then (if away <= 40 then least elseif away <= 70 then 0.13 else 0.2)
		else math.max(least, 0.18)
	local share = Ball.speedAt(gun, ammo.speed, away / STUDS)
	local round = {
		damage = Ball.damage(ammo.damage, share),
		penetration = ammo.penetration * share,
		armorDamage = ammo.armorDamage,
	}
	local keeps = math.exp(-gap / 0.35)
	local fresh = math.sqrt(1 - keeps * keeps)
	me.handX, me.handY = keeps * me.handX + fresh * gauss(), keeps * me.handY + fresh * gauss()
	me.dodge, me.bob = keeps * me.dodge + fresh * gauss(), keeps * me.bob + fresh * gauss()
	me.hurryX, me.hurryY = me.hurryX or gauss() * 1.8, me.hurryY or gauss() * 1.2
	local calm = me.hurry * math.exp(-(now - me.ready) / (0.35 * me.skill))
	local follows = (0.35 + 0.05 * you.moves) * me.skill
	local aim = if me.aims then me.aims elseif you.lean then 3.9 else 3.3
	local middle = if you.lean then 0.35 else 0
	-- What being hit does to the barrel.
	settle(me, now)
	local look = me.look
	local _, _, _, _, _, r02, _, _, r12 = Struck.arms(me.struck, 1):GetComponents()
	local offSide = math.deg(-look.Y - math.asin(math.clamp(r02, -1, 1)))
	local offUp = math.deg(look.X - math.asin(math.clamp(r12, -1, 1)))
	local offX = middle + me.hurryX * calm + me.dodge * follows
	local offY = me.hurryY * calm + me.bob * follows * 0.6
	local shake = 0.45 * me.skill * Body.effects(me.body).shake
	me.burst += 1
	me.shots += 1
	for _ = 1, ammo.pellets or 1 do
		local around, wide = random() * 2 * math.pi, (gun.spread + (ammo.scatter or 0)) * math.sqrt(random())
		local x = offX
			+ math.tan(math.rad(me.side + offSide + me.handX * shake + wide * math.cos(around))) * away
		local y = aim
			+ offY
			+ math.tan(math.rad(me.up + offUp + me.handY * shake + wide * math.sin(around))) * away
		local at, area = zone(x, y, you.lean)
		if at and not you.hidden then
			local result = Armor.resolve(round, at, area, you.pieces, random)
			Body.hurt(you.body, at, result.wound, random)
			settle(you, now)
			Struck.hit(you.struck, {
				damage = result.wound.damage,
				zone = at,
				stopped = result.stopped,
				up = gauss() * 0.5,
				left = gauss() * 0.5,
			}, 1)
			me.hits += 1
			me.firstHit = me.firstHit or now
		end
	end
	local kick = me.kicks[math.min(me.burst, #me.kicks)]
	local fade = math.exp(-gap / 0.18)
	me.up, me.side = (me.up + kick[1] * 0.8) * fade, (me.side + kick[2] * 0.8) * fade
	me.next = now + gap
	me.first = me.first or now
end

-- Returns both after it is over. `a` waits, `b` comes.
local function fight(a: any, b: any, away: number, how: any): (any, any, number)
	local now = 0
	-- Zero is when b is drawn on their own screen past the corner; a sees them later.
	a.ready = (how.waits or WIRE) + math.max(0.18, SIGHT * a.skill + gauss() * SPREADS)
	a.hurry = how.hurry or 0.5
	local run = how.speed > Movement.WALK
	local sees = math.max(
		0.25,
		(if how.expects then SIGHT + gauss() * SPREADS else SURPRISE + gauss() * LOST) * b.skill
	)
	local gun = if how.up then 0 else b.gun.aimTime + (if run then OUT else 0)
	b.hurry = if how.expects then 0.6 else 1
	b.ready = sees + gun
	b.moves, b.lean = how.speed, how.lean == true
	a.lean = how.both == true
	local friend = how.friend
	if friend then
		friend.ready = a.ready + 0.25 * random()
		friend.hurry = a.hurry
	end
	local warned, turned = false, false
	while now < LIMIT do
		now += STEP
		if a.first and not warned then
			warned = true
			b.ready = math.min(b.ready, a.first + math.max(0.18, SHOT + gauss() * SPREADS) + gun)
			if how.back then
				-- Back where they came from: as far as they had got, from a standing start.
				local knows = math.min(sees, a.first + SHOT)
				local far = how.speed * knows
				b.away = knows + (if how.lean then Movement.LEAN_TIME else TURNS + far / 14)
			end
		end
		if b.away and now > b.away then
			b.hidden = true
			break
		end
		local pairs = { { a, b }, { b, if a.body.dead and friend then friend else a } }
		if friend then
			pairs[3] = { friend, b }
		end
		for _, pair in pairs do
			local me, you = pair[1], pair[2]
			if now >= me.ready and now >= me.next and not me.body.dead and not (me == b and how.back) then
				shoot(me, you, away, now)
			end
		end
		if a.body.dead and friend and not turned then
			turned = true
			b.ready, b.next, b.burst = now + 0.3, now + 0.3, 0 -- over to the other one
			b.hurryX, b.hurryY = nil, nil
		end
		if a.body.dead and (friend == nil or friend.body.dead) or b.body.dead then
			break
		end
	end
	return a, b, now
end

local function median(list: { number }): number
	table.sort(list)
	return list[math.ceil(#list / 2)] or 0
end

-- { dead a, dead b, b fired, b's median seconds after the first shot and the first hit }
local function many(one: any, two: any, away: number, how: any): any
	local sum = { a = 0, b = 0, fired = 0, hit = 0, shots = 0, hits = 0 }
	local shot, hit = {}, {}
	for _ = 1, TRIALS do
		local a, b, now = fight(person(table.unpack(one)), person(table.unpack(two)), away, how)
		sum.a += if a.body.dead then 1 else 0
		sum.b += if b.body.dead then 1 else 0
		sum.shots += a.shots + b.shots
		sum.hits += a.hits + b.hits
		sum.fired += if b.first then 1 else 0
		sum.hit += if b.hits > 0 then 1 else 0
		if b.body.dead then
			table.insert(shot, now - a.first)
			table.insert(hit, now - (a.firstHit or now))
		end
	end
	local function share(x: number): number
		return x / TRIALS * 100
	end
	return {
		a = share(sum.a),
		b = share(sum.b),
		fired = share(sum.fired),
		hit = share(sum.hit),
		met = sum.hits / sum.shots * 100,
		shot = median(shot),
		after = median(hit),
	}
end

local WHO = {
	{ "cheap", { "vk74k_thistle", "ammo_545_fmj", "cheap" } },
	{ "cheap, good rounds", { "vk74k_thistle", "ammo_545_ap", "cheap" } },
	{ "middle", { "ar556_sentry", "ammo_556_fmj", "middle" } },
	{ "best", { "hn20_stratus", "ammo_308_ap", "best" } },
}
local WAYS = {
	{ "runs round the corner", { speed = Movement.SPRINT } },
	{ "walks, gun down", { speed = Movement.WALK } },
	{ "walks, gun up", { speed = Movement.WALK * Movement.AIM, up = true } },
	{ "gun up, expects somebody", { speed = Movement.WALK * Movement.AIM, up = true, expects = true } },
	{ "leans out, expects somebody", { speed = 0, up = true, expects = true, lean = true } },
	{ "the same, both half covered", { speed = 0, up = true, expects = true, lean = true, both = true } },
}

-- Hits that land where people hit somebody they aim at the chest of, until they are dead.
local SPOTS = {
	{ 0.5, "thorax", "front" },
	{ 0.66, "stomach", "front" },
	{ 0.72, "head", "face" },
	{ 0.75, "head", "top" },
	{ 0.89, "leftArm", nil },
	{ 1, "rightLeg", nil },
}
local function rounds(round: any, pieces: any, body: any): number
	for n = 1, 60 do
		local roll = random()
		for _, spot in SPOTS do
			if roll < spot[1] then
				Body.hurt(body, spot[2], Armor.resolve(round, spot[2], spot[3], pieces, random).wound, random)
				break
			end
		end
		if body.dead then
			return n
		end
	end
	return 60
end

local ROUNDS = {
	"ammo_9mm_fmj",
	"ammo_9mm_ap",
	"ammo_45_fmj",
	"ammo_46_fmj",
	"ammo_545_fmj",
	"ammo_545_ap",
	"ammo_556_fmj",
	"ammo_556_ap",
	"ammo_762x39_fmj",
	"ammo_762x39_ap",
	"ammo_308_fmj",
	"ammo_308_ap",
	"ammo_12_buck",
}
local NAMES = { "none", "cheap", "middle", "good", "best" }
if PART == 4 then
	print("hits until they are dead, median and nine in ten (only hits count, aimed at the chest)")
	print(string.format("%-18s", "") .. table.concat(NAMES, "       "))
	for _, id in ROUNDS do
		local line = string.format("%-18s", id)
		for _, kit in NAMES do
			local all = {}
			for n = 1, TRIALS do
				local him = person("ar556_sentry", "ammo_556_fmj", kit)
				all[n] = rounds(Items.get(id).ammo, him.pieces, him.body)
			end
			table.sort(all)
			line ..= string.format("%2d %2d      ", all[math.ceil(TRIALS / 2)], all[math.ceil(TRIALS * 0.9)])
		end
		print(line)
	end
end
-- What somebody poor can still do against the best kit: where they aim, and two of them.
if PART == 5 then
	local POOR = {
		{ "5.45 plain", "vk74k_thistle", "ammo_545_fmj" },
		{ "5.45 hollow", "vk74k_thistle", "ammo_545_hp" },
		{ "5.45 piercing", "vk74k_thistle", "ammo_545_ap" },
		{ "9 mm plain", "bh9_cicada", "ammo_9mm_fmj" },
		{ "buckshot", "vs12_brute", "ammo_12_buck" },
	}
	print(
		"of 100, the best kit dies walking into somebody cheap who waits: chest / head / legs, and two who wait, legs"
	)
	for _, away in { 15, 30, 60 } do
		for _, poor in POOR do
			local line = string.format("  %2d studs %-14s", away, poor[1])
			for _, way in { { 3.3, 1 }, { 4.55, 1 }, { 1.1, 1 }, { 1.1, 2 } } do
				local dead = 0
				for _ = 1, TRIALS do
					local b = person("hn20_stratus", "ammo_308_ap", "best")
					local friends = {}
					for n = 1, way[2] do
						local a = person(poor[2], poor[3], "cheap")
						a.aims = way[1]
						friends[n] = a
					end
					fight(friends[1], b, away, { speed = Movement.WALK, friend = friends[2] })
					dead += if b.body.dead then 1 else 0
				end
				line ..= string.format(" %3.0f", dead / TRIALS * 100)
			end
			print(line)
		end
	end
end

-- One alone walks into two friends who wait.
if PART == 6 then
	print("of 100, the same kit on all three: who comes dies / takes at least one of the two with them")
	for _, away in { 15, 30, 60 } do
		for _, way in { WAYS[2], WAYS[#WAYS] } do
			local line = string.format("  %2d studs %-30s", away, way[1])
			for _, who in WHO do
				local dead, took = 0, 0
				for _ = 1, TRIALS do
					local a, friend = person(table.unpack(who[2])), person(table.unpack(who[2]))
					local b = person(table.unpack(who[2]))
					local how = table.clone(way[2])
					how.friend = friend
					fight(a, b, away, how)
					dead += if b.body.dead then 1 else 0
					took += if a.body.dead or friend.body.dead then 1 else 0
				end
				line ..= string.format("| %s %3.0f /%3.0f ", who[1], dead / TRIALS * 100, took / TRIALS * 100)
			end
			print(line)
		end
	end
end

math.randomseed(7)
if PART == nil or PART == 1 then
	print(
		"The same kit on both sides: of 100, who comes dies / who waits dies; who comes shot at all; seconds from the first shot to death"
	)
	for _, away in { 15, 30, 60 } do
		print(`\n{away} studs`)
		for _, way in WAYS do
			local line = string.format("  %-30s", way[1])
			for _, who in WHO do
				local r = many(who[2], who[2], away, way[2])
				line ..= string.format(
					"| %-6s %3.0f /%3.0f  %3.0f  %.2f %2.0f%%",
					string.sub(who[1], 1, 6),
					r.b,
					r.a,
					r.fired,
					r.shot,
					r.met
				)
			end
			print(line)
		end
	end
end
if PART == nil or PART == 2 then
	print("\nGoing back behind the corner at the first shot: of 100, dead before they are there")
	for _, away in { 15, 30, 60 } do
		local line = string.format("  %d studs ", away)
		for _, way in { WAYS[1], WAYS[2], WAYS[3], WAYS[5] } do
			local how = table.clone(way[2])
			how.back = true
			line ..= `| {way[1]}:`
			for _, who in WHO do
				line ..= string.format(" %.0f", many(who[2], who[2], away, how).b)
			end
		end
		print(line)
	end
end
if PART == nil or PART == 3 then
	print("\nWho waits against who comes walking with the gun down, 30 studs: of 100, who comes wins")
	for _, a in WHO do
		local line = string.format("  waits: %-20s", a[1])
		for _, b in WHO do
			line ..= string.format("%s %3.0f   ", b[1], many(a[2], b[2], 30, WAYS[2][2]).a)
		end
		print(line)
	end
end
