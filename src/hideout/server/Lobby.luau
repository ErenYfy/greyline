--!strict
-- The lobby: squads, getting ready, and leaving for a raid together.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Blame = require(ReplicatedStorage.Shared.Raid.Blame)
local Card = require(ReplicatedStorage.Shared.Progress.Card)
local Quests = require(ReplicatedStorage.Shared.Progress.Quests)
local LobbyLayout = require(ReplicatedStorage.Shared.Raid.LobbyLayout)
local Meets = require(ServerScriptService.Common.Meets)
local Names = require(ReplicatedStorage.Shared.Raid.Names)
local Net = require(ReplicatedStorage.Shared.Net)
local Newcomer = require(ReplicatedStorage.Shared.Raid.Newcomer)
local Queue = require(ReplicatedStorage.Shared.Raid.Queue)
local RateLimiter = require(ReplicatedStorage.Shared.Core.RateLimiter)
local Record = require(ReplicatedStorage.Shared.Progress.Record)
local Returning = require("./Returning")
local Rosters = require(ServerScriptService.Common.Rosters)
local Rules = require(ReplicatedStorage.Shared.Raid.Rules)
local Saves = require(ServerScriptService.Common.Saves)
local Sky = require(ReplicatedStorage.Shared.Sky)
local Squads = require(ReplicatedStorage.Shared.Raid.Squads)
local Travel = require(ServerScriptService.Common.Travel)
local Validate = require(ReplicatedStorage.Shared.Core.Validate)

export type View = LobbyLayout.View

-- A squad that is waiting for its raid to leave.
type Trip = {
	leavesAt: number,
	players: number,
	going: boolean,
	busy: boolean,
	late: boolean,
	running: boolean, -- it had left already: they go after it
}

local Lobby = {}

local LOOK = 2 -- seconds between looks at how full the raid is
local MEET = 10 -- seconds between looks at where the away ones of a squad are
local BACK = 10 * 60 -- seconds in which whoever closed the game is asked back into their squad

local book: Squads.Book = Squads.new()
local names: { [number]: string } = {} -- also of those away in a raid
local soldiers: { [number]: string } = {} -- the same, what their soldiers are called
local levels: { [number]: number } = {}
local trips: { [Squads.Squad]: Trip } = {}
local leaving: { [number]: boolean } = {} -- user ids on the way to a raid, or to another lobby
local elsewhere: { [number]: string } = {} -- away ones who are in another lobby
local written: { [number]: string } = {} -- what the memory knows of them, in short
local writing: { [number]: boolean } = {}
local quit: { [number]: { mates: { number }, at: number } } = {} -- who closed the game, and was with whom
local missed: { [number]: string } = {} -- the raid somebody's trip failed to, by user id
local limit = RateLimiter.new(4, 8)

-- `news` is nothing that went wrong.
local function say(player: Player, why: string, news: boolean?)
	Net.event("LobbyNo"):FireClient(player, why, news)
end

-- Kept for those who are away in a raid too.
local function levelOf(id: number): number?
	local player = Players:GetPlayerByUserId(id)
	local data = player and Saves.data(player)
	if data then
		levels[id] = Quests.level(data.progress)
	end
	return levels[id]
end

-- The first of the squad who is in another lobby, for whoever comes after them. Only
-- one of two can go, or they'd change places.
local function toFollow(squad: Squads.Squad, me: number): number?
	for _, member in squad.members do
		if member.id == me then
			return nil
		elseif member.awaySince and elsewhere[member.id] then
			return member.id
		end
	end
	return nil
end

-- The time of day a squad goes at. Until somebody has picked one, a leader who is new
-- or on a bad streak is offered the brighter of the two, and their squad with them.
local function lateOf(squad: Squads.Squad): boolean
	if squad.late ~= nil then
		return squad.late
	end
	local leader = Players:GetPlayerByUserId(Squads.leader(squad) or 0)
	local data = if leader then Saves.data(leader) else nil
	return data ~= nil and Newcomer.is(data.progress.record) and Newcomer.late(os.time() + Rules.GATHER)
end

