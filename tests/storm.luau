--!strict
-- Several lobbies, one market and stores that fail: players trade, hop between
-- servers, quit in the middle of a deal, and servers go down. When the weather
-- is good again, every marked thing must be there exactly once and all the
-- Marks must add up.
local arena = require("./arena")
local cloud = require("./cloud")
local harness = require("./harness")
local Server = require("./server")
local Inventory = harness.shared("Inventory")
local Levels = harness.shared("Progress/Levels")
local Market = harness.shared("Economy/Market")
local Money = harness.shared("Economy/Money")

local storm = {}

local fees = 0 -- all that was ever asked for
local fee = Market.fee
Market.fee = function(...): number
	local asked = fee(...)
	fees += asked
	return asked
end

local FRAME = 0.1
local START = 1_000_000
local GOODS = {
	"bandage",
	"medkit_pocket",
	"medkit_field",
	"coffee_can",
	"field_radio",
	"grenade_frag",
	"key_freight_gate",
	"soldier_tag",
}

local function open(self: any): any
	self.shared.now = self.now
	local world = Server.new(self.shared)
	world.boot({}, "hideout")
	world.frame = FRAME
	return world
end

function storm.note(self: any, what: string)
	self.done[what] = (self.done[what] or 0) + 1
end

local function pick(self: any, list: { any }): any
	return list[1 + math.floor(self.random() * #list)]
end

function storm.pass(self: any, seconds: number)
	for _ = 1, math.floor(seconds / FRAME + 0.5) do
		self.now += FRAME
		for _, world in self.worlds do
			world.pass(FRAME)
		end
		for i = #self.closing, 1, -1 do -- they finish what they were at
			self.closing[i].world.pass(FRAME)
			if self.now > self.closing[i].till then
				table.remove(self.closing, i)
			end
		end
	end
end

local function enter(self: any, id: number, world: any)
	self.where[id] = { world = world, player = world.join(id), id = id }
end

local function data(at: any): any
	return at.world.load("Saves").data(at.player)
end

function storm.new(players: number, servers: number, seed: number): any
	local shared: any = Server.shared()
	shared.places = { lobby = 1, raid = 2 }
	shared.cloud = cloud.new(seed)
	local self: any = {
		random = arena.random(seed + 1),
		shared = shared,
		cloud = shared.cloud,
		now = 100,
		worlds = {},
		closing = {},
		where = {},
		done = {},
		marked = {},
		count = players,
		servers = servers,
	}
	setmetatable(self, { __index = storm })
	for i = 1, servers do
		self.worlds[i] = open(self)
	end
	for id = 1, players do
		enter(self, id, self.worlds[1 + id % servers])
	end
	self:pass(5)
	for id, at in self.where do
		local mine = data(at)
		mine.progress.xp = Levels.start(20 + id)
		assert(Money.take(mine.stash, Money.has(mine.stash)))
		for _, stack in Money.make(START, at.world.load("Saves").newUid) do
			assert(Inventory.add(mine.stash, stack) == nil)
		end
		for i, name in GOODS do
			local item = Inventory.new(name, `good_{id}_{i}`)
			item.found, item.tag = true, { name = `{id}.{i}`, level = 1 }
			if Inventory.add(mine.stash, item) == nil and Market.refuses(item) == nil then
				self.marked[item.tag.name] = name
			else
				Inventory.remove(mine.stash, item.uid)
			end
		end
		coroutine.wrap(at.world.load("Saves").flush)(at.player)
	end
	self:pass(5)
	return self
end

local function shelves(self: any): { any }
	local list = {}
	for id in self.cloud.raw.Market_1 or {} do
		for _, offer in cloud.read(self.cloud, "Market_1", id) do
			table.insert(list, { shelf = id, offer = offer })
		end
	end
	return list
end

local function act(self: any, at: any)
	local mine = data(at)
	if mine == nil then
		return
	end
	local roll = self.random()
	if roll < 0.4 then
		local item = pick(self, Market.sellable(mine.stash))
		if item then
			at.world.ask(at.player, "MarketAsk", "sell", item.uid, 100 + math.floor(self.random() * 900))
			storm.note(self, "sells")
		end
	elseif roll < 0.8 then
		local one = pick(self, shelves(self))
		if one then
			at.world.ask(at.player, "MarketAsk", "buy", one.shelf, one.offer.id, one.offer.price)
			storm.note(self, "buys")
		end
	elseif roll < 0.9 then
		local own = pick(self, mine.offers)
		if own then
			at.world.ask(at.player, "MarketAsk", "close", own.id)
			storm.note(self, "takes back")
		end
	else
		local parcel = pick(self, mine.parcels)
		if parcel then
			at.world.ask(at.player, "InsuranceAsk", "collect", parcel.id)
			storm.note(self, "collects")
		end
	end
end

-- To another server, sometimes there before the old one has noticed.
local function hop(self: any, at: any)
	local to = pick(self, self.worlds)
	local early = to ~= at.world and self.random() < 0.4
	if not early then
		at.world.quit(at.player)
		if self.random() < 0.5 then
			self:pass(self.random() * 2)
		end
	end
	enter(self, at.id, to)
	if early then
		self:pass(self.random() * 3)
		at.world.quit(at.player)
	end
	storm.note(self, "hops")
end

-- Returns how much longer than usual it stays like that.
local function weather(self: any): number
	local sky = self.cloud
	local roll = self.random()
	if self.long and not sky.down and roll > 0.85 then
		sky.down = true
		storm.note(self, "long outages")
		return 60 + self.random() * 180
	end
	sky.fails, sky.lies, sky.down, sky.slow = 0, 0, false, 0.4
	if roll < 0.25 then
		sky.fails = 0.3
	elseif roll < 0.35 then
		sky.lies = self.lies
	elseif roll < 0.5 then
		sky.slow = 6
	elseif roll < 0.6 then
		sky.down = true
	end
	return 0
end

-- `crash`: servers may vanish without a word. Else they close in good order.
function storm.run(self: any, seconds: number, crash: boolean?)
	local till, change = self.now + seconds, self.now
	while self.now < till do
		if self.now > change then
			change = self.now + 5 + self.random() * 25
			change += weather(self)
		end
		for _, at in table.clone(self.where) do
			if self.random() < 0.12 then
				act(self, at)
			end
			if self.random() < 0.008 then
				hop(self, at)
			end
		end
		if self.random() < 0.002 then
			local i = 1 + math.floor(self.random() * #self.worlds)
			local old = self.worlds[i]
			self.worlds[i] = open(self)
			if not crash then
				old.close()
				table.insert(self.closing, { world = old, till = self.now + 30 })
			end
			storm.note(self, if crash then "crashes" else "closed servers")
			for _, at in table.clone(self.where) do
				if at.world == old then
					if not crash then
						old.quit(at.player)
					end
					enter(self, at.id, pick(self, self.worlds))
				end
			end
		end
		self:pass(0.2)
	end
end

-- Good weather, everyone comes back twice, then counts.
function storm.finish(self: any): (number, { string })
	local sky = self.cloud
	sky.fails, sky.lies, sky.down, sky.slow = 0, 0, false, 0.4
	self:pass(70)
	for _ = 1, 2 do
		for _, at in table.clone(self.where) do
			if at.player.Parent then
				at.world.quit(at.player)
			end
		end
		self:pass(30)
		for id = 1, self.count do
			enter(self, id, self.worlds[1 + id % #self.worlds])
		end
		self:pass(130)
	end
	for _, at in self.where do
		assert(data(at), `player {at.id} doesn't get in: {at.player.kicked}`)
		at.world.quit(at.player)
	end
	self:pass(30)
	local seen, marks, wrong = {}, 0, {}
	local function look(root: any, where: string)
		Inventory.walk(root, function(item)
			if item.id == "marks" then
				marks += item.count or 1
			end
			local mark = item.tag and item.tag.name
			if mark and self.marked[mark] then
				if seen[mark] then
					table.insert(wrong, `{item.id} {mark} is {seen[mark]} and {where}`)
				end
				seen[mark] = where
			end
			return false
		end)
	end
	for key in self.cloud.raw.Players_1 do
		local save = cloud.read(self.cloud, "Players_1", key)
		assert(save.MetaData.ActiveSession == nil, `{key} is still open`)
		look(save.Data.stash, `in the stash of {key}`)
		look(save.Data.person, `on {key}`)
		for _, parcel in save.Data.parcels do
			for _, item in parcel.items do
				look(item, `in a parcel of {key}`)
			end
		end
		for _, own in save.Data.offers do
			look(own.item, `for sale by {key}`)
		end
		for _, deal in save.Data.deals do
			table.insert(wrong, `{key} still waits for {deal.offer}`)
		end
		if #save.Data.ends > 0 then
			table.insert(wrong, `{key} still has {#save.Data.ends} ends`)
		end
		for _, update in save.GlobalUpdates[2] do
			table.insert(wrong, `{key} never read a note: {update[2].kind}`)
		end
	end
	for mark, id in self.marked do
		if seen[mark] == nil then
			table.insert(wrong, `{id} {mark} is gone`)
		end
	end
	for _, one in shelves(self) do
		if one.offer.buyer then
			local missing = if one.offer.item then "the buyer" else "the seller"
			table.insert(wrong, `a sold offer stays on the shelf {one.shelf}, waiting for {missing}`)
		end
	end
	local paid = self.count * START - marks
	if paid < 0 or paid > fees then
		table.insert(wrong, `{paid} Marks are missing, the fees were {fees}`)
	end
	return marks, wrong
end

storm.START = START
return storm
