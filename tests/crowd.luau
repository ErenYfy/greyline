--!strict
-- A raid full of pretend players who do everything a player can, at random and
-- partly as cheaters, on the real server. It keeps count of every item, so
-- anything lost or doubled shows up at once.
local fs = require("@lune/fs")

local arena = require("./arena")
local field = require("./field")
local harness = require("./harness")
local instances = require("./instances")
local rummage = require("./rummage")
local Fit = harness.shared("Gunsmith/Fit")
local GunLoad = harness.shared("Inventory/GunLoad")
local Insurance = harness.shared("Economy/Insurance")
local Here = harness.shared("Map/Here")
local Inventory = harness.shared("Inventory")
local Items = harness.shared("Items")
local Parts = harness.shared("Gunsmith/Parts")
local Kinds = harness.shared("Ai/Kinds")
local Kit = harness.shared("Ai/Kit")
local LootRoll = harness.shared("Inventory/LootRoll")
local Movement = harness.shared("Movement")
local CFrame, Vector3 = harness.CFrame, harness.Vector3

local crowd = {}

-- Nobody here plays long enough for the real one: it comes at once, in every raid.
-- Only while the crowd plays, because other specs may run in the same process.
local Train = harness.shared("Raid/Train")
local realPlan = Train.plan
local function soon(startedAt: number, random: () -> number): any
	local stands = startedAt + 15 + random() * 15
	return { stands = stands, leaves = stands + Train.WHISTLE + 5 }
end

local FRAME = 1 / 20
local BUSY = 90 -- seconds; nothing in the hands takes that long
local ACT = 0.5 -- seconds between what someone does
local FLAT = Vector3.new(1, 0, 1)
local EXITS = {
	rail_tunnel = Vector3.new(230, 5, 0),
	freight_gate = Vector3.new(-230, 5, 0),
	south_checkpoint = Vector3.new(0, 5, 230),
	radio_mast = Vector3.new(0, 5, -230),
	army_train = Vector3.new(190, 5, 190),
}
local SPOTS = { garden_hut = Vector3.new(0, 5, 120), line_hut = Vector3.new(0, 5, -120) }
local SLOTS = {
	"primary",
	"secondary",
	"holster",
	"melee",
	"helmet",
	"headset",
	"eyes",
	"face",
	"armor",
	"rig",
	"backpack",
	"armband",
	"secure",
	"magazine",
}
-- All that a client can send, from the list in the shared code.
local REMOTES: { string } = {}
local list = assert(string.match(fs.readFile("src/shared/Net.luau"), "FROM_CLIENT[^=]*= (%b{})"))
for name in string.gmatch(list, "(%w+) = true") do
	table.insert(REMOTES, name)
end
local ACTIONS = {
	"move",
	"merge",
	"pick",
	"drop",
	"give",
	"load",
	"unload",
	"stop",
	"look",
	"leave",
	"hold",
	"fit",
	"examine",
	"unpack",
	"label",
	"send",
	"empty",
	"swap",
	"search",
}

local function walls(): { any }
	local list = {}
	for x = -2, 2 do
		for z = -2, 2 do
			if (x + z) % 2 == 0 and x ~= 0 then
				local at = Vector3.new(x * 70, 0, z * 70)
				table.insert(
					list,
					field.block("Wall", at + Vector3.new(-12, 0, -4), at + Vector3.new(12, 14, 4))
				)
			end
		end
	end
	-- A narrow way at each quest spot, for tripwires.
	for _, at in SPOTS do
		for _, side in { -6, 6 } do
			table.insert(
				list,
				field.block("Wall", Vector3.new(side - 1, 0, at.Z - 12), Vector3.new(side + 1, 12, at.Z + 12))
			)
		end
	end
	-- A yard in the middle for the enemies.
	for _, side in { -1, 1 } do
		local out, long = side * 62, 58
		table.insert(
			list,
			field.block("Wall", Vector3.new(out - 2, 0, -long), Vector3.new(out + 2, 20, long))
		)
		table.insert(
			list,
			field.block("Wall", Vector3.new(-long, 0, out - 2), Vector3.new(long, 20, out + 2))
		)
	end
	return list
end

-- Rounds in magazines, chambers and loose stacks, and money.
local function amount(root: any): number
	local total = 0
	Inventory.walk(root, function(item)
		total += #(item.rounds or {}) + (if item.chamber then 1 else 0)
		if Items.get(item.id) and Items.get(item.id).ammo then
			total += Inventory.count(item)
		end
		return false
	end)
	return total
end

-- Things that are used up, or melt into another stack.
local function mayVanish(id: string): boolean
	local def = Items.get(id)
	return def == nil
		or def.stack > 1
		or def.medical ~= nil
		or def.food ~= nil
		or def.grenade ~= nil
		or def.key ~= nil
		or id == "field_radio"
end

local function everything(root: any): { any }
	local list = {}
	Inventory.walk(root, function(item)
		table.insert(list, item)
		return false
	end)
	return list
end

-- Where parts go on a gun or on another part, and what is in `list` for it.
function crowd.fits(item: any, list: { any }): { { slot: string, part: any? } }
	local data, part = Fit.data(item.id), Parts.get(item.id)
	local found = {}
	for _, slot in if data then data.slots elseif part then part.slots or {} else {} do
		table.insert(found, { slot = slot.name })
		for _, other in list do
			local its = Parts.get(other.id)
			if its and table.find(slot.kinds, its.kind) then
				table.insert(found, { slot = slot.name, part = other })
			end
		end
	end
	return found