local function view(player: Player): View?
	local me = player.UserId
	local squad = Squads.of(book, me)
	if squad == nil then
		return nil
	end
	local members: { LobbyLayout.Member } = {}
	for _, member in squad.members do
		local here = Players:GetPlayerByUserId(member.id)
		local soldier = here and here:GetAttribute(Names.ATTRIBUTE)
		if type(soldier) == "string" then
			soldiers[member.id] = soldier
		end
		table.insert(members, {
			id = member.id,
			name = names[member.id] or "?",
			soldier = soldiers[member.id],
			ready = member.ready,
			away = member.awaySince ~= nil,
			elsewhere = member.awaySince ~= nil and elsewhere[member.id] ~= nil,
			level = levelOf(member.id),
		})
	end
	local invites: { LobbyLayout.Person } = {}
	local asked: { [number]: boolean } = {}
	for _, invite in book.invites do
		if invite.to == me then
			table.insert(
				invites,
				{ id = invite.from, name = names[invite.from] or "?", level = levelOf(invite.from) }
			)
		elseif invite.from == me then
			asked[invite.to] = true
		end
	end
	local others = {}
	for _, other in Players:GetPlayers() do
		local id = other.UserId
		local theirs = Squads.of(book, id) -- none while they are just leaving
		if theirs and id ~= me and theirs ~= squad and names[id] and not leaving[id] then
			table.insert(others, {
				id = id,
				name = names[id],
				asked = asked[id] == true,
				busy = theirs.raid ~= nil,
				level = levelOf(id),
			})
		end
	end
	local trip = trips[squad]
	local data = Saves.data(player)
	return {
		me = me,
		leader = Squads.leader(squad),
		squad = members,
		invites = invites,
		others = others,
		queue = if trip and (leaving[me] or not trip.going)
			then {
				leavesAt = trip.leavesAt,
				players = trip.players,
				going = trip.going,
				late = trip.late,
				running = trip.running,
			}
			else nil,
		drifter = data and data.drifter,
		late = lateOf(squad),
		practice = squad.practice == true,
		follow = toFollow(squad, me),
		raids = Travel.raids(),
	}
end

-- Keeps the memory up to date about everybody here who isn't alone, so that their
-- squad finds together again wherever they come home to. What fails is tried again
-- the next time. Yields.
local remember: (player: Player) -> ()
function remember(player)
	local id = player.UserId
	local squad, mine = Squads.of(book, id)
	if squad == nil or mine == nil or mine.awaySince or writing[id] then
		return
	end
	local ids: { number } = {}
	for _, member in squad.members do
		table.insert(ids, member.id)
	end
	local server = if leaving[id] then "" else game.JobId
	local now = if #ids > 1 then `{table.concat(ids, " ")} {server}` else ""
	if now == (written[id] or "") then
		return
	end
	writing[id] = true
	local done = if now == ""
		then Meets.forget(id)
		else Meets.put(id, {
			ids = ids,
			name = names[id] or "?",
			soldier = soldiers[id],
			level = levelOf(id),
			server = server,
		})
	writing[id] = nil
	if done and player.Parent then
		written[id] = now
		remember(player) -- it may have changed meanwhile
	end
end

local function tellAll()
	for _, player in Players:GetPlayers() do
		local now = view(player)
		if now then
			Net.event("LobbyState"):FireClient(player, now)
		end
		task.spawn(remember, player)
	end
end

local function inSquad(squad: Squads.Squad): { Player }
	local list = {}
	for _, member in squad.members do
		local player = Players:GetPlayerByUserId(member.id)
		if player and member.awaySince == nil then
			table.insert(list, player)
		end
	end
	return list
end

-- `led` is who led the squad until now: whoever does so from here on is told.
local function tellSquad(squad: Squads.Squad?, but: number, text: string, led: number?)
	if squad == nil then
		return
	end
	local leads = if led and #squad.members > 1 then Squads.leader(squad) else nil
	for _, player in inSquad(squad) do
		if player.UserId ~= but then
			local new = leads == player.UserId and led ~= leads
			say(player, if new then `{text}. You lead it now` else text, true)
		end
	end
end

