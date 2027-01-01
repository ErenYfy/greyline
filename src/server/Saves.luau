--!strict
-- Loads and saves each player's profile. Only this file touches the saved data.
--
-- A raid works on a copy. The saved gear changes once, when the raid is over:
-- extracting saves the copy, dying or leaving saves only the secure container.
-- If the whole server goes down, everyone has what they had before the raid.
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Builds = require(ReplicatedStorage.Shared.Gunsmith.Builds)
local Blame = require(ReplicatedStorage.Shared.Raid.Blame)
local Collection = require(ReplicatedStorage.Shared.Progress.Collection)
local Deals = require(ReplicatedStorage.Shared.Traders.Deals)
local Extras = require(ReplicatedStorage.Shared.Hideout.Extras)
local Hideout = require(ReplicatedStorage.Shared.Hideout)
local Examine = require(ReplicatedStorage.Shared.Inventory.Examine)
local Injuries = require(ReplicatedStorage.Shared.Health.Injuries)
local Inventory = require(ReplicatedStorage.Shared.Inventory)
local Items = require(ReplicatedStorage.Shared.Items)
local Kit = require(ReplicatedStorage.Shared.Inventory.Kit)
local ProfileStore = require(ServerScriptService.Vendor.ProfileStore)
local Looks = require(ReplicatedStorage.Shared.Wear.Looks)
local Mail = require(ReplicatedStorage.Shared.Progress.Mail)
local Outfits = require(ReplicatedStorage.Shared.Inventory.Outfits)
local Market = require(ReplicatedStorage.Shared.Economy.Market)
local Names = require(ReplicatedStorage.Shared.Raid.Names)
local Parcels = require(ReplicatedStorage.Shared.Economy.Parcels)
local Pencil = require(ReplicatedStorage.Shared.Raid.Pencil)
local Quests = require(ReplicatedStorage.Shared.Progress.Quests)
local Quick = require(ReplicatedStorage.Shared.Inventory.Quick)
local Settings = require(ReplicatedStorage.Shared.Settings)
local Standing = require(ReplicatedStorage.Shared.Raid.Standing)
local Suspicion = require(ReplicatedStorage.Shared.Suspicion)
local Wanted = require(ReplicatedStorage.Shared.Progress.Wanted)

-- Where their soldier still stands. The save next to it is the one of somebody
-- who died there; only that raid can take the death back.
export type Away = {
	raid: string,
	id: string, -- of this one loss, so nothing older is brought back
	till: number, -- Unix time
	refused: number?, -- how often the raid had no place for them any more
	keep: Keep?,
}

-- What takes the death back, for when everybody was gone and the server with it.
-- As long as the raid's server lives, only its memory counts, not this.
export type Keep = {
	data: any, -- the save from before
	person: Items.Item,
	at: { number }, -- x, y, z and where they look, in radians
	body: any,
	runner: any, -- what RaidFlow knew about them
}

export type Data = {
	version: number,
	person: Items.Item?,
	stash: Items.Item?,
	traders: { [string]: Deals.Record },
	progress: Quests.Progress, -- server/Progress changes it
	uniform: string?, -- picked in the lobby, see Wear/Uniforms
	soldier: Looks.Soldier?, -- made once in the lobby, see server/Soldiers
	parcels: { Parcels.Parcel }, -- on the way or waiting, see server/Post
	offers: { Market.Mine }, -- on the player market
	deals: { Market.Deal }, -- bought there, and not here yet
	ends: { Market.End }, -- what the market has still to be told
	hideout: Hideout.State,
	injuries: Injuries.State, -- what the last raid left, see server/Injuries
	known: Examine.Known, -- kinds of items they have examined, see server/Habits
	brought: Collection.State, -- kinds they have brought out of raids
	keys: Quick.Keys, -- what is on the keys 4 to 9
	drawn: { [string]: { Pencil.Mark } }, -- on their map of each place, see server/Pencil
	wanted: Wanted.List, -- kinds they look for, see server/Habits
	builds: { Builds.Build }, -- how they had their guns, see server/Builds
	outfits: { Outfits.Thing }, -- gear sets, see server/Outfits
	went: Outfits.Thing?, -- what they had on going into their last raid, to put it on again
	mail: Mail.State, -- letters, see hideout/server/MailDesk
	settings: Settings.Settings?, -- see server/Preferences
	blame: Blame.State, -- for shooting their own squad
	drifter: Standing.State, -- drifter runs, see server/Drifters
	watch: Suspicion.Record, -- what looked like cheating, see server/Guard
	stamp: number, -- goes up when a save is waited for
	taken: { string }?, -- in this raid: insured things of theirs somebody else is out with
	before: any?, -- on a practice raid: the whole save as it was, see Saves.rehearse
	away: Away?, -- lost the connection in a raid, see server/Sleepers
	lost: { Items.Item }, -- things a repair couldn't place; kept for support
}

