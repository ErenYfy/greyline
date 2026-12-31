--!strict
-- What this player can see of the server's inventories, and the way to ask for
-- a change. Nothing here changes an item; the server sends back what is true.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Inventory = require(ReplicatedStorage.Shared.Inventory)
local Items = require(ReplicatedStorage.Shared.Items)
local Net = require(ReplicatedStorage.Shared.Net)

local InventoryClient = {}

local roots: { [string]: Items.Item } = {}
local mine: string? = nil
local listeners: { () -> () } = {}
local refused: { (name: string, why: string) -> () } = {}

function InventoryClient.roots(): { [string]: Items.Item }
	return roots
end

function InventoryClient.person(): Items.Item?
	return if mine then roots[mine] else nil
end

-- Only in the lobby.
function InventoryClient.stash(): Items.Item?
	for _, root in roots do
		if Inventory.home(root) then
			return root
		end
	end
	return nil
end

function InventoryClient.ask(name: string, ...: any)
	Net.event("InventoryAsk"):FireServer(name, ...)
end

function InventoryClient.onChanged(listener: () -> ())
	table.insert(listeners, listener)
end

function InventoryClient.onRefused(listener: (name: string, why: string) -> ())
	table.insert(refused, listener)
end

-- Stops watching something that was searched.
function InventoryClient.leave(uid: string)
	if uid ~= mine and roots[uid] then
		roots[uid] = nil
		InventoryClient.ask("leave", uid)
	end
end

function InventoryClient.start()
	Net.event("InventoryRoot").OnClientEvent:Connect(function(uid: string, item: Items.Item?, own: boolean?)
		roots[uid] = item :: any
		if item and own then
			mine = uid
		elseif item == nil and mine == uid then
			mine = nil
		end
		for _, listener in listeners do
			listener()
		end
	end)
	Net.event("InventoryNo").OnClientEvent:Connect(function(name: string, why: string)
		for _, listener in refused do
			listener(name, why)
		end
	end)
end

return InventoryClient