-- What the others have to know about what somebody just did.
local function news(
	player: Player,
	name: string,
	arg: unknown,
	before: Squads.Squad?,
	led: number?,
	ready: boolean
)
	local me = player.UserId
	local now, who = Squads.of(book, me), names[me] or "?"
	if name == "accept" or name == "leave" then
		tellSquad(before, me, `{who} left your squad`, led)
	end
	if name == "accept" then
		tellSquad(now, me, `{who} is in your squad now`)
	elseif name == "leave" then
		say(player, "You left the squad", true)
	elseif name == "stop" then
		tellSquad(now, me, `{who} called it off. Say again when you're ready`)
	elseif name == "ready" and now then
		local leader = Players:GetPlayerByUserId(Squads.leader(now) or 0)
		if leader and leader ~= player and arg ~= ready then
			local all = arg == true
			for _, member in now.members do
				all = all and (member.ready or member.id == leader.UserId) and member.awaySince == nil
			end
			say(
				leader,
				if all
					then `{who} is ready. You can start`
					elseif arg then `{who} is ready`
					else `{who} isn't ready any more`,
				true
			)
		end
	elseif name == "decline" then
		local other = Players:GetPlayerByUserId(arg :: number)
		if other then
			say(other, `{who} doesn't want to right now`, true)
		end
	elseif name == "kick" then
		local other = Players:GetPlayerByUserId(arg :: number)
		if other then
			say(other, "The leader took you out of the squad", true)
		end
	elseif name == "practice" then
		tellSquad(now, me, if arg then "Your leader wants to practice" else "Your leader wants a real raid")
	elseif name == "late" then
		local clock = Sky.clock(Sky.hour(os.time() + Rules.GATHER, arg == true))
		tellSquad(now, me, `Your leader picked another time: {clock}`)
	end
end

local function release(squad: Squads.Squad)
	trips[squad] = nil
	squad.raid = nil
	for _, member in squad.members do
		member.ready = false
	end
end

-- After a trip that didn't work for everybody: once nobody waits to be moved any more
-- the rest can start again.
local function settle(squad: Squads.Squad)
	for _, player in inSquad(squad) do
		if leaving[player.UserId] then
			return
		end
	end
	release(squad)
end

-- `drifter` goes alone, into a raid that is already running if there is one.
local function start(player: Player, late: boolean, drifter: boolean): string?
	local ids, why = Squads.start(book, player.UserId)
	local squad = Squads.of(book, player.UserId)
	if ids == nil or squad == nil then
		return why
	end
	local records: { Record.State } = {}
	for _, member in inSquad(squad) do
		local theirs = Saves.data(member)
		if theirs == nil then
			return `{member.DisplayName}'s gear is still loading`
		end
		table.insert(records, theirs.progress.record)
	end
	if #ids > 1 then
		late = lateOf(squad) -- what the others saw and were ready for
	end
	local data = Saves.data(player)
	if drifter and #ids > 1 then
		return "A drifter goes alone"
	elseif drifter and data and data.drifter.readyAt > os.time() then
		return "The drifters aren't ready for you yet"
	end
	if not Travel.possible() then
		return "Raids open when the game is published"
	end
	squad.raid = "" -- nobody gets in or out while the list is being changed
	-- What they just put on has to be stored, or they'd go in without it.
	local waits, failed = 0, false
	for _, member in inSquad(squad) do
		waits += 1
		task.spawn(function()
			failed = not Saves.flush(member) or failed
			waits -= 1
		end)
	end
	while waits > 0 do
		task.wait(0.1)
	end
	if failed then
		release(squad)
		return "Roblox's storage is slow right now. Your gear is safe, try again in a minute"
	end
	local called: { string } = {}
	for _, id in ids do
		table.insert(called, soldiers[id] or names[id] or "?")
	end
	-- With nobody else in here this lobby closes behind them, and Roblox would only
	-- tell them on the way home that it is gone.
	local stays = false
	for _, other in Players:GetPlayers() do
		stays = stays or table.find(ids, other.UserId) == nil
	end
	local mine: Queue.Squad = {
		ids = ids,
		names = called,
		home = if stays then game.JobId else "",
		drifter = if drifter then true else nil,
	}
	local others = missed[player.UserId]
	missed[player.UserId] = nil
	local raid: Queue.Raid? = nil
	if drifter then
		raid = Rosters.drift(mine)
	elseif squad.practice then
		raid = Rosters.practice(mine, late)
	elseif others then
		raid = Rosters.back(others, mine)
	end
	if raid == nil and (drifter or not squad.practice) then
		raid = Rosters.join(mine, late, Newcomer.among(records))
	end
	if raid == nil then
		release(squad)
		return "Couldn't find a raid. Try again"
	end
	squad.raid = raid.id
	trips[squad] = {
		leavesAt = raid.leavesAt,
		players = Queue.soldiers(raid),
		going = false,
		busy = false,
		late = late,
		running = raid.leavesAt <= os.time(),
	}
	-- Someone may have left while the list was being changed.
	if #inSquad(squad) < #ids and Rosters.leave(raid.id, ids[1]) then
		release(squad)
		return "Someone left the squad"
	end
	return nil
