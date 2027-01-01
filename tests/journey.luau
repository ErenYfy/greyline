--!strict
-- Pretend players who live through the whole game on the real servers, again and
-- again: first login, every desk of the lobby, a squad, the trip into a raid,
-- death or a way out, and back with what's left. All servers share saves, market
-- and lists, like the published game.
local arena = require("./arena")
local cloud = require("./cloud")
local crowd = require("./crowd")
local harness = require("./harness")
local screens = require("./screens")
local Server = require("./server")
local Boards = harness.shared("Progress/Boards")
local Deals = harness.shared("Traders/Deals")
local Extras = harness.shared("Hideout/Extras")
local Hideout = harness.shared("Hideout")
local Inventory = harness.shared("Inventory")
local Items = harness.shared("Items")
local Levels = harness.shared("Progress/Levels")
local Market = harness.shared("Economy/Market")
local Quests = harness.shared("Progress/Quests")
local Traders = harness.shared("Traders")
local Looks = harness.shared("Wear/Looks")
local Uniforms = harness.shared("Wear/Uniforms")

local journey = {}

local EPOCH = 1_800_000_000 -- the fake clock starts there, see server.luau
local FRAME = 0.05
local boards: { [string]: any } = {}
for _, board in Boards.list do
	boards[board.id] = board
end
local PLACES = { lobby = 1, raid = 2 }
local UNPLUG = 0.004 -- how likely someone in a raid loses the connection, each step
local POOR = 5 -- things in the stash; below that somebody gives them Marks

local allQuests: { any } = {}
for _, trader in Traders.list do
	for _, quest in Quests.offered(trader.id) do
		table.insert(allQuests, quest)
	end
end

local function everything(root: any): { any }
	local list = {}
	Inventory.walk(root, function(item)
		table.insert(list, item)
		return false
	end)
	return list
end

