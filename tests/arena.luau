--!strict
-- A small made-up world for the enemies: boxes for walls, people who walk, see,
-- hear, shoot and bleed. It runs the game's own Ai code, so whole fights can be
-- checked in a second without Roblox.
local harness = require("./harness")
local Armor = harness.shared("Health/Armor")
local Beam = harness.shared("Ai/Beam")
local Ballistics = harness.shared("Guns/Ballistics")
local Flesh = harness.shared("Health/Body")
local Builds = harness.shared("Ai/Builds")
local Gunsmith = harness.shared("Gunsmith")
local Inventory = harness.shared("Inventory")
local Items = harness.shared("Items")
local WearRules = harness.shared("Wear/Rules")
local Zones = harness.shared("Health/Zones")
local Cover = harness.shared("Ai/Cover")
local Blast = harness.shared("Grenades/Blast")
local Cloud = harness.shared("Grenades/Cloud")
local Flash = harness.shared("Grenades/Flash")
local Flight = harness.shared("Grenades/Flight")
local Grenades = harness.shared("Grenades")
local GunState = harness.shared("Guns/GunState")
local Gunner = harness.shared("Ai/Gunner")
local Guns = harness.shared("Guns")
local Kinds = harness.shared("Ai/Kinds")
local Memory = harness.shared("Ai/Memory")
local Mind = harness.shared("Ai/Mind")
local Routes = harness.shared("Ai/Routes")
local GunSounds = harness.shared("Guns/Sounds")
local Senses = harness.shared("Ai/Senses")
local Squad = harness.shared("Ai/Squad")
local Sweep = harness.shared("Ai/Sweep")
local Throws = harness.shared("Ai/Throws")
local Vector3 = harness.Vector3

local arena = {}

local THINK = 0.2
local TICK = 1 / 20
local CELL = 3
local SPEED = { walk = 7, jog = 12, run = 16 }
local EYE = Vector3.new(0, 4.6, 0)
local CHEST = Vector3.new(0, 3.2, 0)
local BARREL, SHUT = Vector3.new(0, 3.6, 0), 1.3 -- the gun at the shoulder, with `sills` on
local SEARCH = 9 -- seconds with the head in a crate
local BULLET, CRACK = 400, 9 -- studs, and how close a miss is noticed

type Box = { x0: number, x1: number, z0: number, z1: number, height: number }

function arena.random(seed: number): () -> number
	local value = seed * 7919 % 2147483647 + 1
	return function()
		value = value * 48271 % 2147483647
		return value / 2147483647
	end
end

function arena.new(boxes: { Box }, seed: number, size: number?)
	local self = {
		boxes = boxes,
		half = (size or 300) / 2,
		people = {} :: { any },
		now = 0,
		random = arena.random(seed),
		log = {} :: { string },
		bombs = {} :: { any },
		clouds = {} :: { any },
		thrown = {} :: { [string]: number },
		blocked = {} :: { [number]: boolean },
	}
	return setmetatable(self, { __index = arena }) :: any
end

-- Straight line against every box. By far the most asked question here, so it
-- makes no tables.
function arena.clear(self: any, from: any, to: any): boolean
	local fx, fy, fz = from.X, from.Y, from.Z
	local dx, dy, dz = to.X - fx, to.Y - fy, to.Z - fz
	-- Never quite zero, so a line along a wall needs no special case.
	dx = if math.abs(dx) < 1e-9 then 1e-9 else dx
	dy = if math.abs(dy) < 1e-9 then 1e-9 else dy
	dz = if math.abs(dz) < 1e-9 then 1e-9 else dz
	for _, box in self.boxes do
		local x0, x1 = (box.x0 - fx) / dx, (box.x1 - fx) / dx
		local z0, z1 = (box.z0 - fz) / dz, (box.z1 - fz) / dz
		local y0, y1 = -fy / dy, (box.height - fy) / dy
		local t0 = math.max(0, math.min(x0, x1), math.min(z0, z1), math.min(y0, y1))
		local t1 = math.min(1, math.max(x0, x1), math.max(z0, z1), math.max(y0, y1))
		if t0 <= t1 then
			return false
		end
	end
	return true
end

function arena.sees(self: any, from: any, to: any): boolean
	for _, cloud in self.clouds do
		if Cloud.hides(cloud.at, Cloud.radius(cloud.kind.smoke, self.now - cloud.since), from, to) then
			return false
		end
	end
	return arena.clear(self, from, to)
