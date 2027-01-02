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

local Belongings = require(ReplicatedStorage.Shared.Economy.Belongings)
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
local Newcomer = require(ReplicatedStorage.Shared.Raid.Newcomer)
local Names = require(ReplicatedStorage.Shared.Raid.Names)
local Parcels = require(ReplicatedStorage.Shared.Economy.Parcels)
local Pencil = require(ReplicatedStorage.Shared.Raid.Pencil)
local Quests = require(ReplicatedStorage.Shared.Progress.Quests)
local Quick = require(ReplicatedStorage.Shared.Inventory.Quick)
local Roots = require(ReplicatedStorage.Shared.Inventory.Roots)
local Settings = require(ReplicatedStorage.Shared.Settings)
local Spare = require("./Spare")
local Standing = require(ReplicatedStorage.Shared.Raid.Standing)
local Suspicion = require(ReplicatedStorage.Shared.Suspicion)
local TestGear = require(ReplicatedStorage.Shared.TestGear)
local Travel = require("./Travel")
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
	notes: { string }, -- parcels others sent them, so none comes twice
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
	theirs: { Belongings.Theirs }?, -- gear of fallen squad mates they carried out
	sending: { Belongings.Sending }?, -- and what of it is on its way back
	away: Away?, -- lost the connection in a raid, see server/Sleepers
	aside: Items.Item?, -- while in a raid: was in things of theirs that somebody else got out with
	raid: boolean?, -- went into a raid with this gear, and nobody has said how it ended
	lost: { Items.Item }, -- things a repair couldn't place; kept for support
	unknown: { Items.Item }, -- this version of the game doesn't have them, maybe a newer one does
	odd: { [string]: any }?, -- small things that couldn't be read, kept for support
}

local START_MARKS = 60000 -- for a first look at the traders

-- Goes up when a save changes so much that an older server would break it. Those
-- run on for a while after an update, and send such players on to a new one.
local VERSION = 1

local TEMPLATE: Data = {
	version = VERSION,
	person = nil,
	stash = nil,
	traders = {},
	progress = Quests.new(),
	parcels = {},
	notes = {},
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
	unknown = {},
}

-- Small things nobody should be kept out of the game for. Gear and money aren't among them.
local SMALL: { [string]: string } = {
	known = "table",
	brought = "table",
	keys = "table",
	drawn = "table",
	wanted = "table",
	builds = "table",
	outfits = "table",
	mail = "table",
	blame = "table",
	drifter = "table",
	watch = "table",
	injuries = "table",
	went = "table",
	settings = "table",
	soldier = "table",
	uniform = "string",
}

local Saves = {}

local SAVE_WAIT = 20 -- seconds
local TRIES = 5 -- to load a save
local SLOW = 15 -- seconds to load a save before its player is told why
local AGAIN = { 5, 10, 20 } -- seconds before something that isn't stored is sent again
local LAST = 8 -- seconds a last save may take before it goes to Spare as well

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
local stored: { [Player]: number } = {} -- the newest stamp that is safe
local brought: { [Player]: { [string]: number } } = {} -- what came in stacks when they went in
local insisting: { [Player]: boolean } = {}
local lasts = 0 -- last saves that aren't stored yet
local sending = 0 -- messages to others that aren't stored yet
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

-- How much of each kind that comes in stacks, and rounds wherever they are in.
local function amounts(roots: { Items.Item }): { [string]: number }
	local all: { [string]: number } = {}
	for _, root in roots do
		Inventory.walk(root, function(item)
			local def = Items.get(item.id)
			if def and def.stack > 1 then
				all[item.id] = (all[item.id] or 0) + Inventory.count(item)
			end
			for _, round in item.rounds or {} do
				all[round] = (all[round] or 0) + 1
			end
			if item.chamber then
				all[item.chamber] = (all[item.chamber] or 0) + 1
			end
			return false
		end)
	end
	return all
end

-- Things an older server didn't know are back in the game.
local function welcome(data: Data, loose: { Items.Item })
	for i = #data.unknown, 1, -1 do
		if Items.get(data.unknown[i].id) then
			table.insert(loose, table.remove(data.unknown, i) :: Items.Item)
		end
	end
