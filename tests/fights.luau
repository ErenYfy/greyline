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
	local group = a:squad()
	for i, id in kinds do
		local kind = if id == "miner" then MINER else Kinds.get(id)
		local person, gun, uniform = AiKit.make(kind, danger, a.random, uid)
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