end

function arena.free(self: any, x: number, z: number): boolean
	if math.abs(x) > self.half or math.abs(z) > self.half then
		return false
	end
	for _, box in self.boxes do
		if x > box.x0 - 1.2 and x < box.x1 + 1.2 and z > box.z0 - 1.2 and z < box.z1 + 1.2 then
			return false
		end
	end
	return true
end

local function key(cx: number, cz: number): number
	return (cx + 500) * 1000 + cz + 500
end

function arena.freeCell(self: any, cx: number, cz: number): boolean
	local k = key(cx, cz)
	local known = self.blocked[k]
	if known == nil then
		known = not arena.free(self, cx * CELL, cz * CELL)
		self.blocked[k] = known
	end
	return not known
end

-- Breadth first over a grid: good enough to walk around walls.
function arena.path(self: any, from: any, to: any): { any }?
	local sx, sz = math.round(from.X / CELL), math.round(from.Z / CELL)
	local gx, gz = math.round(to.X / CELL), math.round(to.Z / CELL)
	local queue, came = { { sx, sz } }, { [key(sx, sz)] = false :: any }
	local head = 1
	while queue[head] do
		local x, z = queue[head][1], queue[head][2]
		if x == gx and z == gz then
			local path = { to }
			local at: any = came[key(x, z)]
			while at do
				table.insert(path, 1, Vector3.new(at[1] * CELL, 0, at[2] * CELL))
				at = came[key(at[1], at[2])]
			end
			table.remove(path, 1)
			return path
		end
		head += 1
		for _, step in
			{ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 }, { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 } }
		do
			local nx, nz = x + step[1], z + step[2]
			local k = key(nx, nz)
			local corner = step[1] ~= 0 and step[2] ~= 0
			if
				came[k] == nil
				and (arena.freeCell(self, nx, nz) or (nx == gx and nz == gz))
				and (
					not corner
					or (arena.freeCell(self, x + step[1], z) and arena.freeCell(self, x, z + step[2]))
				)
			then
				came[k] = { x, z }
				table.insert(queue, { nx, nz })
			end
		end
	end
	return nil
end

function arena.squad(_self: any)
	return Squad.new()
end

-- side: people on different sides are enemies. `brain` false makes a dummy.
function arena.add(self: any, spec: any): any
	local kind = if type(spec.kind) == "table" then spec.kind else Kinds.get(spec.kind or "drifter")
	local person: any = {
		name = spec.name or `p{#self.people + 1}`,
		side = spec.side,
		position = spec.at,
		velocity = Vector3.zero,
		look = (spec.look or Vector3.new(0, 0, -1)).Unit,
		health = 1,
		alive = true,
		crouched = spec.crouched or false,
		kind = kind,
		skill = if type(spec.skill) == "table" then spec.skill else Kinds.skills[spec.skill or "regular"],
		gun = Guns.get("ar556_sentry"),
		heals = kind.heals,
		healTill = nil,
		steps = {},
		grenades = table.clone(spec.grenades or {}), -- sort to item id
		blindTill = 0,
		busyTill = 0,
		armed = kind.guns == nil or #kind.guns > 0,
		swingAt = 0,
		said = {} :: { [string]: number },
		shots = 0,
		hits = 0,
		walk = spec.walk,
		plan = spec.plan, -- has the last word on every order: a player with an idea
		crates = spec.crates,
		lamp = spec.lamp,
		torch = spec.torch,
		states = {},
		thinkAt = self.random() * THINK,
	}
	local character = Kinds.character(kind, spec.uniform)
	person.skill = Kinds.tuned(person.skill, character)
	local loadout = spec.loadout
	if loadout then
		-- Real things: the gun and round, armor that wears out, a body with zones.
		person.flesh = Flesh.new(kind.tough)
		person.ammo = loadout.ammo and Items.get(loadout.ammo)
		person.gun = if loadout.gun then Gunsmith.gun(loadout.gun) else person.gun
		local plain = loadout.gun and Guns.get(person.gun.id)
		if plain and spec.side ~= "player" then
			person.skill = Builds.used(person.skill, person.gun, plain)
		end
		person.armor = {}
		for _, item in loadout.person.parts do
			local def = Items.get(item.id)
			local armor = def and WearRules.armor(def, true)
			if armor then
				table.insert(person.armor, { armor = armor, item = item })
			end
		end
		-- And the grenades in the pockets.
		person.stock = {}
		Inventory.walk(loadout.person, function(item)
			local def = Items.get(item.id)
			local grenade = def and def.grenade and Grenades.get(def.grenade)
			if grenade then
				local list = person.stock[grenade.kind] or {}
				person.stock[grenade.kind] = list
				table.insert(list, grenade.id)
			end
			return false
		end)
		for sort, list in person.stock do
			person.grenades[sort] = table.remove(list)
		end
	end
	person.state = GunState.new(person.gun, 4)
	person.state.mode = table.find(person.gun.modes, "auto") or table.find(person.gun.modes, "semi") or 1
	if spec.brain ~= false then
		person.mind = Mind.new(kind, spec.at, spec.squad or Squad.new(), character)
		person.gunner = Gunner.new(person.look, self.random() * 1000)
		person.route = Routes.new(spec.patrol or {})
	end
	table.insert(self.people, person)
	return person
