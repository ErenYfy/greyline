--!strict
-- Owns every inventory in the raid: people, bodies, crates and things on the
-- ground. Clients ask for one action at a time. The rules are in
-- Shared/Inventory; this file decides who may touch what, and tells everyone
-- who is looking.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Examine = require(ReplicatedStorage.Shared.Inventory.Examine)
local Guard = require("./Guard")
local GunServer = require("./GunServer")
local Gunsmith = require(ReplicatedStorage.Shared.Gunsmith)
local Inventory = require(ReplicatedStorage.Shared.Inventory)
local Items = require(ReplicatedStorage.Shared.Items)
local Net = require(ReplicatedStorage.Shared.Net)
local RateLimiter = require(ReplicatedStorage.Shared.Core.RateLimiter)
local Search = require(ReplicatedStorage.Shared.Inventory.Search)
local Saves = require("./Saves")
local Sight = require(ReplicatedStorage.Shared.Sight)
local Tidy = require(ReplicatedStorage.Shared.Inventory.Tidy)
local Types = require(ReplicatedStorage.Shared.Items.Types)

type Item = Items.Item

-- Furniture: somebody gets to one of its spaces. Opens it if it's shut and says
-- how many seconds pass until they see in. Without a grid they are through.
export type Visit = (grid: number?) -> number

-- `at` is where it is in the world. Your own things have no place.
type Root = {
	item: Item,
	owner: Player?,
	at: (() -> Vector3?)?,
	viewers: { [Player]: boolean },
	seen: { [Player]: Search.Seen }, -- what each one found in it so far
	searching: { [Player]: boolean },
	finding: { [Player]: Types.Finding }, -- what turns up next
	visit: Visit?,
	order: { number }?, -- with `visit`: the grids as they get searched
	been: { [Player]: { [number]: boolean } }, -- grids they have looked into
	safe: boolean?, -- in the lobby: no gun in the hands, nothing on the ground
}

local InventoryServer = {}

local REACH = 9 -- studs from the body's middle
local FAR = 40 -- studs; asking for things this far away is no late message
local ROUND_TIME = 0.32 -- seconds to press one round in or out
local FIT_TIME = 3.5 -- seconds to put a gun part on in a raid
local SEND_SHOTS = 0.5 -- seconds between updates while shooting
local HANDS: { Items.Slot } = { "primary", "secondary", "holster" }

local roots: { [string]: Root } = {}
local people: { [Player]: Root } = {}
local working: { [Player]: number } = {} -- loading a magazine; another number stops the old job
local jobs = 0
local stale: { [Root]: boolean } = {} -- changed by shooting, sent once in a while
local limiter = RateLimiter.new(12, 20)
local dropListeners: { (item: Item, at: CFrame) -> () } = {}
local bodyListeners: { (body: Item, character: Model?, at: () -> Vector3?) -> () } = {}
local roundListeners: { (player: Player) -> () } = {}
local firstLooks: { [string]: () -> () } = {} -- by root
local foundListeners: { (player: Player) -> () } = {}
local changedListeners: { (uid: string) -> () } = {}
local examinedListeners: { (player: Player, item: Item) -> () } = {}
local emptyListeners: { (uid: string) -> () } = {}

local reach: (player: Player, uid: unknown) -> Root?

-- What others do with it is no longer theirs to see.
local function walkedAway(player: Player, root: Root)
	root.viewers[player] = nil
	Net.event("InventoryRoot"):FireClient(player, root.item.uid, nil)
end

