--!strict
-- How hard the enemies are: a player, or a squad of them, meets a group of
-- enemies in a yard of walls and low cover. Both sides carry what they carry in
-- the game: real guns, rounds, armor and wounds. The player stand-ins think like
-- the enemies do and only shoot better, so read the results as "how two sides
-- compare", not as a promise about a real person. See tools/fights.
local arena = require("./arena")
local harness = require("./harness")
local AiKit = harness.shared("Ai/Kit")
local Bosses = harness.shared("Ai/Bosses")
local GunLoad = harness.shared("Inventory/GunLoad")
local Gunsmith = harness.shared("Gunsmith")
local Inventory = harness.shared("Inventory")
local Items = harness.shared("Items")
local Kinds = harness.shared("Ai/Kinds")
local StartKit = harness.shared("Inventory/Kit")
local Vector3 = harness.Vector3

local EYE = Vector3.new(0, 4.6, 0)

local fights = {}

-- How well the person at the keyboard shoots.
fights.players = {
	new = {
		reaction = 0.6,
		wild = 4.5,
		steady = 1,
		settle = 0.7,
		kick = 0.35,
		turn = 300,
		burst = 4,
		pause = 0.6,
		head = 0.12,
	},
	usual = {
		reaction = 0.45,
		wild = 3.6,
		steady = 0.75,
		settle = 0.55,
		kick = 0.28,
		turn = 380,
		burst = 5,
		pause = 0.45,
		head = 0.2,
	},
	good = {
		reaction = 0.32,
		wild = 2.8,
		steady = 0.5,
		settle = 0.4,
		kick = 0.18,
		turn = 480,
		burst = 6,
		pause = 0.3,
		head = 0.32,
	},
}

local PLAYER = table.clone(Kinds.get("drifter"))
PLAYER.id, PLAYER.name = "player", "player"
PLAYER.eyes = { range = 460, angle = 110, close = 8, ears = 1.1 }
PLAYER.bold, PLAYER.nerve, PLAYER.breaks = 0.5, 0.25, 0
PLAYER.heals, PLAYER.tough = 2, 1
PLAYER.character, PLAYER.looks = "firm", nil

-- A drifter who is certainly one of the miners.
local MINER = table.clone(Kinds.get("drifter"))
local OUTFIT = table.clone((MINER.looks :: any)[1])
OUTFIT.chance = 1
MINER.looks = { OUTFIT }

-- And one who certainly isn't.
local TOWNSMAN = table.clone(Kinds.get("drifter"))
TOWNSMAN.looks = nil

local MIDDLE = { "helmet_eldmark_ac", "carrier_lowline4" }
local TOP = { "helmet_kordava_z12", "armor_rampart" }

-- What a player has on, by how much money is in it.
fights.gear = {
	start = {}, -- the free kit
	middle = { wears = MIDDLE, ammo = "ammo_556_fmj" },
	top = { wears = TOP, ammo = "ammo_556_ap" },
} :: { [string]: { wears: { string }?, ammo: string? } }

local BOXES = {}
local function box(x: number, z: number, w: number, d: number, height: number)
	table.insert(BOXES, { x0 = x - w / 2, x1 = x + w / 2, z0 = z - d / 2, z1 = z + d / 2, height = height })
end
box(0, 0, 30, 20, 12)
box(-50, 20, 24, 14, 12)
box(45, -25, 14, 30, 12)
box(-60, -40, 20, 20, 12)
box(60, 35, 20, 10, 12)
box(20, 40, 10, 4, 3.6)
box(-25, -30, 10, 4, 3.6)
box(0, -55, 6, 3, 3.6)
box(0, 60, 12, 3, 3.6)
box(30, 5, 4, 10, 3.6)
box(-15, 32, 8, 3, 3.6)
box(18, -40, 8, 3, 3.6)

local count = 0
local function uid(): string
	count += 1
	return tostring(count)
end