end

local function eyeOf(p: any): any
	return p.position
		+ (if p.crouched then EYE - Vector3.new(0, 1.9, 0) else EYE)
		+ (p.lean or Vector3.zero) * Cover.LEAN
end

local function chestOf(p: any): any
	return p.position
		+ (if p.crouched then CHEST - Vector3.new(0, 1.4, 0) else CHEST)
		+ (p.lean or Vector3.zero) * Cover.LEAN_GUN
end

function arena.world(self: any, p: any): any
	return {
		now = self.now,
		random = self.random,
		dark = self.dark,
		clear = function(a, b)
			return arena.clear(self, a, b)
		end,
		ground = function(near)
			local at = Vector3.new(near.X, 0, near.Z)
			return if arena.free(self, at.X, at.Z) then at else nil
		end,
		others = if self.mixed
			then nil
			else function(near, reach)
				local list = {}
				for _, other in self.people do
					local goal = other.order and other.order.move
					if
						other ~= p
						and other.side == p.side
						and other.alive
						and (
							(other.position - near).Magnitude < reach
							or (goal and (goal - near).Magnitude < reach)
						)
					then
						table.insert(list, { at = other.position, goal = goal })
					end
				end
				return list
			end,
		patrol = function()
			return Routes.next(p.route, p.position, self.random)
		end,
		body = function()
			return if p.crates then p.crates[1] else self.body
		end,
		haunts = if self.haunts
			then function(near, reach)
				local list = {}
				for _, haunt in self.haunts do
					if (haunt.at - near).Magnitude <= reach then
						table.insert(list, haunt)
					end
				end
				return list
			end
			else nil,
		sight = function(who)
			return {
				look = who.look,
				busy = who.healTill ~= nil or who.state.reload ~= nil or who.searching ~= nil,
				lamp = who.lamp == true,
			}
		end,
	}
end

function arena.noise(self: any, by: any, at: any, loudness: number, nameless: boolean?)
	for _, p in self.people do
		if p.alive and p.mind and p.side ~= by.side then
			local distance = (p.position - at).Magnitude
			local walls = if arena.clear(self, at + CHEST, eyeOf(p)) then 0 else 1
			local strength = Senses.heard(p.kind.eyes, loudness, distance, walls)
			if strength > 0 then
				local doubt = Senses.doubt(strength, distance)
				local angle = self.random() * 6.28
				local guess = at + Vector3.new(math.cos(angle), 0, math.sin(angle)) * doubt * self.random()
				Mind.hear(
					p.mind,
					arena.world(self, p),
					if nameless then nil else by,
					guess,
					strength,
					p.position
				)
			end
		end
	end
end

local function die(self: any, p: any, by: any)
	p.alive, p.killer = false, by
	table.insert(self.log, `{math.round(self.now * 10) / 10}s {by.name} dropped {p.name}`)
	if p.mind then
		Mind.leave(p.mind)
	end
end

-- Where on a real body a bullet struck: `side` studs from the middle, `y` over
-- the feet. The front of the body is where it looks.
local function zoneAt(p: any, side: number, y: number, direction: any): (string?, string?)
	local up = if p.crouched then y + 1.7 else y
	if up > 5.2 or side > 2 then
		return nil, nil
	elseif up > 4 then
		if side > 0.6 then
			return nil, nil
		end
		local front = if direction:Dot(p.look) < 0 then -0.6 else 0.6
		local size = Vector3.new(1.2, 1.2, 1.2)
		return "head", Zones.area("head", Vector3.new(side, up - 4.6, front), size)
	elseif up > 2 and side > 1 then
		return "leftArm", nil
	elseif side > 1 then
		return nil, nil
	elseif up > 2.4 then
		return "thorax", nil
	end
	return if up > 2 then "stomach" else "leftLeg", nil