-- What a player sees of something. Their own things and single things on the
-- ground at once; anything else turns up bit by bit.
local function show(player: Player, root: Root)
	if root.owner or root.item.id == "@ground" then
		Net.event("InventoryRoot"):FireClient(player, root.item.uid, root.item, people[player] == root)
		return
	end
	local seen = root.seen[player] or {}
	root.seen[player] = seen
	local order, visit = root.order, root.visit
	local been = root.been[player] or {}
	root.been[player] = been
	local function tell()
		local view = Search.view(root.item, seen, root.finding[player])
		for _, grid in order or {} do
			view.searching = view.searching or not been[grid]
		end
		Net.event("InventoryRoot"):FireClient(player, root.item.uid, view, false)
	end
	local function following(): (Item?, number?)
		if order then
			return Search.within(root.item, seen, order, been)
		end
		return Search.next(root.item, seen), nil
	end
	local thing, grid = following()
	if root.searching[player] or (thing == nil and grid == nil) then
		tell()
		return
	end
	root.searching[player] = true
	if thing == nil then
		tell()
	end
	task.spawn(function()
		while thing or grid do
			local character = player.Character
			local skill = (character and character:GetAttribute("SkillSearch") :: number?) or 1
			local found = thing
			if found then
				local worn = false
				for _, part in root.item.parts or {} do
					worn = worn or part == found
				end
				local time = Search.time(found, worn) * skill
				root.finding[player] = Search.finding(root.item, found, time, workspace:GetServerTimeNow())
				tell()
				task.wait(time)
				root.finding[player] = nil
			elseif grid and visit then
				task.wait((visit :: Visit)(grid :: number))
			end
			if not root.viewers[player] then
				break
			elseif reach(player, root.item.uid) ~= root then
				walkedAway(player, root)
				break
			end
			if found == nil then
				been[grid :: number] = true
			elseif Inventory.contains(root.item, found.uid) then -- nobody was quicker
				seen[found.uid] = true
				for _, listener in foundListeners do
					task.spawn(listener, player)
				end
			end
			thing, grid = following()
			if thing == nil then
				tell() -- otherwise the next round does
			end
			if visit and thing == nil and grid == nil then
				(visit :: Visit)(nil)
			end
		end
		root.searching[player] = nil
	end)
end

local function send(root: Root)
	stale[root] = nil
	for viewer in table.clone(root.viewers) do
		if reach(viewer, root.item.uid) then
			show(viewer, root)
		else
			walkedAway(viewer, root)
		end
	end
end

-- Whoever put something there knows it's there.
local function know(player: Player, root: Root, uid: string)
	local seen = root.seen[player]
	local place = Inventory.find(root.item, uid)
	if seen and place then
		Inventory.walk(place.item, function(inner)
			seen[inner.uid] = true
			return false
		end)
	end
end

local function middle(player: Player): BasePart?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return if humanoid and humanoid.Health > 0 then humanoid.RootPart else nil
end

-- The root this player may use right now, or nil.
function reach(player: Player, uid: unknown): Root?
	local root = if type(uid) == "string" then roots[uid] else nil
	if root == nil then
		return nil
	elseif root.owner then
		return if root.owner == player then root else nil
	end
	local body = middle(player)
	if body == nil then
		return nil
	end
	local at = root.at and root.at()
	if at == nil then
		return nil
	end
	local away = (at - body.Position).Magnitude
	if away > REACH then
		if away > FAR then
			Guard.note(player, "reach", `{math.round(away)} studs`)
		end
		return nil
	end
	return if Sight.reaches(body.Position, at) then root else nil
end

-- Whether they may touch this thing: nothing in a crate, a drawer or on a body
-- before it turned up, whatever a client asks for.
local function knows(player: Player, root: Root, uid: string): boolean
	if root.owner or root.item.id == "@ground" or uid == root.item.uid then
		return true
	end
	local seen = root.seen[player]
	return seen ~= nil and Inventory.contains(Search.view(root.item, seen), uid)
end

-- Something in these roots changed.
local function changed(...: Root)
	local done: { [Root]: boolean } = {}
	for _, root in { ... } do
		if not done[root] then
			done[root] = true
			send(root)
			for _, listener in changedListeners do
				task.spawn(listener, root.item.uid)
			end
			if root.owner then
				InventoryServer.checkHands(root.owner)
			elseif root.item.id == "@ground" and #(root.item.grids :: any)[1] == 0 then
				InventoryServer.close(root.item.uid)
			end
		end
	end
end

-- Keeps the gun in the hands matched to what is worn.
function InventoryServer.checkHands(player: Player)
	local root = people[player]
	if root == nil or root.safe then
		return
	end
	local worn: { [string]: Item } = root.item.parts or {}
	local held = GunServer.held(player)
	for _, slot in HANDS do
		if held and worn[slot] == held then
			GunServer.refresh(player)
			return
		end
	end
	for _, slot in HANDS do
		local def = worn[slot] and Items.get(worn[slot].id)
		if def and def.gun then
			GunServer.hold(player, root.item, worn[slot])
			return
		end
	end
	GunServer.take(player)
