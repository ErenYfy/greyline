--!strict
-- Two players against each other over a slow connection, on the real server code:
-- does a clean shot count, how long does somebody die behind cover, and who wins
-- when both shoot at once.
--   lune run tools/versus [shots] [now|then] [clean|wall|burst|duel]     "now" shoots at where bodies stand now, as it was before
--
-- What Roblox does in between is put in here: places are sent 20 times a second
-- and drawn a little late, lost ones are missed, messages are sent again.
local process = require("@lune/process")
local harness = require("../tests/harness")
local Server = require("../tests/server")
local instances = require("../tests/instances")
local Body = harness.shared("Health/Body")
local Guns, Items = harness.shared("Guns"), harness.shared("Items")
local Vector3, CFrame = harness.Vector3, harness.CFrame

local SHOTS = tonumber(process.args[1]) or 200
local NOW = process.args[2] == "now"
local ONLY = process.args[3]
local SEND = 1 / 20
local LATE_UP, LATE_DOWN = 0.05, 0.1 -- seconds a place is drawn late, on top of the way
local SPEED = 3000 -- roughly, for how far to aim ahead
local HIP, CHEST, HEAD = 3, Vector3.new(0, 0.2, 0), Vector3.new(0, 1.6, 0)

local random = math.random

-- One way over the network for something that is sent all the time.
local function stream(delay: number, loss: number, late: number): any
	local sent, last = {} :: { any }, -1
	local self = {}
	function self.put(now: number, value: any)
		if now - last < SEND then
			return
		end
		last = now
		if random() >= loss then
			table.insert(sent, { at = now, here = now + delay * (0.9 + 0.3 * random()), value = value })
		end
		if #sent > 40 then
			table.remove(sent, 1)
		end
	end
	function self.get(now: number): any
		local want = now - delay - late
		local before, after = nil, nil
		for _, one in sent do
			if one.here <= now then
				if one.at <= want then
					before = one
				elseif after == nil then
					after = one
				end
			end
		end
		if before and after then
			return before.value:Lerp(after.value, (want - before.at) / (after.at - before.at))
		end
		return (before or after or { value = nil }).value
	end
	return self
end

-- And for a message that has to arrive.
local function message(delay: number, loss: number): number
	local time = delay * (0.9 + 0.3 * random())
	while random() < loss do
		time += delay * 2 + 0.05
	end
	return time
end

local function through(boxes: { any }, from: any, move: any): any
	local best: any = nil
	for _, box in boxes do
		local t = 0
		local out = 1
		for _, axis in { "X", "Y", "Z" } do
			local a, w = from[axis], move[axis]
			if math.abs(w) < 1e-9 then
				if a < box.low[axis] or a > box.high[axis] then
					out = -1
				end
			else
				local one, other = (box.low[axis] - a) / w, (box.high[axis] - a) / w
				t, out = math.max(t, math.min(one, other)), math.min(out, math.max(one, other))
			end
		end
		if t <= out and (best == nil or t < best) then
			best = t
		end
	end
	return best
end

type Scene = {
	away: number,
	move: (t: number) -> any, -- where the target really is, from its place
	wall: any?,
	head: boolean?,
	both: boolean?,
}

