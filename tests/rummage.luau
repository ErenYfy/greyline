--!strict
-- The searching half of the crowd (see crowd.luau): furniture on the field,
-- players who look through it, through crates and through bodies, and cheaters
-- who ask for what they haven't found. Keeps what every client was shown.
local harness = require("./harness")
local instances = require("./instances")
local Containers = harness.shared("Map/Containers")
local Inventory = harness.shared("Inventory")
local Search = harness.shared("Inventory/Search")
local CFrame, Vector3 = harness.CFrame, harness.Vector3

local rummage = {}

local FLAT = Vector3.new(1, 0, 1)
local BEFORE = 3 -- studs in front of a piece where they stand
local QUICKEST = 0.12 -- seconds between two finds, for the most skilled
local STUCK = 12 -- seconds without anything new while something is still hidden
local FINDING = { holder = 1, slot = 1, grid = 1, x = 1, y = 1, w = 1, h = 1, time = 1, till = 1 }

export type Client = {
	views: { [string]: any }, -- by root, as last sent
	news: { [string]: number }, -- when that was
	found: { [string]: number }, -- when the last thing turned up in it
	foundAt: number?, -- and in anything at all
	own: { [string]: boolean }, -- what they put somewhere themselves
	learned: { [string]: boolean }, -- everything they were ever shown
	since: { [string]: number }, -- looking without a break
}

-- Two of each kind, in two rings around the middle.
function rummage.furnish(world: any, free: (at: any) -> boolean): { any }
	local kinds, models = {}, {}
	for kind in Containers.kinds do
		table.insert(kinds, kind)
	end
	table.sort(kinds)
	for ring, radius in { 88, 150 } do
		for i, kind in kinds do
			local turn = (i + ring * 0.5) / #kinds * math.pi * 2
			local at = Vector3.new(math.cos(turn), 0, math.sin(turn)) * radius
			while not free(at + Vector3.new(0, 0, BEFORE)) or not free(at) do
				at += Vector3.new(5, 0, 0)
			end
			local model = instances.new("Model", `{kind}_{ring}`, world.workspace)
			model.GetPivot = function()
				return CFrame.new(at)
			end
			model:SetAttribute("Kind", kind)
			model:SetAttribute("Scale", 3.93)
			model:AddTag(Containers.TAG)
			table.insert(
				models,
				{ model = model, kind = Containers.kinds[kind], stand = at + Vector3.new(0, 3, BEFORE) }
			)
		end
	end
	return models
end

function rummage.client(player: any): Client
	if player.client == nil then
		player.client = { views = {}, news = {}, found = {}, own = {}, learned = {}, since = {} }
	end
	return player.client
end

local function uids(root: any): { [string]: any }
	local all = {}
	Inventory.walk(root, function(item: any)
		all[item.uid] = item
		return false
	end)
	return all
end

-- Whether they were shown this thing of a root that isn't theirs.
function rummage.knows(player: any, root: any, uid: string): boolean
	local client = rummage.client(player)
	return client.own[uid] or uid == root.uid or client.learned[uid] == true
end

-- What nobody told them about.
function rummage.hidden(player: any, root: any): { any }
	local list = {}
	Inventory.walk(root, function(item: any)
		if item ~= root and not rummage.knows(player, root, item.uid) then
			table.insert(list, item)
		end
		return false
	end)
	return list
end

-- Whether anybody sees it who comes near: what is worn, with all that is fitted to it.
local function plain(root: any, uid: string): boolean
	local function on(item: any): boolean
		if item.uid == uid then
			return true
		end
		for _, part in item.parts or {} do
			if on(part) then
				return true
			end
		end
		return false
	end
	for _, item in Search.plain(root) do
		if on(item) then
			return true
		end
	end
	return false
end

-- They put this in themselves, maybe into something they don't look into.
function rummage.puts(player: any, item: any)
	local client = rummage.client(player)
	for uid in uids(item) do
		client.own[uid] = true
	end
end

-- What is in there after they did something and wasn't before is theirs too: a part of
-- a stack gets a name of its own.
function rummage.during(player: any, root: any, act: () -> ())
	local before = uids(root)
	act()
	for uid, item in uids(root) do
		if before[uid] == nil then
			rummage.puts(player, item)
		end
	end
end

-- What they were told since the last step counts already.
local function news(self: any, player: any, root: any)
	local client = rummage.client(player)
	for _, message in self.world.sent do
		if message.to == player and message.name == "InventoryRoot" and message.args[1] == root.uid then
			for shown in if message.args[2] then uids(message.args[2]) else {} do
				client.learned[shown] = true
			end
		end
	end
end

