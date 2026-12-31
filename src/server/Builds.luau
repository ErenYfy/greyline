--!strict
-- Saved gun builds, in the lobby: keeps one, forgets one, or puts one on a gun and
-- buys what is missing for it. The rules are in Shared/Gunsmith/Builds.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Deals = require(ReplicatedStorage.Shared.Traders.Deals)
local Gunsmith = require(ReplicatedStorage.Shared.Gunsmith)
local Inventory = require(ReplicatedStorage.Shared.Inventory)
local InventoryServer = require("./InventoryServer")
local Items = require(ReplicatedStorage.Shared.Items)
local Net = require(ReplicatedStorage.Shared.Net)
local PartShop = require(ReplicatedStorage.Shared.Traders.PartShop)
local RateLimiter = require(ReplicatedStorage.Shared.Core.RateLimiter)
local Rules = require(ReplicatedStorage.Shared.Gunsmith.Builds)
local Saves = require("./Saves")
local Validate = require(ReplicatedStorage.Shared.Core.Validate)

local Builds = {}

local limiter = RateLimiter.new(3, 5)

-- Where that gun of theirs is: on them or in the stash.
local function find(data: Saves.Data, uid: string): (Items.Item?, Items.Item?)
	for _, root in { data.person or false, data.stash or false } :: { any } do
		local found: Items.Item? = nil
		if root then
			Inventory.walk(root, function(item)
				found = if item.uid == uid then item else found
				return found ~= nil
			end)
		end
		if found and Gunsmith.moddable(found.id) then
			return root, found
		end
	end
	return nil, nil
end

local function put(data: Saves.Data, stash: Items.Item, uid: string, index: number, buy: boolean): string?
	local root, gun = find(data, uid)
	local build = data.builds[index]
	if root == nil or gun == nil or build == nil or build.id ~= gun.id then
		return "gone"
	end
	local shop = PartShop.list(stash, data.traders, data.progress, os.time())
	local plan = Rules.plan(gun, stash, build, shop)
	if #plan.lacking > 0 then
		if not buy or plan.why then
			return "missing"
		elseif Deals.has(stash, "marks") < plan.price then
			return "money"
		end
		-- Everything is tried on copies first: it's all bought and on, or nothing is.
		local function buyAll(mine: Deals.Account, on: Items.Item): string?
			for _, id in plan.lacking do
				local sold = shop[id]
				local problem = Deals.buy(mine, sold.trader, sold.offer, 1, os.time(), Saves.newUid)
				if problem then
					return problem
				end
			end
			return Rules.put(mine.stash, on, uid, build)
		end
		local trial = Inventory.copy(stash)
		local records: { [string]: Deals.Record } = {}
		for id, record in data.traders do
			local copy = table.clone(record)
			copy.bought = table.clone(record.bought)
			records[id] = copy
		end
		return buyAll(
			{ stash = trial, traders = records, progress = data.progress },
			if root == stash then trial else Inventory.copy(root)
		) or buyAll({ stash = stash, traders = data.traders, progress = data.progress }, root)
	end
	return Rules.put(stash, root, uid, build)
end

local function onAsk(player: Player, name: unknown, first: unknown, uid: unknown, buy: unknown)
	local data = Saves.data(player)
	local stash = data and data.stash
	if data == nil or stash == nil or not limiter:allow(player, os.clock()) then
		return
	end
	-- Only in the lobby: in a raid what they have on is a copy.
	if InventoryServer.person(player) ~= data.person then
		return
	end
	local problem: string? = nil
	if name == "save" and Validate.string(first, 80) then
		local _, gun = find(data, first :: string)
		if gun == nil then
			problem = "gone"
		elseif #data.builds >= Rules.MOST then
			problem = "full"
		else
			table.insert(data.builds, Rules.of(gun))
		end
	elseif not Validate.integer(first, 1, Rules.MOST) then
		return
	elseif name == "forget" then
		if data.builds[first :: number] then
			table.remove(data.builds, first :: number)
		end
	elseif name == "put" and Validate.string(uid, 80) then
		problem = put(data, stash, uid :: string, first :: number, buy == true)
		InventoryServer.touched(player)
	else
		return
	end
	Net.event("GunBuilds"):FireClient(player, data.builds, problem)
end

function Builds.start()
	Net.event("GunBuilds").OnServerEvent:Connect(onAsk)
	Saves.onLoaded(function(player, data)
		Net.event("GunBuilds"):FireClient(player, data.builds)
	end)
	Players.PlayerRemoving:Connect(function(player)
		limiter:forget(player)
	end)
end

return Builds