local START_MARKS = 60000 -- for a first look at the traders

local TEMPLATE: Data = {
	version = 1,
	person = nil,
	stash = nil,
	traders = {},
	progress = Quests.new(),
	parcels = {},
	offers = {},
	deals = {},
	ends = {},
	hideout = Hideout.new(),
	injuries = Injuries.new(),
	known = {},
	brought = {},
	keys = {},
	drawn = {},
	wanted = {},
	builds = {},
	outfits = {},
	mail = Mail.new(),
	blame = Blame.new(),
	drifter = Standing.new(),
	watch = Suspicion.new(),
	stamp = 0,
	lost = {},
}

local Saves = {}

local SAVE_WAIT = 20 -- seconds
local TRIES = 5 -- to load a save

local store = (ProfileStore :: any).New("Players_1", TEMPLATE)
-- A place that was never published has no saves, so use a pretend store there.
if RunService:IsStudio() and game.PlaceId == 0 then
	store = store.Mock
end

local profiles: { [Player]: any } = {}
local raids: { [Player]: Items.Item } = {}
local borrowed: { [Player]: boolean } = {} -- in there with things that aren't theirs
local loaded: { (player: Player, data: Data) -> () } = {}
local ending: { [Player]: boolean } = {} -- their last save is being made, no need for another
local leaving: { (player: Player) -> () } = {}
local entered: { (player: Player, person: Items.Item) -> () } = {}
type Settled = (player: Player, data: Data, out: { Items.Item }, alive: boolean) -> ()
local settled: { Settled } = {}
local messages: { (player: Player, data: Data, message: any) -> () } = {}
local losing: { (player: Player) -> boolean } = {}
local resting: { [number]: Resting } = {} -- by user id
local woken: { (player: Player) -> () } = {}
local gate: ((player: Player, away: Away) -> boolean)? = nil
local returning: ((player: Player, away: Away) -> boolean)? = nil

-- What takes back a death that was only a lost connection. It is in this
-- server's memory. The copy in the save (Keep) only counts after that is gone.
type Resting = { id: string, data: Data, person: Items.Item }

function Saves.newUid(): string
	return HttpService:GenerateGUID(false)
end

local function everything(person: Items.Item): { Items.Item }
	local list: { Items.Item } = {}
	for _, item in person.parts or {} do
		table.insert(list, item)
	end
	for _, grid in person.grids or {} do
		for _, placed in grid do
			table.insert(list, placed.item)
		end
	end
	return list
end

