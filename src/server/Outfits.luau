--!strict
-- Gear sets, in the lobby: keeps what somebody has on, forgets it again, or puts
-- it on and buys what is missing. The rules are in Shared/Inventory/Outfits.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Deals = require(ReplicatedStorage.Shared.Traders.Deals)
local InventoryServer = require("./InventoryServer")
local Net = require(ReplicatedStorage.Shared.Net)
local OutfitShop = require(ReplicatedStorage.Shared.Traders.OutfitShop)
local RateLimiter = require(ReplicatedStorage.Shared.Core.RateLimiter)
local Refill = require(ReplicatedStorage.Shared.Traders.Refill)
local Rules = require(ReplicatedStorage.Shared.Inventory.Outfits)
local Saves = require("./Saves")
local TraderServer = require("./TraderServer")
local Validate = require(ReplicatedStorage.Shared.Core.Validate)

local Outfits = {}

local limiter = RateLimiter.new(2, 4)

local function onAsk(player: Player, name: unknown, number: unknown, buy: unknown)
	local data = Saves.data(player)
	local stash, person = data and data.stash, data and data.person
	if data == nil or stash == nil or person == nil or not limiter:allow(player, os.clock()) then
		return
	end
	-- Only in the lobby: in a raid what they have on is a copy.
	if InventoryServer.person(player) ~= person then
		return
	end
	local problem: string? = nil
	if name == "save" then
		local set = Rules.of(person)
		if set == nil then
			problem = "nothing"
		elseif #data.outfits >= Rules.MOST then
			problem = "full"
		else
			table.insert(data.outfits, set)
		end
	elseif name == "fill" or name == "mend" or name == "care" or name == "spare" then
		-- Every magazine on them, all guns and armor, or what is missing, before a raid.
		local account = TraderServer.account(player)
		if account == nil then
			return
		end
		problem = if name == "fill"
			then Refill.go(person, account, os.time(), Saves.newUid)
			elseif name == "mend" then Deals.mend(account, person)
			else Refill.fix(person, account, os.time(), Saves.newUid, name :: Refill.Fix)
		InventoryServer.touched(player)
		TraderServer.tell(player)
	elseif name == "again" then
		-- What they had on going into the last raid. What is missing is bought.
		local account = TraderServer.account(player)
		if account == nil or data.went == nil then
			return
		end
		problem = OutfitShop.wear(person, account, data.went, true, os.time(), Saves.newUid)
		InventoryServer.touched(player)
		TraderServer.tell(player)
	elseif not Validate.integer(number, 1, Rules.MOST) or data.outfits[number :: number] == nil then
		return
	elseif name == "over" then
		local set = Rules.of(person)
		if set then
			data.outfits[number :: number] = set
		else
			problem = "nothing"
		end
	elseif name == "forget" then
		table.remove(data.outfits, number :: number)
	elseif name == "wear" then
		problem = OutfitShop.wear(
			person,
			{ stash = stash, traders = data.traders, progress = data.progress },
			data.outfits[number :: number],
			buy == true,
			os.time(),
			Saves.newUid
		)
		InventoryServer.touched(player)
		if buy == true then
			TraderServer.tell(player)
		end
	else
		return
	end
	Net.event("Outfits"):FireClient(player, data.outfits, problem, data.went)
end

function Outfits.start()
	Net.event("Outfits").OnServerEvent:Connect(onAsk)
	Saves.onLoaded(function(player, data)
		Net.event("Outfits"):FireClient(player, data.outfits, nil, data.went)
	end)
	Players.PlayerRemoving:Connect(function(player)
		limiter:forget(player)
	end)
end

return Outfits
