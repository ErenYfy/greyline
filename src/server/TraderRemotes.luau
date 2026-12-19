--!strict
-- Trader remotes for the hideout: GetTraders, TraderBuy, TraderSell.
-- Every rule lives in the pure Trading module; this file validates the
-- client's arguments, supplies the clock and item factory, and pushes the
-- updated inventory. Purchases only go into the stash and sales only come
-- from the stash, so gear on the body is never touched.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Items = require(ReplicatedStorage.Shared.Items)
local Net = require(ReplicatedStorage.Shared.Net)
local TraderStock = require(ReplicatedStorage.Shared.TraderStock)
local Trading = require(ReplicatedStorage.Shared.Trading)
local Validate = require(ReplicatedStorage.Shared.Validate)
local PlayerData = require(script.Parent.PlayerData)
local RateLimiter = require(script.Parent.RateLimiter)

local TraderRemotes = {}

local MAX_ID = 64
local MAX_UID = 64
local MAX_COUNT = 1000

local function traderId(raw: unknown): TraderStock.TraderId?
	local id = Validate.oneOf(raw, TraderStock.IDS :: { string })
	return id :: TraderStock.TraderId?
end

-- `pushInventory` refreshes the player's stash view after a trade.
function TraderRemotes.start(pushInventory: (player: Player) -> ())
	Net.handle("GetTraders", RateLimiter.new(2, 6), function(player: Player)
		local data = PlayerData.waitFor(player)
		if data == nil then
			return nil
		end
		return Trading.view(data, os.time())
	end)

	Net.handle(
		"TraderBuy",
		RateLimiter.new(4, 8),
		function(player: Player, rawTrader: unknown, rawItem: unknown, rawCount: unknown)
			local data = PlayerData.get(player)
			local id = traderId(rawTrader)
			local itemId = Validate.string(rawItem, MAX_ID)
			local count = Validate.integer(rawCount, 1, MAX_COUNT)
			if data == nil or id == nil or itemId == nil or count == nil or Items.get(itemId) == nil then
				return false, "Invalid request."
			end
			local now = os.time()
			local ok, reason = Trading.buy(
				data,
				id,
				itemId,
				count,
				now,
				function(defId: string, stack: number)
					return PlayerData.createItem(player, defId, stack, false)
				end
			)
			if ok then
				pushInventory(player)
			end
			return ok, reason, Trading.view(data, now)
		end
	)

	Net.handle(
		"TraderSell",
		RateLimiter.new(6, 12),
		function(player: Player, rawTrader: unknown, rawUid: unknown)
			local data = PlayerData.get(player)
			local id = traderId(rawTrader)
			local uid = Validate.string(rawUid, MAX_UID)
			if data == nil or id == nil or uid == nil then
				return false, "Invalid request."
			end
			local ok, reason, price = Trading.sell(data, id, uid)
			if ok then
				-- Drop any quick-slot binding to the sold item.
				for key, bound in data.loadout.quickSlots do
					if bound == uid then
						data.loadout.quickSlots[key] = nil
					end
				end
				pushInventory(player)
				return true, `Sold for {price} Marks.`, Trading.view(data, os.time())
			end
			return false, reason, Trading.view(data, os.time())
		end
	)
end

return TraderRemotes