local function loaded(person: any, gun: any?): any
	local rounds = nil
	if gun then
		local mag = GunLoad.magazine(gun)
		rounds = if mag then mag.rounds else gun.rounds
	end
	return { person = person, gun = gun, ammo = if gun then gun.chamber or rounds[#rounds] else nil }
end

local function playerKit(name: string): any
	local person, stash = Inventory.new("@person", uid()), Inventory.new("@stash_4", uid())
	StartKit.give(person, stash, uid)
	local gear = fights.gear[name]
	for _, id in gear.wears or {} do
		local def = Items.get(id)
		person.parts[def.slots[1]] = Inventory.new(id, uid())
	end
	return { person = person, gun = person.parts.primary, ammo = gear.ammo or "ammo_556_fmj" }
end

local function points(): { any }
	local list = {}
	for x = -90, 90, 45 do
		for z = -90, 90, 45 do
			table.insert(list, Vector3.new(x, 0, z))
		end
	end
	return list
end

export type Fight = {
	won: boolean, -- every enemy that fights is down and a player lives
	lost: boolean, -- no player lives
	alive: number, -- players at the end
	seconds: number,
}

-- `kinds` are the enemies; `danger` 0 to 1 is how rough the place is.
function fights.fight(
	kinds: { string },
	size: number,
	player: string,
	gear: string,
	danger: number,
	seed: number
): Fight
	local a = arena.new(BOXES, seed, 260)
	local walk = points()
	local squad = a:squad()
	for i = 1, size do
		a:add({
			name = `player{i}`,
			side = "player",
			kind = PLAYER,
			skill = fights.players[player],
			at = Vector3.new(-100 + i * 7, 0, -95),
			look = Vector3.new(1, 0, 1),
			squad = squad,
			patrol = walk,
			loadout = playerKit(gear),
		})
	end
	local group, sort = a:squad(), a.random()
	for i, id in kinds do
		local kind = if id == "miner" then MINER elseif id == "townsman" then TOWNSMAN else Kinds.get(id)
		local person, gun, uniform = AiKit.make(kind, danger, a.random, uid, nil, sort)
		a:add({
			name = `{id}{i}`,
			side = "enemy",
			kind = kind,
			skill = Kinds.skill(kind, danger, a.random),
			at = Vector3.new(100 - i * 7, 0, 90),
			look = Vector3.new(-1, 0, -1),
			squad = group,
			patrol = walk,
			loadout = loaded(person, gun),
			uniform = uniform,
		})
	end
	a:run(240, function()
		return a:left("player") == 0 or a:left("enemy") == 0
	end)
	local alive = a:left("player")
	fights.last = a
	return { won = alive > 0 and a:left("enemy") == 0, lost = alive == 0, alive = alive, seconds = a.now }
end

-- The same yard with more round it, for somebody who takes their time.
local WIDE = table.clone(BOXES)
do
	local yard = BOXES
	BOXES = WIDE
	for x = -200, 200, 50 do
		for z = -200, 200, 50 do
			if math.max(math.abs(x), math.abs(z)) > 90 then
				local odd = (x + z) / 50 % 2 == 0
				box(x + (if odd then 6 else -4), z, if odd then 20 else 10, if odd then 10 else 18, 12)
				box(x + 24, z + (if odd then 14 else -12), 8, 3, 3.6)
			end
		end
	end
	BOXES = yard
end

local NEAR, OPEN = 120, 7 -- studs to shoot from, and seconds they stay for it
local AWAY = 175 -- studs from all of them before they stop running
local WAITS = 25 -- seconds behind a wall afterwards

-- Whether somebody there could be seen by `other` right now.
local function watched(self: any, other: any, at: any): boolean
	local way = at - other.position
	return other.look:Dot(way.Unit) > 0.4 and arena.sees(self, other.position + EYE, at + EYE)
end

-- Alone against many, the way people do it: creep up until one of them can be
-- seen without the others, a few seconds of shooting, and gone before the rest is
-- there. Wait, and again.
local function alone(self: any, p: any, order: any): any
	local state = p.idea or { does = "creep", since = 0 }
	p.idea = state
	local now, seen, closest, middle, count = self.now, 0, nil, Vector3.zero, 0
	for _, other in self.people do
		if other.side ~= p.side and other.alive then
			middle += other.position
			count += 1
			local away = (other.position - p.position).Magnitude
			if arena.sees(self, p.position + EYE, other.position + EYE) then
				seen += 1
			end
			if closest == nil or away < (closest.position - p.position).Magnitude then
				closest = other
			end
		end
	end
	if closest == nil then
		return order
	end
	middle /= count
	local distance = (closest.position - p.position).Magnitude
	local hit = p.mind.hurtAt > state.since
	if state.does == "shoot" then
		if (seen > 1 or (hit and p.health < 0.7) or now - state.since > OPEN) and count > 1 then
			state.does, state.since, state.to = "leave", now, nil
		elseif count == 1 and (p.health < 0.5 and p.heals > 0) then
			state.does, state.since, state.to = "leave", now, nil
		else
			if seen == 0 and now - state.since > 4 then
				state.does, state.since = "creep", now
			end
			return order
		end
	end
	if state.does == "leave" then
		if state.to == nil then
			local best, most = nil, -math.huge
			for x = -200, 200, 40 do
				for z = -200, 200, 40 do
					local at = Vector3.new(x, 0, z)
					local far = (at - middle).Magnitude
					local score = -(at - p.position).Magnitude
						+ (if arena.clear(self, at + EYE, middle + EYE) then -120 else 0)
						+ math.min(far, AWAY)
					if arena.free(self, x, z) and far > 120 and score > most then
						best, most = at, score
					end
				end
			end
			state.to = best or p.position
		end
		local new = table.clone(order)
		new.state, new.target, new.look, new.crouch, new.lean, new.throw = "leave", nil, nil, false, nil, nil
		if (state.to - p.position).Magnitude > 4 then
			new.move, new.pace, new.heal, new.reload = state.to, "run", false, false
			if now - state.since > 40 then
				state.to = p.position
			end
			return new
		end
		new.move, new.crouch, new.look = nil, true, middle + EYE
		new.heal = p.heals > 0 and (p.health < 0.75 or order.heal)
		new.reload = p.state.reload == nil and order.reload ~= false
		if seen > 0 and distance < 80 then
			state.does, state.since = "shoot", now -- they found them
			return order
		elseif now - state.since > WAITS then
			state.does, state.since = "creep", now
		end
		return new
	end
	local clear = arena.sees(self, p.position + EYE, closest.position + EYE)
	if seen == 1 and clear and distance < NEAR or hit then
		state.does, state.since = "shoot", now
		return order
	end
	local new = table.clone(order)
	new.state, new.target, new.crouch, new.lean, new.throw = "creep", nil, distance < 110, nil, nil
	new.look = closest.position + EYE
	new.pace = "walk"
	-- Goes where only one of them can be seen, or nobody.
	if state.spot == nil or now > state.look then
		local best, most = p.position, -math.huge
		for i = 0, 40 do
			local at = p.position
			if i > 0 then
				local angle, far = self.random() * 6.28, 6 + self.random() * 34
				at += Vector3.new(math.cos(angle), 0, math.sin(angle)) * far
			end
			if arena.free(self, at.X, at.Z) then
				local see, near, eyes = 0, math.huge, 0
				for _, other in self.people do
					if other.side ~= p.side and other.alive then
						near = math.min(near, (other.position - at).Magnitude)
						if arena.sees(self, at + EYE, other.position + EYE) then
							see += 1
						end
						eyes += if watched(self, other, at) then 1 else 0
					end
				end
				local score = -math.abs(near - 90)
					+ (if see == 1 then 60 elseif see == 0 then 0 else -80 * see)
					- 120 * eyes
					- (at - p.position).Magnitude * 0.3
				if score > most then
					best, most = at, score
				end
			end
		end
		state.spot, state.look = best, now + 1
	end
	new.move = if (state.spot - p.position).Magnitude > 2 then state.spot else nil
	return new
end

-- One player and a boss with his guards at home. Up to ten minutes.
function fights.sneak(kinds: { string }, player: string, gear: string, seed: number, limit: number?): any
	local a = arena.new(WIDE, seed, 440)
	-- Comes round a corner, not over the open field.
	local start
	repeat
		start = Vector3.new(-190 + a.random() * 380, 0, -190 + a.random() * 60)
	until arena.free(a, start.X, start.Z)
		and not arena.clear(a, start + EYE, EYE)
		and not arena.clear(a, start + EYE, Vector3.new(25, 0, -30) + EYE)
	local one = a:add({
		name = "player",
		side = "player",
		kind = PLAYER,
		skill = fights.players[player],
		at = start,
		look = Vector3.zAxis,
		patrol = { Vector3.zero },
		loadout = playerKit(gear),
		plan = alone,
	})
	a.haunts = { { kind = "iron", at = Vector3.new(24, 0, 12), way = Vector3.zAxis, high = 4.3 } }
	local group = a:squad()
	for i, id in kinds do
		local kind = Kinds.get(id)
		local person, gun, uniform = AiKit.make(kind, 1, a.random, uid)
		a:add({
			name = `{id}{i}`,
			side = "enemy",
			kind = kind,
			skill = Kinds.skill(kind, 1, a.random),
			at = Vector3.new(20 - i * 6, 0, 24),
			squad = group,
			patrol = {
				Vector3.new(-30, 0, 0),
				Vector3.new(25, 0, 25),
				Vector3.new(25, 0, -30),
				Vector3.new(-30, 0, 45),
			},
			loadout = loaded(person, gun),
			uniform = uniform,
		})
	end
	a:run(limit or 600, function()
		return a:left("player") == 0 or a:left("enemy") == 0
	end)
	fights.last = a
	return {
		won = a:left("enemy") == 0,
		alive = one.alive,
		left = a:left("enemy"),
		seconds = a.now,
		hits = #(one.taken or {}),
	}
end

-- Drifters at a fire, and one player who comes up to them: `bold` walks upright with
-- a light on, else crouched in the dark. Opens fire from `from` studs, or once seen.
function fights.camp(
	count: number,
	gear: string,
	seed: number,
	dark: boolean,
	bold: boolean,
	from: number
): any
	local a = arena.new(WIDE, seed, 440)
	a.dark = dark
	-- Bits of rubble, boards and broken glass, as in the town.
	a.floor = function(at: any): string
		local cell = math.sin(math.floor(at.X / 6) * 12.9898 + math.floor(at.Z / 6) * 78.233 + seed)
			* 43758.5453
		cell -= math.floor(cell)
		return if cell < 0.03
			then "glass"
			elseif cell < 0.15 then "rubble"
			elseif cell < 0.3 then "wood"
			else "concrete"
	end
	local fire
	repeat
		fire = Vector3.new(-60 + a.random() * 120, 0, -60 + a.random() * 120)
		local room = true
		for angle = 0, 330, 30 do
			local way = Vector3.new(math.cos(math.rad(angle)), 0, math.sin(math.rad(angle)))
			room = room and arena.free(a, fire.X + way.X * 9, fire.Z + way.Z * 9)
		end
	until room and arena.free(a, fire.X, fire.Z)
	a.haunts = { { kind = "fire", at = fire, high = 2.75 } }
	local group = a:squad()
	for i = 1, count do
		local kind = Kinds.get("drifter")
		local person, gun, uniform = AiKit.make(kind, 0.5, a.random, uid)
		a:add({
			name = `drifter{i}`,
			side = "enemy",
			kind = kind,
			skill = Kinds.skill(kind, 0.5, a.random),
			torch = dark and a.random() < 0.9,
			at = fire + Vector3.new(5 + i * 0.5, 0, i * 2 - 4),
			squad = group,
			patrol = { fire + Vector3.new(7, 0, 5), fire + Vector3.new(-5, 0, -7) },
			loadout = loaded(person, gun),
			uniform = uniform,
		})
	end
	a:run(150, function()
		return group.outing ~= nil and group.outing.since ~= nil
	end)
	a:run(15 + a.random() * 40)
	local spot
	repeat
		local angle = a.random() * 6.28
		spot = fire + Vector3.new(math.cos(angle) * 150, 0, math.sin(angle) * 150)
	until arena.free(a, spot.X, spot.Z)
		and not arena.clear(a, spot + EYE, fire + EYE)
		and arena.path(a, spot, fire) ~= nil
	local result = { seen = nil :: number?, slept = 0 }
	a:add({
		name = "player",
		side = "player",
		kind = PLAYER,
		skill = fights.players.usual,
		at = spot,
		look = (fire - spot).Unit,
		patrol = { fire },
		lamp = bold or nil,
		loadout = playerKit(gear),
		plan = function(self: any, p: any, order: any): any
			if p.starts then
				return order
			end
			local near, seen = math.huge, false
			for _, other in self.people do
				if other.side ~= p.side and other.alive then
					local contact = other.mind.memory.contacts[p]
					local away = (other.position - p.position).Magnitude
					seen = seen or contact ~= nil and contact.level >= 1
					if arena.sees(self, p.position + EYE, other.position + Vector3.new(0, 2.4, 0)) then
						near = math.min(near, away)
					end
				end
			end
			-- Found out before it was ready: takes a moment to see that.
			p.caught = p.caught or (if seen then self.now else nil)
			local ready = near < from or p.mind.hurtAt > 0
			if ready or p.caught and self.now - p.caught > 0.7 then
				p.starts, result.seen = true, if p.caught then (p.position - fire).Magnitude else nil
				result.from = (p.position - fire).Magnitude
				for _, other in self.people do
					result.slept += if other.order and other.order.idle == "sleep" then 1 else 0
				end
				return order
			end
			local new = table.clone(order)
			new.state, new.target, new.throw, new.lean = "creep", nil, nil, nil
			new.move, new.pace, new.crouch, new.look = fire, "walk", not bold, fire + EYE
			return new
		end,
	})
	a:run(240, function()
		return a:left("player") == 0 or a:left("enemy") == 0
	end)
	fights.last = a
	result.won = a:left("enemy") == 0 and a:left("player") > 0
	result.lost = a:left("player") == 0
	return result
end

-- Streets between houses, in the dusk.
local TOWN = {}
do
	local yard = BOXES
	BOXES = TOWN
	for x = -90, 90, 45 do
		for z = -90, 90, 45 do
			local odd = (x + z) / 45 % 2 == 0
			box(x, z, if odd then 27 else 20, if odd then 18 else 27, 12)
			box(x + 22, z + (if odd then 6 else -8), 3, 6, 3.6)
		end
	end
	BOXES = yard
end

-- Somebody goes from crate to crate while the Moles are about. Ends when either
-- side is dead or the last crate is empty.
function fights.hunt(
	moles: number,
	player: string,
	gear: string,
	seed: number,
	careful: boolean?
): { alive: boolean, killed: number, searched: number, hits: number, seconds: number }
	local a = arena.new(TOWN, seed, 260)
	a.light = 0.3
	local streets = {}
	for x = -112.5, 112.5, 45 do
		for z = -112.5, 112.5, 45 do
			table.insert(streets, Vector3.new(x + 4, 0, z))
		end
	end
	local crates = {}
	for i = 1, 6 do
		local x = math.floor(a.random() * 4) * 45 - 67.5
		table.insert(crates, Vector3.new(x + (if i % 2 == 0 then 3 else -3), 0, a.random() * 180 - 90))
	end
	local kind = table.clone(PLAYER)
	kind.loots, kind.eyes = true, table.clone(PLAYER.eyes)
	kind.eyes.range = 280 -- in the mist
	local one = a:add({
		name = "player",
		side = "player",
		kind = kind,
		skill = fights.players[player],
		at = Vector3.new(-67.5, 0, -115),
		patrol = streets,
		crates = crates,
		lamp = careful,
		loadout = playerKit(gear),
	})
	local group = a:squad()
	for i = 1, moles do
		local mole = Kinds.get("mole")
		local person, gun, uniform = AiKit.make(mole, 0.5, a.random, uid)
		a:add({
			name = `mole{i}`,
			side = "enemy",
			kind = mole,
			skill = Kinds.skill(mole, 0.5, a.random),
			at = Vector3.new(67.5, 0, 40 * i - 40),
			squad = group,
			patrol = streets,
			loadout = loaded(person, gun),
			uniform = uniform,
		})
	end
	a:run(300, function()
		return a:left("player") == 0 or a:left("enemy") == 0 or #crates == 0
	end)
	fights.last = a
	return {
		alive = one.alive,
		killed = moles - a:left("enemy"),
		searched = one.searched or 0,
		hits = #(one.taken or {}),
		seconds = a.now,
	}
end

export type Odds = { won: number, lost: number, alive: number, seconds: number }

-- The same fight many times. `alive` is the share of the players that live.
function fights.odds(
	kinds: { string },
	size: number,
	player: string,
	gear: string,
	danger: number,
	times: number
): Odds
	local odds = { won = 0, lost = 0, alive = 0, seconds = 0 }
	for seed = 1, times do
		local f = fights.fight(kinds, size, player, gear, danger, seed)
		odds.won += (if f.won then 1 else 0) / times
		odds.lost += (if f.lost then 1 else 0) / times
		odds.alive += f.alive / size / times
		odds.seconds += f.seconds / times
	end
	return odds
end

export type Duel = {
	warned: number, -- seconds from the first look at the player to the first shot
	missed: number, -- from the first shot to the first hit
	survived: number, -- from the first shot until the player is dead
	alive: boolean, -- still, after 20 seconds
	shots: number,
	gun: string,
	taken: { string }, -- every hit, where and how much
}

-- How long someone lives who never shoots back: `kind` sees a player at `away`
-- studs who stands there, or walks across at `pace` studs a second.
function fights.duel(id: string, danger: number, away: number, pace: number, seed: number): Duel
	local a = arena.new({}, seed, 600)
	local kind = Kinds.get(id)
	local person, gun = AiKit.make(kind, danger, a.random, uid)
	local shooter = a:add({
		name = id,
		side = "enemy",
		kind = kind,
		skill = Kinds.skill(kind, danger, a.random),
		at = Vector3.zero,
		look = Vector3.new(0, 0, -1),
		loadout = loaded(person, gun),
	})
	local way = 1
	local target = a:add({
		name = "player",
		side = "player",
		kind = PLAYER,
		at = Vector3.new(0, 0, -away),
		look = Vector3.new(0, 0, 1),
		brain = false,
		loadout = playerKit("start"),
		walk = function(_, p, dt)
			if math.abs(p.position.X) > 15 then
				way = if p.position.X > 0 then -1 else 1
			end
			p.velocity = Vector3.new(way * pace, 0, 0)
			p.position += p.velocity * dt
		end,
	})
	a:run(20, function()
		return not target.alive
	end)
	local shot = shooter.firstShot or a.now
	return {
		warned = shot - (shooter.spotted or 0),
		missed = (shooter.firstHit or a.now) - shot,
		survived = a.now - shot,
		alive = target.alive,
		shots = shooter.shots,
		gun = shooter.gun.id,
		taken = target.taken or {},
	}
end

-- A boss with everybody around him.
function fights.party(id: string): { string }
	local party = assert(Bosses.get(id), id)
	local kinds = table.clone(party.kinds)
	for _, kind in party.help or {} do
		table.insert(kinds, kind)
	end
	return kinds
end

return fights