end

-- What one bullet does to somebody with a real body.
local function wound(self: any, by: any, p: any, zone: string, area: string?, distance: number)
	local ammo = by.ammo.ammo
	local speed = Ballistics.speedAt(by.gun, ammo.speed, distance / Ballistics.STUDS)
	local result = Armor.resolve({
		damage = Ballistics.damage(ammo.damage, speed),
		penetration = ammo.penetration * speed,
		armorDamage = ammo.armorDamage,
	}, zone, area, p.armor, self.random)
	Flesh.hurt(p.flesh, zone, result.wound, self.random)
	-- For looking into why somebody won.
	local list = p.taken or {}
	p.taken = list
	table.insert(list, `{zone} {area or ""} {math.floor(result.wound.damage)}`)
end

local function condition(p: any)
	local hp, max = Flesh.total(p.flesh)
	p.health = if p.flesh.dead then 0 else math.max(hp / max, 1e-3)
end

-- Hurt by something that isn't a bullet: a blade or a blast. `share` of all health.
local function batter(self: any, p: any, share: number)
	if p.flesh then
		local zone = Zones.list[1 + math.floor(self.random() ^ 1.5 * #Zones.list)]
		Flesh.hurt(
			p.flesh,
			if zone == "head" then "thorax" else zone,
			{ damage = share * 100, light = 0.4, heavy = 0.15, broken = 0 },
			self.random
		)
		condition(p)
	else
		p.health -= share
	end
end

-- One bullet, against bodies seen as upright boxes. 0.42 of health per hit.
local function bullet(self: any, p: any, origin: any, direction: any)
	local nearest, best, struck = nil, math.huge, nil
	for _, other in self.people do
		if other ~= p and other.alive then
			local flat = (other.position - origin) * Vector3.new(1, 0, 1)
			local level = direction * Vector3.new(1, 0, 1)
			local along = flat:Dot(level.Unit) / level.Magnitude
			if along > 0 and along < best then
				local at = origin + direction * along
				local off = ((at - other.position) * Vector3.new(1, 0, 1)).Magnitude
				local top = if other.crouched then 3.6 else 5.2
				local zone, area = nil, nil
				if other.flesh then
					zone, area = zoneAt(other, off, at.Y, direction)
				elseif off < 0.95 and at.Y < top then
					zone = "thorax"
				end
				if zone and at.Y > 0 and arena.clear(self, origin, at) then
					nearest, best, struck = other, along, { zone = zone, area = area }
				end
			end
		end
	end
	-- Everybody it cracked past hears it, like on the server.
	local reach = if nearest then best else BULLET
	for _, other in self.people do
		if other ~= nearest and other.alive and other.mind and other.side ~= p.side then
			local miss = Senses.passing(origin, direction, reach, eyeOf(other))
			if miss and miss < CRACK and arena.clear(self, origin, eyeOf(other)) then
				Mind.nearMiss(other.mind, arena.world(self, other), p, origin, other.position)
			end
		end
	end
	if nearest then
		if nearest.side == p.side then
			self.friendly = (self.friendly or 0) + 1
		end
		p.hits += 1
		p.firstHit = p.firstHit or self.now
		if nearest.flesh and p.ammo then
			wound(self, p, nearest, struck.zone, struck.area, best)
			condition(nearest)
		else
			nearest.health -= 0.3 / nearest.kind.tough
		end
		if nearest.mind and nearest.side ~= p.side then
			Mind.hurt(nearest.mind, arena.world(self, nearest), p, p.position, nearest.position)
			Gunner.flinch(nearest.gunner, nearest.skill)
		end
		if nearest.health <= 0 then
			die(self, nearest, p)
		end
	end
end

local function walkTo(self: any, p: any, goal: any?, speed: number, dt: number)
	if goal and p.order.near then
		local offset = (goal - p.position) * Vector3.new(1, 0, 1)
		local step = if offset.Magnitude > speed * dt then offset.Unit * (speed * dt) else offset
		p.steps, p.goal, p.stuck = {}, nil, false
		p.position += step
		p.velocity = step / dt
		return
	end
	if goal == nil then
		p.steps, p.goal, p.velocity, p.stuck = {}, nil, Vector3.zero, false -- as Walker.stop
		return
	end
	-- As Walker.step: further off it needn't be that exact.
	local far = if p.goal then ((p.goal - p.position) * Vector3.new(1, 0, 1)).Magnitude else 0
	local slack = if p.steps[1] then math.clamp(far * 0.3, 2.5, 8) else 1
	if p.goal == nil or (p.goal - goal).Magnitude > slack then
		p.goal = goal
		local path = arena.path(self, p.position, goal)
		p.stuck = path == nil
		p.steps = path or {}
	end
	local left = speed * dt
	local before = p.position
	while left > 0 and p.steps[1] do
		local offset = (p.steps[1] - p.position) * Vector3.new(1, 0, 1)
		if offset.Magnitude <= left then
			p.position += offset
			left -= offset.Magnitude
			table.remove(p.steps, 1)
		else
			p.position += offset.Unit * left
			left = 0
		end
	end
	p.velocity = (p.position - before) / dt
end

local GLOWS = 20 -- studs a burning drum lights

-- `torch` is a light they only use when they want to.
-- On whenever something is up and on their rounds, like in server/Ai/Enemy.
local CALM = { post = true, loot = true }
local function shines(p: any): boolean
	local order = p.order
	return p.lamp == true
		or p.torch == true
			and order ~= nil
			and (order.lights == true or order.target ~= nil or CALM[order.state] == nil)
end

-- With `dark` it's night: only who stands in somebody's light is seen well.
function arena.lit(self: any, who: any): number
	local most = if shines(who) then 0.9 else 0.02
	for _, haunt in self.haunts or {} do
		if haunt.kind == "fire" then
			most = math.max(most, 0.7 * (1 - (haunt.at - who.position).Magnitude / GLOWS))
		end
	end
	for _, other in self.people do
		if other.alive and shines(other) and other ~= who then
			local offset = chestOf(who) - eyeOf(other)
			if arena.clear(self, eyeOf(other), chestOf(who)) then
				most = math.max(most, Beam.lights(offset, other.look, Beam.GUN))
			end
		end
	end
	return most
end

local function sense(self: any, p: any, dt: number)
	for _, other in self.people do
		if other.side == p.side then
			continue
		end
		if not other.alive then
			Memory.forget(p.mind.memory, other)
			continue
		end
		local eye = eyeOf(p)
		local rate = 0
		local blind = self.now < p.blindTill
		if not blind and (arena.sees(self, eye, eyeOf(other)) or arena.sees(self, eye, chestOf(other))) then
			rate = Senses.notice(p.kind.eyes, eye, p.look, {
				position = chestOf(other),
				speed = other.velocity.Magnitude,
				crouched = other.crouched,
				light = if self.dark then arena.lit(self, other) else self.light or 1,
				reach = self.reach,
			}) * Mind.sharpness(p.mind, self.now)
		end
		if rate > 0 then
			p.spotted = p.spotted or self.now
		end
		if rate > 0 then
			if Memory.see(p.mind.memory, other, other.position, other.velocity, rate, dt, self.now) then
				p.noticed = p.noticed or self.now
			end
		else
			Memory.unseen(p.mind.memory, other, dt, self.now)
		end
	end
end

-- A grenade in the air. Walls stop it dead, the ground lets it bounce.
function arena.throw(self: any, by: any, id: string, from: any, velocity: any)
	local kind = Grenades.get(id)
	self.thrown[kind.kind] = (self.thrown[kind.kind] or 0) + 1
	table.insert(self.log, `{math.round(self.now * 10) / 10}s {by.name} throws {id}`)
	table.insert(self.bombs, {
		kind = kind,
		by = by,
		flight = Flight.new(from, velocity),
		till = self.now + kind.fuse,
	})
end

-- What is turned to a blast, as server/Health does it with real parts: zone, height
-- over the feet and square studs.
local PARTS = {
	{ "head", 4.6, 1.44 },
	{ "thorax", 3.4, 2.4 },
	{ "stomach", 2.3, 0.9 },
	{ "leftArm", 3, 2 },
	{ "rightArm", 3, 2 },
	{ "leftLeg", 1, 2 },
	{ "rightLeg", 1, 2 },
}

local function blast(self: any, p: any, at: any, frag: any): boolean
	local from, touched = at + Vector3.new(0, 0.4, 0), false
	for _, part in PARTS do
		local zone, high, face = part[1], part[2], part[3]
		local middle = p.position + Vector3.new(0, if p.crouched then high * 0.65 else high, 0)
		if p.flesh.dead or not arena.clear(self, from, middle) then
			continue
		end
		local distance = (middle - from).Magnitude
		local pressure = if zone == "thorax" or zone == "stomach" then Blast.pressure(frag, distance) else 0
		if pressure > 0 then
			touched = true
			Flesh.hurt(p.flesh, zone, { damage = pressure, light = 0, heavy = 0, broken = 0 }, self.random)
		end
		local force = Blast.force(frag, distance)
		for _ = 1, Blast.hits(frag, face, distance, self.random) do
			touched = true
			local result = Armor.resolve({
				damage = frag.damage * force,
				penetration = frag.penetration * force,
				armorDamage = frag.armorDamage,
				bleed = 1.5,
			}, zone, nil, p.armor, self.random)
			Flesh.hurt(p.flesh, zone, result.wound, self.random)
		end
	end
	condition(p)
	return touched
end

local function bang(self: any, bomb: any)
	local at = bomb.flight.position
	arena.noise(self, bomb.by, at, Senses.LOUDNESS[bomb.kind.kind], true)
	if bomb.kind.smoke then
		table.insert(self.clouds, { kind = bomb.kind, at = at, since = self.now })
		return
	end
	for _, p in self.people do
		if p.mind and bomb.kind.kind == "frag" then
			Mind.bang(p.mind, at)
		end
		local distance = (p.position - at).Magnitude
		if not p.alive or not arena.clear(self, at + Vector3.new(0, 0.5, 0), chestOf(p)) then
			continue
		end
		if bomb.kind.kind == "flash" then
			local ready = if p.side == bomb.by.side then 0.25 else 1
			p.blindTill = self.now + Flash.BLIND * ready * Flash.exposure(eyeOf(p), p.look, at)
		elseif if p.flesh then blast(self, p, at, bomb.kind.frag) else distance < 32 then
			if p.flesh == nil then
				batter(self, p, 1.3 * (1 - distance / 32))
			end
			self.blasted = (self.blasted or 0) + (if p.side == bomb.by.side then 0 else 1)
			self.own = (self.own or 0) + (if p.side == bomb.by.side then 1 else 0)
			if p.health <= 0 then
				die(self, p, bomb.by)
			end
		end
	end
end

local function fly(self: any, dt: number)
	local function cast(from: any, move: any): any
		if from.Y >= 0 and from.Y + move.Y < 0 then
			return { Position = from - move * (from.Y / move.Y), Normal = Vector3.yAxis }
		elseif not arena.clear(self, from, from + move) then
			return { Position = from, Normal = -(move * Vector3.new(1, 0, 1)).Unit }
		end
		return nil
	end
	for i = #self.bombs, 1, -1 do
		local bomb = self.bombs[i]
		Flight.step(bomb.flight, dt, cast)
		if self.now >= bomb.till then
			table.remove(self.bombs, i)
			bang(self, bomb)
		end
	end
end

-- Follows an order to throw, like the server does: pin first, then the throw.
local function throwing(self: any, p: any, order: any)
	local function clear(a: any, b: any): boolean
		return arena.clear(self, a, b)
	end
	local pulled = p.pulled
	if pulled then
		if self.now >= pulled.till then
			p.pulled = nil
			p.busyTill = self.now + Grenades.AFTER
			local kind = Grenades.get(pulled.id)
			local plan = Throws.plan(kind, eyeOf(p), pulled.at, clear) or pulled.plan
			local velocity = Throws.hand(kind, eyeOf(p), plan, 3, self.random, clear)
			arena.throw(self, p, pulled.id, eyeOf(p), velocity)
		end
		return
	end
	local throw = order.throw
	if throw == nil or self.now < p.busyTill or p.healTill then
		return
	end
	local id = p.grenades[throw.sort]
	local plan = Throws.plan(Grenades.get(id), eyeOf(p), throw.at, clear)
	Mind.threw(p.mind, arena.world(self, p), throw, plan and plan.bang)
	if plan then
		p.grenades[throw.sort] = if p.stock and p.stock[throw.sort]
			then table.remove(p.stock[throw.sort])
			else nil
		p.pulled = { id = id, at = throw.at, plan = plan, till = self.now + Grenades.PULL }
	end
end

local function friends(self: any, p: any): { any }
	local list = {}
	for _, other in self.people do
		if other ~= p and other.alive and other.side == p.side then
			table.insert(list, other.position)
		end
	end
	return list
end

function arena.step(self: any)
	local dt = TICK
	self.now += dt
	fly(self, dt)
	for _, p in self.people do
		if not p.alive then
			continue
		end
		if p.flesh then
			Flesh.tick(p.flesh, dt, false)
			condition(p)
			if p.flesh.dead then
				die(self, p, p)
				continue
			end
		end
		GunState.finishReload(p.gun, p.state, self.now)
		if p.healTill and self.now >= p.healTill then
			p.healTill = nil
			p.heals -= 1
			p.health = math.min(1, p.health + 0.5)
			if p.flesh then
				Flesh.patch(p.flesh, 0.45)
				condition(p)
			end
		end
		if p.mind == nil then
			if p.walk then
				p.walk(self, p, dt)
			end
			continue
		end
		if self.now >= p.thinkAt then
			p.thinkAt = self.now + THINK
			sense(self, p, THINK)
			for _, bomb in self.bombs do
				local at = bomb.flight.position
				if bomb.kind.kind == "frag" and arena.sees(self, eyeOf(p), at + Vector3.new(0, 0.3, 0)) then
					if (at - eyeOf(p)).Unit:Dot(p.look) > 0.5 or (at - eyeOf(p)).Magnitude < 20 then
						Mind.grenade(p.mind, arena.world(self, p), at, p.position)
					end
				end
			end
			p.order = Mind.think(p.mind, arena.world(self, p), {
				position = p.position,
				look = p.look,
				health = p.health,
				bleeding = p.flesh ~= nil and Flesh.bleeding(p.flesh),
				heals = p.heals,
				rounds = GunState.rounds(p.state),
				magSize = p.gun.magSize,
				spares = GunState.canReload(p.gun, p.state),
				reloading = p.state.reload ~= nil,
				healing = p.healTill ~= nil,
				blind = self.now < p.blindTill,
				grenades = {
					frag = p.grenades.frag ~= nil,
					flash = p.grenades.flash ~= nil,
					smoke = p.grenades.smoke ~= nil,
				},
				stuck = p.stuck == true,
				armed = p.armed,
				shut = if p.shutAt then self.now - p.shutAt else nil,
				swung = if p.swingAt > 0 then self.now - p.swingAt + 1 else nil,
				reach = if p.side == "enemy" then Gunner.reach(p.gun.caliber) else nil,
			})
			if p.plan then
				p.order = p.plan(self, p, p.order)
			end
			p.states[p.order.state] = (p.states[p.order.state] or 0) + THINK
			if p.order.say then
				p.said[p.order.say] = (p.said[p.order.say] or 0) + 1
				table.insert(self.log, `{math.round(self.now * 10) / 10}s {p.name} shouts {p.order.say}`)
			end
			if p.order.strikes then
				table.insert(self.log, `{math.round(self.now * 10) / 10}s {p.name} strikes`)
				self.struck = self.struck or {}
				table.insert(self.struck, self.now)
			end
			if p.lastState ~= p.order.state then
				p.lastState = p.order.state
				table.insert(self.log, `{math.round(self.now * 10) / 10}s {p.name} {p.order.state}`)
			end
		end
		local order = p.order
		if order == nil then
			continue
		end
		local hurt = if p.flesh then Flesh.effects(p.flesh) else { speed = 1, shake = 1 }
		throwing(self, p, order)
		-- Things to search, one after the other (`spec.crates`).
		if p.crates and order.loot and (order.loot - p.position).Magnitude < 5 then
			p.searching = p.searching or self.now
			if self.now - p.searching > SEARCH then
				table.remove(p.crates, 1)
				p.searching = nil
				p.searched = (p.searched or 0) + 1
				Mind.searched(p.mind, self.now)
			end
		else
			p.searching = nil
		end
		p.lean = order.lean
		p.crouched = if p.pulled
			then p.crouched
			else order.crouch and (order.move == nil or order.state == "creep" or order.lean ~= nil)
		if order.heal and p.healTill == nil and p.heals > 0 then
			p.healTill = self.now + 3
		end
		if order.reload then
			GunState.startReload(p.gun, p.state, self.now)
		end
		walkTo(
			self,
			p,
			if p.healTill or p.pulled and order.state ~= "dodge" then nil else order.move,
			(if p.crouched then 5 else SPEED[order.pace]) * hurt.speed,
			dt
		)

		if order.strike and self.now >= p.swingAt then
			p.swingAt = self.now + 1
			for _, other in self.people do
				if other.alive and other.side ~= p.side and (other.position - p.position).Magnitude < 5 then
					batter(self, other, 0.35)
					p.hits += 1
					if other.health <= 0 then
						die(self, other, p)
					end
				end
			end
		end
		local eye = eyeOf(p)
		local look = if order.look
			then order.look - eye
			elseif p.velocity.Magnitude > 0.5 then p.velocity
			else p.look
		local target = nil
		if order.target and (order.target.visible or order.blind) then
			local c = order.target
			local who = c.who
			local at = if c.visible then who.position else c.position
			target = {
				who = who,
				point = at + (if c.visible then chestOf(who) - who.position else CHEST),
				head = at + (if c.visible then eyeOf(who) - who.position else EYE),
				velocity = c.velocity,
				visible = c.visible,
			}
		end
		local pull = Gunner.step(p.gunner, p.skill, {
			eye = eye,
			look = look,
			target = target,
			speed = p.velocity.Magnitude,
			shake = hurt.shake - 1,
			bulletSpeed = p.gun.muzzleSpeed,
			fight = p.mind ~= nil and Mind.inFight(p.mind, self.now),
			unaware = order.warns,
			slow = if order.sweep then Sweep.SPEED else nil,
		}, dt, self.random)
		p.look = p.gunner.direction
		local reach = if target then (target.point - eye).Magnitude else 0
		if pull and Gunner.inTheWay(friends(self, p), eye, p.gunner.direction, reach + 120) then
			pull = false
		end
		if pull and target and p.healTill == nil and p.pulled == nil and self.now >= p.busyTill then
			local barrel = p.position + BARREL
			if self.sills and target.visible and not order.crouch then
				local free = arena.clear(self, barrel, target.point) or arena.clear(self, barrel, target.head)
				p.shutAt = if free then nil else p.shutAt or self.now
				if not free and self.now - p.shutAt < SHUT then
					continue
				end
			end
			while Gunner.ready(p.gunner) and GunState.fire(p.gun, p.state, self.now, dt) do
				p.shots += 1
				p.firstShot = p.firstShot or self.now
				local _, _, carries = GunSounds.fired(p.gun.sounds, p.gun.loud or 1)
				local loud = Senses.shot(carries)
				arena.noise(self, p, p.position, loud)
				for _, other in if self.dark then self.people else {} do
					if other.alive and other.mind and other.side ~= p.side then
						if arena.clear(self, eyeOf(other), eye) then
							Mind.flash(other.mind, self.now, p, p.position, eyeOf(other), other.look, loud)
						end
					end
				end
				local ammo = p.ammo and p.ammo.ammo
				local pellets = if ammo then ammo.pellets or 1 else 1
				local wide = if ammo then p.gun.spread + (ammo.scatter or 0) else 0
				for _ = 1, pellets do
					if ammo then
						bullet(self, p, eye, Throws.spread(p.gunner.direction, wide, self.random).Unit)
					else
						bullet(self, p, eye, p.gunner.direction)
					end
				end
				if p.mind then
					p.mind.shotAt = self.now
				end
				Gunner.fired(p.gunner, p.skill, reach, self.random)
			end
		end
	end
	-- Footsteps, twice a second.
	if self.now % 0.5 < dt then
		for _, p in self.people do
			local floor = if self.floor then self.floor(p.position) else nil
			local loud = if p.alive then Senses.steps(p.velocity.Magnitude, p.crouched, nil, floor) else nil
			if loud then
				arena.noise(self, p, p.position, loud)
			end
		end
	end
end

function arena.run(self: any, seconds: number, stop: (() -> boolean)?)
	local till = self.now + seconds
	while self.now < till and not (stop and stop()) do
		arena.step(self)
	end
end

function arena.left(self: any, side: string): number
	local count = 0
	for _, p in self.people do
		if p.alive and p.side == side then
			count += 1
		end
	end
	return count
end

arena.Cover = Cover
return arena