-- Runs `shots` shots of A at B. `ping` is there and back, in seconds.
local function play(scene: Scene, pingA: number, pingB: number, loss: number): any
	local world = Server.new()
	world.dice = random
	world.boot({ Range = { build = function() end, hit = function() end } })
	local boxes = { { low = Vector3.new(-2000, -5, -2000), high = Vector3.new(2000, 0, 2000) } }
	if scene.wall then
		table.insert(boxes, scene.wall)
	end
	world.wall = function(from: any, move: any): any
		local t = through(boxes, from, move)
		return if t
			then { Position = from + move * t, Normal = Vector3.yAxis, Distance = move.Magnitude * t }
			else nil
	end
	local home = Vector3.new(0, HIP, -scene.away)
	local a, b = world.join(1, Vector3.new(0, HIP, 0)), world.join(2, home)
	a.ping, b.ping = pingA, pingB
	world.pass(1)
	local health, guns = world.load("Health"), world.load("GunServer")
	local inventory, rewind = world.load("InventoryServer"), world.load("Rewind")
	if NOW then
		rewind.back = function()
			return 0
		end
	end
	local up, down = stream(pingB / 2, loss, LATE_UP), stream(pingA / 2, loss, LATE_DOWN)
	local origin = world.now
	local result = { shots = 0, hits = 0, late = {} :: { number }, a = 0, b = 0, trade = 0, none = 0 }
	local function ready(player: any)
		local person = inventory.person(player)
		local gun = person.parts.primary
		local magazine = gun.parts.magazine
		local round = gun.chamber or magazine.rounds[1]
		gun.chamber, gun.durability = round, 100
		for i = 1, 20 do
			magazine.rounds[i] = round
		end
		person.parts.armor, person.parts.helmet, person.parts.rig = nil, nil, person.parts.rig
		guns.refresh(player)
		health.setBody(player.Character, Body.new())
	end
	local fired: { [any]: number } = {}
	guns.onHit(function(hit: any)
		local owner = hit.result.Instance.Parent
		if hit.by == a.Character and b.Character and owner == b.Character then
			result.hits += 1
			local seen = world.now + pingB / 2
			local x = scene.move(seen - origin).X
			if scene.wall and x > scene.wall.low.X + 1 then
				table.insert(result.late, x - scene.wall.low.X - 1)
			end
		end
	end)
	local function step(dt: number)
		local t = world.now - origin
		local real = home + scene.move(t)
		up.put(world.now, real)
		local place = up.get(world.now)
		if place and b.Character and health.alive(b.Character) then
			local root = b.Character:FindFirstChild("HumanoidRootPart")
			root.AssemblyLinearVelocity = (place - root.Position) / dt
			instances.move(b.Character, CFrame.new(place) * root.CFrame.Rotation)
			down.put(world.now, place)
		end
	end
	world.physics = step
	world.pass(1)
	local queue: { any } = {}
	local spot = if scene.head then HEAD else CHEST
	local was = nil
	local nextShot, early = world.now + 0.3, 5
	while result.shots < SHOTS do
		world.pass(1 / 60)
		local drawn = down.get(world.now)
		local muzzle = Vector3.new(0, HIP + 1.6, -1.5)
		if drawn and was and world.now >= nextShot then
			local aim = drawn + spot
			local clear = through(boxes, muzzle, aim - muzzle) == nil
			-- With a wall they shoot in the last half second before he is behind it.
			local due = scene.wall == nil or (drawn.X > scene.wall.low.X - early and drawn.X > was.X)
			if clear and due then
				ready(a)
				ready(b)
				local time = (aim - muzzle).Magnitude / SPEED
				local lead = aim + (drawn - was) * 60 * time + Vector3.new(0, 17 * time * time, 0)
				local direction = (lead - muzzle).Unit
				table.insert(queue, {
					at = world.now + message(pingA / 2, loss),
					args = { muzzle, direction, b.Character, drawn },
				})
				result.shots += 1
				nextShot, early = world.now + 0.8 + random() * 0.5, random() * 9
			end
		end
		was = drawn
		for i = #queue, 1, -1 do
			if queue[i].at <= world.now then
				world.ask(a, "GunFire", table.unpack(table.remove(queue, i).args))
			end
		end
	end
	world.pass(0.5)
	return result
end

