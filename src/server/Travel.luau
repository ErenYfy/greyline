--!strict
-- Moves players between the lobby and a raid, and tries again when Roblox
-- doesn't manage at once. What travels along is only the raid's id, or why the
-- raid sent them back; everything else is in the saves and in Rosters.
local AssetService = game:GetService("AssetService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TeleportService = game:GetService("TeleportService")

local Meets = require("./Meets")
local Net = require(ReplicatedStorage.Shared.Net)
local Places = require(ReplicatedStorage.Shared.Raid.Places)

local Travel = {}

local TRIES = 5
local WAIT = 2 -- seconds before the second try; longer each time
local LOST = 30 -- seconds after which a trip nobody hears of any more has failed
local LOOK = 5 -- seconds between looks for those

-- Why a raid sent somebody back. Clients can write into what travels along, so
-- it is only the name of one of these.
local WHY = {
	lists = "The raid couldn't be reached. Your gear is safe",
	late = "The raid had already started without you. Your gear is safe",
	slow = "Your gear took too long to load, so the raid went on without you. It is safe",
	over = "That raid is over",
}
export type Why = "lists" | "late" | "slow" | "over"

-- One line for somebody who has to wait, ready to show.
export type News = { text: string, try: number?, of: number? }

type Trip = {
	place: number,
	raid: string?,
	server: string?,
	visit: number?, -- the friend it goes to
	why: Why?,
	tries: number,
	at: number, -- when this try began
	failed: boolean, -- it is known already; Roblox can say so twice
}

local trips: { [Player]: Trip } = {}
local failed: { (player: Player) -> () } = {}
local trying: { (player: Player, toRaid: boolean, try: number) -> () } = {}

local function find(): { lobby: number, raid: number }?
	if RunService:IsStudio() or game.PlaceId == 0 then
		return nil
	end
	for try = 1, TRIES do
		local ok, found = pcall(function()
			local pages, all = AssetService:GetGamePlacesAsync() :: StandardPages, {}
			while true do
				for _, place in pages:GetCurrentPage() do
					table.insert(all, place)
				end
				if pages.IsFinished then
					return all
				end
				pages:AdvanceToNextPageAsync()
			end
		end)
		if ok then
			local places = Places.pick(found)
			if places == nil then
				warn('[Travel] the game needs two places, one of them with "raid" in its name')
			end
			return places
		end
		warn(`[Travel] {found}`)
		task.wait(WAIT * try)
	end
	return nil
end

-- Asked once, before anything on the server starts.
local places = find()

-- False in Studio and before both places are published: nobody can travel there.
function Travel.possible(): boolean
	return places ~= nil
end

-- Called with a player who couldn't be moved after several tries.
function Travel.onFailed(listener: (player: Player) -> ())
	table.insert(failed, listener)
end

-- Called at every try to move somebody. The test place's notes listen.
function Travel.onTrip(listener: (player: Player, toRaid: boolean, try: number) -> ())
	table.insert(trying, listener)
end

local go: (players: { Player }) -> ()

-- One line on the screen of somebody who waits, nil to take it away.
function Travel.tell(player: Player, news: News?)
	if player.Parent then
		Net.event("TravelNews"):FireClient(player, news)
	end
end

local function again(player: Player)
	local trip = trips[player]
	if trip == nil or trip.failed then
		return
	end
	trip.failed = true
	trip.tries += 1
	if trip.tries > TRIES or trip.visit then
		trips[player] = nil
		Travel.tell(player, nil)
		for _, listener in failed do
			task.spawn(listener, player)
		end
		return
	end
	if trip.server then
		-- That lobby is full or gone. Any other will do, so there is nothing to tell
		-- and nothing to wait for.
		trip.server = nil
		task.delay(0, function()
			if player.Parent and trips[player] == trip then
				go({ player })
			end
		end)
		return
	end
	Travel.tell(player, { text = "Roblox couldn't move you. Trying again", try = trip.tries, of = TRIES })
	task.delay(WAIT * (trip.tries - 1), function()
		if player.Parent and trips[player] == trip then
			go({ player })
		end
	end)
end

-- All of them have the same trip.
function go(players: { Player })
	local trip = trips[players[1]]
	local options = Instance.new("TeleportOptions")
	for _, player in players do
		trips[player].at, trips[player].failed = os.clock(), false
		for _, listener in trying do
			task.spawn(listener, player, trip.raid ~= nil, trips[player].tries)
		end
	end
	if trip.raid then
		options.ReservedServerId = trip.raid
		options:SetTeleportData({ raid = trip.raid })
	elseif trip.server then
		options.ServerInstanceId = trip.server
		if trip.visit then
			options:SetTeleportData({ visit = trip.visit })
		end
	end
	if trip.why then
		options:SetTeleportData({ why = trip.why })
	end
	local ok, problem = pcall(function()
		TeleportService:TeleportAsync(trip.place, players, options)
	end)
	if not ok then
		warn(`[Travel] {problem}`)
		for _, player in players do
			again(player)
		end
	end
end

local function send(players: { Player }, place: number, raid: string?, server: string?, why: Why?)
	local ready: { Player } = {}
	for _, player in players do
		if player.Parent and trips[player] == nil then
			trips[player] = {
				place = place,
				raid = raid,
				server = server,
				why = why,
				tries = 1,
				at = os.clock(),
				failed = false,
			}
			table.insert(ready, player)
		end
	end
	if #ready > 0 then
		go(ready)
	end
end

function Travel.toRaid(players: { Player }, raid: string)
	assert(places, "there is no raid place")
	send(players, places.raid, raid, nil)
end

-- `server` is the lobby they came from, so that squads meet again. That one closed if
-- nobody stayed there; then it is where the first of them came home to. Yields.
-- `why` is for whoever is sent back without having been in the raid.
function Travel.toLobby(player: Player, server: string?, why: Why?)
	assert(places, "there is no lobby place")
	local home = Meets.home(player.UserId) or server
	send({ player }, places.lobby, nil, if home ~= "" then home else nil, why)
end

-- From this lobby into another one, where somebody of their squad is.
function Travel.toServer(player: Player, server: string)
	assert(places, "there is no lobby place")
	send({ player }, places.lobby, nil, server)
end

-- What to tell somebody who was sent back here, if anything.
function Travel.reason(player: Player): string?
	local data: any = player:GetJoinData().TeleportData
	local why = if type(data) == "table" then data.why else nil
	return if type(why) == "string" then (WHY :: { [string]: string })[why] else nil
end

-- Into the lobby where this friend is now. Only there makes sense, so it isn't tried
-- again elsewhere. Says why it can't be done. Yields.
function Travel.toFriend(player: Player, friend: number): string?
	assert(places, "there is no lobby place")
	local ok, here, _, place, server = pcall(function()
		return TeleportService:GetPlayerPlaceInstanceAsync(friend)
	end)
	if not ok or type(server) ~= "string" or server == "" then
		return "They aren't playing any more"
	elseif here or server == game.JobId then
		return "They are here already"
	elseif place ~= places.lobby then
		return "They are in a raid now"
	elseif player.Parent and trips[player] == nil then
		trips[player] = {
			place = places.lobby,
			server = server,
			visit = friend,
			tries = 1,
			at = os.clock(),
			failed = false,
		}
		go({ player })
	end
	return nil
end

-- The friend someone says they came for.
function Travel.visits(player: Player): number?
	local data: any = player:GetJoinData().TeleportData
	local friend = if type(data) == "table" then data.visit else nil
	return if type(friend) == "number" and friend % 1 == 0 then friend else nil
end

-- The place the raids are in, once there is one.
function Travel.raids(): number?
	return places and places.raid
end

-- The raid someone says they belong to. Rosters knows whether that's true.
function Travel.ticket(player: Player): string?
	local data: any = player:GetJoinData().TeleportData
	local raid = if type(data) == "table" then data.raid else nil
	return if type(raid) == "string" and #raid <= 50 then raid else nil
end

function Travel.start()
	TeleportService.TeleportInitFailed:Connect(
		function(player: Player, result: Enum.TeleportResult, problem: string)
			warn(`[Travel] {problem}`)
			-- An earlier try is still going on. If nothing comes of it, LOST is next.
			if result ~= Enum.TeleportResult.IsTeleporting then
				again(player)
			end
		end
	)
	-- Sometimes Roblox takes a trip and never says another word about it.
	task.spawn(function()
		while true do
			task.wait(LOOK)
			for player, trip in table.clone(trips) do
				if not trip.failed and os.clock() - trip.at >= LOST then
					warn("[Travel] nothing came of a trip")
					again(player)
				end
			end
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		trips[player] = nil
	end)
end

return Travel