local function prepare(player: Player, data: Data)
	local person: Items.Item = data.person or Inventory.new("@person", Saves.newUid())
	local stash: Items.Item = data.stash or Inventory.new("@stash", Saves.newUid())
	if data.person == nil then
		local marks = Inventory.new("marks", Saves.newUid())
		marks.count = START_MARKS
		assert(Inventory.add(stash, marks) == nil, "no room for the first Marks")
	end
	data.person, data.stash = person, stash
	local loose = Inventory.repair(person)
	for _, item in Inventory.repair(stash) do
		table.insert(loose, item)
	end
	-- A room may have fewer levels than when this was saved.
	for _, room in Hideout.list do
		if (data.hideout.rooms[room.id] or 0) >= #room.steps then
			data.hideout.rooms[room.id] = #room.steps
			data.hideout.work[room.id] = nil
		end
	end
	-- Kinds of things that aren't in the game any more can't hang anywhere.
	for i = #data.hideout.guns, 1, -1 do
		if Items.get(data.hideout.guns[i].id) == nil then
			table.insert(loose, table.remove(data.hideout.guns, i) :: Items.Item)
		end
	end
	for _, set in data.hideout.stands do
		for slot, item in table.clone(set) do
			if Items.get(item.id) == nil then
				table.insert(loose, item)
				set[slot] = nil
			end
		end
	end
	for _, item in Extras.kept(data.hideout) do
		for _, broken in Inventory.repair(item) do
			table.insert(loose, broken)
		end
	end
	-- Everyone has a secure container. The first one is free.
	local function secure(item: Items.Item): boolean
		local def = Items.get(item.id)
		return def ~= nil and table.find(def.slots, "secure" :: Items.Slot) ~= nil
	end
	if not Inventory.walk(person, secure) and not Inventory.walk(stash, secure) then
		local box = Inventory.new("secure_box_s", Saves.newUid())
		box.issued = true
		if Inventory.put(person, box, { holder = person.uid, slot = "secure" }) then
			table.insert(loose, box)
		end
	end
	if Kit.needed(person, stash) then
		for _, item in Kit.give(person, stash, Saves.newUid) do
			table.insert(loose, item)
		end
	end
	-- What was in something that is gone from the game is still there.
	local i = 1
	while i <= #loose do
		local item = loose[i]
		if Items.get(item.id) == nil then
			for _, inner in everything(item) do
				table.insert(loose, inner)
			end
			item.parts, item.grids = nil, nil
		else
			for _, inner in Inventory.repair(item) do
				table.insert(loose, inner)
			end
		end
		i += 1
	end
	local function bought(item: Items.Item): boolean
		return not item.issued
	end
	local waits: { Items.Item } = {}
	for _, item in loose do
		-- A copied uid would be cut again next time, so it stays out for good.
		local copied = Inventory.contains(person, item.uid) or Inventory.contains(stash, item.uid)
		local over = if copied or Items.get(item.id) == nil then item else Inventory.add(stash, item)
		if over and over.issued and not Inventory.walk(over, bought) then
			continue -- free gear, there is always more of it
		elseif over and not copied and Items.get(over.id) then
			table.insert(waits, over)
		elseif over then
			table.insert(data.lost, over)
			warn(`[Saves] {player.UserId}: {over.id} had no place, kept aside`)
		end
	end
	if #waits > 0 then
		table.insert(data.parcels, Parcels.new("stash", waits, os.time(), Saves.newUid()))
	end
end

-- Whoever goes in the middle of a raid dies in it, unless their soldier waits.
local function abandon(player: Player)
	ending[player] = true
	for _, callback in losing do
		if callback(player) then
			ending[player] = nil
			return
		end
	end
	for _, callback in leaving do
		callback(player)
	end
	Saves.die(player)
	ending[player] = nil
end

local function deepCopy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for key, inner in value do
		copy[key] = deepCopy(inner)
	end
	return copy
end

-- A practice raid is behind them: everything is as it was before. What they set in
-- the settings meanwhile stays.
local function unrehearse(data: Data)
	local all, before = data :: any, data.before :: any
	if before == nil then
		return
	end
	local stamp, settings = data.stamp, data.settings
	for key in all do
		all[key] = nil
	end
	for key, value in before do
		all[key] = value
	end
	data.stamp, data.settings = stamp, settings
end

-- They are back where their soldier stands: everything is as it was.
local function wake(player: Player, data: Data): Items.Item?
	local away = data.away
	data.away = nil
	if away == nil then
		return nil
	end
	local rest = resting[player.UserId]
	if rest == nil or rest.id ~= away.id then
		local keep = away.keep
		if returning == nil or keep == nil then
			return nil
		end
		rest = { id = away.id, data = keep.data, person = keep.person }
	end
	resting[player.UserId] = nil
	local all, stamp = data :: any, data.stamp
	local settings = data.settings -- they may have changed some meanwhile
	for key in all do
		all[key] = nil
	end
	for key, value in rest.data :: any do
		all[key] = value
	end
	data.stamp, data.settings = stamp, settings
	for _, callback in woken do
		callback(player)
	end
	return rest.person
end

local function save(player: Player)
	if not ending[player] then
		profiles[player]:Save()
	end
end

