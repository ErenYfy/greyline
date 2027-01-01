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
local Labels = require(ReplicatedStorage.Shared.Inventory.Labels)
local Near = require("./Near")
local Net = require(ReplicatedStorage.Shared.Net)
local RateLimiter = require(ReplicatedStorage.Shared.Core.RateLimiter)
local Search = require(ReplicatedStorage.Shared.Inventory.Search)
local Saves = require("./Saves")
local Sight = require(ReplicatedStorage.Shared.Sight)
local Types = require(ReplicatedStorage.Shared.Items.Types)

type Item = Items.Item

-- Furniture: somebody gets to one of its spaces. Opens it if it's shut and says
-- how many seconds pass until they see in. Without a grid they are through.
export type Visit = (grid: number?) -> number

-- Somebody has only two hands: of all they look into, one thing is searched at a time.
type Hands = {
	looks: { Root }, -- in the order they looked
	job: number, -- goes up when the hands do something else
	busy: boolean,
	root: Root?, -- what is searched right now
	thing: string?, -- and what is just turning up
	wish: Root?, -- where they asked for something to be searched first
}

-- `at` is where it is in the world. Your own things have no place.
type Root = {
	item: Item,
	owner: Player?,
	at: (() -> Vector3?)?,
	viewers: { [Player]: boolean },
	seen: { [Player]: Search.Seen }, -- what each one found in it so far
	finding: { [Player]: Types.Finding }, -- what turns up next
	first: { [Player]: string }, -- the holder in it they want to go through first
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
local GIVE_TIME = 0.6 -- to hand something over
local SEND_SHOTS = 0.5 -- seconds between updates while shooting
local SETTLE = 0.3 -- seconds: what is done in the stash meanwhile is sent together
local WAITING = 20 -- magazines that wait for the one in the hands
local HANDS: { Items.Slot } = { "primary", "secondary", "holster" }

local roots: { [string]: Root } = {}
local people: { [Player]: Root } = {}
local working: { [Player]: number } = {} -- loading a magazine; another number stops the old job
local waiting: { [Player]: { () -> () } } = {} -- the magazines after that one
local jobs = 0
-- Who is being answered right now. They keep what they see until all of it is there.
local answering: Player? = nil
local atOnce = false -- the answer can't wait for others
-- Done in the stash, but not told yet: the number of the last request.
local owed: { [Player]: { number: number, roots: { [Root]: boolean } } } = {}
local stale: { [Root]: boolean } = {} -- changed by shooting, sent once in a while
local limiter = RateLimiter.new(20, 40)
local dropListeners: { (item: Item, at: CFrame) -> () } = {}
local bodyListeners: { (body: Item, character: Model?, at: () -> Vector3?) -> () } = {}
local takes: (player: Player) -> Player? = function(_player)
	return nil
end
local gave: (from: Player, to: Player, item: Item) -> () = function(_from, _to, _item) end
local roundListeners: { (player: Player) -> () } = {}
local firstLooks: { [string]: () -> () } = {} -- by root
local foundListeners: { (player: Player) -> () } = {}
local changedListeners: { (uid: string) -> () } = {}
local examinedListeners: { (player: Player, item: Item) -> () } = {}
local emptyListeners: { (uid: string) -> () } = {}

local searching: { [Player]: Hands } = {}
-- Bags taken along before they were gone through: what in them their new owner
-- hasn't seen yet, by uid.
local unseen: { [Player]: { [string]: boolean } } = {}
-- Who puts down what is opened right now, and what in it they never found.
local laid: { by: Player, unknown: { string } }? = nil

local reach: (player: Player, uid: unknown) -> Root?

-- What others do with it is no longer theirs to see.
local function walkedAway(player: Player, root: Root)
	root.viewers[player] = nil
	Net.event("InventoryRoot"):FireClient(player, root.item.uid, nil)
end

local function new(item: Item, owner: Player?): Root
	return {
		item = item,
		owner = owner,
		viewers = if owner then { [owner] = true } else {},
		seen = {},
		finding = {},
		first = {},
		been = {},
	}
end

local function handsOf(player: Player): Hands
	local hands: Hands = searching[player]
		or { looks = {}, job = 0, busy = false, root = nil, thing = nil, wish = nil }
	searching[player] = hands
	return hands
end

-- Everything in it that this player knows of.
local function knowledge(player: Player, root: Root): Search.Seen
	if root.owner == nil then
		local seen = root.seen[player] or {}
		root.seen[player] = seen
		for _, item in Search.plain(root.item) do
			seen[item.uid] = true
		end
		return seen
	end
	local seen: Search.Seen, own = {}, unseen[player] or {}
	Inventory.walk(root.item, function(item)
		seen[item.uid] = not own[item.uid]
		return false
	end)
	-- What was used meanwhile, like a magazine that is in a gun now, was seen.
	local left: { [string]: boolean } = {}
	for _, holder in { root.item, table.unpack(Search.plain(root.item)) } do
		for _, uid in Search.unknown(holder, seen) do
			left[uid] = true
		end
	end
	for uid in own do
		seen[uid] = not left[uid]
	end
	unseen[player] = if next(left) then left else nil :: any
	return seen
end

-- What a player sees of something. Anything they haven't found yet is left out.
local function tell(player: Player, root: Root)
	local uid = root.item.uid
	if roots[uid] ~= root then
		return
	end
	local all = root.safe or (root.owner ~= nil and unseen[player] == nil)
	local seen: Search.Seen = if all then {} else knowledge(player, root)
	if all or (root.owner and unseen[player] == nil) then
		Net.event("InventoryRoot")
			:FireClient(player, uid, root.item, people[player] == root, answering == player)
		return
	end
	local view = Search.view(root.item, seen, root.finding[player])
	for _, grid in root.order or {} do
		view.searching = view.searching or not (root.been[player] or {})[grid]
	end
	Net.event("InventoryRoot"):FireClient(player, uid, view, people[player] == root, answering == player)
end

-- What this player finds next in it, or the next space of furniture to open.
local function following(player: Player, root: Root): (Item?, number?)
	local seen, first = knowledge(player, root), root.first[player]
	if root.owner then
		-- Their own bags only when they ask for it.
		local holder = if first then Inventory.holder(root.item, first) else nil
		return if holder then Search.inside(holder, seen) else nil, nil
	elseif root.order then
		local been = root.been[player] or {}
		root.been[player] = been
		return Search.within(root.item, seen, root.order, been)
	end
	return Search.next(root.item, seen, first), nil
end

-- Whether they still have their hands on it.
local function holds(player: Player, root: Root): boolean
	return root.viewers[player] and reach(player, root.item.uid) == root
end

-- What the hands do next: where they were asked to, where they are, or the next
-- thing they look into.
local function due(player: Player, hands: Hands): (Root?, Item?, number?)
	for i = #hands.looks, 1, -1 do
		local root = hands.looks[i]
		if roots[root.item.uid] ~= root or not root.viewers[player] then
			table.remove(hands.looks, i)
		end
	end
	local list: { Root } = {}
	for _, root in { hands.wish or hands.root, hands.root } :: { Root? } do
		table.insert(list, root :: Root)
	end
	table.move(hands.looks, 1, #hands.looks, #list + 1, list)
	for _, root in list do
		if holds(player, root) then
			local thing, grid = following(player, root)
			if thing or grid then
				return root, thing, grid
			end
		end
	end
	return nil, nil, nil
end

-- Some come up from behind just then (Ai/Stalk).
local function rummages(player: Player, does: boolean?)
	if player.Character then
		player.Character:SetAttribute("Searching", does)
	end
end

local function halt(hands: Hands, player: Player)
	rummages(player, nil)
	hands.job += 1
	hands.busy, hands.thing = false, nil
	if hands.root then
		hands.root.finding[player] = nil
	end
end

-- Goes through everything they look into, one thing after the other. Called
-- again it drops what it was at and starts with what is due now.
local function seek(player: Player)
	local hands = handsOf(player)
	halt(hands, player)
	hands.busy = true
	rummages(player, true)
	local job = hands.job
	task.spawn(function()
		while hands.job == job do
			local before = hands.root
			local root, thing, grid = due(player, hands)
			hands.root = root
			if before and before ~= root and before.viewers[player] and not holds(player, before) then
				walkedAway(player, before)
			elseif before and before ~= root and before.viewers[player] then
				tell(player, before)
				local more, shut = following(player, before)
				if before.visit and not more and not shut and holds(player, before) then
					before.visit(nil)
				end
			end
			if root == nil then
				hands.busy = false
				rummages(player, nil)
				break
			end
			if thing then
				local character = player.Character
				local skill = character and character:GetAttribute("SkillSearch") :: number?
				local time = Search.time(thing) * (skill or 1)
				root.finding[player] = Search.finding(root.item, thing, time, workspace:GetServerTimeNow())
				hands.thing = thing.uid
				tell(player, root)
				task.wait(time)
			else
				tell(player, root)
				task.wait(if grid and root.visit then root.visit(grid) else 0)
			end
			if hands.job ~= job then
				break
			end
			root.finding[player], hands.thing = nil, nil
			if not holds(player, root) then
				continue
			elseif thing == nil then
				root.been[player][grid :: number] = true
				continue
			end
			local own = unseen[player]
			if root.owner then
				if own then
					own[thing.uid] = nil
					unseen[player] = if next(own) then own else nil :: any
				end
			else
				root.seen[player][thing.uid] = true
			end
			for _, listener in foundListeners do
				task.spawn(listener, player)
			end
		end
	end)
end

-- Something in it changed, or they just began to look.
local function show(player: Player, root: Root)
	local hands = handsOf(player)
	local finding = root.finding[player]
	if finding and hands.thing and Search.gone(root.item, hands.thing, finding) then
		seek(player) -- somebody was quicker
		return
	elseif not hands.busy and due(player, hands) then
		seek(player)
		if hands.root == root then
			return -- they were told
		end
	end
	tell(player, root)
end

local send: (root: Root) -> ()

-- Tells somebody everything that was done in their stash since the last time.
local function settle(player: Player)
	local due = owed[player]
	if due == nil then
		return
	end
	owed[player] = nil
	local before = answering
	answering = player
	for root in due.roots do
		send(root)
	end
	answering = before
	Net.event("InventoryDone"):FireClient(player, due.number)
end

function send(root: Root)
	stale[root] = nil
	local due = if root.owner then owed[root.owner] else nil
	if due and root.safe then
		-- The rest belongs to it, or something would be in two places.
		due.roots[root] = true
		settle(root.owner :: Player)
		return
	end
	for viewer in table.clone(root.viewers) do
		if reach(viewer, root.item.uid) then
			show(viewer, root)
		else
			walkedAway(viewer, root)
		end
	end
end

-- Something went to another place: whoever moved it still knows what they knew of
-- it, and no more. `unknown` is what they hadn't found in it before.
local function know(player: Player, root: Root, uid: string, unknown: { string }?)
	local place = Inventory.find(root.item, uid)
	if place == nil or root.safe then
		return
	end
	local hidden: { [string]: boolean } = {}
	for _, inner in unknown or {} do
		hidden[inner] = true
	end
	if root.owner then
		local own = unseen[player] or {}
		Inventory.walk(place.item, function(inner)
			own[inner.uid] = hidden[inner.uid]
			return false
		end)
		unseen[player] = if next(own) then own else nil :: any
		return
	end
	local seen = knowledge(player, root)
	Inventory.walk(place.item, function(inner)
		seen[inner.uid] = seen[inner.uid] or not hidden[inner.uid]
		return false
	end)
end

local function unknownIn(player: Player, root: Root, uid: string): { string }
	local place = Inventory.find(root.item, uid)
	return if place then Search.unknown(place.item, knowledge(player, root)) else {}
end

-- The root this player may use right now, or nil.
function reach(player: Player, uid: unknown): Root?
	local root = if type(uid) == "string" then roots[uid] else nil
	if root == nil then
		return nil
	elseif root.owner then
		return if root.owner == player then root else nil
	end
	local body = Near.standing(player)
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

-- Whether they may touch this thing: nothing in a crate, a drawer, a pocket or a
-- bag they took along before it turned up, whatever a client asks for.
local function knows(player: Player, root: Root, uid: string): boolean
	if root.safe or uid == root.item.uid or (root.owner and unseen[player] == nil) then
		return true
	end
	return Inventory.contains(Search.view(root.item, knowledge(player, root)), uid)
end

-- Something in these roots changed.
local function changed(...: Root)
	local done: { [Root]: boolean } = {}
	for _, root in { ... } do
		if not done[root] then
			done[root] = true
			local owner = root.owner
			if root.safe and owner and answering == owner then
				local due = owed[owner] or { number = 0, roots = {} }
				due.roots[root] = true
				owed[owner] = due
			else
				send(root)
			end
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
			local before = held.chamber
			GunServer.refresh(player)
			stale[root] = stale[root] or held.chamber ~= before or nil
			return
		end
	end
	for _, slot in HANDS do
		local def = worn[slot] and Items.get(worn[slot].id)
		if def and def.gun then
			local before = worn[slot].chamber
			GunServer.hold(player, root.item, worn[slot])
			-- The hands brought up a round after the rest was sent.
			stale[root] = stale[root] or worn[slot].chamber ~= before or nil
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
	local root = new(person, player)
	roots[person.uid], people[player], unseen[player] = root, root, nil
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
		local root = new(item, player)
		root.safe = true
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
	local root = new(item)
	root.at, root.visit, root.order = at, visit, order
	roots[item.uid] = root
	if laid then
		for _, thing in Search.plain(item) do
			know(laid.by, root, thing.uid, laid.unknown)
		end
	end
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

-- `near` says who takes what a player hands over, `done` runs when they have it.
function InventoryServer.onGive(
	near: (player: Player) -> Player?,
	done: (from: Player, to: Player, item: Item) -> ()
)
	takes, gave = near, done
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

local function dropAt(item: Item, at: CFrame, by: Player?, unknown: { string }?)
	Labels.clear(item)
	laid = if by then { by = by, unknown = unknown or {} } else nil
	for _, listener in dropListeners do
		task.spawn(listener, item, at)
	end
	laid = nil
end

-- Puts something down in front of them, like dropping it.
function InventoryServer.lay(item: Item, at: CFrame)
	dropAt(item, at)
end

-- Ends this life. What was on them can be searched where the body lies.
function InventoryServer.die(player: Player, at: () -> Vector3?): Item?
	working[player] = nil
	GunServer.fall(player)
	local root = people[player]
	if root == nil then
		return nil
	end
	people[player], roots[root.item.uid], unseen[player] = nil, nil, nil
	Net.event("InventoryRoot"):FireClient(player, root.item.uid, nil)
	local body = Saves.die(player)
	if body then
		Labels.clear(body)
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
		people[player], roots[root.item.uid], unseen[player] = nil, nil, nil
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
		people[player], roots[root.item.uid], unseen[player] = nil, nil, nil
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
-- `queue` waits for the magazine in the hands instead of putting it away.
local function byHand(
	player: Player,
	count: number,
	step: () -> string?,
	each: number?,
	queue: boolean?,
	after: (() -> ())?
)
	local function start()
		jobs += 1
		local job = jobs
		working[player] = job
		task.spawn(function()
			for _ = 1, count do
				local character = player.Character
				local skill = character and character:GetAttribute("SkillHands") :: number?
				task.wait((each or ROUND_TIME) * (skill or 1))
				if working[player] ~= job then
					break
				end
				local problem = step()
				if problem then
					Net.event("InventoryNo"):FireClient(player, "hand", problem)
					break
				end
			end
			if after then
				after()
			end
			if working[player] ~= job then
				return
			end
			working[player] = nil
			local line = waiting[player]
			local next = line and table.remove(line, 1)
			if next then
				next()
			end
		end)
	end
	local line = waiting[player]
	if queue and line and working[player] then
		if #line < WAITING then
			table.insert(line, start)
		end
		return
	end
	waiting[player] = if queue then {} else nil :: any
	start()
end

-- A gun part goes on and off by hand, which takes time or a workbench ("fit").
-- Only the magazine comes out just like that.
local function screwed(on: Item?, slot: string?): boolean
	local def = if on and slot and slot ~= "magazine" then Items.get(on.id) else nil
	return def ~= nil and (def.gun ~= nil or def.part ~= nil)
end

local function tight(player: Player, from: Root, uid: string): boolean
	local me = people[player]
	local place = if me and not me.safe then Inventory.find(from.item, uid) else nil
	return place ~= nil and screwed(place.holder, place.slot :: string?)
end

-- The same for the place it would go to.
local function screwsOn(player: Player, to: Root, holder: string, slot: string?): boolean
	local me = people[player]
	return me ~= nil and not me.safe and screwed(Inventory.holder(to.item, holder), slot)
end

-- A quick move: to wherever it fits there.
local function hand(player: Player, source: unknown, uid: unknown, to: Root): string?
	local from = reach(player, source)
	if from == nil or type(uid) ~= "string" or not knows(player, from, uid) then
		return "gone"
	elseif tight(player, from, uid) then
		return "bench"
	end
	local unknown = unknownIn(player, from, uid)
	local problem = Inventory.send(from.item, uid, to.item)
	if problem == nil then
		know(player, to, uid, unknown)
		changed(from, to)
	end
	return problem
end

-- One round went in or out. At home only that is told, not the whole stash.
local function pressed(player: Player, magazine: string, stack: string, root: Root, from: Root?)
	if not root.safe then
		changed(root, from or root)
		return
	end
	Net.event("InventoryRound"):FireClient(player, root.item.uid, magazine, stack, from and from.item.uid)
	for _, listener in changedListeners do
		task.spawn(listener, root.item.uid)
	end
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
		elseif tight(player, from, args[2]) or screwsOn(player, to, target.holder, (target :: any).slot) then
			return "bench"
		end
		local uid, unknown = args[2], unknownIn(player, from, args[2])
		local problem = Inventory.move(from.item, uid, to.item, target, count, function()
			uid = Saves.newUid() -- of the half that goes
			return uid
		end)
		if problem == nil then
			know(player, to, uid, unknown)
			changed(from, to)
			if uid ~= args[2] then
				atOnce = true -- they can't touch it before they know its uid
			end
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
		local me = people[player]
		return if me then hand(player, args[1], args[2], me) else "gone"
	end,
	-- from root, item, to root: to wherever it fits there
	send = function(player, args)
		local to = reach(player, args[3])
		return if to then hand(player, args[1], args[2], to) else "gone"
	end,
	-- from root, bag, to root: all that is in the bag goes there, at home. What doesn't
	-- fit stays.
	empty = function(player, args)
		local from, to = reach(player, args[1]), reach(player, args[3])
		if from == nil or to == nil or type(args[2]) ~= "string" or from == to then
			return "gone"
		elseif not (from.safe and to.safe) or Inventory.holder(from.item, args[2]) == nil then
			return "gone"
		end
		Inventory.empty(from.item, args[2], to.item)
		changed(from, to)
		return nil
	end,
	-- from root, item, to root, holder, slot: goes on instead of what is there
	swap = function(player, args)
		local from, to = reach(player, args[1]), reach(player, args[3])
		local uid, holder, slot = args[2], args[4], args[5]
		if from == nil or to == nil or type(uid) ~= "string" then
			return "gone"
		elseif type(holder) ~= "string" or type(slot) ~= "string" then
			return "gone"
		elseif not (knows(player, from, uid) and knows(player, to, holder)) then
			return "gone"
		elseif tight(player, from, uid) or screwsOn(player, to, holder, slot) then
			return "bench"
		end
		local on = Inventory.holder(to.item, holder)
		local old = on and on.parts and on.parts[slot]
		if old == nil then
			return "gone"
		end
		local there, here = unknownIn(player, from, uid), unknownIn(player, to, old.uid)
		local problem = Inventory.swap(from.item, uid, to.item, holder, slot :: Items.Slot)
		if problem == nil then
			know(player, to, uid, there)
			know(player, from, old.uid, here)
			changed(from, to)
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
		local me, body = people[player], Near.standing(player)
		if me == nil or me.safe or body == nil or type(args[1]) ~= "string" then
			return "gone"
		elseif tight(player, me, args[1]) then
			return "bench"
		end
		local unknown = unknownIn(player, me, args[1])
		local item = Inventory.remove(me.item, args[1])
		if item == nil then
			return "gone"
		end
		changed(me)
		dropAt(item, body.CFrame, player, unknown)
		return nil
	end,
	-- item: from me to the squad mate beside me, wherever it fits on them
	give = function(player, args)
		local uid = args[1]
		if type(uid) ~= "string" then
			return "gone"
		end
		byHand(player, 1, function()
			local me, to = people[player], takes(player)
			local mate = to and people[to]
			if to == nil or mate == nil or mate.safe then
				return "mate"
			elseif me == nil or me.safe then
				return "gone"
			end
			local place = Inventory.find(me.item, uid)
			if place == nil or (place.slot and table.find(Inventory.KEPT, place.slot :: Items.Slot)) then
				return "gone"
			end
			local spot = Inventory.quickSpot(mate.item, place.item)
			if spot == nil then
				return "theirs"
			end
			local problem = Inventory.move(me.item, uid, mate.item, spot, nil, Saves.newUid)
			if problem == nil then
				know(to, mate, uid, {})
				changed(me, mate)
				gave(player, to, place.item)
			end
			return problem
		end, GIVE_TIME)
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
			settle(player)
			local problem = Inventory.loadMagazine(now.item, mag, ammo, 1, from.item)
			if problem == nil then
				pressed(player, mag, ammo, now, from)
				for _, listener in roundListeners do
					task.spawn(listener, player)
				end
			end
			return problem
		end, nil, true)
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
			settle(player)
			local uid = Saves.newUid()
			local problem = Inventory.pressOut(me.item, mag, function()
				return uid
			end)
			if problem == nil then
				pressed(player, mag, uid, me)
			end
			return problem
		end, nil, true)
		return nil
	end,
	-- root, closed box
	unpack = function(player, args)
		local root = reach(player, args[1])
		if root == nil or type(args[2]) ~= "string" or not knows(player, root, args[2]) then
			return "gone"
		end
		local made: { string } = {}
		local problem = Inventory.unpack(root.item, args[2], function()
			table.insert(made, Saves.newUid())
			return made[#made]
		end)
		if problem == nil then
			for _, uid in made do
				know(player, root, uid)
			end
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
	-- root, item, word or lock: what they write on their own things, at home
	label = function(player, args)
		local root, uid, what = reach(player, args[1]), args[2], args[3]
		if root == nil or not root.safe or type(uid) ~= "string" then
			return "gone"
		end
		local place = Inventory.find(root.item, uid)
		if place == nil then
			return "gone"
		end
		local done = if type(what) == "boolean"
			then Labels.lock(place.item, what)
			else Labels.write(place.item, what)
		if done then
			changed(root)
		end
		return if done then nil else "gone"
	end,
	stop = function(player)
		working[player], waiting[player] = nil, nil
		-- The bags on them wait until they look again.
		local me, hands = people[player], handsOf(player)
		if me and me.first[player] then
			me.first[player] = nil
			if hands.busy and hands.root == me then
				seek(player)
			end
		end
		return nil
	end,
	-- root, holder: go through this pocket, rig or bag before the rest
	search = function(player, args)
		local root, uid = reach(player, args[1]), args[2]
		if root == nil or root.safe or root.order or not root.viewers[player] or type(uid) ~= "string" then
			return "gone"
		end
		local seen, holder = knowledge(player, root), Inventory.holder(root.item, uid)
		if holder == nil or not (holder == root.item or seen[uid]) then
			return "gone"
		end
		if Search.inside(holder, seen) then
			root.first[player], handsOf(player).wish = uid, root
			local finding = root.finding[player]
			if finding == nil or finding.holder ~= uid then -- not what the hands are at anyway
				seek(player)
			end
		end
		return nil
	end,
	-- root: start looking into it
	look = function(player, args)
		local root = reach(player, args[1])
		if root == nil then
			return "gone"
		end
		root.viewers[player] = true
		local looks = handsOf(player).looks
		if root.owner == nil and table.find(looks, root) == nil then
			table.insert(looks, root)
		end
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
			local hands = handsOf(player)
			if hands.busy and hands.root == root then
				seek(player)
			end
		end
		return nil
	end,
}