end

-- Gives a player their gear for this life.
function InventoryServer.wear(player: Player, person: Item)
	local old = people[player]
	if old then
		roots[old.item.uid] = nil
	end
	local root: Root = {
		item = person,
		owner = player,
		viewers = { [player] = true },
		seen = {},
		searching = {},
		finding = {},
		been = {},
	}
	roots[person.uid], people[player] = root, root
	send(root)
	InventoryServer.checkHands(player)
end

-- Opens the saved gear and the stash themselves, for the lobby. Changes are
-- the save; there is no copy to lose.
function InventoryServer.lobby(player: Player)
	local data = Saves.data(player)
	if data == nil or data.person == nil or data.stash == nil then
		return
	end
	for _, item in { data.person, data.stash } do
		local root: Root = {
			item = item,
			owner = player,
			viewers = { [player] = true },
			seen = {},
			searching = {},
			finding = {},
			been = {},
			safe = true,
		}
		roots[item.uid] = root
		if item == data.person then
			people[player] = root
		end
		send(root)
	end
end

function InventoryServer.person(player: Player): Item?
	local root = people[player]
	return root and root.item
end

-- Tells the owner and refreshes their gun after another system changed an item.
-- In the lobby that includes the stash.
function InventoryServer.touched(player: Player)
	local root = people[player]
	if root and root.safe then
		for _, own in roots do
			if own.owner == player then
				send(own)
			end
		end
	elseif root then
		changed(root)
	end
end

-- Puts something in the world that can be searched: a crate, a body, a drop.
-- Furniture has spaces to open one after another, in this order.
function InventoryServer.open(item: Item, at: () -> Vector3?, visit: Visit?, order: { number }?)
	assert(roots[item.uid] == nil, "already open")
	roots[item.uid] = {
		item = item,
		at = at,
		viewers = {},
		seen = {},
		searching = {},
		finding = {},
		visit = visit,
		order = order,
		been = {},
	}
end

-- Called after something in it was moved, taken or put there.
function InventoryServer.onChanged(listener: (uid: string) -> ())
	table.insert(changedListeners, listener)
end

-- Runs once, when the first player looks into it.
function InventoryServer.onLook(uid: string, listener: () -> ())
	firstLooks[uid] = listener
end

function InventoryServer.close(uid: string)
	local root = roots[uid]
	if root == nil then
		return
	end
	roots[uid], firstLooks[uid] = nil, nil
	for viewer in root.viewers do
		Net.event("InventoryRoot"):FireClient(viewer, uid, nil)
	end
	for _, listener in emptyListeners do
		task.spawn(listener, uid)
	end
end

-- For enemies: moves up to `most` things from something open to a person that
-- isn't a player. `order` says which are worth it, best first. What doesn't fit stays.
function InventoryServer.collect(uid: string, person: Item, order: (from: Item) -> { string }, most: number)
	local root = roots[uid]
	if root == nil or root.owner then
		return
	end
	local taken = 0
	for _, wanted in order(root.item) do
		local place = Inventory.find(root.item, wanted)
		local spot = if place then Inventory.quickSpot(person, place.item) else nil
		if spot and Inventory.move(root.item, wanted, person, spot, nil, Saves.newUid) == nil then
			taken += 1
			if taken >= most then
				break
			end
		end
	end
	if taken > 0 then
		changed(root)
	end
end

function InventoryServer.onClosed(listener: (uid: string) -> ())
	table.insert(emptyListeners, listener)
end

-- Called with an item that should appear on the ground.
function InventoryServer.onDrop(listener: (item: Item, at: CFrame) -> ())
	table.insert(dropListeners, listener)
end

-- Called for every round pressed into a magazine.
function InventoryServer.onRound(listener: (player: Player) -> ())
	table.insert(roundListeners, listener)
end

-- Called for every thing someone finds in a crate or on a body.
function InventoryServer.onFound(listener: (player: Player) -> ())
	table.insert(foundListeners, listener)
end

-- Called when someone took a good look at one item.
function InventoryServer.onExamined(listener: (player: Player, item: Item) -> ())
	table.insert(examinedListeners, listener)
end