-- Asks for something with a thing of a root, and it must not work when they
-- never saw it.
function rummage.ask(self: any, player: any, root: any, uid: string, ...: any)
	news(self, player, root)
	local secret = root.id ~= "@ground" and not rummage.knows(player, root, uid) and not plain(root, uid)
	local item = uids(root)[uid]
	local count = item and Inventory.count(item)
	local place = Inventory.find(root, uid)
	local before = place and `{place.holder.uid} {place.grid} {place.slot}`
	self.world.ask(player, "InventoryAsk", ...)
	if secret and item then
		self:note("asked for something not found")
		local after = Inventory.find(root, uid)
		assert(
			after
				and `{after.holder.uid} {after.grid} {after.slot}` == before
				and Inventory.count(item) == count,
			`{player.UserId} got a {item.id} out of {root.id} before it was found: {(...)}`
		)
	end
end

local function sealed(view: any): boolean
	local any = view.searching == true
	Inventory.walk(view, function(item: any)
		any = any or item.searching == true
		return any
	end)
	return any
end

-- One message to a client.
local function hear(self: any, player: any, uid: string, view: any)
	local client, now = rummage.client(player), self.world.now
	local root = self.roots[uid]
	if view == nil then
		client.views[uid], client.since[uid] = nil, nil
		return
	elseif root == nil or root.id == "@ground" then
		client.views[uid] = view
		return
	end
	for key in view.finding or {} do
		assert(FINDING[key], `{key} is told before a thing is found`)
	end
	local last = client.views[uid]
	local known = if last then uids(last) else {}
	local new, seen = 0, ""
	-- What hangs on a new thing comes with it.
	Inventory.walk(view, function(item: any)
		-- Somebody took it out and put it back: they know it already.
		if known[item.uid] or client.own[item.uid] or client.learned[item.uid] or item.uid == uid then
			return false
		end
		local place = Inventory.find(view, item.uid)
		local holder = place and place.holder.uid
		if holder == uid or known[holder] then
			new, seen = new + 1, `{item.id} {item.uid}`
		end
		return false
	end)
	if last and new > 0 then
		assert(new == 1, `{new} things in {root.id} turned up at once`)
		local since = now - (client.found[uid] or -math.huge)
		client.found[uid], client.foundAt = now, now
		assert(
			since > QUICKEST,
			`two things (now {seen}) in {root.id} {root.uid} for {player.UserId} after {since} seconds`
		)
		self:note(if root.id == "@person" then "found on a body" else `found in {root.id}`)
	end
	client.views[uid], client.news[uid] = view, now
	for shown in uids(view) do
		client.learned[shown] = true
	end
end

local function shows(self: any, model: any, list: { any })
	local kind = Containers.get(model:GetAttribute("Kind")) :: any
	for _, thing in list do
		local leaf = kind.spaces[thing.grid].leaf
		assert(model:GetAttribute(leaf), `{thing.id} is shown behind a shut {leaf}`)
	end
	self:note("furniture shown")
end

function rummage.hear(self: any, message: any)
	local player = message.to
	if message.name == "InventoryRoot" and not message.args[3] then
		hear(self, player, message.args[1], message.args[2])
	elseif message.name == "ContainerShows" then
		shows(self, message.args[1], message.args[2])
	end
end

local function pick(self: any, list: { any }): any
	return if #list == 0 then nil else list[math.floor(self.random() * #list) + 1]
end

local function rootNear(self: any, here: any, reach: number, body: boolean?): (any, any)
	local best, at, away = nil, nil, reach
	for _, thing in self.world.tagged("Loot") do
		local root = self.roots[thing:GetAttribute("Root")]
		local distance = (thing.Position - here).Magnitude
		if root and root.id ~= "@ground" and distance < away and (not body or root.id == "@person") then
			best, at, away = root, thing.Position, distance
		end
	end
	return best, at
end

-- Somewhere to search: a piece of furniture, or a body somebody left.
function rummage.goal(self: any, here: any): any
	if self.random() < 0.35 then
		local _, at = rootNear(self, here, 120, true)
		if at then
			return at * FLAT + Vector3.new(0, 3, 0)
		end
	end
	local piece = pick(self, self.furniture)
	return piece and piece.stand
end

local function cheat(self: any, player: any, person: any, root: any)
	local thing = pick(self, rummage.hidden(player, root))
	local mine = pick(
		self,
		(function()
			local list = {}
			for _, item in uids(person) do
				table.insert(list, item)
			end
			table.sort(list, function(a, b)
				return a.uid < b.uid
			end)
			return list
		end)()
	)
	if thing == nil or mine == nil then
		return
	end
	local spot = {
		holder = root.uid,
		grid = 1 + math.floor(self.random() * 4),
		x = math.floor(self.random() * 5),
		y = 0,
	}
	local roll = math.floor(self.random() * 7)
	local function ask(...: any)
		rummage.ask(self, player, root, thing.uid, ...)
	end
	if roll == 0 then
		ask("pick", root.uid, thing.uid)
	elseif roll == 1 then
		ask("move", root.uid, thing.uid, root.uid, spot)
	elseif roll == 2 then
		spot.holder, spot.grid = person.uid, 1 + math.floor(self.random() * 4)
		ask("move", root.uid, thing.uid, person.uid, spot, if self.random() < 0.5 then 1 else nil)
	elseif roll == 3 then
		ask("merge", root.uid, thing.uid, person.uid, mine.uid)
	elseif roll == 4 then
		ask("merge", person.uid, mine.uid, root.uid, thing.uid)
	elseif roll == 5 then
		ask("examine", root.uid, thing.uid)
	else
		ask("unpack", root.uid, thing.uid)
	end