-- Both stand still and shoot at the other's head, B `gap` seconds after A. Says
-- who is dead: "a", "b", "both" or "none".
local function duel(gap: number, pingA: number, pingB: number, loss: number): string
	local world = Server.new()
	world.dice = random
	world.boot({ Range = { build = function() end, hit = function() end } })
	local a, b = world.join(1, Vector3.new(0, HIP, 0)), world.join(2, Vector3.new(0, HIP, -30))
	a.ping, b.ping = pingA, pingB
	world.pass(1)
	local health, guns = world.load("Health"), world.load("GunServer")
	if NOW then
		guns.fall = guns.take
		world.load("Rewind").back = function()
			return 0
		end
	end
	local inventory = world.load("InventoryServer")
	local models = { [a] = a.Character, [b] = b.Character }
	local dead: { [any]: number } = {}
	for _, player in { a, b } do
		local parts = inventory.person(player).parts
		parts.armor, parts.helmet, parts.primary.durability = nil, nil, 100
		guns.refresh(player)
	end
	world.pass(0.2)
	local queue = {}
	for _, who in
		{ { me = a, other = b, at = 0.2, ping = pingA }, { me = b, other = a, at = 0.2 + gap, ping = pingB } }
	do
		local from, to = Vector3.new(0, HIP + 1.6, 0), Vector3.new(0, HIP + 1.6, -30)
		if who.me == b then
			from, to = to, from
		end
		local out = (to - from).Unit
		table.insert(queue, {
			who = who,
			pressed = world.now + who.at,
			at = world.now + who.at + message(who.ping / 2, loss),
			args = { from + out * 1.5, out, models[who.other], to - Vector3.new(0, 1.6, 0) },
		})
	end
	for _ = 1, 60 do
		world.pass(1 / 60)
		for player, model in models do
			if dead[player] == nil and not health.alive(model) then
				dead[player] = world.now
			end
		end
		for i = #queue, 1, -1 do
			local shot = queue[i]
			if shot.at <= world.now then
				table.remove(queue, i)
				-- Who has heard of their own death doesn't shoot any more.
				local fell = dead[shot.who.me]
				if fell == nil or fell + shot.who.ping / 2 > shot.pressed then
					world.ask(shot.who.me, "GunFire", table.unpack(shot.args))
				end
			end
		end
	end
	return if dead[a] and dead[b] then "both" elseif dead[a] then "a" elseif dead[b] then "b" else "none"
end

-- Holds the trigger for 20 rounds. How many of them count? One lost packet holds
-- up all that come after it, and then they arrive together.
local function burst(ping: number, loss: number): number
	local world = Server.new()
	world.dice = random
	world.boot({ Range = { build = function() end, hit = function() end } })
	local a = world.join(1, Vector3.new(0, HIP, 0))
	a.ping = ping
	world.pass(1)
	local guns, inventory = world.load("GunServer"), world.load("InventoryServer")
	local gun = inventory.person(a).parts.primary
	local round = gun.chamber or gun.parts.magazine.rounds[1]
	for i = 1, 20 do
		gun.parts.magazine.rounds[i] = round
	end
	gun.chamber, gun.durability = round, 100
	guns.refresh(a)
	world.pass(0.3)
	gun = inventory.person(a).parts.primary
	local count = 0
	guns.onShot(function()
		count += 1
	end)
	local queue, last = {}, 0
	local every = 60 / Guns.get(Items.get(gun.id).gun).rpm
	for i = 1, 20 do
		-- Their screen shoots in whole frames.
		local pressed = math.ceil(i * every * 60) / 60
		last = math.max(last, pressed + message(ping / 2, loss))
		table.insert(queue, world.now + last)
	end
	local away = Vector3.new(0, 0, -1)
	for _ = 1, 240 do
		world.pass(1 / 60)
		while queue[1] and queue[1] <= world.now do
			table.remove(queue, 1)
			world.ask(a, "GunFire", Vector3.new(0, HIP + 1.6, -1.5), away)
		end
	end
	return count
end

local function run(speed: number): (number) -> any
	return function(t: number)
		-- There and back over 60 studs.
		local way = t * speed % 120
		return Vector3.new(if way < 60 then way - 30 else 90 - way, 0, 0)
	end
end

