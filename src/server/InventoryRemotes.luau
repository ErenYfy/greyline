--!strict
-- Wires the inventory remotes (GetInventory, MoveItem, QuickMove) for a place.
-- Each place passes which containers it allows and how to reach world containers.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage.Shared.Net)
local Validate = require(ReplicatedStorage.Shared.Validate)
local Types = require(ReplicatedStorage.Shared.Types)
local Inventory = require(script.Parent.Inventory)
local PlayerData = require(script.Parent.PlayerData)
local ProfileView = require(script.Parent.ProfileView)
local RateLimiter = require(script.Parent.RateLimiter)

export type Options = {
	-- Player containers shown in this place, in display order.
	ids: { string },
	-- Build the move context for a player (allowed ids, world lookup, loot hook).
	context: (player: Player) -> Inventory.Context?,
	-- Called after any successful move (e.g. to refresh a searched crate for viewers).
	onChanged: ((player: Player, fromId: string, toId: string) -> ())?,
	-- Where QuickMove sends items from a given container, in order of preference.
	quickTargets: (player: Player, fromId: string) -> { string },
}

local InventoryRemotes = {}

local MAX_ID = 48
local MAX_UID = 64

function InventoryRemotes.push(player: Player, ids: { string })
	local data = PlayerData.get(player)
	if data ~= nil then
		Net.fireClient("InventoryUpdated", player, ProfileView.inventory(data, ids))
	end
end

function InventoryRemotes.start(options: Options)
	Net.handle("GetInventory", RateLimiter.new(2, 5), function(player: Player)
		local data = PlayerData.waitFor(player)
		if data == nil then
			return nil
		end
		return ProfileView.inventory(data, options.ids)
	end)

	Net.handle(
		"MoveItem",
		RateLimiter.new(8, 16),
		function(
			player: Player,
			rawUid: unknown,
			rawFrom: unknown,
			rawTo: unknown,
			rawX: unknown,
			rawY: unknown,
			rawRot: unknown
		)
			local data = PlayerData.get(player)
			local ctx = options.context(player)
			local uid = Validate.string(rawUid, MAX_UID)
			local fromId = Validate.string(rawFrom, MAX_ID)
			local toId = Validate.string(rawTo, MAX_ID)
			if data == nil or ctx == nil or uid == nil or fromId == nil or toId == nil then
				return false
			end
			local placement: Types.Placement? = nil
			if rawX ~= nil then
				local x = Validate.integer(rawX, 0, 200)
				local y = Validate.integer(rawY, 0, 200)
				local rotated = Validate.boolean(rawRot)
				if x == nil or y == nil or rotated == nil then
					return false
				end
				placement = { x = x, y = y, rotated = rotated }
			end
			local ok, reason = Inventory.transfer(data, ctx, uid, fromId, toId, placement)
			InventoryRemotes.push(player, options.ids)
			if ok and options.onChanged then
				options.onChanged(player, fromId, toId)
			end
			return ok, reason
		end
	)

	Net.handle(
		"QuickMove",
		RateLimiter.new(8, 16),
		function(player: Player, rawUid: unknown, rawFrom: unknown)
			local data = PlayerData.get(player)
			local ctx = options.context(player)
			local uid = Validate.string(rawUid, MAX_UID)
			local fromId = Validate.string(rawFrom, MAX_ID)
			if data == nil or ctx == nil or uid == nil or fromId == nil then
				return false
			end
			local ok, toId, reason =
				Inventory.quickMove(data, ctx, uid, fromId, options.quickTargets(player, fromId))
			if ok and toId ~= nil then
				InventoryRemotes.push(player, options.ids)
				if options.onChanged then
					options.onChanged(player, fromId, toId)
				end
				return true, nil
			end
			-- Same as MoveItem: a readable reason when a rule refused it.
			return false, reason
		end
	)
end

return InventoryRemotes