-- With `stormy` the servers use the real ProfileStore, on stores that are slow
-- and fail now and then.
function journey.new(count: number, seed: number, stormy: boolean?): any
	local random = arena.random(seed)
	local shared: any = Server.shared()
	shared.cloud = if stormy then cloud.new(seed + 1) else nil
	shared.places, shared.now = PLACES, 100
	local lobby = Server.new(shared)
	lobby.boot({}, "hideout")
	lobby.frame = FRAME
	local self: any = {
		random = random,
		seed = seed,
		count = count,
		shared = shared,
		lobby = lobby,
		desk = { random = random, world = lobby, server = lobby.load("InventoryServer") },
		raids = {}, -- by id
		closing = {}, -- raids everybody has left
		where = {}, -- by user id
		done = {}, -- what happened how often
		gifts = 0,
	}
	setmetatable(self, { __index = journey })
	for id = 1, count do
		journey.enter(self, id)
		lobby.pass(if stormy then 3 else FRAME)
		-- One in two has played for a while.
		local data = shared.saved[`player_{id}`]
		if id % 2 == 0 then
			data.progress.xp = Levels.start(3 + id)
			for _, room in Hideout.list do
				data.hideout.rooms[room.id] = 1 + math.floor(random() * #room.steps)
			end
		end
	end
	return self
end

function journey.note(self: any, what: string)
	self.done[what] = (self.done[what] or 0) + 1
end

function journey.enter(self: any, id: number)
	self.where[id] = { world = self.lobby, player = self.lobby.join(id), thinkAt = 0, since = self.lobby.now }
end

local function pick(self: any, list: { any }): any
	return if #list == 0 then nil else list[1 + math.floor(self.random() * #list)]
end

-- Something turns up in their stash.
local function give(self: any, data: any, id: string, count: number)
	local stack = Items.get(id).stack
	while count > 0 do
		self.gifts += 1
		local item = Inventory.new(id, `gift_{self.gifts}`)
		local some = math.min(count, stack)
		if stack > 1 then
			item.count = some
		end
		item.found = true
		Inventory.add(data.stash, item)
		count -= some
	end
end

-- Moves things about; nothing may come or go.
local function tidy(self: any, player: any, data: any)
	local roots = { data.person, data.stash }
	local function rounds(): number
		return crowd.amount(data.person) + crowd.amount(data.stash)
	end
	local before, had = rounds(), {}
	for _, root in roots do
		for _, item in everything(root) do
			had[item.uid] = item.id
		end
	end
	crowd.shuffle(self.desk, player, data.person, roots)
	assert(rounds() == before, "rounds or coins came or went in the lobby")
	for uid, id in had do
		local def = Items.get(id)
		assert(
			def == nil
				or def.stack > 1
				or Inventory.contains(data.person, uid)
				or Inventory.contains(data.stash, uid),
			`{id} is gone in the lobby`
		)
	end
end

local function trade(self: any, player: any, data: any)
	local trader = pick(self, Traders.list).id
	if self.random() < 0.7 then
		local offer = pick(self, Traders.offers(trader)).id
		self.lobby.ask(player, "TraderAsk", "buy", trader, offer, 1 + math.floor(self.random() * 2))
		return
	end
	local uids = {}
	for _, placed in data.stash.grids[1] do
		if self.random() < 0.15 and placed.item.id ~= "marks" then
			table.insert(uids, placed.item.uid)
		end
	end
	for _, item in Deals.carried(data.person) do
		if self.random() < 0.05 and item.id ~= "marks" then
			table.insert(uids, item.uid)
		end
	end
	self.lobby.ask(player, "TraderAsk", pick(self, { "sell", "repair" }), trader, uids)
end

-- What each action of the hideout needs to have a chance.
local extras: { [string]: (self: any, data: any) -> string? } = {
	workout = function(self)
		return pick(self, Extras.trains)
	end,
	send = function(self)
		return pick(self, Extras.errands).id
	end,
	hang = function(self, data)
		local id = pick(self, Extras.trophies)
		give(self, data, id, 1)
		return id
	end,
	unhang = function(self, data)
		return pick(self, data.hideout.shown)
	end,
	rack = function(self, data)
		local guns = {}
		for _, item in everything(data.stash) do
			if Extras.isGun(item) then
				table.insert(guns, item.uid)
			end
		end
		return pick(self, guns)
	end,
	unrack = function(self, data)
		local gun = pick(self, data.hideout.guns)
		return gun and gun.uid
	end,
	swap = function(self)
		return tostring(1 + math.floor(self.random() * 3))
	end,
	leave = function(self, data)
		local placed = pick(self, data.stash.grids[1])
		return placed and placed.item.uid
	end,
	build = function(self, data)
		local room = pick(self, Hideout.list)
		local step = Hideout.next(data.hideout, room.id)
		for _, need in if step then step.goods else {} do
			give(self, data, need.id, need.count)
		end
		return room.id
	end,
	make = function(self, data)
		local recipe = pick(self, Hideout.recipes)
		for _, need in recipe.needs do
			give(self, data, need.id, need.count)
		end
		return recipe.id
	end,
}
local EXTRAS = {
	"workout",
	"send",
	"hang",
	"unhang",
	"rack",
	"unrack",
	"swap",
	"leave",
	"build",
	"build",
	"make",
	"make",
}

local function home(self: any, player: any, data: any)
	if self.random() < 0.5 then
		local what = pick(self, { "finish", "finish", "collect", "collect", "fuel", "switch" })
		self.lobby.ask(player, "HideoutAsk", what, pick(self, Hideout.list).id)
		return
	end
	local what = pick(self, EXTRAS)
	local arg = extras[what](self, data)
	local before = self.lobby.last(player, "ProgressNews")
	if arg then
		self.lobby.ask(player, "HideoutAsk", what, arg)
		if self.lobby.last(player, "ProgressNews") == before then
			journey.note(self, `hideout {what}`)
		end
	end
end

journey.home = home

local function quest(self: any, player: any, data: any)
	local open = Quests.running(data.progress)
	for _, one in open do
		for _, task in one.tasks do
			if task.kind == "give" and self.random() < 0.3 then
				give(self, data, task.item, task.count)
			end
		end
	end
	for _, one in allQuests do
		if Quests.status(data.progress, one) == "open" then
			table.insert(open, one)
		end
	end
	local one = pick(self, open)
	if one then
		self.lobby.ask(player, "ProgressAsk", pick(self, { "take", "take", "give", "finish" }), one.id)
		if Quests.done(data.progress, one.id) then
			journey.note(self, "quests finished")
		end
	end
end

local function shelves(self: any): { [string]: any }
	local sky = self.shared.cloud
	if sky == nil then
		return self.shared.market
	end
	local all = {}
	for _, shelf in Market.SHELVES do
		all[shelf.id] = cloud.read(sky, "Market_1", shelf.id)
	end
	return all
end

local function market(self: any, player: any, data: any)
	local shelf = pick(self, Market.SHELVES).id
	local offer = pick(self, shelves(self)[shelf] or {})
	local mine = pick(self, Market.sellable(data.stash))
	if offer and self.random() < 0.5 then
		self.lobby.ask(player, "MarketAsk", "buy", shelf, offer.id, offer.price)
	elseif #data.offers > 0 and self.random() < 0.3 then
		self.lobby.ask(player, "MarketAsk", "close", pick(self, data.offers).id)
	elseif mine then
		self.lobby.ask(player, "MarketAsk", "sell", mine.uid, 100)
	end
end

local function squad(self: any, player: any)
	local lobby = self.lobby
	local what = pick(
		self,
		{ "invite", "accept", "ready", "ready", "start", "start", "drift", "leave", "stop", "follow" }
	)
	local arg: any = nil
	if what == "invite" then
		arg = 1 + math.floor(self.random() * self.count)
	elseif what == "accept" then
		local view = lobby.last(player, "LobbyState")
		local invite = view and pick(self, view[1].invites)
		arg = if invite then invite.id else 0
	elseif what == "ready" then
		arg = true
	elseif what == "start" then
		arg = self.random() < 0.3
	end
	lobby.ask(player, "LobbyAsk", what, arg)
end

local TYPED =
	{ "Mara Voss", " J.  O'Neil ", "Jörg-7", "a bad one", "x", "1234", "<b>Max</b>", string.rep("n", 40) }

-- Who they are and what they wear, now and then as a broken client.
local function dress(self: any, player: any, data: any)
	if self.random() < 0.5 then
		local uniform = if self.random() < 0.8
			then pick(self, Uniforms.list).id
			else pick(self, { "", "uniform_nobody", 7, {} } :: { any })
		self.lobby.ask(player, "Uniform", uniform)
		journey.note(self, "uniforms picked")
		return
	end
	local before = data.soldier
	local look: any = Looks.write(Looks.random(function(most)
		return 1 + math.floor(self.random() * most)
	end))
	if self.random() < 0.2 then
		look = pick(self, { "calm,1", "calm,99,crew,1,none", "calm,1,crew,1,none,x", 5, {} } :: { any })
	end
	self.lobby.ask(player, "Soldier", pick(self, TYPED), look)
	if before then
		assert(data.soldier == before, "somebody is made twice")
	elseif data.soldier then
		journey.note(self, "soldiers made")
	end
end

-- The last page before a raid: everything full, whole and there with one click, sets,
-- labels and locks, and what mates lost back to them.
local function prepare(self: any, player: any, data: any)
	local lobby = self.lobby
	local roll = self.random()
	if roll < 0.5 then
		local what =
			pick(self, { "fill", "fill", "mend", "care", "spare", "again", "again", "save", "forget" })
		local before = crowd.amount(data.person) + crowd.amount(data.stash)
		lobby.ask(player, "Outfits", what, 1)
		local told = lobby.last(player, "Outfits")
		local after = crowd.amount(data.person) + crowd.amount(data.stash)
		if what == "save" or what == "forget" or (told and told[2]) then
			assert(before == after, `{what} changed the rounds or the money`)
		end
		journey.note(self, `{what}{if told and told[2] then ": " .. told[2] else ""}`)
	elseif roll < 0.65 and #data.outfits > 0 then
		lobby.ask(
			player,
			"Outfits",
			"wear",
			1 + math.floor(self.random() * #data.outfits),
			self.random() < 0.7
		)
		journey.note(self, "sets put on")
	elseif roll < 0.9 then
		local root = if self.random() < 0.7 then data.stash else data.person
		local item = pick(self, everything(root))
		if item and self.random() < 0.6 then
			lobby.ask(player, "InventoryAsk", "label", root.uid, item.uid, self.random() < 0.8)
			journey.note(self, if item.locked then "things locked" else "things unlocked")
		elseif item then
			lobby.ask(player, "InventoryAsk", "label", root.uid, item.uid, math.floor(self.random() * 14))
		end
	else
		lobby.ask(player, "InsuranceAsk", "giveBack", 1 + math.floor(self.random() * self.count))
	end
end

local function act(self: any, id: number, at: any)
	local player = at.player
	local data = self.lobby.load("Saves").data(player)
	if data == nil then
		-- They lost the connection in a raid and are asked about it.
		local asked = self.lobby.last(player, "RaidReturn")
		if asked and asked[1] then
			local yes = self.random() < 0.85
			self.lobby.ask(player, "RaidReturn", yes)
			journey.note(self, if yes then "went back in" else "gave up")
		end
		return
	end
	crowd.age(self.lobby, player)
	if #data.stash.grids[1] < POOR then
		give(self, data, "marks", 200000)
	end
	local roll = self.random()
	if roll < 0.03 then
		local view = self.lobby.last(player, "LobbyState")
		local now = EPOCH + math.floor(self.lobby.now)
		screens.all(self.random, data, id, view and view[1], shelves(self), now)
	elseif roll < 0.08 then
		dress(self, player, data)
	elseif roll < 0.15 then
		prepare(self, player, data)
	elseif roll < 0.3 then
		tidy(self, player, data)
	elseif roll < 0.45 then
		trade(self, player, data)
	elseif roll < 0.63 then
		home(self, player, data)
	elseif roll < 0.7 then
		local parcel = pick(self, data.parcels)
		if parcel then
			self.lobby.ask(player, "InsuranceAsk", "collect", parcel.id)
		else
			self.lobby.ask(player, "InsuranceAsk", "insure")
		end
		if next(data.injuries.parts) then
			journey.note(self, "injured")
			self.lobby.ask(player, "Injuries")
		end
	elseif roll < 0.8 then
		quest(self, player, data)
	elseif roll < 0.86 then
		market(self, player, data)
	elseif roll < 0.88 then
		self.lobby.ask(player, "Boards")
	else
		squad(self, player)
	end
end

local function raidOf(self: any, id: string): any
	if self.raids[id] == nil then
		journey.note(self, "raids")
		self.ids = self.ids or {}
		if self.ids[id] then
			journey.note(self, "gone back into a raid without a server")
		end
		self.ids[id] = true
		self.shared.now = self.lobby.now
		local raid = crowd.new(0, self.seed + 10 * self.done.raids, self.shared, true)
		raid.cheats, raid.leave, raid.quits = 0.03, 0.8, false
		self.raids[id] = raid
	end
	return self.raids[id]
end

-- Everyone who was sent somewhere since the last look gets there.
local function travel(self: any, world: any, raid: any?)
	local trips = table.clone(world.trips)
	table.clear(world.trips)
	for _, trip in trips do
		local player = trip.player
		local id = player.UserId
		if self.where[id].player ~= player then
			continue
		end
		local function out()
			if raid then
				raid.players[id] = nil
			end
			world.quit(player)
		end
		-- Sometimes they arrive before the old server has noticed.
		local early = self.random() < 0.3
		if not early then
			out()
		end
		if trip.place == PLACES.raid then
			local ticket = trip.options.ReservedServerId
			local new = raidOf(self, ticket)
			local there = new.world.join(id, nil, { raid = ticket })
			there.thinkAt = new.world.now + 1
			new.players[id] = there
			self.where[id] = { world = new.world, raid = new, player = there, since = self.lobby.now }
			journey.note(self, "trips to a raid")
		else
			journey.enter(self, id)
			journey.note(self, "trips back")
		end
		if early then
			out()
		end
	end
end

-- Every now and then the stores get worse or better.
local function weather(self: any)
	local sky = self.shared.cloud
	local now = self.lobby.now
	if sky == nil or now < (self.change or 0) then
		return
	end
	self.change = now + 5 + self.random() * 20
	local roll = self.random()
	sky.fails, sky.lies, sky.slow, sky.down = 0, 0, 0.4, false
	if roll < 0.3 then
		sky.fails, sky.lies = 0.3, 0.05
	elseif roll < 0.5 then
		sky.slow = 5
	elseif roll < 0.6 then
		sky.down = true
		if self.long then
			self.change += 60 + self.random() * 180
			journey.note(self, "long outages")
		end
	end
	-- So do the lists of the raids and the teleports.
	local lists, teleports = self.random() < 0.2, self.random() < 0.2
	self.lobby.noMemory, self.lobby.stuck = lists, teleports
	for _, raid in self.raids do
		raid.world.noMemory, raid.world.stuck = lists, teleports
	end
end

function journey.step(self: any)
	local lobby = self.lobby
	weather(self)
	for id, at in table.clone(self.where) do
		if self.shared.cloud and at.player.kicked then
			journey.note(self, `thrown out: {at.player.kicked}`)
			journey.crash(self, id)
		end
	end
	for id, at in table.clone(self.where) do
		if at.world == lobby and lobby.now >= at.thinkAt then
			at.thinkAt = lobby.now + 0.3 + self.random() * 0.6
			act(self, id, at)
		end
	end
	for id, at in table.clone(self.where) do
		-- Alone too: then the server goes down, and a new one goes on with the raid.
		local out = at.raid and at.raid.server.person(at.player)
		if out and self.random() < UNPLUG then
			journey.note(self, "lost the connection")
			journey.crash(self, id)
		end
	end
	lobby.pass(FRAME)
	if #lobby.sent > 600 then
		lobby.sent = table.move(lobby.sent, #lobby.sent - 199, #lobby.sent, 1, {})
	end
	travel(self, lobby, nil)
	for id, raid in table.clone(self.raids) do
		raid:step()
		travel(self, raid.world, raid)
		if next(raid.players) == nil then
			for what, times in raid.done do
				self.done[what] = (self.done[what] or 0) + times
			end
			self.raids[id] = nil
			raid.world.close()
			table.insert(self.closing, { world = raid.world, till = raid.world.now + 30 })
		end
	end
	-- They still save what they have to.
	for i = #self.closing, 1, -1 do
		local old = self.closing[i]
		old.world.pass(FRAME)
		if old.world.now > old.till then
			table.remove(self.closing, i)
		end
	end
	-- While nobody is in a raid, hours can go by.
	if next(self.raids) == nil and #self.closing == 0 and self.random() < 0.02 then
		local time = 3600 * (1 + math.floor(self.random() * 12))
		lobby.now += time
		for _, at in self.where do
			at.thinkAt += time
			at.since += time
		end
		journey.note(self, "long breaks")
	end
end

-- Somebody pulls the plug.
function journey.crash(self: any, id: number)
	local at = self.where[id]
	if at.raid then
		at.raid.players[id] = nil
	end
	at.world.quit(at.player)
	journey.enter(self, id)
end

-- When a store fails that is written to the log, and nothing else is.
local function calm(self: any, world: any)
	local text = world.warned
	if text and self.shared.cloud and string.find(text, "502", 1, true) then
		return
	elseif text and self.shared.cloud and string.find(text, "ritical state") then
		return
	elseif text and self.shared.cloud and string.find(text, "^%[Rosters%]") then
		return
	elseif text and self.shared.cloud and string.find(text, "^%[Meets%]") then
		return
	elseif text and self.shared.cloud and string.find(text, "^%[Travel%]") then
		return
	elseif text and self.shared.cloud and string.find(text, "^%[Spare%]") then
		return
	end
	assert(text == nil, text)
end

-- The name and look are ones the game made, and in a raid everybody shows theirs.
function journey.dressed(self: any, at: any, data: any)
	local soldier = data.soldier
	if soldier then
		assert(
			Looks.name(soldier.name) == soldier.name and not string.find(soldier.name, "bad"),
			soldier.name
		)
		assert(Looks.write(Looks.read(soldier.look) :: any) == soldier.look, soldier.look)
	end
	assert(data.uniform == nil or Uniforms.has(data.uniform), data.uniform)
	local character = at.raid and at.player.Character
	if character and at.raid.server.person(at.player) then
		local drifter = at.raid.world.load("Drifters").is(at.player)
		local look = if drifter then nil else soldier and soldier.look
		assert(character:GetAttribute("Soldier") == look, `{character:GetAttribute("Soldier")}, not {look}`)
		if not drifter then
			local uniform = Uniforms.pick(data.uniform)
			local worn = character:GetAttribute("Worn")
			assert(string.find(worn, uniform, 1, true), `{worn} has no {uniform}`)
			journey.note(self, "seen in a raid as they are")
		end
	end
end

-- No thing is in two places, over all saves, parcels, offers and hideouts.
function journey.check(self: any)
	local seen: { [string]: string } = {}
	for key, data in self.shared.saved do
		crowd.storable(data, key)
		local at = self.where[tonumber(string.sub(key, #"player_" + 1)) :: number]
		local function look(root: any, name: string)
			for _, item in everything(root) do
				local count = Inventory.count(item)
				assert(count >= 1 and count % 1 == 0, `{count} {item.id}`)
				assert(seen[item.uid] == nil, `{item.id} is in {seen[item.uid]} and in {key} {name}`)
				seen[item.uid] = `{key} {name}`
			end
		end
		if data.stash == nil then
			continue
		end
		journey.dressed(self, at, data)
		look(data.stash, "stash")
		-- In a raid the save is only what they get back if the server goes down.
		if at.raid == nil then
			look(data.person, "person")
		end
		assert(#Inventory.repair(Inventory.copy(data.stash)) == 0, `the stash of {key} is broken`)
		assert(#data.lost == 0, `{key} has something without a place`)
		for _, item in Extras.kept(data.hideout) do
			look(item, "hideout")
		end
		for _, offer in data.offers do
			look(offer.item, "offer")
		end
		for _, parcel in data.parcels do
			for _, item in parcel.items do
				look(item, `parcel from {parcel.from}`)
			end
		end
	end
	-- The boards show nobody with more than they have, the best one first.
	for _, at in self.where do
		local sent = self.lobby.last(at.player, "Boards")
		for id, rows in if sent then sent[1] else {} do
			local board = boards[id]
			for i, row in rows do
				local data = self.shared.saved[string.gsub(row.name, "player", "player_")]
				assert(data and row.value <= board.value(data.progress), `{row.name} has {row.value} on {id}`)
				assert(i == 1 or rows[i - 1].value >= row.value, `the board {id} isn't sorted`)
				self.done["rows on boards"] = math.max(self.done["rows on boards"] or 0, #rows)
			end
		end
	end
	for _, raid in self.raids do
		raid:check()
		calm(self, raid.world)
	end
	calm(self, self.lobby)
	for id, at in self.where do
		local fine = at.player.kicked == nil or at.player.Parent == nil or self.shared.cloud ~= nil
		assert(fine, `{id} was thrown out: {at.player.kicked}`)
	end
end

return journey
