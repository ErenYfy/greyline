--!strict
-- Moving things on a slow connection: they move at once, and the server only
-- confirms it. Nothing may jump back, vanish or be there twice.
local arena = require("./arena")
local clicker = require("./clicker")
local harness = require("./harness")
local machine = require("./machine")
local Server = require("./server")
local Inventory = harness.shared("Inventory")
local InventoryMoves = harness.shared("Menu/InventoryMoves")
local Items = harness.shared("Items")

local FRAME = 1 / 30
local THINGS = {
	"bandage",
	"duct_tape",
	"marks",
	"mag_p9_15",
	"ammo_9mm_fmj",
	"helmet_varrow_hc",
	"ar556_sentry",
	"supp_556_long",
	"daypack",
	"splint",
	"helmet_varrow_mt",
	"pack_medic",
	"rig_strap",
}

-- Somebody in the lobby whose messages take `lag` seconds, each way.
local function start(lag: number, things: { string }): any
	local world = Server.new()
	world.copies, world.frame = true, FRAME
	world.boot({}, "hideout")
	local player = world.join(1)
	world.pass(1)
	local data = world.saved.player_1
	for i, id in things do
		local def = assert(Items.get(id), id)
		local item = Inventory.new(id, `own{i}`)
		item.count = if def.stack > 1 then math.max(1, def.stack // 2) else nil
		Inventory.add(data.stash, item)
	end
	local m = machine.new({ width = 1920, height = 1080, world = world, me = player })
	local client = m.client("InventoryClient")
	client.start()
	world.load("InventoryServer").touched(player)
	m.step(FRAME)
	m.step(FRAME)
	m.lag = lag
	local self: any = { world = world, m = m, client = client, player = player, data = data, no = 0 }
	client.onRefused(function()
		self.no += 1
	end)
	function self.wait(seconds: number, each: (() -> ())?)
		for _ = 1, math.ceil(seconds / FRAME) do
			m.step(FRAME)
			if each then
				each()
			end
		end
	end
	return self
end

-- How many there are of each kind, with the rounds in magazines, and that no uid is there twice.
local function total(...: any): { [string]: number }
	local sum: { [string]: number }, seen = {}, {}
	for _, root in { ... } do
		Inventory.walk(root, function(item)
			assert(seen[item.uid] == nil, `{item.id} is there twice`)
			seen[item.uid] = true
			sum[item.id] = (sum[item.id] or 0) + Inventory.count(item)
			for _, round in item.rounds or {} do
				sum[round] = (sum[round] or 0) + 1
			end
			return false
		end)
	end
	return sum
end

local function same(a: any, b: any): boolean
	if type(a) ~= "table" or type(b) ~= "table" then
		return a == b
	end
	for key, value in a do
		if not same(value, b[key]) then
			return false
		end
	end
	for key in b do
		if a[key] == nil then
			return false
		end
	end
	return true
end

local function place(self: any, uid: string): string
	for name, root in { person = self.client.person(), stash = self.client.stash() } do
		local at = Inventory.find(root, uid)
		if at then
			local lies = if at.grid then at.holder.grids[at.grid][at.index] else nil
			return `{name} {at.holder.uid} {at.slot or at.grid} {lies and lies.x} {lies and lies.y}`
		end
	end
	return "nowhere"
end

return {
	["quick clicks one after another all work at once, on a slow connection too"] = function()
		for _, lag in { 0.05, 0.4 } do
			local self = start(lag, { "duct_tape", "bandage", "bandage", "splint", "pliers", "multitool" })
			local home, me = self.client.stash().uid, self.client.person().uid
			local sent = #self.world.sent
			local went: { [string]: string } = {}
			for i = 1, 6 do
				local item = (Inventory.find(self.client.stash(), `own{i}`) or {}).item
				if item then
					local ask = InventoryMoves.quick(self.client.roots(), me, home, item, home)
					assert(ask.problem == nil, `{item.id}: {ask.problem}`)
					self.client.ask(ask.name, table.unpack(ask.args, 1, 5))
					assert(Inventory.find(self.client.stash(), item.uid) == nil, "it waits for the server")
					went[item.uid] = place(self, item.uid)
					self.wait(0.1)
				end
			end
			self.wait(lag * 2 + 1, function()
				for uid, at in went do
					assert(
						at == "nowhere" or place(self, uid) == at,
						`{uid} went from {at} to {place(self, uid)}`
					)
				end
			end)
			assert(self.no == 0 and next(went))
			local big = 0
			for i = sent + 1, #self.world.sent do
				if self.world.sent[i].name == "InventoryRoot" then
					big += 1
				end
			end
			assert(big <= 8, `the whole stash was sent {big} times for a second of clicking`)
			assert(
				same(self.client.stash(), self.data.stash) and same(self.client.person(), self.data.person)
			)
		end
	end,
	["whatever somebody does quickly, nothing vanishes, doubles or is refused"] = function()
		local kinds: { [string]: boolean } = {}
		for seed = 1, 6 do
			local list = {}
			for i = 1, 30 do
				table.insert(list, THINGS[1 + i % #THINGS])
			end
			local self = start(0.05 + seed * 0.06, list)
			local random = arena.random(seed)
			local home, me = self.client.stash().uid, self.client.person().uid
			local before = total(self.data.person, self.data.stash)
			local acts = 0
			for _ = 1, 160 do
				local roots = self.client.roots()
				local from = if random() < 0.6 then home else me
				local items: { any } = {}
				Inventory.walk(roots[from], function(item)
					if item ~= roots[from] and string.sub(item.uid, 1, 1) ~= "~" then
						table.insert(items, item)
					end
					return false
				end)
				table.sort(items, function(a: any, b: any)
					return a.uid < b.uid
				end)
				local item = items[1 + math.floor(random() * #items)]
				local what, ask = random(), nil :: any
				if item == nil then
					continue
				elseif what < 0.35 then
					ask = InventoryMoves.quick(roots, me, from, item, home)
				elseif what < 0.55 then
					ask = InventoryMoves.equip(roots, me, from, item)
				elseif what < 0.65 then
					local all = Inventory.count(item)
					ask = if all > 1 then InventoryMoves.split(roots, from, item, all // 2) else nil
				else
					local target = {
						holder = home,
						grid = 1,
						x = math.floor(random() * 9),
						y = math.floor(random() * 25),
					}
					ask = {
						name = "move",
						args = { from, item.uid, home, target },
						problem = Inventory.move(
							Inventory.copy(roots[from]),
							item.uid,
							Inventory.copy(roots[home]),
							target :: any,
							nil,
							tostring :: any
						),
					}
					if from == home then
						local copy = Inventory.copy(roots[home])
						ask.problem =
							Inventory.move(copy, item.uid, copy, target :: any, nil, tostring :: any)
					end
				end
				if ask and ask.problem == nil then
					self.client.ask(ask.name, table.unpack(ask.args, 1, 5))
					acts += 1
					kinds[ask.name] = true
				end
				self.wait(random() * 0.15, function()
					local now = total(self.client.person(), self.client.stash())
					assert(same(now, before), `seed {seed}: something is missing or too much`)
				end)
			end
			self.wait(2)
			assert(acts > 60, `only {acts}`)
			assert(self.no == 0, `{self.no} of {acts} were refused`)
			assert(same(total(self.data.person, self.data.stash), before))
			assert(
				same(self.client.stash(), self.data.stash) and same(self.client.person(), self.data.person)
			)
		end
	end,
	["magazines are filled one after another, and only the rounds are told"] = function()
		local self = start(0.2, { "mag_p9_15", "mag_p9_15", "mag_p9_15", "ammo_9mm_fmj", "ammo_9mm_fmj" })
		local home = self.client.stash().uid
		local mags, ammo = {}, nil :: any
		Inventory.walk(self.client.stash(), function(item)
			if item.id == "mag_p9_15" and #item.rounds == 0 then
				table.insert(mags, item.uid)
			elseif item.id == "ammo_9mm_fmj" then
				ammo = if ammo == nil or Inventory.count(item) > ammo.count then item else ammo
			end
			return false
		end)
		local sent = #self.world.sent
		for _, uid in mags do
			self.client.ask("load", home, uid, ammo.uid, 5)
		end
		self.wait(#mags * 5 * 0.4 + 2)
		for _, uid in mags do
			local place = Inventory.find(self.client.stash(), uid)
			assert(#place.item.rounds == 5, `{#place.item.rounds} rounds`)
		end
		assert(#mags >= 2 and same(self.client.stash(), self.data.stash))
		for i = sent + 1, #self.world.sent do
			assert(self.world.sent[i].name ~= "InventoryRoot", "the whole stash for one round")
		end
		self.client.ask("unload", mags[1], home)
		self.wait(3.5)
		assert(#(Inventory.find(self.client.stash(), mags[1]) :: any).item.rounds == 0)
		assert(same(self.client.stash(), self.data.stash))
	end,
	["what the server refuses goes back, and the rest stays"] = function()
		local self = start(0.3, { "bandage", "pliers", "splint" })
		local home, me = self.client.stash().uid, self.client.person().uid
		-- Sold a moment ago, somewhere else.
		Inventory.remove(self.data.stash, "own2")
		self.client.ask("pick", home, "own1")
		self.client.ask("pick", home, "own2")
		self.client.ask("pick", home, "own3")
		assert(Inventory.contains(self.client.person(), "own2"))
		self.wait(1.5)
		assert(self.no == 1 and place(self, "own2") == "nowhere")
		assert(Inventory.contains(self.client.person(), "own3") and me)
		assert(same(self.client.person(), self.data.person))
	end,
	["one pull of the mouse with ctrl empties a bag, and a helmet goes on over another"] = function()
		local c = clicker.new(3, 1920, 1080, "some")
		local m = c.m
		local layout = m.shared("Menu/InventoryLayout")
		local solve, made = layout.solve, nil :: any
		layout.solve = function(input: any)
			made = solve(input)
			return made
		end
		local me, stash = c.data.person, c.data.stash
		for i = 1, 20 do -- after a raid there is room
			local first = stash.grids[1][1]
			if first and i then
				Inventory.remove(stash, first.item.uid)
			end
		end
		me.parts.backpack = Inventory.new("daypack", "bag")
		me.parts.helmet = Inventory.new("helmet_varrow_hc", "old")
		local count = 0
		for i = 1, 9 do
			if Inventory.add(me.parts.backpack, Inventory.new("pliers", `haul{i}`)) == nil then
				count += 1
			end
		end
		assert(Inventory.add(stash, Inventory.new("helmet_varrow_mt", "new")) == nil)
		c.world.load("InventoryServer").touched(c.player)
		c:wait(0.2)
		local screen, client = m.client("InventoryScreen"), m.client("InventoryClient")
		m.client("IntroScreen").close()
		c:wait(0.2)
		screen.open()
		c:wait(0.2)
		local function middle(uid: string): (number, number)
			for _, tile in made.tiles do
				if tile.item.uid == uid then
					return tile.x + tile.w / 2, tile.y + tile.h / 2
				end
			end
			error(`{uid} is not on the screen`)
		end
		m.lag, c.world.copies = 0.3, true
		local control = harness.Enum and harness.Enum.KeyCode.LeftControl
			or require("@lune/roblox").Enum.KeyCode.LeftControl
		-- Where they lie now: the page doesn't move under the mouse.
		local spots = {}
		for i = 1, count do
			local x, y = middle(`haul{i}`)
			table.insert(spots, { x = x, y = y })
		end
		m.keys[control] = true
		m.move(spots[1].x, spots[1].y)
		m.down()
		for _, spot in spots do
			m.move(spot.x, spot.y)
			c:wait(1 / 30)
		end
		m.up()
		m.keys[control] = nil
		assert(#client.person().parts.backpack.grids[1] == 0, "something is left in the bag")
		c:wait(1.5)
		for i = 1, count do
			assert(Inventory.contains(stash, `haul{i}`), "the server has it")
		end
		-- Dragged onto the helmet that is worn.
		local x, y = middle("new")
		m.move(x, y)
		m.down()
		c:wait(0.05)
		m.move(middle("old"))
		c:wait(0.05)
		m.up()
		assert(client.person().parts.helmet.uid == "new" and Inventory.contains(client.stash(), "old"))
		c:wait(1.5)
		assert(me.parts.helmet.uid == "new" and Inventory.contains(stash, "old"))
		assert(count >= 6, `only {count}`)
	end,
}