end

local function stop(player: Player): string?
	local squad = Squads.of(book, player.UserId)
	local trip = squad and trips[squad]
	if squad == nil or trip == nil or trip.going or trip.busy then
		return "Too late to stop"
	elseif Squads.leader(squad) ~= player.UserId then
		return "Only the leader can stop it"
	end
	trip.busy = true
	local left = Rosters.leave(squad.raid :: string, player.UserId)
	trip.busy = false
	if not left then
		return "Too late to stop"
	end
	release(squad)
	return nil
end

-- Why this player can't be in a squad with others.
local function shunned(player: Player): string?
	local data = Saves.data(player)
	return data and Blame.why(data.blame, os.time())
end

-- To the lobby where the first of the squad came home to.
local function follow(player: Player): string?
	local squad = Squads.of(book, player.UserId)
	local id = squad and toFollow(squad, player.UserId)
	local server = id and elsewhere[id]
	if server == nil then
		return "They aren't in another lobby any more"
	elseif not Travel.possible() then
		return "Raids open when the game is published"
	end
	leaving[player.UserId] = true
	say(player, `On the way to {names[id :: number] or "them"}`, true)
	task.spawn(Travel.toServer, player, server)
	return nil
end

local function friends(player: Player, id: number): boolean
	local ok, are = pcall(function()
		return player:IsFriendsWithAsync(id)
	end)
	return ok and are == true
end

-- To a friend in another lobby, for somebody who has no squad here. Yields.
local function visit(player: Player, id: number)
	local me = player.UserId
	local function alone(): boolean
		local squad = Squads.of(book, me)
		return squad ~= nil and #squad.members < 2 and squad.raid == nil
	end
	local why: string?
	if not alone() then
		why = "Leave your squad first"
	elseif not Travel.possible() then
		why = "Raids open when the game is published"
	else
		leaving[me] = true -- nobody asks them meanwhile, and they can't start
		tellAll()
		if not friends(player, id) then
			why = "You can only go to friends"
		else
			say(player, "On the way to your friend", true)
			why = Travel.toFriend(player, id)
		end
		if why then
			leaving[me] = nil
		end
	end
	if why and player.Parent then
		say(player, why)
		tellAll()
	end
end

-- One argument each: a user id, or true and false. Checked before it gets here.
local withPlayer: { [string]: (player: Player, id: number) -> string? } = {
	invite = function(player, id)
		return shunned(player) or Squads.invite(book, player.UserId, id, os.clock())
	end,
	accept = function(player, id)
		return shunned(player) or Squads.answer(book, player.UserId, id, true)
	end,
	decline = function(player, id)
		return Squads.answer(book, player.UserId, id, false)
	end,
	kick = function(player, id)
		return Squads.kick(book, player.UserId, id)
	end,
}
local alone: { [string]: (player: Player) -> string? } = {
	leave = function(player)
		return Squads.leave(book, player.UserId)
	end,
	stop = stop,
	follow = follow,
}

local function onAsk(player: Player, name: unknown, arg: unknown)
	if type(name) ~= "string" or not limit:allow(player, os.clock()) or leaving[player.UserId] then
		return
	end
	if name == "look" then
		-- How somebody who is here has done so far.
		local who = if Validate.integer(arg, -2 ^ 53, 2 ^ 53)
			then Players:GetPlayerByUserId(arg :: number)
			else nil
		local data = if who then Saves.data(who) else nil
		if who and data then
			local called = who:GetAttribute(Names.ATTRIBUTE)
			local soldier = if type(called) == "string" then called else nil
			Net.event("PersonCard")
				:FireClient(player, Card.of(who.UserId, who.DisplayName, soldier, data.progress))
		end
		return
	end
	if name == "visit" then
		if Validate.integer(arg, 1, 2 ^ 53) then
			visit(player, arg :: number)
		end
		return
	end
	local why: string?
	local before = Squads.of(book, player.UserId)
	if name == "accept" and before and type(arg) == "number" and before == Squads.of(book, arg) then
		return -- said yes twice, before the first answer was back
	elseif name == "start" and before and before.raid and Squads.leader(before) == player.UserId then
		return -- pressed twice as well
	end
	local late = before ~= nil and lateOf(before)
	local practice = before ~= nil and before.practice == true
	local led = if before then Squads.leader(before) else nil
	local _, mine = Squads.of(book, player.UserId)
	local ready = mine ~= nil and mine.ready
	if withPlayer[name] and Validate.integer(arg, -2 ^ 53, 2 ^ 53) then
		why = withPlayer[name](player, arg :: number)
	elseif alone[name] then
		why = alone[name](player)
	elseif name == "start" and (arg == nil or type(arg) == "boolean") then
		why = start(player, arg == true, false)
	elseif name == "drift" and (arg == nil or type(arg) == "boolean") then
		why = start(player, arg == true, true)
	elseif name == "late" and type(arg) == "boolean" then
		if before and led == player.UserId then
			before.late = late -- what they saw, so that picking the other one counts
		end
		why = Squads.plan(book, player.UserId, arg)
	elseif name == "practice" and type(arg) == "boolean" then
		why = Squads.practise(book, player.UserId, arg)
	elseif name == "ready" and type(arg) == "boolean" then
		why = Squads.ready(book, player.UserId, arg)
		if before and arg and why == nil then
			before.late = late -- doesn't change any more under who said yes to it
		end
	else
		return
	end
	if why then
		say(player, why)
	elseif (name ~= "late" or arg ~= late) and (name ~= "practice" or arg ~= practice) then
		news(player, name, arg, before, led, ready)
	end
	tellAll()