-- Called when someone's body can be searched.
function InventoryServer.onBody(listener: (body: Item, character: Model?, at: () -> Vector3?) -> ())
	table.insert(bodyListeners, listener)
end

local function dropAt(item: Item, at: CFrame)
	for _, listener in dropListeners do
		task.spawn(listener, item, at)
	end
end

-- Puts something down in front of them, like dropping it.
function InventoryServer.lay(item: Item, at: CFrame)
	dropAt(item, at * CFrame.new(0, 0, -2))
end

-- Ends this life. What was on them can be searched where the body lies.
function InventoryServer.die(player: Player, at: () -> Vector3?): Item?
	working[player] = nil
	GunServer.take(player)
	local root = people[player]
	if root == nil then
		return nil
	end
	people[player], roots[root.item.uid] = nil, nil
	Net.event("InventoryRoot"):FireClient(player, root.item.uid, nil)
	local body = Saves.die(player)
	if body then
		InventoryServer.layBody(body, player.Character, at)
	end
	return body
end

-- Their connection is gone. Nobody reaches into their things any more, and what
-- their hands were doing stops.
function InventoryServer.let(player: Player)
	working[player] = nil
	GunServer.take(player)
	local root = people[player]
	if root then
		people[player], roots[root.item.uid] = nil, nil
	end
end

-- A body that can be searched.
function InventoryServer.layBody(body: Item, character: Model?, at: () -> Vector3?)
	InventoryServer.open(body, at)
	for _, listener in bodyListeners do
		listener(body, character, at)
	end
end

-- Out of the raid alive, with everything.
function InventoryServer.extract(player: Player)
	working[player] = nil
	GunServer.take(player)
	local root = people[player]
	if root then
		people[player], roots[root.item.uid] = nil, nil
		Saves.extract(player)
	end
end

-- Rebuilds the target from parts, so nothing else a client sends gets through.
local function readTarget(raw: unknown): Inventory.Target?
	if type(raw) ~= "table" then
		return nil
	end
	local t = raw :: { [string]: unknown }
	if type(t.holder) ~= "string" then
		return nil
	end
	if type(t.slot) == "string" then
		return { holder = t.holder, slot = t.slot :: Items.Slot }
	end
	if type(t.grid) == "number" and type(t.x) == "number" and type(t.y) == "number" then
		return { holder = t.holder, grid = t.grid, x = t.x, y = t.y, turned = t.turned == true }
	end
	return nil
end

-- Does a job one round at a time, until it's done, stopped or not possible.
local function byHand(player: Player, count: number, step: () -> string?, each: number?)
	jobs += 1
	local job = jobs
	working[player] = job
	task.spawn(function()
		for _ = 1, count do
			local character = player.Character
			local skill = character and character:GetAttribute("SkillHands") :: number?
			task.wait((each or ROUND_TIME) * (skill or 1))
			if working[player] ~= job then
				return
			end
			local problem = step()
			if problem then
				Net.event("InventoryNo"):FireClient(player, "hand", problem)
				return
			end
		end
	end)
end

-- The arguments come from a client: check the type of each before using it.
type Action = (player: Player, args: { any }) -> string?

