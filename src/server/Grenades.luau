--!strict
-- Owns every grenade from the pocket to the bang. Clients say when they pull
-- and where they throw; the flight and what it hits are worked out here.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Characters = require("./Characters")
local Cloud = require(ReplicatedStorage.Shared.Grenades.Cloud)
local Flight = require(ReplicatedStorage.Shared.Grenades.Flight)
local Hands = require("./Hands")
local Health = require("./Health")
local Inventory = require(ReplicatedStorage.Shared.Inventory)
local InventoryServer = require("./InventoryServer")
local Items = require(ReplicatedStorage.Shared.Items)
local Kinds = require(ReplicatedStorage.Shared.Grenades)
local Near = require("./Near")
local Net = require(ReplicatedStorage.Shared.Net)
local Lit = require("./Lit")
local RateLimiter = require(ReplicatedStorage.Shared.Core.RateLimiter)
local Validate = require(ReplicatedStorage.Shared.Core.Validate)

type Live = {
	number: number,
	kind: Kinds.Grenade,
	flight: Flight.Flight,
	bangAt: number,
	by: Model?,
	lit: Lit.Lit?,
	seen: { Player }, -- who was told that it flies
}
type Held = { kind: Kinds.Grenade, character: Model, readyAt: number, lit: Lit.Lit? }
type Smoke = { smoke: Kinds.Smoke, position: Vector3, at: number }

local Grenades = {}

local EARLY = 0.12 -- seconds a throw may come early because of the network
local OUT = 1.2 -- studs in front of the eyes where it leaves the hand
local SEEN = 500 -- studs from where on nobody notices a grenade in the air
local LIGHT = 800 -- and a light on the ground
local BOOM = 4500 -- and how far a bang carries, see client/Grenades/Bangs

local numbers = 0
local flying: { [number]: Live } = {}
local held: { [Player]: Held } = {}
local picked: { [Player]: string } = {}
local clouds: { Smoke } = {}
local listeners: { (kind: string, position: Vector3, by: Model?) -> () } = {}
local pathListeners: { (from: Vector3, to: Vector3) -> () } = {}
local limit = RateLimiter.new(6, 6)

-- Runs for every grenade that goes off, for ears and eyes of enemies.
function Grenades.onBang(listener: (kind: string, position: Vector3, by: Model?) -> ())
	table.insert(listeners, listener)
end

-- Called for every piece of a grenade's way, for things it breaks on the way.
function Grenades.onPath(listener: (from: Vector3, to: Vector3) -> ())
	table.insert(pathListeners, listener)
end

-- Every grenade that hasn't gone off yet, for eyes of enemies.
function Grenades.live(): { { kind: string, position: Vector3 } }
	local list = {}
	for _, live in flying do
		table.insert(list, { kind = live.kind.kind, position = live.flight.position })
	end
	return list
end

-- True when smoke hides one place from another.
function Grenades.smoked(from: Vector3, to: Vector3): boolean
	local now = os.clock()
	for _, cloud in clouds do
		if Cloud.hides(cloud.position, Cloud.radius(cloud.smoke, now - cloud.at), from, to) then
			return true
		end
	end
	return false
end

-- Only solid things stop a grenade; it goes past people, like on every screen.
local function cast(from: Vector3, move: Vector3): RaycastResult?
	local params = RaycastParams.new()
	params.CollisionGroup = "Debris"
	params.RespectCanCollide = true
	return workspace:Raycast(from, move, params)
end

-- A live grenade leaves somebody's hand. Players come here through their
-- remotes, enemies directly. `lit` is a light that already burns in the hand.
function Grenades.throw(by: Model, id: string, origin: Vector3, velocity: Vector3, lit: Lit.Lit?)
	local kind = assert(Kinds.get(id), `no grenade {id}`)
	numbers += 1
	local seen = Near.players(origin, SEEN)
	flying[numbers] = {
		number = numbers,
		kind = kind,
		flight = Flight.new(origin, velocity),
		bangAt = os.clock() + kind.fuse,
		by = by,
		lit = if kind.light then lit or Lit.new(kind, nil) else nil,
		seen = seen,
	}
	for _, player in seen do
		Net.event("GrenadeFly"):FireClient(player, numbers, id, origin, velocity)
	end