local function join(player: Player)
	local profile: any = nil
	for try = 1, TRIES do
		profile = store:StartSessionAsync(`player_{player.UserId}`, {
			Cancel = function()
				return player.Parent ~= Players
			end,
		})
		-- Whoever quits and comes right back can get caught in their own leaving.
		if profile or player.Parent ~= Players or ProfileStore.IsClosing then
			break
		end
		task.wait(try)
	end
	if profile == nil then
		player:Kick("Your gear couldn't be loaded. Please join again.")
		return
	end
	profile:AddUserId(player.UserId)
	unrehearse(profile.Data)
	profile:Reconcile()
	local data: Data = profile.Data
	local away = data.away
	if gate and away then
		if gate(player, away) then
			profile:EndSession() -- nothing was touched, so the raid can take it back
			for _, callback in woken do
				callback(player)
			end
			return
		elseif player.Parent ~= Players then
			profile:EndSession() -- the way back stays open
			return
		elseif not profile:IsActive() then
			player:Kick("You joined from somewhere else.")
			return
		end
		data.away = nil
	elseif returning and away then
		-- Whoever can't go back to their soldier here is sent away again, and
		-- nothing else in their save has changed.
		local here = returning(player, away)
		if not here or player.Parent ~= Players or not profile:IsActive() then
			if not here and player.Parent == Players then
				away.refused = (away.refused or 0) + 1
			end
			profile:EndSession()
			return
		end
	end
	profile.OnLastSave:Connect(function(reason: string)
		-- Someone joined another server with the same account. Without this they'd
		-- keep what they had, and so would whoever they gave it to in the raid.
		if reason == "External" and profiles[player] == profile then
			abandon(player)
		end
	end)
	profile.OnSessionEnd:Connect(function()
		profiles[player] = nil
		raids[player], borrowed[player] = nil, nil
		player:Kick("You joined from somewhere else.")
	end)
	if player.Parent ~= Players then
		profile:EndSession()
		return
	end
	local person = wake(player, profile.Data)
	prepare(player, profile.Data)
	profiles[player] = profile
	if person then
		raids[player] = person
		for _, callback in entered do
			callback(player, Inventory.copy(profile.Data.person)) -- what they went in with
		end
		profile:Save() -- from here on it is an ordinary raid again
	end
	for _, callback in loaded do
		task.spawn(callback, player, profile.Data)
	end
	profile:MessageHandler(function(message: any, processed: () -> ())
		if profile.Data.before then
			return -- it would be forgotten with the practice raid; it comes again after it
		end
		for _, callback in messages do
			callback(player, profile.Data, message)
		end
		processed()
	end)
end

local function leave(player: Player)
	local profile = profiles[player]
	if profile == nil then
		return
	end
	-- Quitting in a raid is dying in it, unless it was the server that quit.
	if not ProfileStore.IsClosing then
		abandon(player)
	end
	raids[player], borrowed[player] = nil, nil
	profiles[player] = nil
	profile:EndSession()
end

function Saves.data(player: Player): Data?
	local profile = profiles[player]
	return profile and profile.Data
end

-- Runs once a player's gear is there, also for players who already have it.
function Saves.onLoaded(callback: (player: Player, data: Data) -> ())
	table.insert(loaded, callback)
	for player, profile in profiles do
		task.spawn(callback, player, profile.Data)
	end
end

-- Runs before a leaving player is saved, but not when the server shuts down.
-- Must not yield.
function Saves.onLeaving(callback: (player: Player) -> ())
	table.insert(leaving, callback)
end

-- Runs first for whoever goes in the middle of a raid. True when their soldier
-- stays there and waits (Saves.rest), so nobody dies. Must not yield.
function Saves.onLosing(callback: (player: Player) -> boolean)
	table.insert(losing, callback)
end

-- Saves them as dead and keeps what takes that back. Returns their things and
-- the body with them, in case they are killed before they come back.
function Saves.rest(
	player: Player,
	away: Away,
	place: { at: { number }, body: any, runner: any }
): (Items.Item?, Items.Item?)
	local data, person = Saves.data(player), raids[player]
	if data == nil or person == nil or borrowed[player] then
		return nil, nil
	end
	local rest: Resting = { id = away.id, data = deepCopy(data), person = Inventory.copy(person) }
	local body = Saves.die(player)
	away.keep = {
		data = deepCopy(rest.data),
		person = Inventory.copy(person),
		at = place.at,
		body = deepCopy(place.body),
		runner = deepCopy(place.runner),
	}
	data.away = away
	resting[player.UserId] = rest
	return rest.person, body
end

-- The soldier of this user didn't make it.
function Saves.forget(id: number)
	resting[id] = nil
end

-- What somebody carries who came back, or nil.
function Saves.carried(player: Player): Items.Item?
	return raids[player]
end

-- Raid: runs when somebody is back and their death is taken back. Lobby: when
-- they are to be sent there. Must not yield.
function Saves.onWoken(callback: (player: Player) -> ())
	table.insert(woken, callback)
end

-- The lobby asks whoever lost the connection what they want before their gear is
-- there, so nothing can change in between. The callback yields.
function Saves.setGate(callback: (player: Player, away: Away) -> boolean)
	gate = callback
end