local actions: { [string]: Action } = {
	-- from root, item, to root, target, count or nil
	move = function(player, args)
		local from, to = reach(player, args[1]), reach(player, args[3])
		local target, count = readTarget(args[4]), args[5]
		if from == nil or to == nil or target == nil or type(args[2]) ~= "string" then
			return "gone"
		end
		if count ~= nil and type(count) ~= "number" then
			return "count"
		elseif not (knows(player, from, args[2]) and knows(player, to, target.holder)) then
			return "gone"
		end
		local problem = Inventory.move(from.item, args[2], to.item, target, count, Saves.newUid)
		if problem == nil then
			know(player, to, args[2])
			changed(from, to)
		end
		return problem
	end,
	-- from root, item, to root, onto item, count or nil
	merge = function(player, args)
		local from, to, count = reach(player, args[1]), reach(player, args[3]), args[5]
		if from == nil or to == nil or type(args[2]) ~= "string" or type(args[4]) ~= "string" then
			return "gone"
		end
		if count ~= nil and type(count) ~= "number" then
			return "count"
		elseif not (knows(player, from, args[2]) and knows(player, to, args[4])) then
			return "gone"
		end
		local problem = Inventory.merge(from.item, args[2], to.item, args[4], count)
		if problem == nil then
			changed(from, to)
		end
		return problem
	end,
	-- from root, item: to wherever it fits on me
	pick = function(player, args)
		local from, me = reach(player, args[1]), people[player]
		if from == nil or me == nil or type(args[2]) ~= "string" then
			return "gone"
		end
		local place = Inventory.find(from.item, args[2])
		if place == nil or not knows(player, from, args[2]) then
			return "gone"
		end
		local spot = Inventory.quickSpot(me.item, place.item)
		if spot == nil then
			return "space"
		end
		local problem = Inventory.move(from.item, args[2], me.item, spot, nil, Saves.newUid)
		if problem == nil then
			changed(from, me)
		end
		return problem
	end,
	-- where parts come from and go to, part or nil to take one off, root, holder, slot
	fit = function(player, args)
		local uid, holder, slot = args[2], args[4], args[5]
		if type(holder) ~= "string" or type(slot) ~= "string" then
			return "gone"
		end
		if uid ~= nil and type(uid) ~= "string" then
			return "gone"
		end
		local function step(): string?
			local from, to = reach(player, args[1]), reach(player, args[3])
			if from == nil or to == nil or not knows(player, to, holder) then
				return "gone"
			elseif uid and not knows(player, from, uid) then
				return "gone"
			end
			local problem = Inventory.fit(from.item, uid, to.item, holder, slot)
			if problem == nil then
				changed(from, to)
			end
			return problem
		end
		local me, to = people[player], reach(player, args[3])
		if me == nil or to == nil then
			return "gone"
		elseif me.safe then
			return step()
		end
		-- Some parts take a workbench, on as well as off.
		local place, from = Inventory.holder(to.item, holder), reach(player, args[1])
		local old = place and place.parts and place.parts[slot]
		local new = if uid and from then Inventory.holder(from.item, uid) else nil
		for _, item in { old or new, new or old } do
			local part = Gunsmith.part(item.id)
			if part and Gunsmith.bench(part.kind) then
				return "bench"
			end
		end
		byHand(player, 1, step, FIT_TIME)
		return nil
	end,
	-- item: from me to the ground
	drop = function(player, args)
		local me, body = people[player], middle(player)
		if me == nil or me.safe or body == nil or type(args[1]) ~= "string" then
			return "gone"
		end
		local item = Inventory.remove(me.item, args[1])
		if item == nil then
			return "gone"
		end
		changed(me)
		dropAt(item, body.CFrame * CFrame.new(0, 0, -2))
		return nil
	end,
	-- root, magazine, ammo stack, count, where the ammo is if that is somewhere else
	load = function(player, args)
		local root, mag, ammo, count = args[1], args[2], args[3], args[4]
		if type(mag) ~= "string" or type(ammo) ~= "string" or type(count) ~= "number" then
			return "gone"
		end
		if count ~= count or count < 1 or count > 200 then
			return "count"
		end
		byHand(player, math.floor(count), function()
			local now = reach(player, root)
			local from = if args[5] == nil then now else reach(player, args[5])
			if now == nil or from == nil then
				return "gone"
			elseif not (knows(player, now, mag) and knows(player, from, ammo)) then
				return "gone"
			end
			local problem = Inventory.loadMagazine(now.item, mag, ammo, 1, from.item)
			if problem == nil then
				if from == now then
					changed(now)
				else
					changed(now, from)
				end
				for _, listener in roundListeners do
					task.spawn(listener, player)
				end
			end
			return problem
		end)
		return nil
	end,
	-- slot: take the gun there into the hands
	hold = function(player, args)
		local me, slot = people[player], args[1]
		if me == nil or me.safe or table.find(HANDS, slot) == nil then
			return "gone"
		end
		local item = me.item.parts and me.item.parts[slot]
		local def = item and Items.get(item.id)
		if item == nil or def == nil or def.gun == nil then
			return "gone"
		elseif GunServer.busy(player) then
			return "busy"
		elseif GunServer.held(player) ~= item then
			GunServer.hold(player, me.item, item)
		end
		return nil
	end,
	-- magazine that is on me, or in my stash: then with the stash
	unload = function(player, args)
		local mag = args[1]
		if type(mag) ~= "string" then
			return "gone"
		end
		byHand(player, 200, function()
			local me = people[player]
			if args[2] ~= nil then
				local other = reach(player, args[2])
				me = if other and other.safe then other else nil
			end
			if me == nil then
				return "gone"
			end
			local place = Inventory.find(me.item, mag)
			if place == nil or place.item.rounds == nil then
				return "gone"
			end
			local round, problem = Inventory.unloadMagazine(me.item, mag, Saves.newUid, 1)
			if round == nil then
				return problem
			end
			if Inventory.stow(me.item, round) then
				-- No room: it goes back in.
				table.insert(place.item.rounds, round.id)
				if round.issued then
					place.item.freeRounds = Inventory.freeRounds(place.item) + 1
				end
				return "space"
			end
			changed(me)
			return nil
		end)
		return nil
	end,
	-- the stash: everything in it in order, only in the lobby
	tidy = function(player, args)
		local root = reach(player, args[1])
		if root == nil or not root.safe or root == people[player] then
			return "gone"
		end
		local problem = Tidy(root.item)
		if problem == nil then
			changed(root)
		end
		return problem
	end,
	-- root, closed box
	unpack = function(player, args)
		local root = reach(player, args[1])
		if root == nil or type(args[2]) ~= "string" or not knows(player, root, args[2]) then
			return "gone"
		end
		local problem = Inventory.unpack(root.item, args[2], Saves.newUid)
		if problem == nil then
			changed(root)
		end
		return problem
	end,
	-- root, item: take a good look at it
	examine = function(player, args)
		local uid = args[2]
		if type(uid) ~= "string" then
			return "gone"
		end
		byHand(player, 1, function()
			local root = reach(player, args[1])
			local place = root and Inventory.find(root.item, uid)
			if root == nil or place == nil or not knows(player, root, uid) then
				return "gone"
			end
			for _, listener in examinedListeners do
				task.spawn(listener, player, place.item)
			end
			return nil
		end, Examine.TIME)
		return nil
	end,
	stop = function(player)
		working[player] = nil
		return nil
	end,
	-- root: start looking into it
	look = function(player, args)
		local root = reach(player, args[1])
		if root == nil then
			return "gone"
		end
		root.viewers[player] = true
		show(player, root)
		local first = firstLooks[root.item.uid]
		if first then
			firstLooks[root.item.uid] = nil
			first()
		end
		return nil
	end,
	leave = function(player, args)
		local root = if type(args[1]) == "string" then roots[args[1]] else nil
		if root and root.owner == nil then
			root.viewers[player] = nil
		end
		return nil
	end,
}