end

-- Two different things with one uid are no copies, so the second gets its own.
local function apart(person: Items.Item, stash: Items.Item)
	local ids: { [string]: string } = {}
	for _, root in { person, stash } do
		Inventory.walk(root, function(item)
			if (ids[item.uid] or item.id) ~= item.id then
				item.uid = Saves.newUid()
			end
			ids[item.uid] = item.id
			return false
		end)
	end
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

-- Something of the wrong kind would only break later, with half of it changed.
local function fits(data: any, template: any, name: string)
	for key, value in template do
		local there = data[key]
		if type(there) ~= type(value) then
			error(`{name}{key} is a {type(there)}`)
		elseif type(value) == "table" then
			fits(there, value, `{name}{key}.`)
		end
	end
end

-- Starts a small thing anew when it can't be read, and keeps what was there.
local function mend(player: Player, data: Data)
	local all, template = data :: any, TEMPLATE :: any
	local odd: { [string]: any } = {}
	for key, kind in SMALL do
		local there = all[key]
		if there == nil then
			continue
		end
		local ok = type(there) == kind
		if ok and kind == "table" and template[key] then
			ok = pcall(fits, there, template[key], "")
		end
		if not ok then
			odd[key] = there
			all[key] = deepCopy(template[key])
		end
	end
	if type(data.traders) == "table" then
		for id, record in data.traders :: { [string]: any } do
			if type(record) ~= "table" then
				odd[`traders.{id}`] = record
				data.traders[id] = nil
			end
		end
	end
	if next(odd) then
		local kept = data.odd or {}
		for key, value in odd do
			warn(`[Saves] {player.UserId}: {key} was a {type(value)}, started anew`)
			kept[key] = value
		end
		data.odd = kept
	end
end