local function zigzag(t: number): any
	local way = t * 11 % 14
	return Vector3.new(if way < 7 then way - 3.5 else 10.5 - way, 0, 0)
end

-- Into cover, and out again on the same side.
local past = run(18)

local PINGS = { { 0.06, 0.06, 0.0 }, { 0.15, 0.15, 0.01 }, { 0.25, 0.25, 0.02 }, { 0.25, 0.06, 0.02 } }

local DUELS = math.max(2, SHOTS // 2)

math.randomseed(7)
if ONLY == nil or ONLY == "clean" then
	print(
		`{SHOTS} clean shots each, {if NOW then "at where bodies stand now" else "at what the shooter saw"}`
	)
	print("ping shooter/target, loss      runs 18, 30 studs   runs, 120 studs   zigzag, 30   stands, 120")
	for _, ping in PINGS do
		local out = {}
		for _, scene in
			{
				{ away = 30, move = run(18) },
				{ away = 120, move = run(18) },
				{ away = 30, move = zigzag },
				{
					away = 120,
					move = function()
						return Vector3.zero
					end,
				},
			} :: { Scene }
		do
			local r = play(scene, ping[1], ping[2], ping[3])
			table.insert(out, string.format("%3d %%", math.round(100 * r.hits / r.shots)))
		end
		print(
			string.format(
				"%3d / %3d ms, %d %%   %18s %17s %12s %13s",
				ping[1] * 1000,
				ping[2] * 1000,
				ping[3] * 100,
				table.unpack(out)
			)
		)
	end
end
if ONLY == nil or ONLY == "wall" then
	print("Runs behind a wall 40 studs away, shot in the last half second before that")
	for _, ping in PINGS do
		local r = play({
			away = 40,
			move = past,
			wall = { low = Vector3.new(0, 0, -30), high = Vector3.new(60, 12, -29) },
		}, ping[1], ping[2], ping[3])
		table.sort(r.late)
		local function share(at: number): number
			return (r.late[math.max(1, math.ceil(#r.late * at))] or 0) / 18
		end
		print(
			string.format(
				"%3d / %3d ms   hit %3d %%   felt behind the wall already %3d %% of hits, half of those %.2f s, worst %.2f s",
				ping[1] * 1000,
				ping[2] * 1000,
				math.round(100 * r.hits / r.shots),
				math.round(100 * #r.late / math.max(1, r.hits)),
				share(0.5),
				share(1)
			)
		)
	end
end
if ONLY == nil or ONLY == "burst" then
	print("Twenty rounds in one go, how many the server counts")
	for _, ping in PINGS do
		local sum, least = 0, 20
		for _ = 1, DUELS do
			local n = burst(ping[1], ping[3])
			sum, least = sum + n, math.min(least, n)
		end
		print(
			string.format(
				"%3d ms, %d %% lost   on average %.1f, worst %d",
				ping[1] * 1000,
				ping[3] * 100,
				sum / DUELS,
				least
			)
		)
	end
end
if ONLY == nil or ONLY == "duel" then
	print("Both shoot at the head, 30 studs, B a little after A or before")
	for _, ping in { { 0.06, 0.06, 0 }, { 0.06, 0.15, 0.01 }, { 0.06, 0.25, 0.02 }, { 0.15, 0.25, 0.02 } } do
		local out = {}
		for _, gap in { -0.1, 0, 0.1 } do
			local ends = { a = 0, b = 0, both = 0, none = 0 }
			for _ = 1, DUELS do
				ends[duel(gap, ping[1], ping[2], ping[3])] += 1
			end
			local function share(of: string): number
				return math.round(100 * ends[of] / DUELS)
			end
			table.insert(
				out,
				string.format(
					"%+.1f s: A wins %3d, B %3d, both dead %3d",
					gap,
					share("b"),
					share("a"),
					share("both")
				)
			)
		end
		print(
			string.format("%3d / %3d ms   ", ping[1] * 1000, ping[2] * 1000) .. table.concat(out, "   |   ")
		)
	end
end
