--!strict
-- The traders, in the lobby. Clients ask for one deal at a time; the rules are
-- in Shared/Traders.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Deals = require(ReplicatedStorage.Shared.Traders.Deals)
local Home = require("./Home")
local InventoryServer = require("./InventoryServer")
local Net = require(ReplicatedStorage.Shared.Net)
local RateLimiter = require(ReplicatedStorage.Shared.Core.RateLimiter)
local Saves = require("./Saves")
local Traders = require(ReplicatedStorage.Shared.Traders)
local Validate = require(ReplicatedStorage.Shared.Core.Validate)

local TraderServer = {}

local limiter = RateLimiter.new(5, 10)

-- Only in the lobby: there the gear in use is the saved gear itself. In a raid
-- it is a copy.
local function account(player: Player): Deals.Account?
	local data = Saves.data(player)
	if data == nil or data.stash == nil or InventoryServer.person(player) ~= data.person then
		return nil
	end
	return {
		stash = data.stash,
		person = data.person,
		traders = data.traders,
		progress = data.progress,
		repairs = { guns = Home.help(player, "fix_guns"), armor = Home.help(player, "fix_armor") },
	}
end

local function send(player: Player)
	local mine = account(player)
	if mine then
		Net.event("TraderState"):FireClient(player, mine.traders, os.time())
	end
end

-- Something was bought outside of the traders page.
TraderServer.tell = send
TraderServer.account = account

-- The arguments come from a client: check the type of each before using it.
type Action = (mine: Deals.Account, args: { unknown }) -> string?

local function readUids(sent: unknown): { string }?
	if type(sent) ~= "table" then
		return nil
	end
	local uids: { string } = {}
	for _, uid in sent :: { unknown } do
		if not Validate.string(uid, 80) or #uids >= Deals.MOST_SOLD then
			return nil
		end
		table.insert(uids, uid :: string)
	end
	return uids
end

local actions: { [string]: Action } = {
	-- trader, offer, how often
	buy = function(mine, args)
		local trader, offer, count = args[1], args[2], args[3]
		if
			not Validate.string(trader, 40)
			or not Validate.string(offer, 80)
			or not Validate.integer(count, 1, 10000)
		then
			return "count"
		end
		return Deals.buy(mine, trader :: string, offer :: string, count :: number, os.time(), Saves.newUid)
	end,
	-- trader, list of item uids
	sell = function(mine, args)
		local uids = readUids(args[2])
		if not Validate.string(args[1], 40) or uids == nil then
			return "gone"
		end
		return Deals.sell(mine, args[1] :: string, uids, os.time(), Saves.newUid)
	end,
	repair = function(mine, args)
		local uids = readUids(args[2])
		if not Validate.string(args[1], 40) or uids == nil then
			return "gone"
		end
		return Deals.repair(mine, args[1] :: string, uids)
	end,
}

-- For quests: what they did for this trader.
function TraderServer.trust(player: Player, trader: string, amount: number)
	local mine = account(player)
	if mine and Traders.get(trader) then
		local record = Deals.record(mine, trader, os.time())
		record.rep = math.max(0, record.rep + amount)
		send(player)
	end
end

function TraderServer.start()
	Net.event("TraderAsk").OnServerEvent:Connect(function(player: Player, name: unknown, ...: unknown)
		if type(name) ~= "string" or not limiter:allow(player, os.clock()) then
			return
		end
		local mine = account(player)
		if mine == nil then
			return
		elseif name == "look" then
			send(player)
			return
		end
		local action = actions[name]
		if action == nil then
			return
		end
		local problem = action(mine, { ... })
		if problem then
			Net.event("TraderNo"):FireClient(player, problem)
		else
			InventoryServer.touched(player)
			send(player)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		limiter:forget(player)
	end)
end

return TraderServer