-- `back` when they are in a raid again: then what they carry is the same things.
local function prepare(player: Player, data: Data, back: boolean)
	mend(player, data)
	fits(data, TEMPLATE, "")
	local person: Items.Item = data.person or Inventory.new("@person", Saves.newUid())
	local stash: Items.Item = data.stash or Inventory.new("@stash", Saves.newUid())
	if data.person == nil then
		local marks = Inventory.new("marks", Saves.newUid())
		marks.count = START_MARKS
		assert(Inventory.add(stash, marks) == nil, "no room for the first Marks")
		if workspace:GetAttribute("TestGear") == true then -- only the private test has it
			for _, wrong in TestGear.give(stash, Saves.newUid) do
				warn(`[TestGear] {wrong}`)
			end
		end
	end
	data.person, data.stash = person, stash
	person.id = "@person"
	if Roots[stash.id] == nil then -- nothing in it would have a place
		stash.id = Hideout.stash(Hideout.level(data.hideout, "stash"))
	end
	apart(person, stash)
	local seen: { [string]: boolean } = {}
	local loose = Inventory.repair(person, Saves.newUid, seen)
	welcome(data, loose)
	if data.aside and not back then
		table.move(Inventory.within(data.aside), 1, #Inventory.within(data.aside), #loose + 1, loose)
		data.aside = nil
	end
	for _, item in Inventory.repair(stash, Saves.newUid, seen) do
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
		for _, broken in Inventory.repair(item, Saves.newUid) do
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
	elseif Newcomer.is(data.progress.record) then
		Kit.dress(person, stash, Saves.newUid)
	end
	-- What was in something that is gone from the game is still there.
	local i = 1
	while i <= #loose do
		local item = loose[i]
		if Items.get(item.id) == nil then
			for _, inner in Inventory.within(item) do
				table.insert(loose, inner)
			end
			item.parts, item.grids = nil, nil
		else
			for _, inner in Inventory.repair(item, Saves.newUid) do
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
			table.insert(if copied then data.lost else data.unknown, over)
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

-- A practice raid is behind them: everything is as it was before. What they set in
-- the settings meanwhile stays.
local function unrehearse(data: Data)
	local all, before = data :: any, data.before :: any
	if before == nil then
		return
	end
	local stamp, settings, watch = data.stamp, data.settings, data.watch
	for key in all do
		all[key] = nil
	end
	for key, value in before do
		all[key] = value
	end
	data.stamp, data.settings, data.watch = stamp, settings, watch -- cheating counts there too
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
	local all, stamp, watch = data :: any, data.stamp, data.watch
	local settings = data.settings -- they may have changed some meanwhile
	for key in all do
		all[key] = nil
	end
	for key, value in rest.data :: any do
		all[key] = value
	end
	data.stamp, data.settings, data.watch = stamp, settings, watch
	for _, callback in woken do
		callback(player)
	end
	return rest.person
end

-- True when everything that was decided for them is stored.
function Saves.safe(player: Player): boolean
	local profile = profiles[player]
	return profile == nil or (stored[player] or 0) >= profile.Data.stamp
end

-- ProfileStore sends a save only once and tries again minutes later.
local function insist(player: Player, profile: any)
	if insisting[player] then
		return
	end
	insisting[player] = true
	local try = 1
	while profiles[player] == profile and not Saves.safe(player) do
		task.wait(AGAIN[math.min(try, #AGAIN)])
		try += 1
		if profiles[player] == profile and not Saves.safe(player) then
			profile:Save()
		end
	end
	insisting[player] = nil
end

-- Saves now, and until it works.
local function send(player: Player, profile: any)
	profile.Data.stamp += 1
	profile:Save()
	if not Saves.safe(player) then
		task.spawn(insist, player, profile)
	end
end

local function save(player: Player)
	if not ending[player] then
		send(player, profiles[player])
	end
end

-- A session is over. Its last save is tried until it works, but this server may
-- go down before that, so after a while it is put somewhere else as well.
local function watchLast(player: Player, profile: any)
	local done = false
	lasts += 1
	profile.OnAfterSave:Connect(function(saved: Data)
		if not done and saved.stamp >= profile.Data.stamp then
			done = true
			lasts -= 1
		end
	end)
	task.delay(LAST, function()
		if not done then
			Spare.put(player.UserId, profile.SessionLoadCount, profile.Data)
			lasts -= if done then 0 else 1
			done = true
		end
	end)
end

-- Runs with everything in the save as it was if it goes wrong.
local function repaired(player: Player, data: Data, back: boolean): boolean
	local before = deepCopy(data)
	local ok, problem = pcall(prepare, player, data, back)
	if not ok then
		warn(`[Saves] {player.UserId}: {problem}`)
		table.clear(data :: any)
		for key, value in before do
			(data :: any)[key] = value
		end
	end
	return ok
end

local function join(player: Player)
	local profile: any = nil
	local told = false
	task.delay(SLOW, function()
		if profile == nil and player.Parent == Players then
			told = true
			Travel.tell(
				player,
				{ text = "Roblox's storage is slow right now. Your gear is safe, we keep trying" }
			)
		end
	end)
	for try = 1, TRIES do
		-- Whoever quits and comes right back can get caught in their own leaving: then
		-- there is nothing, or an error when this server still has the old session.
		local ok, found = pcall(function(): any
			return store:StartSessionAsync(`player_{player.UserId}`, {
				Cancel = function()
					return player.Parent ~= Players
				end,
			})
		end)
		if ok then
			profile = found
		else
			warn(`[Saves] {player.UserId}: {found}`)
		end
		if profile or player.Parent ~= Players or ProfileStore.IsClosing then
			break
		end
		task.wait(try)
	end
	if profile == nil then
		player:Kick("Your gear couldn't be loaded. Please join again")
		return
	end
	if told then
		Travel.tell(player, nil)
	end
	profile:AddUserId(player.UserId)
	local spare = Spare.take(player.UserId, profile.SessionLoadCount)
	if spare and profile:IsActive() then
		profile.Data = spare
		profile:Save() -- it can't be fetched from there a second time
	end
	if not profile:IsActive() then
		player:Kick("You joined from somewhere else")
		return
	end
	if (profile.Data.version or 0) > VERSION then
		profile:EndSession()
		player:Kick("The game was just updated. Please join again")
		return
	end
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
			player:Kick("You joined from somewhere else")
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
		watchLast(player, profile)
		if profiles[player] == profile then
			local inRaid = raids[player] ~= nil and not borrowed[player]
			profiles[player], stored[player] = nil, nil
			raids[player], borrowed[player] = nil, nil
			if not ProfileStore.IsClosing then
				player:Kick("You joined from somewhere else")
			elseif inRaid then
				player:Kick("This server went down. You have everything you went in with. Join again")
			else
				player:Kick("This server is closing. Your gear is saved. Join again")
			end
		end
	end)
	if player.Parent ~= Players then
		profile:EndSession()
		return
	end
	local person = wake(player, profile.Data)
	if person then
		profile:Reconcile() -- that save may be from before an update
	end
	if not repaired(player, profile.Data, person ~= nil) then
		player:Kick("Something in your save can't be read. Nothing was changed, please tell us about it")
		profile:EndSession()
		return
	end
	profiles[player], stored[player] = profile, profile.Data.stamp
	profile.OnAfterSave:Connect(function(saved: Data)
		if profiles[player] == profile then
			stored[player] = math.max(stored[player] or 0, saved.stamp)
		end
	end)
	if person then
		raids[player] = person
		brought[player] = amounts({ profile.Data.person :: Items.Item })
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
	profiles[player], stored[player], brought[player] = nil, nil, nil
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
	-- From here on `person` is the body: with a tag, and without what the dead keep.
	local body = Saves.die(player)
	away.keep = {
		data = deepCopy(rest.data),
		person = Inventory.copy(rest.person), -- dying took their secure box out of `person`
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
	sending += 1
	local ok = store:MessageAsync(`player_{userId}`, message)
	sending -= 1
	return ok
end

-- Before somebody is sent away. As long as they are here this server stays up and
-- goes on trying; alone, it would be closed with what it knows. Yields.
function Saves.settle(player: Player)
	local since, told = os.clock(), false
	while player.Parent == Players and not (Saves.safe(player) and sending == 0) do
		if not told and os.clock() - since > 2 then
			told = true
			Travel.tell(
				player,
				{ text = "Roblox's storage is slow right now. Saving how your raid ended, please stay" }
			)
		end
		task.wait(0.2)
	end
	if told then
		Travel.tell(player, nil)
	end
end

local function settle(player: Player, data: Data, out: { Items.Item }, alive: boolean)
	data.raid, data.aside = nil, nil
	for _, callback in settled do
		-- Nothing that goes wrong there may keep them from getting their things.
		local ok, problem = pcall(callback, player, data, out, alive)
		if not ok then
			warn(`[Saves] {problem}`)
		end
	end
end

-- Takes that many of a kind out of somebody's save, loose ones first. Returns
-- how many it didn't find.
local function lessen(person: Items.Item, id: string, count: number): number
	local empty: { string } = {}
	Inventory.walk(person, function(item)
		if item.id == id and count > 0 then
			local take = math.min(count, Inventory.count(item))
			count -= take
			if take == Inventory.count(item) then
				table.insert(empty, item.uid)
			else
				item.count = Inventory.count(item) - take
			end
		end
		return false
	end)
	for _, uid in empty do
		Inventory.remove(person, uid)
	end
	Inventory.walk(person, function(item)
		local rounds = item.rounds or {}
		for i = #rounds, 1, -1 do
			if rounds[i] == id and count > 0 then
				table.remove(rounds, i)
				count -= 1
			end
		end
		if item.freeRounds then
			item.freeRounds = math.min(item.freeRounds, #rounds)
		end
		return false
	end)
	return count
end

-- Everyone else who is in the raid with their save in it: what it says they have
-- and what they carry. Also whoever lost the connection and may come back.
type Inside = { data: Data, person: Items.Item, carries: Items.Item, save: () -> () }
local function others(player: Player): { Inside }
	local list: { Inside } = {}
	for other, carries in raids do
		local data = if other ~= player and not borrowed[other] then Saves.data(other) else nil
		if data and data.person then
			table.insert(list, {
				data = data,
				person = data.person,
				carries = carries,
				save = function()
					save(other)
				end,
			})
		end
	end
	for _, rest in resting do
		if rest.data.person then
			table.insert(list, {
				data = rest.data,
				person = rest.data.person,
				carries = rest.person,
				save = function() end, -- it is saved when they are back
			})
		end
	end
	return list
end

-- The same as handOver for what has no name of its own, like Marks and rounds: as
-- far as somebody leaves with more than they brought, and others in there have
-- less than in their save, it may have been theirs.
local function handOverStacks(player: Player, out: { Items.Item })
	local more = amounts(out)
	for id, count in brought[player] or {} do
		more[id] = (more[id] or 0) - count
	end
	for _, other in others(player) do
		local aside = other.data.aside
		local now, changed = amounts({ other.carries }), false
		for id, count in amounts({ other.person, aside } :: { Items.Item }) do
			local take = math.min(more[id] or 0, count - (now[id] or 0))
			if take > 0 then
				more[id] -= take
				changed = true
				local left = lessen(other.person, id, take)
				if aside and left > 0 then
					lessen(aside, id, left)
				end
			end
		end
		if changed then
			other.save()
		end
	end
end

-- Somebody got out with these. Whoever went in with one of them and is still in
-- there has it in their save, for when the server goes down; it would be there twice.
local function handOver(player: Player, out: { Items.Item })
	local has: { [string]: boolean } = {}
	for _, root in out do
		Inventory.walk(root, function(item)
			has[item.uid] = true
			return false
		end)
	end
	for _, other in others(player) do
		local data, person = other.data, other.person
		local gone: { string } = {}
		for _, root in { person, data.aside } :: { Items.Item } do
			Inventory.walk(root, function(item)
				if has[item.uid] then
					table.insert(gone, item.uid)
				end
				return false
			end)
		end
		for _, uid in gone do
			local item = Inventory.remove(person, uid) or (data.aside and Inventory.remove(data.aside, uid))
			-- What was in it and isn't out there stays theirs. Not in the stash: they
			-- still carry it in the raid, and may lose it or hand it over as well.
			for _, one in if item then Inventory.within(item) else {} do
				local aside = data.aside or Inventory.new("@person", Saves.newUid())
				data.aside = aside
				table.insert((aside.grids :: any)[1], { item = one, x = 0, y = 0, turned = false })
			end
		end
		if #gone > 0 then
			other.save()
		end
	end
	handOverStacks(player, out)
end

-- Saves now and waits for it. False when that didn't work. A save that was on its
-- way before doesn't count: it may not have what changed just now.
function Saves.flush(player: Player): boolean
	local profile = profiles[player]
	if profile == nil then
		return false
	end
	local stamp = profile.Data.stamp + 1
	local function done(): boolean
		return (stored[player] or 0) >= stamp
	end
	local till = os.clock() + SAVE_WAIT
	send(player, profile)
	while not done() and profiles[player] == profile and os.clock() < till do
		task.wait(0.1)
	end
	return profiles[player] == profile and done()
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
	brought[player] = amounts({ person })
	data.taken, data.raid, data.aside = nil, true, nil
	for _, callback in entered do
		callback(player, person)
	end
	save(player)
	return person
end

-- Goes into a raid with things that aren't theirs. Their own gear stays home.
-- What they bring out comes in a parcel.
function Saves.borrow(player: Player, person: Items.Item)
	raids[player], borrowed[player] = person, true
	brought[player] = amounts({ person })
end

function Saves.extract(player: Player)
	local data, person = Saves.data(player), raids[player]
	if data and person then
		if borrowed[player] then
			local out = Inventory.within(person)
			handOver(player, out)
			settle(player, data, out, true)
			table.insert(data.parcels, Parcels.new("drifter", out, os.time(), Saves.newUid()))
		else
			data.person = person
			handOver(player, { person })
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
	handOver(player, { kept })
	settle(player, data, { kept }, false)
	save(player)
	return body
end

function Saves.start()
	-- Roblox gives a closing server half a minute for this.
	game:BindToClose(function()
		task.wait(1) -- ProfileStore ends the sessions first
		while lasts > 0 do
			task.wait(0.2)
		end
	end)
	Players.PlayerAdded:Connect(join)
	Players.PlayerRemoving:Connect(leave)
	for _, player in Players:GetPlayers() do
		task.spawn(join, player)
	end
end

return Saves