-- The raid says whether this player's soldier waits here. The callback may yield;
-- from its answer on nothing may happen to that soldier.
function Saves.setReturning(callback: (player: Player, away: Away) -> boolean)
	returning = callback
end

-- Runs with the copy that goes into a raid.
function Saves.onEntered(callback: (player: Player, person: Items.Item) -> ())
	table.insert(entered, callback)
end

-- Runs when a raid decided what someone has now, just before it's saved, with
-- what they brought out and whether they are alive. Must not yield.
function Saves.onSettled(callback: Settled)
	table.insert(settled, callback)
end

-- Runs once for every message, as soon as its player is here. Must not yield.
function Saves.onMessage(callback: (player: Player, data: Data, message: any) -> ())
	table.insert(messages, callback)
end

-- Leaves a message in someone's save, wherever they are. Yields.
function Saves.message(userId: number, message: any): boolean
	return store:MessageAsync(`player_{userId}`, message)
end

local function settle(player: Player, data: Data, out: { Items.Item }, alive: boolean)
	for _, callback in settled do
		callback(player, data, out, alive)
	end
end

-- Saves now and waits for it. False when that didn't work. A save that was on its
-- way before doesn't count: it may not have what changed just now.
function Saves.flush(player: Player): boolean
	local profile = profiles[player]
	if profile == nil then
		return false
	end
	local done = false
	profile.Data.stamp += 1
	local stamp = profile.Data.stamp
	local connection = profile.OnAfterSave:Connect(function(saved: Data)
		done = done or saved.stamp >= stamp
	end)
	local till = os.clock() + SAVE_WAIT
	profile:Save()
	while not done and profiles[player] == profile and os.clock() < till do
		task.wait(0.1)
	end
	connection:Disconnect()
	return done
end

-- From here on nothing counts for them: the whole save is kept as it is now, and the
-- next server that loads it puts it back (`unrehearse`), however this one ends.
function Saves.rehearse(player: Player)
	local data = Saves.data(player)
	if data and data.before == nil then
		data.before = deepCopy(data)
	end
end

-- Goes into a raid with a copy of the saved gear.
function Saves.enter(player: Player): Items.Item?
	local data = Saves.data(player)
	if data == nil or data.person == nil then
		return nil
	end
	local person = Inventory.copy(data.person)
	Inventory.unfind(person)
	if Outfits.armed(person) then
		data.went = Outfits.of(person)
	end
	if data.before then
		-- Or what stays there would be sent home, beside the real one.
		Inventory.walk(person, function(item)
			item.insured = nil
			return false
		end)
	end
	raids[player], borrowed[player] = person, nil
	data.taken = nil
	for _, callback in entered do
		callback(player, person)
	end
	return person
end

-- Goes into a raid with things that aren't theirs. Their own gear stays home.
-- What they bring out comes in a parcel.
function Saves.borrow(player: Player, person: Items.Item)
	raids[player], borrowed[player] = person, true
end

function Saves.extract(player: Player)
	local data, person = Saves.data(player), raids[player]
	if data and person then
		if borrowed[player] then
			local out = everything(person)
			settle(player, data, out, true)
			table.insert(data.parcels, Parcels.new("drifter", out, os.time(), Saves.newUid()))
		else
			data.person = person
			settle(player, data, { person }, true)
		end
		raids[player], borrowed[player] = nil, nil
		save(player)
	end
end

-- Returns what stays on the body.
function Saves.die(player: Player): Items.Item?
	local data, person = Saves.data(player), raids[player]
	if data == nil or person == nil then
		return nil
	elseif borrowed[player] then
		raids[player], borrowed[player] = nil, nil
		save(player)
		return person
	end
	local kept, body = Inventory.death(person, Saves.newUid)
	local tag = Inventory.new("soldier_tag", Saves.newUid())
	tag.found, tag.tag = true, { name = Names.of(player), level = Quests.level(data.progress) }
	local worn: { [string]: Items.Item } = body.parts or {}
	worn.tag = tag
	body.parts = worn
	data.person = kept
	raids[player] = nil
	if data.stash and Kit.needed(kept, data.stash) then
		Kit.give(kept, data.stash, Saves.newUid) -- what finds no room is free anyway
	end
	settle(player, data, { kept }, false)
	save(player)
	return body
end

function Saves.start()
	Players.PlayerAdded:Connect(join)
	Players.PlayerRemoving:Connect(leave)
	for _, player in Players:GetPlayers() do
		task.spawn(join, player)
	end
end

return Saves