end

-- Smoke stands there for everybody who comes by later. A bang far away is only heard,
-- and nobody hears exactly where; a light that far off isn't noticed at all.
local function tellBang(number: number, kind: Kinds.Grenade, position: Vector3, seen: { Player })
	for _, player in Players:GetPlayers() do
		local ear = Near.position(player)
		local away = if ear then (ear - position).Magnitude else math.huge
		if kind.smoke or table.find(seen, player) or away <= (if kind.light then LIGHT else BOOM) then
			local at = if ear and not kind.smoke then Near.rough(position, ear) else position
			Net.event("GrenadeBang"):FireClient(player, number, kind.id, at)
		end
	end
end

local function bang(live: Live)
	flying[live.number] = nil
	if live.lit then
		Lit.lie(live.lit, live.flight.position)
	end
	local position = live.flight.position
	tellBang(live.number, live.kind, position, live.seen)
	if live.kind.frag then
		Health.blast(position, live.kind.frag, live.by, live.kind.name)
	elseif live.kind.smoke then
		table.insert(clouds, { smoke = live.kind.smoke, position = position, at = os.clock() })
	end
	for _, listener in listeners do
		task.spawn(listener, live.kind.kind, position, live.by)
	end
end

-- One that nobody threw goes off right here: smoke and light beside a supply crate.
function Grenades.flare(id: string, position: Vector3)
	numbers += 1
	local kind = assert(Kinds.get(id), `no grenade {id}`)
	bang({
		number = numbers,
		kind = kind,
		flight = Flight.new(position, Vector3.zero),
		bangAt = 0,
		by = nil,
		lit = if kind.light then Lit.new(kind, nil) else nil,
		seen = {},
	})
end

-- Everything they carry, counted by kind.
local function carried(player: Player): { [string]: { Items.Item } }
	local found: { [string]: { Items.Item } } = {}
	local person = InventoryServer.person(player)
	if person then
		Inventory.walk(person, function(item)
			local def = Items.get(item.id)
			if def and def.grenade then
				found[def.grenade] = found[def.grenade] or {}
				table.insert(found[def.grenade], item)
			end
			return false
		end)
	end
	return found
end

