--!strict
-- What this player can see of the server's inventories, and the way to ask for
-- a change. What was asked shows at once (Inventory/Foresee), as if the server had
-- said yes. It then sends what is true, and what it refused goes back.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Foresee = require(ReplicatedStorage.Shared.Inventory.Foresee)
local Inventory = require(ReplicatedStorage.Shared.Inventory)
local Items = require(ReplicatedStorage.Shared.Items)
local Net = require(ReplicatedStorage.Shared.Net)

type Roots = { [string]: Items.Item }
type Asked = { number: number, name: string, args: { any } }

local InventoryClient = {}

local LONG = 10 -- seconds without an answer until it counts as lost

local truth: Roots = {} -- as the server last said
local roots: Roots = truth -- with everything it hasn't answered yet
local asked: { Asked } = {}
local number = 0
local mine: string? = nil
-- Looked into or not: what was asked for last. An answer may come after they have
-- left again, and would then be shown for good.
local looks: { [string]: boolean } = {}
local listeners: { () -> () } = {}
local refused: { (name: string, why: string) -> () } = {}

function InventoryClient.roots(): Roots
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

local function again()
	roots = truth
	for _, one in asked do
		roots = Foresee.after(roots, mine or "", one.name, one.args)
	end
	for _, listener in listeners do
		listener()
	end
end

-- The server has seen it. Refused, only this one is off; else all up to it are in
-- what it sent.
local function answered(to: number, problem: string?)
	for i = #asked, 1, -1 do
		if asked[i].number == to or (problem == nil and asked[i].number < to) then
			table.remove(asked, i)
		end
	end
	again()
end

function InventoryClient.ask(name: string, ...: any)
	local args = { ... }
	if name == "look" then
		looks[args[1]] = true
	end
	if Foresee.touches(roots, mine or "", name, args) == nil then
		Net.event("InventoryAsk"):FireServer(name, ...)
		return
	end
	number += 1
	local this = number
	table.insert(asked, { number = this, name = name, args = args })
	Net.event("InventoryAsk"):FireServer(this, name, ...)
	task.delay(LONG, function()
		for _, one in asked do
			if one.number == this then
				answered(this, "lost")
				for _, listener in refused do
					listener(name, "lost")
				end
				break
			end
		end
	end)
	again()
end

function InventoryClient.onChanged(listener: () -> ())
	table.insert(listeners, listener)
end

function InventoryClient.onRefused(listener: (name: string, why: string) -> ())
	table.insert(refused, listener)
end

-- Stops watching something that was searched.
function InventoryClient.leave(uid: string)
	if uid ~= mine and (roots[uid] or looks[uid]) then
		looks[uid] = false
		truth[uid] = nil
		if roots ~= truth then
			roots[uid] = nil
		end
		InventoryClient.ask("leave", uid)
	end
end

function InventoryClient.start()
	Net.event("InventoryRoot").OnClientEvent
		:Connect(function(uid: string, item: Items.Item?, own: boolean?, more: boolean?)
			-- Sent before the server knew that they had left.
			truth[uid] = if looks[uid] == false then nil else item :: any
			if item == nil then
				looks[uid] = nil
			end
			if item and own then
				mine = uid
			elseif item == nil and mine == uid then
				mine = nil
			end
			-- An answer has more than one part; the last one is InventoryDone.
			if not more then
				again()
			end
		end)
	Net.event("InventoryDone").OnClientEvent:Connect(answered)
	-- One round went into a magazine or out of it. The stash is big, so it isn't
	-- sent again for each of them.
	Net.event("InventoryRound").OnClientEvent
		:Connect(function(uid: string, magazine: string, stack: string, from: string?)
			local root, other = truth[uid], truth[from or uid]
			if root == nil or other == nil then
				return
			end
			truth[uid] = Inventory.copy(root)
			if from then
				truth[from] = if from == uid then truth[uid] else Inventory.copy(other)
				Inventory.loadMagazine(truth[uid], magazine, stack, 1, truth[from])
			else
				Inventory.pressOut(truth[uid], magazine, function()
					return stack
				end)
			end
			again()
		end)
	Net.event("InventoryNo").OnClientEvent:Connect(function(name: string, why: string)
		for _, listener in refused do
			listener(name, why)
		end
	end)
end

return InventoryClient