function InventoryServer.start()
	Net.event("InventoryAsk").OnServerEvent
		:Connect(function(player: Player, first: unknown, second: unknown, ...: unknown)
			local number: number? = if type(first) == "number" then first else nil
			local name = if number then second else first
			local args: { any } = if number then { ... } else { second, ... }
			local action = if type(name) == "string" then actions[name] else nil
			local me = people[player]
			local problem: string? = nil
			-- The dead can't reach for anything.
			if me == nil or not (me.safe or Near.standing(player)) or action == nil then
				problem = "gone"
			elseif not limiter:allow(player, os.clock()) then
				problem = "busy"
			else
				answering, atOnce = if number then player else nil, false
				local fine, answer = pcall(action, player, args)
				-- Also after a mistake of ours: the next change would go to them.
				answering = nil
				if not fine then
					warn(`[Inventory] {name}: {answer}`)
				end
				problem = if fine then answer else "gone"
				if problem then
					Net.event("InventoryNo"):FireClient(player, name, problem)
				end
			end
			local due = owed[player]
			if number == nil then
				return
			elseif problem then
				Net.event("InventoryDone"):FireClient(player, number, problem)
			elseif due == nil then
				Net.event("InventoryDone"):FireClient(player, number)
			else
				local new = due.number == 0
				due.number = number
				if atOnce then
					settle(player)
				elseif new then
					task.delay(SETTLE, function()
						if owed[player] == due then
							settle(player)
						end
					end)
				end
			end
		end)
	GunServer.onUse(function(player, dropped)
		local root, body = people[player], Near.standing(player)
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
			root.first[player] = nil
		end
		if searching[player] then
			halt(searching[player], player)
		end
		searching[player], unseen[player] = nil, nil
		working[player], waiting[player], owed[player] = nil, nil, nil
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
		local root, body = people[player], Near.standing(player)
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