function InventoryServer.start()
	Net.event("InventoryAsk").OnServerEvent:Connect(function(player: Player, name: unknown, ...: unknown)
		local action = if type(name) == "string" then actions[name] else nil
		local me = people[player]
		-- The dead can't reach for anything.
		if me == nil or not (me.safe or middle(player)) then
			return
		end
		if action == nil or not limiter:allow(player, os.clock()) then
			return
		end
		local problem = action(player, { ... })
		if problem then
			Net.event("InventoryNo"):FireClient(player, name, problem)
		end
	end)
	GunServer.onUse(function(player, dropped)
		local root, body = people[player], middle(player)
		if root then
			stale[root] = true
		end
		if dropped and body then
			dropAt(dropped, body.CFrame)
		end
	end)
	task.spawn(function()
		while true do
			task.wait(SEND_SHOTS)
			for root in table.clone(stale) do
				send(root)
			end
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		for _, root in roots do
			root.viewers[player], root.seen[player], root.finding[player], root.been[player] =
				nil, nil, nil, nil
		end
		working[player] = nil
		limiter:forget(player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		for uid, root in roots do
			if root.safe and root.owner == player then
				roots[uid] = nil
				people[player] = nil
			end
		end
	end)
	-- Runs before the profile is let go, so a quitter still leaves a body.
	Saves.onLeaving(function(player)
		local root, body = people[player], middle(player)
		if root and root.safe then
			return
		elseif root and body then
			local at = body.Position
			InventoryServer.die(player, function()
				return at
			end)
		elseif root then
			people[player], roots[root.item.uid] = nil, nil
		end
	end)
end

return InventoryServer