end

-- With `plain` they come with nothing but what is in their save.
function crowd.new(count: number, seed: number, together: any?, plain: boolean?): any
	local random = arena.random(seed)
	local world = field.new(walls(), seed, together)
	world.frame = FRAME
	world.workspace:SetAttribute("Places", "station_street,miners_flats,station")
	Here.follow(world.workspace)
	for i = 1, 8 do
		field.marker(
			world,
			"PlayerSpawn",
			CFrame.Angles(0, i * math.pi / 4, 0):PointToWorldSpace(Vector3.new(0, 0, -330)),
			{}
		)
	end
	instances.new("Model", "Train", world.workspace):AddTag("ArmyTrain")
	for id, at in EXITS do
		field.marker(world, "Extract", at, { Id = id })
	end
	for _, part in world.workspace:GetChildren() do
		if part:HasTag("Extract") then
			part.Size = Vector3.new(30, 14, 30)
		end
	end
	for id, at in SPOTS do
		field.marker(world, "QuestSpot", at, { Id = id })
	end
	for i = 1, 8 do
		local at = CFrame.Angles(0, i * math.pi / 4, 0):PointToWorldSpace(Vector3.new(0, 0, 100))
		local key = if i % 2 == 0 then "key_freight_gate" else nil
		field.marker(world, "DoorPoint", at, { Prop = "steel_door", Key = key })
		if i == 1 then
			field.marker(world, "MainsDoor", at, {})
		end
	end
	-- More of them where everybody walks: wood, one with a key that a boot breaks, glass.
	for i, at in
		{
			Vector3.new(190, 0, 178),
			Vector3.new(-218, 0, 0),
			Vector3.new(0, 0, 218),
			Vector3.new(0, 0, -218),
			Vector3.new(218, 0, 0),
			Vector3.new(0, 0, 108),
			Vector3.new(0, 0, -108),
			Vector3.new(190, 0, 200),
		}
	do
		for j = -1, 1 do
			field.marker(world, "DoorPoint", at + Vector3.new(j * 5, 0, j * 4), {
				Prop = if j == 1 then "steel_door" else "inner_door",
				Key = if i % 2 == 0 and j == 0 then "key_freight_gate" else nil,
				Weak = if i % 4 == 0 then true else nil,
				Ajar = if (i + j) % 3 == 0 and not (i % 2 == 0 and j == 0) then 40 else nil,
				Swing = if i % 3 == 0 then 1 else nil,
			})
		end
	end
	local boss = ({ "foreman", "dispatcher", "brandt", "ferryman" })[seed % 4 + 1]
	field.marker(world, "EnemySpawn", Vector3.new(0, 0, 0), { Zone = "z1", Danger = 1, Kind = "lookout" })
	local other = ({ "drifter", "cordon", "cutter", "cordon" })[seed // 4 % 4 + 1]
	for i, kind in { "drifter", other, "drifter", boss } do
		local at = Vector3.new(if i % 2 == 0 then 35 else -35, 0, if i > 2 then 35 else -35)
		field.marker(world, "EnemySpawn", at, { Zone = `z{i}`, Danger = 1, Kind = kind })
		field.marker(world, "EnemyPatrol", at * 3, { Zone = `z{i}` })
		field.marker(world, "EnemyPatrol", at, { Zone = `z{i}` })
	end
	local blocks = walls()
	local furniture = rummage.furnish(world, function(at: any): boolean
		for _, block in blocks do
			if
				at.X > block.low.X - 4
				and at.X < block.high.X + 4
				and at.Z > block.low.Z - 4
				and at.Z < block.high.Z + 4
			then
				return false
			end
		end
		return true
	end)
	local n, kinds = 0, {}
	for kind in LootRoll.places do
		table.insert(kinds, kind)
	end
	table.sort(kinds)
	for x = -200, 200, 40 do
		for z = -190, 190, 38 do
			n += 1
			local at = Vector3.new(x, 1, z)
			field.marker(world, "LootPoint", at, { Kind = kinds[n % #kinds + 1] })
		end
	end

	local self: any = {
		world = world,
		random = random,
		count = count,
		players = {},
		furniture = furniture,
		roots = {}, -- open things in the world, by uid
		known = {}, -- uid to id of everything there was at the last check
		entered = 0, -- rounds that came in with players and dead enemies
		out = 0, -- rounds that left with those who got out
		shots = 0,
		why = {},
		tally = {}, -- messages by name
		done = {}, -- what happened how often
		mine = {}, -- uids of players' persons
		cheats = 0.15,
		quests = 0.3, -- how often they walk to a quest spot, else anywhere
		leave = 0.35, -- how often they walk to a way out
		searches = 0.4, -- how often they walk to something to search
		anger = 0.25, -- how often they shoot
	}
	setmetatable(self, { __index = crowd })
	-- Grenades that hang on wires are nowhere else.
	self.wires = function(): { any }
		local found = {}
		for _, thing in world.workspace:GetChildren() do
			if thing:HasTag("Tripwire") then
				table.insert(found, thing)
			end
		end
		return found
	end

	local server = world.load("InventoryServer")
	self.server = server
	local open, close, wear, extract = server.open, server.close, server.wear, server.extract
	function server.open(item: any, at: any, ...: any)
		self.roots[item.uid] = item
		if item.id == "@person" and not self.mine[item.uid] then
			self.entered += amount(item)
			crowd.note(self, "enemy bodies")
		end
		return open(item, at, ...)
	end
	function server.close(uid: string)
		self.roots[uid] = nil
		return close(uid)
	end
	function server.wear(player: any, person: any)
		self.mine[person.uid] = true
		self.entered += amount(person)
		crowd.note(self, if world.load("Drifters").is(player) then "lives as a drifter" else "lives")
		return wear(player, person)
	end
	-- What a living enemy takes is out of the count until its own body is there.
	local collect = server.collect
	function server.collect(uid: string, person: any, order: any, most: number)
		local root = self.roots[uid]
		local before, rounds = everything(root), amount(root)
		collect(uid, person, order, most)
		self.entered -= rounds - amount(root)
		for _, item in before do
			if not Inventory.contains(root, item.uid) then
				self.known[item.uid] = nil
				crowd.note(self, "taken by enemies")
			end
		end
	end
	-- The dead keep their secure box, and the rounds in it.
	local die = server.die
	function server.die(player: any, at: any): any
		local person = server.person(player)
		local rounds, drifter = 0, world.load("Drifters").is(player)
		for _, slot in if person and not drifter then Inventory.KEPT else {} do
			local kept = person.parts and person.parts[slot]
			rounds += if kept then amount(kept) else 0
		end
		if rounds > 0 then
			self.out += rounds
			crowd.note(self, "rounds kept in the secure box")
		end
		return die(player, at)
	end
	function server.extract(player: any)
		local person = server.person(player)
		if person then
			self.out += amount(person)
			local drifter = world.load("Drifters").is(player)
			crowd.note(self, if drifter then "extracted as a drifter" else "extracted")
		end
		return extract(player)
	end
	-- Whoever loses the connection is out of the count until they are back, or
	-- until their body is there.
	local let = server.let
	function server.let(player: any)
		local person = server.person(player)
		if person then
			self.out += amount(person)
			self.mine[person.uid] = nil
			for _, item in everything(person) do
				self.known[item.uid] = nil
			end
			crowd.note(self, "soldiers left standing")
		end
		return let(player)
	end
	local lay = server.layBody
	function server.layBody(body: any, character: any, at: any)
		if self.world.load("Health").alive(character) == false and self.mine[body.uid] == nil then
			crowd.note(self, "soldiers killed without their player")
		end
		return lay(body, character, at)
	end
	-- A raid that goes on in a new server has nothing left to find.
	local loot = world.load("Loot")
	local empty = loot.empty
	function loot.empty()
		local before: { [string]: any } = {}
		for uid, root in self.roots do
			before[uid] = { amount = amount(root), items = everything(root), root = root }
		end
		empty()
		for uid, old in before do
			local left = self.roots[uid]
			self.entered -= old.amount - (if left then amount(left) else 0)
			for _, item in old.items do
				if left == nil or not Inventory.contains(left, item.uid) then
					self.known[item.uid] = nil
				end
			end
		end
		crowd.note(self, "raids that went on")
	end
	-- The supply crate has its own things in it.
	local loot = world.load("Loot")
	local put = loot.put
	function loot.put(root: any, at: any)
		self.entered += amount(root)
		crowd.note(self, "supply crates landed")
		put(root, at)
	end
	-- What is hidden for a quest is gone for good.
	local quests = harness.shared("Progress/Quests")
	local place = quests.place
	function quests.place(progress: any, step: any, person: any): boolean
		local before = everything(person)
		local placed = place(progress, step, person)
		if placed then
			for _, item in before do
				if not Inventory.contains(person, item.uid) then
					self.known[item.uid] = nil
				end
			end
			crowd.note(self, "hidden for a quest")
		end
		return placed
	end
	local guns = {}
	for _, def in Items.list do
		if def.gun then
			table.insert(guns, def.id)
		end
	end
	-- Everyone brings more than the start kit, picked from all there is.
	world.load("Saves").onLoaded(function(player, data)
		if plain then
			return
		end
		data.progress.quests.ilse_shop = { counts = { 0, 0 } }
		data.progress.quests.tinker_coffee = { counts = { 0, 0 } }
		for _, slot in { "rig", "backpack", "secure", "melee", "helmet", "armor" } do
			local fitting = {}
			for _, def in Items.list do
				if table.find(def.slots, slot) then
					table.insert(fitting, def)
				end
			end
			local def = fitting[math.floor(random() * #fitting) + 1]
			if def and not (data.person.parts or {})[slot] then
				local item = Inventory.new(def.id, `{slot}_{random()}`)
				Inventory.put(data.person, item, { holder = data.person.uid, slot = slot })
			end
		end
		-- A gun of any kind on the back, loaded, and a spare magazine.
		if random() < 0.7 then
			local kind = table.clone(Kinds.get("drifter"))
			kind.guns = guns
			local other, gun = Kit.make(kind, 1, random, function()
				return `gun_{random()}`
			end)
			local slots = Items.get(gun.id).slots
			local slot = slots[math.floor(random() * #slots) + 1]
			Inventory.remove(data.person, ((data.person.parts or {})[slot] or gun).uid)
			Inventory.put(data.person, gun, { holder = data.person.uid, slot = slot })
			for _, item in everything(other) do
				if
					Items.get(item.id)
					and Items.get(item.id).magazine
					and not Inventory.contains(gun, item.uid)
				then
					Inventory.stow(data.person, Inventory.copy(item))
					break
				end
			end
		end
		for _, id in
			{
				"grenade_frag",
				"grenade_frag",
				"light_flare",
				"light_stick",
				"key_freight_gate",
				"field_radio",
				"marks",
				"medkit_pocket",
				"medkit_field",
				"coffee_can",
			}
		do
			local item = Inventory.new(id, `extra_{random()}`)
			item.count = if id == "marks" then 7000 else item.count
			Inventory.stow(data.person, item)
		end
		for _ = 1, 12 do
			local def = Items.list[math.floor(random() * #Items.list) + 1]
			local item = Inventory.new(def.id, `extra_{random()}`)
			if def.stack > 1 then
				item.count = 1 + math.floor(random() * math.min(def.stack, 9000))
			end
			Inventory.stow(data.person, item)
		end
		if random() < 0.7 then
			for _, item in Insurance.open(data.person, player.UserId) do
				item.insured = player.UserId
			end
		end
	end)
	world.load("GunServer").onShot(function(by)
		if by:GetAttribute("Enemy") == nil then -- also of somebody who is gone already
			self.shots += 1
		end
	end)
	world.load("Health").onDeath(function(_, death)
		if death.cause == "train" then
			crowd.note(self, "run over by the train")
		end
		crowd.note(self, if death.player then `death by {death.cause}` else "enemies killed")
	end)
	world.boot({ Range = { build = function() end, hit = function() end } })
	for _, item in self.roots do
		self.entered += amount(item)
	end
	for id = 1, count do
		crowd.join(self, id)
	end
	return self
end

function crowd.note(self: any, what: string)
	self.log = self.log or {}
	table.insert(self.log, `{self.world.now} {what}`)
	self.done[what] = (self.done[what] or 0) + 1
end

function crowd.join(self: any, id: number)
	self.world.workspace:SetAttribute("TestDrifter", self.random() < 0.3)
	local player = self.world.join(id)
	player.thinkAt = self.world.now + self.random() * ACT
	player.blind = self.random() < 0.1 -- never says that they see the raid
	self.players[id] = player
	crowd.age(self.world, player)
end

-- Two of three know the town. To newcomers alone no boss ever comes.
function crowd.age(world: any, player: any)
	local data = world.load("Saves").data(player)
	if data and player.UserId % 3 ~= 0 then
		data.progress.record.raids = math.max(data.progress.record.raids, 9)
	end
end

function crowd.quit(self: any, id: number)
	local player = self.players[id]
	self.players[id] = nil
	self.world.quit(player)
	crowd.note(self, "quit")
end

local function pick(self: any, list: { any }): any
	return if #list == 0 then nil else list[math.floor(self.random() * #list) + 1]
end

-- What a cheater or a broken client might send.
local function junk(self: any, depth: number): any
	local r = math.floor(self.random() * 22)
	local values: { any } = {
		0 / 0,
		math.huge,
		-math.huge,
		-1,
		0,
		1,
		1.5,
		1e308,
		2 ^ 53,
		true,
		false,
		"",
		string.rep("x", 5000),
		"@person",
		Vector3.new(0 / 0, 0, 0),
		Vector3.new(1e30, 1e30, 1e30),
		Vector3.new(0, 0, -1),
		CFrame.new(),
	}
	if r < #values then
		return values[r + 1]
	elseif r == 18 then
		return nil
	elseif r == 19 and depth < 2 then
		return { junk(self, depth + 1), junk(self, depth + 1) }
	elseif r == 20 and depth < 2 then
		return {
			holder = junk(self, 2),
			slot = junk(self, 2),
			grid = junk(self, 2),
			x = junk(self, 2),
			y = junk(self, 2),
			turned = junk(self, 2),
		}
	end
	-- Something real, but not theirs.
	local other = pick(self, self.world.players)
	local person = other and self.server.person(other)
	return if person then (pick(self, everything(person)) :: any).uid else nil
end

local function cheat(self: any, player: any)
	local name = pick(self, REMOTES)
	if name == "InventoryAsk" then
		local ask: { any } = { if self.random() < 0.8 then pick(self, ACTIONS) else junk(self, 0) }
		for i = 2, 6 do
			ask[i] = junk(self, 0)
		end
		-- Their number comes first (client/InventoryClient), or anything instead.
		if self.random() < 0.5 then
			table.move(ask, 1, 6, 2)
			ask[1] = if self.random() < 0.5 then math.floor(self.random() * 1000) else junk(self, 0)
		end
		self.world.ask(player, name, table.unpack(ask, 1, 7))
	else
		self.world.ask(player, name, junk(self, 0), junk(self, 0), junk(self, 0))
	end
end

crowd.cheat = cheat

-- Roots this player can use: their own and what lies next to them.
local function reachable(self: any, player: any, person: any): { any }
	local list = { person, person }
	local at = player.Character.PrimaryPart.Position
	for _, thing in self.world.tagged("Loot") do
		if (thing.Position - at).Magnitude < 9 then
			local root = self.roots[thing:GetAttribute("Root")]
			if root then
				table.insert(list, root)
			end
		end
	end
	return list
end

function crowd.shuffle(self: any, player: any, person: any, roots: { any })
	local world = self.world
	local from, to = pick(self, roots), pick(self, roots)
	-- Mostly what they can see, sometimes what they only heard of.
	local function visible(root: any): { any }
		local view = root ~= person and self.roots and rummage.client(player).views[root.uid]
		if view and self.random() > self.cheats then
			return everything(view)
		end
		return everything(root)
	end
	local item, holder = pick(self, visible(from)), pick(self, visible(to))
	local roll = self.random()
	local function ask(...: any)
		local args = { ... }
		if self.roots == nil then
			world.ask(player, "InventoryAsk", ...)
			return
		end
		rummage.during(player, to, function()
			if from ~= person then
				rummage.ask(self, player, from, item.uid, table.unpack(args))
			else
				rummage.puts(player, item)
				world.ask(player, "InventoryAsk", table.unpack(args))
			end
		end)
	end
	if from ~= person then
		world.ask(player, "InventoryAsk", "look", from.uid)
	end
	if self.random() < 0.05 then
		ask("examine", from.uid, item.uid)
		return
	end
	if roll < 0.35 then
		local target: any = { holder = holder.uid, slot = pick(self, SLOTS) }
		if self.random() < 0.6 then
			target = {
				holder = holder.uid,
				grid = 1 + math.floor(self.random() * 4),
				x = math.floor(self.random() * 5),
				y = math.floor(self.random() * 5),
				turned = self.random() < 0.5,
			}
		end
		local count = if self.random() < 0.3 then 1 + math.floor(self.random() * 30) else nil
		ask("move", from.uid, item.uid, to.uid, target, count)
	elseif roll < 0.6 and from ~= person then
		ask("pick", from.uid, item.uid)
	elseif roll < 0.5 then
		world.ask(player, "InventoryAsk", "give", item.uid)
	elseif roll < 0.7 then
		ask("merge", from.uid, item.uid, to.uid, holder.uid)
	elseif roll < 0.78 then
		if item.id ~= "ar556_sentry" then
			ask("drop", item.uid)
		end
	elseif roll < 0.88 then
		local mags, ammo = {}, {}
		for _, inner in everything(from) do
			local def = Items.get(inner.id)
			if def and def.magazine then
				table.insert(mags, inner)
			elseif def and def.ammo then
				table.insert(ammo, inner)
			end
		end
		if #mags > 0 and #ammo > 0 then
			ask("load", from.uid, pick(self, mags).uid, pick(self, ammo).uid, 1 + self.random() * 30)
		end
	elseif roll < 0.9 then
		ask("unload", item.uid)
	elseif roll < 0.96 then
		-- A part on a gun, or off it.
		local fits = {}
		for _, inner in everything(to) do
			for _, fit in crowd.fits(inner, everything(from)) do
				table.insert(fits, { on = inner, slot = fit.slot, part = fit.part })
			end
		end
		local fit = pick(self, fits)
		if fit then
			ask("fit", from.uid, if fit.part then fit.part.uid else nil, to.uid, fit.on.uid, fit.slot)
		end
	else
		ask("hold", pick(self, SLOTS))
	end
end

local function goal(self: any, player: any): any
	local folder = self.world.workspace:FindFirstChild("Doors")
	if folder and self.random() < 0.6 then
		local here = player.Character.PrimaryPart.Position
		local list = folder:GetChildren()
		table.sort(list, function(a, b)
			return (a:FindFirstChild("Leaf").Position - here).Magnitude
				< (b:FindFirstChild("Leaf").Position - here).Magnitude
		end)
		local at = list[math.floor(self.random() * 5) + 1]:FindFirstChild("Leaf").Position
		return Vector3.new(
			at.X + self.random() * 2 - 1,
			3,
			at.Z + (if self.random() < 0.5 then 2.5 else -2.5)
		)
	end
	if self.random() < self.searches then
		local at = rummage.goal(self, player.Character.PrimaryPart.Position)
		if at then
			return at
		end
	end
	local boxes = self.world.tagged("SupplyCrate")
	if #boxes > 0 and self.random() < 0.25 then
		local angle = self.random() * math.pi * 2
		local beside = Vector3.new(math.cos(angle) * 6, 0, math.sin(angle) * 6)
		return boxes[#boxes].Position * FLAT + beside + Vector3.new(0, 3, 0)
	end
	if self.random() < self.leave then
		return pick(self, {
			EXITS.rail_tunnel,
			EXITS.freight_gate,
			EXITS.south_checkpoint,
			EXITS.radio_mast,
			EXITS.army_train,
		})
	elseif self.random() < self.quests then
		return pick(self, { SPOTS.garden_hut, SPOTS.line_hut })
	end
	return Vector3.new((self.random() - 0.5) * 400, 3, (self.random() - 0.5) * 400)
end

local function act(self: any, player: any)
	local world = self.world
	if self.random() < self.cheats then
		cheat(self, player)
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local person = self.server.person(player)
	if humanoid == nil or humanoid.Health <= 0 or person == nil then
		world.ask(player, if self.random() < 0.3 then "RaidLeave" else "RaidWatch")
		return
	elseif self.random() < 0.0005 then
		world.ask(player, "RaidLeave", "give up")
		return
	end
	local here = character.PrimaryPart.Position
	if rummage.act(self, player, person, here) then
		return
	end
	-- Stays in the way out once there.
	local stay = false
	for _, exit in EXITS do
		stay = stay or ((exit - here) * FLAT).Magnitude < 12
	end
	-- Some ways out stay closed; nobody waits there for ever.
	player.waited = if stay then (player.waited or 0) + 1 else 0
	stay = stay and player.waited % 60 < 50
	if stay then
		player.way = nil
		world.ask(player, "RaidUse")
	end
	local narrow = false
	for id, at in SPOTS do
		narrow = narrow or ((at - here) * FLAT).Magnitude < 10
		if ((at - here) * FLAT).Magnitude < 6 then
			world.ask(player, "QuestPlace", id)
			stay = stay or player.Character:GetAttribute("HandsBusy") ~= nil
		end
	end
	if not stay and #(player.way or {}) == 0 then
		player.way = world.path(here, goal(self, player)) or {}
	end
	-- The main switch of the town stands wherever they get close to first.
	local switch = world.tagged("MainsSwitch")[1]
	if switch and not switch:GetAttribute("On") and self.random() < 0.01 then
		switch.Position = here
		world.ask(player, "MainsThrow")
		if switch:GetAttribute("On") then
			crowd.note(self, "power thrown")
		end
	end
	local doors = world.workspace:FindFirstChild("Doors")
	for _, door in if doors then doors:GetChildren() else {} do
		if (door:FindFirstChild("Leaf").Position - here).Magnitude < 9 then
			crowd.note(self, "at a door")
			player.atDoor = (player.atDoor or 0) + 1
			if player.atDoor % 12 ~= 0 then
				player.way = nil
				humanoid.goal = here
			end
			local open = door:GetAttribute("Open")
			local how = pick(self, { "kick", "kick", "kick", "hand", "ease", "stop", "burst" })
			local locked, kicks, bursts =
				door:GetAttribute("Locked"), door:GetAttribute("Kicks") or 0, door:GetAttribute("Bursts") or 0
			world.ask(player, "DoorUse", door, if how == "hand" then nil else how)
			if how == "kick" and character:GetAttribute("HandsBusy") == "kick" then
				crowd.note(self, "kicks")
				if self.quits ~= false and self.random() < 0.05 then
					player.quitAt = world.now + 0.2
				end
			end
			if door:GetAttribute("Open") ~= open then
				crowd.note(self, "doors used")
			end
			if locked and not door:GetAttribute("Locked") then
				crowd.note(self, "unlocked with a key")
			end
			break
		end
	end
	local hurt = Movement.hurt(character)
	humanoid.WalkSpeed = Movement.limit(Movement.stance(character), hurt.sprint, Movement.depth(character))
		* hurt.speed

	local roll = if narrow and self.random() < 0.6 then 0.97 else self.random()
	if roll < 0.35 then
		crowd.shuffle(self, player, person, reachable(self, player, person))
	elseif roll < 0.6 then
		if self.random() > self.anger * 4 then
			return
		end
		-- Shoots at whoever is close.
		local head = character:FindFirstChild("Head").Position
		local best, distance = nil, 130
		for _, other in field.characters(world) do
			local root = other.PrimaryPart
			local away = (root.Position - here).Magnitude
			if
				other ~= character
				and other:FindFirstChildOfClass("Humanoid").Health > 0
				and away < distance
			then
				best, distance = root, away
			end
		end
		if best then
			for _ = 1, 5 do
				world.ask(player, "GunFire", head, (best.Position - head).Unit)
			end
		end
	elseif roll < 0.66 then
		world.ask(player, "GunReload", self.random() < 0.2)
		if self.random() < 0.5 then
			world.ask(player, "GunReload", "fast")
		end
	elseif roll < 0.72 then
		-- The best thing for it, or a certain one on a certain part; sometimes not to the end.
		local medical = {}
		for _, item in everything(person) do
			local def = Items.get(item.id)
			if def and (def.medical or def.food) then
				table.insert(medical, item)
			end
		end
		local item = if self.random() < 0.7 then pick(self, medical) else nil
		if item then
			world.ask(player, "HealthUse", item.uid, pick(self, { "leftLeg", "rightArm", "stomach" }))
		else
			world.ask(player, "HealthUse")
		end
		if character:GetAttribute("HandsBusy") then
			crowd.note(self, "treated")
			if self.random() < 0.3 then
				player.cancels = world.now + self.random() * 4
			end
		end
	elseif roll < 0.76 then
		if self.random() < 0.3 then
			world.ask(player, "GrenadePick")
		end
		world.ask(player, "GrenadePull")
		if character:GetAttribute("HoldsLight") then
			crowd.note(self, "lights in hand")
		end
	elseif roll < 0.82 then
		local way = Vector3.new(self.random() - 0.5, 0.2, self.random() - 0.5).Unit
		world.ask(player, "GrenadeThrow", way, self.random() < 0.5)
	elseif roll < 0.86 then
		world.ask(player, "MeleeSwing", self.random() < 0.5)
	elseif roll < 0.9 then
		world.ask(player, "MeleeStrike", Vector3.new(0, 0, -1))
	elseif roll < 0.93 then
		world.ask(player, "GunMode")
	elseif roll < 0.95 then
		world.ask(
			player,
			"Stance",
			pick(self, { "stand", "crouch", "prone" }),
			pick(self, { -1, 0, 1 }),
			self.random(),
			pick(self, { -1, 0, 1 })
		)
	elseif roll < 0.98 then
		-- Sets up a tripwire, or takes one down that is close.
		local wire = pick(self, self.wires())
		if wire and (wire.Position - here).Magnitude < 5 then
			player.way = {}
			world.ask(player, "Tripwire", wire)
			crowd.note(self, "at a tripwire")
			return
		end
		for _, item in everything(person) do
			if item.id == "grenade_frag" then
				instances.move(character, CFrame.new(character.PrimaryPart.Position)) -- looks north
				world.ask(player, "Tripwire", item.uid)
				if character:GetAttribute("HandsBusy") == "tripwire" then
					player.way, humanoid.goal = nil, here
					player.thinkAt = world.now + 6
					crowd.note(self, "setting a tripwire")
				end
				break
			end
		end
	elseif roll < 0.98 then
		world.ask(
			player,
			"MapPencil",
			self.random() * 400 - 200,
			self.random() * 400 - 100,
			pick(self, { "cross", "loot" })
		)
	elseif roll < 0.985 then
		world.ask(player, "Wanted", pick(self, { "bandage", "multitool", "marks" }))
	elseif roll < 0.99 then
		world.ask(
			player,
			"QuickKeys",
			tostring(math.floor(4 + self.random() * 6)),
			pick(self, { "bandage", "coffee_can", "grenade_frag", "light_flare", "marks" })
		)
	end
end

function crowd.step(self: any)
	local world = self.world
	for _, player in table.clone(self.players) do
		if world.now >= player.thinkAt then
			player.thinkAt = world.now + ACT * (0.5 + self.random())
			act(self, player)
		end
	end
	-- A shot that was on its way when they fell still counts.
	for _, player in self.players do
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local head = character and character:FindFirstChild("Head")
		if head and humanoid and humanoid.Health <= 0 and player.fell ~= character then
			player.fell = character
			for _ = 1, 3 do
				world.ask(
					player,
					"GunFire",
					head.Position,
					Vector3.new(self.random() - 0.5, 0, self.random() - 0.5).Unit
				)
			end
			crowd.note(self, "shot while falling")
		end
	end
	for id, player in table.clone(self.players) do
		if player.quitAt and world.now >= player.quitAt then
			player.quitAt = nil
			crowd.note(self, "quit while kicking")
			self:quit(id)
			self:join(id)
			continue
		end
		if player.cancels and world.now > player.cancels then
			player.cancels = nil
			world.ask(player, "HealthCancel")
		end
		local character, way = player.Character, player.way or {}
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if player.body ~= character then
			player.body, player.way = character, nil
		elseif humanoid and way[1] then
			if ((way[1] - character.PrimaryPart.Position) * FLAT).Magnitude < 1 then
				table.remove(way, 1)
			end
			humanoid.goal = way[1]
		end
	end
	Train.plan = soon
	world.pass(FRAME)
	Train.plan = realPlan
	for _, message in world.sent do
		self.tally[message.name] = (self.tally[message.name] or 0) + 1
		rummage.hear(self, message)
		if message.name == "RaidResult" then
			crowd.note(
				self,
				`out: {message.args[1].outcome}{if message.args[1].through then " as a run through" else ""}`
			)
			if message.args[1].through then
				-- What this server has of them. They may be on another one by now, with
				-- what was saved last.
				local data = world.load("Saves").data(message.to)
				if data then
					Inventory.walk(data.person, function(item)
						assert(not item.found, `{item.id} is found in raid after a run through`)
						return false
					end)
					crowd.note(self, "run through checked")
				end
			end
			if message.args[1].exitId == "army_train" then
				crowd.note(self, "out by train")
			end
		elseif message.name == "InventoryNo" then
			local k = `{message.args[1]} {message.args[2]}`
			self.why[k] = (self.why[k] or 0) + 1
		end
	end
	table.clear(world.sent)
end

-- Saves can only hold plain lists and named values, no half numbers of things.
function crowd.storable(value: any, path: string)
	local kind = type(value)
	if kind == "number" then
		assert(value == value and math.abs(value) < math.huge, `{path} is {value}`)
	elseif kind == "string" then
		assert(utf8.len(value), `{path} isn't text`)
	elseif kind == "table" then
		local size = 0
		for key, inner in value do
			size += 1
			assert(type(key) == "string" or #value > 0, `{path} has holes`)
			crowd.storable(inner, `{path}.{key}`)
		end
		assert(#value == 0 or #value == size, `{path} is half a list`)
	else
		assert(kind == "boolean", `{path} is a {kind}`)
	end
end

-- Every item is in one place only, fits there, and nothing went missing.
function crowd.check(self: any)
	local world = self.world
	local where: { [string]: string } = {}
	local tables: { [any]: string } = {}
	local now: { [string]: string } = {}
	local total = 0
	local function look(root: any, name: string)
		local rounds = amount(root)
		total += rounds
		self.per = self.per or {}
		self.per[name] = rounds
		Inventory.walk(root, function(item)
			assert(where[item.uid] == nil, `{item.id} {item.uid} is in {where[item.uid]} and in {name}`)
			assert(tables[item] == nil, `{item.id} is the same table in {tables[item]} and in {name}`)
			assert(item.count == nil or (item.count >= 1 and item.count % 1 == 0), `{item.count} {item.id}`)
			where[item.uid], tables[item], now[item.uid] = name, name, item.id
			return false
		end)
		local loose = Inventory.repair(Inventory.copy(root))
		assert(#loose == 0, `{loose[1] and loose[1].id} doesn't fit in {name}`)
	end
	for _, player in world.players do
		local person = self.server.person(player)
		if person then
			look(person, `player {player.UserId}`)
		end
	end
	for uid, root in self.roots do
		look(root, `{root.id} {uid}`)
	end
	-- A gun beside a dead one is on them, or was a moment ago.
	local ghosts: { [any]: number } = {}
	for _, spot in world.tagged("Loot") do
		local root = self.roots[spot:GetAttribute("Root")]
		local gun = spot.Parent and spot.Parent:FindFirstChild("HeldGun")
		local text = gun and gun:GetAttribute("Build")
		if root and gun and text then
			crowd.note(self, "guns seen beside a body")
			local id = string.split(text, ";")[1]
			local held = false
			Inventory.walk(root, function(item)
				held = held or item.id == id
				return held
			end)
			if not held then
				ghosts[gun] = (self.ghosts or {})[gun] or world.now
				assert(world.now - ghosts[gun] < 1, `{id} still lies beside a body, but was taken`)
			end
		end
	end
	self.ghosts = ghosts
	local folder = world.workspace:FindFirstChild("Doors")
	self.slow = self.slow or {}
	for _, door in if folder then folder:GetChildren() else {} do
		local turn, locked = door:GetAttribute("Turn"), door:GetAttribute("Locked")
		assert(turn == turn and math.abs(turn) <= 130, `door at {turn}`)
		assert(not locked or turn == 0, `a locked door stands at {turn}`)
		assert(
			not (locked and door:GetAttribute("Broken") and not door:GetAttribute("Mains")),
			"locked and broken"
		)
		if door:GetAttribute("Material") == "metal" and door:GetAttribute("Broken") then
			assert(door:GetAttribute("Key") == nil or not locked, "steel gave way")
		end
		assert((door:GetAttribute("Open") == true) == (turn ~= 0), "open or not")
		if door:GetAttribute("Bursts") and not door.told then
			door.told = true
			crowd.note(self, "doors kicked in")
		end
		if door:GetAttribute("Broken") and not door.told2 then
			door.told2 = true
			crowd.note(self, "locks broken")
		end
		self.slow[door] = if door:GetAttribute("Slow") then (self.slow[door] or world.now) else nil
		assert(world.now - (self.slow[door] or world.now) < 20, "eased for ever")
	end
	-- The save of somebody in the raid still has what they carried in, also what
	-- others took from them. That is only for when the server goes down.
	local inside: { [string]: boolean } = {}
	for _, player in world.players do
		inside[`player_{player.UserId}`] = self.server.person(player) ~= nil
	end
	local saved: { [string]: boolean } = {}
	local home: { [string]: string } = {}
	for key, data in world.saved do
		assert(inside[key] or not data.aside, `{key} isn't in the raid and has things set aside`)
		crowd.storable(data, key)
		local once: { [string]: boolean } = {}
		for _, root in { data.person, data.stash, table.unpack(data.lost) } do
			Inventory.walk(root, function(item)
				assert(not once[item.uid], `{item.id} is twice in the save of {key}`)
				once[item.uid], saved[item.uid] = true, true
				if not (inside[key] and root == data.person) then
					home[item.uid] = key
				end
				return false
			end)
		end
	end
	-- What a drifter brought out is on its way, and nowhere else.
	for key, data in world.saved do
		for _, parcel in data.parcels do
			for _, sent in if parcel.from == "drifter" then parcel.items else {} do
				Inventory.walk(sent, function(item)
					assert(
						not home[item.uid] and not now[item.uid],
						`{item.id} for {key} is also {home[item.uid] or now[item.uid]}`
					)
					saved[item.uid], home[item.uid] = true, `with {key}`
					return false
				end)
			end
		end
	end
	-- What the insurance sends back isn't also with whoever carried it out. Somebody who
	-- left hears of it when they log in, long before the parcel is there.
	for key, data in world.saved do
		local told: { [string]: boolean } = {}
		for _, message in world.messages[key] or {} do
			for _, uid in if message.kind == "taken" then message.uids else {} do
				told[uid] = true
			end
		end
		for _, parcel in data.parcels do
			-- Whoever isn't there reads later that somebody carried it out.
			local waits = #(world.messages[key] or {}) > 0
			for _, sent in if parcel.from == "insurance" and not waits then parcel.items else {} do
				Inventory.walk(sent, function(item)
					assert(
						not home[item.uid] or told[item.uid],
						`{item.id} {item.uid} comes back to {key}, and {home[item.uid]} has it`
					)
					self.done.insured = math.max(self.done.insured or 0, #parcel.items)
					return false
				end)
			end
		end
	end
	for uid, id in self.known do
		if now[uid] == nil and not saved[uid] and not mayVanish(id) then
			error(`{id} {uid} is gone`)
		end
	end
	self.known = now
	rummage.check(self)
	-- A burning light in a hand is gone with its hand.
	local burning: { [any]: number } = {}
	for _, light in world.tagged("Lit") do
		local id = light:GetAttribute("Holder")
		if id then
			local holder = self.players[id]
			local character = holder and holder.Character
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")
			if humanoid == nil or humanoid.Health <= 0 then
				burning[light] = (self.burning or {})[light] or world.now
				assert(world.now - burning[light] < 0.5, `a light burns in the hand of {id}, who is gone`)
			end
		end
	end
	self.burning = burning
	-- Whatever hands do comes to an end; only a grenade can be held for ever.
	for _, player in self.players do
		local character = player.Character
		local busy = character and character:GetAttribute("HandsBusy")
		if busy ~= player.busy then
			player.busy, player.busyAt = busy, world.now
		end
		assert(
			busy == nil
				or busy == "grenade"
				or world.now - player.busyAt < BUSY
				or self.server.person(player) == nil,
			`{player.UserId} has had {busy} in the hands for {BUSY} seconds`
		)
	end
	local expected = self.entered - self.out - self.shots
	if total ~= expected then
		for name, n in self.per do
			if (self.last or {})[name] ~= n then
				print("CHANGED", name, (self.last or {})[name], n)
			end
		end
		for name, n in self.last or {} do
			if self.per[name] == nil then
				print("GONE", name, n)
			end
		end
		for _, line in self.log or {} do
			print("  ", line)
		end
	end
	self.last, self.per, self.log = self.per, nil, {}
	assert(total == expected, `{total} rounds, there should be {expected}`)
end

crowd.amount = amount
crowd.junk = junk
crowd.GunLoad = GunLoad
return crowd
