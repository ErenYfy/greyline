--!strict
-- The lobby: squads, getting ready, and leaving for a raid together.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Blame = require(ReplicatedStorage.Shared.Raid.Blame)
local Quests = require(ReplicatedStorage.Shared.Progress.Quests)
local LobbyLayout = require(ReplicatedStorage.Shared.Raid.LobbyLayout)
local Names = require(ReplicatedStorage.Shared.Raid.Names)
local Net = require(ReplicatedStorage.Shared.Net)
local Queue = require(ReplicatedStorage.Shared.Raid.Queue)
local RateLimiter = require(ReplicatedStorage.Shared.Core.RateLimiter)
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
type Trip = { leavesAt: number, players: number, going: boolean, busy: boolean, late: boolean }

local Lobby = {}

local LOOK = 2 -- seconds between looks at how full the raid is

local book: Squads.Book = Squads.new()
local names: { [number]: string } = {} -- also of those away in a raid
local soldiers: { [number]: string } = {} -- the same, what their soldiers are called
local levels: { [number]: number } = {}
local trips: { [Squads.Squad]: Trip } = {}
local leaving: { [number]: boolean } = {} -- user ids on the way to a raid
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
		if id ~= me and Squads.of(book, id) ~= squad and names[id] and not leaving[id] then
			table.insert(
				others,
				{ id = id, name = names[id], asked = asked[id] == true, level = levelOf(id) }
			)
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
		queue = if trip
			then { leavesAt = trip.leavesAt, players = trip.players, going = trip.going, late = trip.late }
			else nil,
		drifter = data and data.drifter,
		late = squad.late == true,
	}
end

local function tellAll()
	for _, player in Players:GetPlayers() do
		local now = view(player)
		if now then
			Net.event("LobbyState"):FireClient(player, now)
		end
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

local function tellSquad(squad: Squads.Squad?, but: number, text: string)
	for _, player in if squad then inSquad(squad) else {} do
		if player.UserId ~= but then
			say(player, text, true)
		end
	end
end

-- What the others have to know about what somebody just did.
local function news(player: Player, name: string, arg: unknown, before: Squads.Squad?)
	local me = player.UserId
	local now, who = Squads.of(book, me), names[me] or "?"
	if name == "accept" or name == "leave" then
		tellSquad(before, me, `{who} left your squad`)
	end
	if name == "accept" then
		tellSquad(now, me, `{who} is in your squad now`)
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

-- `drifter` goes alone, into a raid that is already running if there is one.
local function start(player: Player, late: boolean, drifter: boolean): string?
	local ids, why = Squads.start(book, player.UserId)
	local squad = Squads.of(book, player.UserId)
	if ids == nil or squad == nil then
		return why
	end
	for _, member in inSquad(squad) do
		if Saves.data(member) == nil then
			return `{member.DisplayName}'s gear is still loading`
		end
	end
	if #ids > 1 then
		late = squad.late == true -- what the others saw and were ready for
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
	local mine: Queue.Squad = { ids = ids, home = game.JobId, drifter = if drifter then true else nil }
	local raid = if drifter then Rosters.drift(mine) else nil
	raid = raid or Rosters.join(mine, late)
	if raid == nil then
		release(squad)
		return "Couldn't find a raid. Try again"
	end
	squad.raid = raid.id
	trips[squad] =
		{ leavesAt = raid.leavesAt, players = Queue.soldiers(raid), going = false, busy = false, late = late }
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
}

local function onAsk(player: Player, name: unknown, arg: unknown)
	if type(name) ~= "string" or not limit:allow(player, os.clock()) or leaving[player.UserId] then
		return
	end
	local why: string?
	local before = Squads.of(book, player.UserId)
	local late = before ~= nil and before.late == true
	if withPlayer[name] and Validate.integer(arg, -2 ^ 53, 2 ^ 53) then
		why = withPlayer[name](player, arg :: number)
	elseif alone[name] then
		why = alone[name](player)
	elseif name == "start" and (arg == nil or type(arg) == "boolean") then
		why = start(player, arg == true, false)
	elseif name == "drift" and (arg == nil or type(arg) == "boolean") then
		why = start(player, arg == true, true)
	elseif name == "late" and type(arg) == "boolean" then
		why = Squads.plan(book, player.UserId, arg)
	elseif name == "ready" and type(arg) == "boolean" then
		why = Squads.ready(book, player.UserId, arg)
	else
		return
	end
	if why then
		say(player, why)
	elseif name ~= "late" or arg ~= late then
		news(player, name, arg, before)
	end
	tellAll()
end

-- Looks at the raid's list, and leaves when it's time.
local function follow(squad: Squads.Squad, trip: Trip)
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

local function join(player: Player)
	names[player.UserId] = player.DisplayName
	leaving[player.UserId] = nil
	Squads.arrive(book, player.UserId)
	tellAll()
end

local function leave(player: Player)
	local id = player.UserId
	local squad = Squads.of(book, id)
	local trip = squad and trips[squad]
	local toRaid = leaving[id] == true
	leaving[id] = nil
	limit:forget(player)
	if squad and trip and not trip.going then
		-- They quit while waiting: the others stay and can start again.
		local raid = squad.raid :: string
		release(squad)
		task.spawn(Rosters.leave, raid, id)
	end
	Squads.depart(book, id, toRaid, os.clock())
	if squad and not toRaid then
		tellSquad(squad, id, `{names[id] or "?"} left the game`)
	end
	if squad and trip and trip.going and #inSquad(squad) == 0 then
		release(squad)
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
		if squad then
			release(squad)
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
		while true do
			task.wait(LOOK)
			Squads.sweep(book, os.clock())
			for squad, trip in table.clone(trips) do
				task.spawn(follow, squad, trip)
			end
			tellAll()
		end
	end)
end

return Lobby