end

-- Looks at the raid's list, and leaves when it's time.
local function watch(squad: Squads.Squad, trip: Trip)
	if trip.going or trip.busy then
		return
	end
	trip.busy = true
	local raid = Rosters.read(squad.raid :: string)
	trip.busy = false
	if trips[squad] ~= trip then
		return
	end
	-- Without an answer the time that was agreed still counts.
	if raid then
		trip.players = Queue.soldiers(raid)
	end
	local due = if raid then Queue.leaving(raid, os.time()) else os.time() >= trip.leavesAt
	if due then
		trip.going = true
		local players = inSquad(squad)
		for _, player in players do
			leaving[player.UserId] = true
		end
		tellAll()
		Travel.toRaid(players, squad.raid :: string)
	end
end

-- Where the away ones of this squad are. Who isn't in it any more is taken out.
local function lookFor(squad: Squads.Squad)
	for _, member in table.clone(squad.members) do
		local id, since = member.id, member.awaySince
		if since == nil then
			continue
		end
		local theirs, ok = Meets.get(id)
		if not ok or member.awaySince ~= since then
			continue
		end
		local still = false
		for _, player in inSquad(squad) do
			still = still or theirs ~= nil and table.find(theirs.ids, player.UserId) ~= nil
		end
		if theirs and still then
			names[id], soldiers[id] = theirs.name, theirs.soldier
			levels[id] = theirs.level or levels[id]
			elsewhere[id] = if theirs.server ~= "" and theirs.server ~= game.JobId then theirs.server else nil
		elseif #inSquad(squad) > 0 then
			Squads.lose(book, id)
			elsewhere[id] = nil
			tellSquad(squad, id, `{names[id] or "Somebody"} isn't in your squad any more`)
		end
	end
end

-- Asks somebody into the squad of whoever they came for, or were with a moment ago.
local function askIn(player: Player, by: number, text: string)
	local host = Players:GetPlayerByUserId(by)
	local squad = Squads.of(book, by)
	if host and squad and squad ~= Squads.of(book, player.UserId) and not leaving[by] then
		if Squads.invite(book, by, player.UserId, os.clock()) == nil then
			say(host, `{player.DisplayName} {text}. They are asked into your squad`, true)
		end
	end
end

-- After a raid, or a lobby that closed: back to those they were with. Yields.
local function reunite(player: Player)
	local id = player.UserId
	local mates, mine, ok = Meets.mates(id)
	local squad = Squads.of(book, id)
	if not ok or squad == nil or player.Parent == nil or leaving[id] then
		return
	end
	local ids: { number } = {}
	for mate, theirs in mates do
		table.insert(ids, mate)
		names[mate], soldiers[mate] = names[mate] or theirs.name, soldiers[mate] or theirs.soldier
		levels[mate] = levels[mate] or theirs.level
	end
	if mine and Squads.gather(book, id, ids, mine.ids, os.clock()) then
		squad = Squads.of(book, id) :: Squads.Squad
		tellSquad(squad, id, `{names[id]} is back`)
		lookFor(squad)
	elseif mine and #squad.members < 2 then
		task.spawn(Meets.forget, id) -- the others have gone on without them
	end
	tellAll()
end