end

-- What somebody does who has something open. False when they are done with it.
local function on(self: any, player: any, person: any, root: any): boolean
	local world, client = self.world, rummage.client(player)
	local view = client.views[root.uid]
	if self.random() < self.cheats then
		cheat(self, player, person, root)
	end
	local roll = self.random()
	if view == nil or roll < 0.05 then
		world.ask(player, "InventoryAsk", "look", root.uid)
	elseif roll < 0.35 then
		local seen = {}
		for uid, item in uids(view) do
			if uid ~= root.uid then
				table.insert(seen, item)
			end
		end
		table.sort(seen, function(a, b)
			return a.uid < b.uid
		end)
		local item = pick(self, seen)
		if item then
			rummage.ask(self, player, root, item.uid, "pick", root.uid, item.uid)
			self:note("took what was found")
		end
	elseif roll < 0.55 then
		-- Puts something of their own in, also until it's full.
		local mine = {}
		for _, grid in person.grids do
			for _, placed in grid do
				table.insert(mine, placed.item)
			end
		end
		local item = pick(self, mine)
		if item then
			rummage.puts(player, item)
			local grid = 1 + math.floor(self.random() * #root.grids)
			local x, y = math.floor(self.random() * 5), math.floor(self.random() * 3)
			world.ask(player, "InventoryAsk", "move", person.uid, item.uid, root.uid, {
				holder = root.uid,
				grid = grid,
				x = x,
				y = y,
				turned = self.random() < 0.5,
			})
			if Inventory.contains(root, item.uid) then
				self:note("put something in")
			end
		end
	elseif roll < 0.58 then
		world.ask(player, "InventoryAsk", "leave", root.uid)
		client.since[root.uid], client.views[root.uid] = nil, nil
	elseif roll < 0.6 then
		self:note("walked off in the middle")
		return false
	elseif roll < 0.603 and self.quits ~= false then
		self:note("quit in the middle")
		self:quit(player.UserId)
		return true
	end
	return sealed(view or { uid = "", id = "", searching = true }) or self.random() < 0.8
end

-- Takes over somebody's turn while they search. True when it did.
function rummage.act(self: any, player: any, person: any, here: any): boolean
	local uid = player.search
	local root = uid and self.roots[uid]
	if root == nil then
		player.search = nil
		root = nil
		if self.random() < 0.6 then
			root = rootNear(self, here, 7.5)
		end
		if root == nil or player.searched == root.uid then
			return false
		end
		player.search, player.searched, player.till = root.uid, root.uid, self.world.now + 60
		self:note(if root.id == "@person" then "bodies searched" else `searched {root.id}`)
	end
	player.way, player.Character:FindFirstChildOfClass("Humanoid").goal = {}, here
	if not on(self, player, person, root) or self.world.now > player.till then
		if self.random() < 0.7 then
			self.world.ask(player, "InventoryAsk", "leave", root.uid)
			local client = rummage.client(player)
			client.since[root.uid], client.views[root.uid] = nil, nil
		end
		player.search, player.way = nil, nil
	end
	return true
end

-- Nobody waits in front of something for ever, and furniture is only as open as
-- somebody made it.
function rummage.check(self: any)
	local now = self.world.now
	for _, piece in self.furniture do
		for name, leaf in piece.kind.leaves do
			local opened = piece.model:GetAttribute(name)
			local pushed = piece.model:GetAttribute(name .. Containers.BACK)
			assert(pushed == nil or (opened and leaf.back), `{piece.model.Name}: {name} went back while shut`)
		end
	end
	for _, player in self.players do
		local client, uid = rummage.client(player), player.search
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local root, view = uid and self.roots[uid], uid and client.views[uid]
		if root == nil or view == nil or humanoid == nil or humanoid.Health <= 0 or not sealed(view) then
			if uid then
				client.since[uid] = nil
			end
			continue
		end
		client.since[uid] = client.since[uid] or now
		local quiet = now - math.max(client.since[uid], client.news[uid] or 0, client.foundAt or 0) -- the hands may be in something else
		if quiet > STUCK then
			error(`{player.UserId} waits {quiet} seconds before {root.id} {root.uid}, and nothing turns up`)
		end
	end
end

return rummage