-- The kind they chose while they still have one, or the next they have.
local function choose(player: Player, nextOne: boolean): (string?, { Items.Item })
	local have = carried(player)
	local at = 0
	for i, kind in Kinds.list do
		if kind.id == picked[player] then
			at = i
			if have[kind.id] and not nextOne then
				return kind.id, have[kind.id]
			end
		end
	end
	for step = 1, #Kinds.list do
		local kind = Kinds.list[(at + step - 1) % #Kinds.list + 1]
		if have[kind.id] then
			picked[player] = kind.id
			return kind.id, have[kind.id]
		end
	end
	return nil, {}
end

local function onPick(player: Player, wanted: unknown)
	if limit:allow(player, os.clock()) then
		local asked = type(wanted) == "string" and Kinds.get(wanted) ~= nil
		if asked then
			picked[player] = wanted :: string
		end
		local id, items = choose(player, not asked)
		Net.event("GrenadePick"):FireClient(player, id, #items)
	end
end

local function onPull(player: Player)
	local character, person = player.Character, InventoryServer.person(player)
	if not limit:allow(player, os.clock()) or character == nil or person == nil then
		return
	end
	local id, items = choose(player, false)
	if id == nil then
		Net.event("GrenadePick"):FireClient(player, nil, 0)
		return
	end
	if not Health.alive(character) or not Hands.take(player, "grenade", `pull {id}`) then
		return
	end
	Inventory.remove(person, items[1].uid)
	InventoryServer.touched(player)
	local kind = Kinds.get(id) :: Kinds.Grenade
	held[player] = {
		kind = kind,
		character = character,
		readyAt = os.clock() + Kinds.wait(kind),
		lit = if kind.light then Lit.new(kind, player) else nil,
	}
	Net.event("GrenadePull"):FireClient(player, id)
	Net.event("GrenadePick"):FireClient(player, id, #items - 1)
end

local function letGo(player: Player): Held?
	local hold = held[player]
	held[player] = nil
	if hold then
		Net.event("GrenadePull"):FireClient(player, nil)
	end
	return hold
end

local function onThrow(player: Player, direction: unknown, toss: unknown)
	local hold = held[player]
	local from = hold and Near.eye(hold.character)
	if hold == nil or from == nil or not Validate.direction(direction) then
		return
	end
	if os.clock() < hold.readyAt - EARLY then
		return
	end
	letGo(player)
	Hands.act(hold.character, if toss == true then "toss" else "throw")
	local aim = (direction :: Vector3).Unit
	-- Right in front of a wall it leaves from the eyes, never from behind the wall.
	local origin = if cast(from, aim * (OUT + 0.3)) then from else from + aim * OUT
	Grenades.throw(hold.character, hold.kind.id, origin, Kinds.velocity(aim, toss == true), hold.lit)
	task.delay(Kinds.AFTER, function()
		Hands.free(player, "grenade")
	end)
end

-- Something else that goes off like a fragmentation grenade: a mine, or one on a
-- wire that somebody put there.
function Grenades.burst(position: Vector3, frag: Kinds.Frag, name: string, by: Model?)
	tellBang(0, Kinds.get("grenade_frag") :: Kinds.Grenade, position, {})
	Health.blast(position, frag, by, name)
	for _, listener in listeners do
		task.spawn(listener, "frag", position, by)
	end
end

function Grenades.start()
	Net.event("GrenadePick").OnServerEvent:Connect(onPick)
	Net.event("GrenadePull").OnServerEvent:Connect(onPull)
	Net.event("GrenadeThrow").OnServerEvent:Connect(onThrow)
	Characters.onSpawn(function(player)
		local hold = letGo(player) -- one from the life before is gone
		if hold and hold.lit then
			Lit.out(hold.lit)
		end
	end)
	-- The pin is out: whoever dies with it in the hand drops it at their feet.
	Health.onDeath(function(character, death)
		local player = death.player
		local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local hold = player and letGo(player)
		if player and hold then
			Hands.free(player, "grenade")
			if root then
				Grenades.throw(character, hold.kind.id, root.Position, Vector3.zero, hold.lit)
			end
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		local hold = held[player]
		if hold and hold.lit then
			Lit.out(hold.lit)
		end
		picked[player], held[player] = nil, nil
		limit:forget(player)
	end)
	RunService.Heartbeat:Connect(function(dt)
		local now = os.clock()
		for _, live in table.clone(flying) do
			local from = live.flight.position
			Flight.step(live.flight, dt, cast)
			for _, listener in pathListeners do
				listener(from, live.flight.position)
			end
			if live.lit then
				Lit.move(live.lit, live.flight.position)
			end
			-- A light is only somewhere once it has stopped rolling.
			local rolls = live.lit and not live.flight.resting and now < live.bangAt + Kinds.ROLLS
			if now >= live.bangAt and not rolls then
				bang(live)
			end
		end
		for player, hold in table.clone(held) do
			if hold.character.Parent == nil then
				-- They got out of the raid with it.
				letGo(player)
				if hold.lit then
					Lit.out(hold.lit)
				end
				Hands.free(player, "grenade")
			elseif hold.lit and not Lit.carry(hold.lit, hold.character) then
				letGo(player) -- burnt down in the hand
				Hands.free(player, "grenade")
			end
		end
		for i = #clouds, 1, -1 do
			if now - clouds[i].at >= clouds[i].smoke.seconds then
				table.remove(clouds, i)
			end
		end
	end)
end

return Grenades