local function join(player: Player)
	local id = player.UserId
	names[id] = player.DisplayName
	leaving[id], elsewhere[id], written[id] = nil, nil, nil
	Squads.arrive(book, id)
	local squad = Squads.of(book, id) :: Squads.Squad
	if #squad.members > 1 then
		tellSquad(squad, id, `{names[id]} is back`)
	else
		task.spawn(reunite, player)
	end
	local was = quit[id]
	quit[id] = nil
	local data: any = player:GetJoinData()
	local came = data.ReferredByPlayerId -- by "Ask a friend"
	if was and os.clock() - was.at < BACK then
		for _, mate in was.mates do
			if Players:GetPlayerByUserId(mate) then
				askIn(player, mate, "is back")
				break
			end
		end
	elseif type(came) == "number" and came ~= 0 then
		askIn(player, came, "is here")
	else
		local friend = Travel.visits(player)
		if friend then
			task.spawn(function()
				if friends(player, friend) and player.Parent then
					askIn(player, friend, "came to you")
					tellAll()
				end
			end)
		end
	end
	tellAll()
end

local function leave(player: Player)
	local id = player.UserId
	local squad = Squads.of(book, id)
	local trip = squad and trips[squad]
	local toRaid = leaving[id] == true
	local led = if squad then Squads.leader(squad) else nil
	local off = squad ~= nil and trip ~= nil and not trip.going
	leaving[id] = nil
	limit:forget(player)
	if squad and trip and not trip.going then
		-- They quit while waiting: the others stay and can start again.
		local raid = squad.raid :: string
		release(squad)
		task.spawn(Rosters.leave, raid, id)
	end
	Squads.depart(book, id, toRaid, os.clock())
	missed[id] = nil
	if squad and not toRaid then
		local who = names[id] or "?"
		tellSquad(
			squad,
			id,
			if off then `{who} left the game, so the raid is off` else `{who} left the game`,
			led
		)
		local mates: { number } = {}
		for _, member in squad.members do
			table.insert(mates, member.id)
		end
		if #mates > 0 then
			quit[id] = { mates = mates, at = os.clock() }
		end
		if written[id] and written[id] ~= "" then
			task.spawn(Meets.forget, id)
		end
	end
	written[id] = nil
	if squad and trip and trip.going then
		settle(squad)
	end
	tellAll()
end

function Lobby.start()
	Net.event("LobbyAsk").OnServerEvent:Connect(onAsk)
	-- Back to where their soldier waits; not a word of it is in their squad's plans.
	Saves.onWoken(function(player)
		local away = Returning.going(player)
		if away then
			leaving[player.UserId] = true
			tellAll()
			Travel.toRaid({ player }, away.raid)
		end
	end)
	Travel.onFailed(function(player)
		if Saves.data(player) == nil then
			player:Kick("Couldn't get you back to the raid. Join again")
			return
		end
		leaving[player.UserId] = nil
		local squad = Squads.of(book, player.UserId)
		if squad and squad.raid == nil then
			say(player, "Couldn't get to the other lobby. Try again")
			tellAll()
			return
		elseif squad then
			for _, member in inSquad(squad) do
				missed[member.UserId] = squad.raid or missed[member.UserId]
			end
			settle(squad)
		end
		say(player, "Couldn't get to the raid. Your gear is safe")
		tellAll()
	end)
	Travel.start()
	Returning.start()
	Players.PlayerAdded:Connect(join)
	Players.PlayerRemoving:Connect(leave)
	Saves.onLoaded(function(player, data)
		-- Nobody ever said how their last raid ended: its server is gone.
		local why = if data.raid
			then "The raid's server went down. You have everything you went in with"
			else Travel.reason(player)
		data.raid = nil
		if why then
			say(player, why)
		end
		tellAll() -- level and drifters are known from here on
	end)
	for _, player in Players:GetPlayers() do
		join(player)
	end
	task.spawn(function()
		local looked = os.clock()
		while true do
			task.wait(LOOK)
			for _, invite in Squads.sweep(book, os.clock()) do
				local from = Players:GetPlayerByUserId(invite.from)
				if from then
					say(from, `{names[invite.to] or "They"} didn't answer`, true)
				end
			end
			if os.clock() - looked >= MEET then
				looked = os.clock()
				for _, squad in book.squads do
					if #squad.members > 1 then
						task.spawn(lookFor, squad)
					end
				end
			end
			for squad, trip in table.clone(trips) do
				task.spawn(watch, squad, trip)
			end
			tellAll()
		end
	end)
end

return Lobby
