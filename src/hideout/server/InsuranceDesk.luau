--!strict
-- Insuring gear and collecting parcels, in the lobby.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Belongings = require(ReplicatedStorage.Shared.Economy.Belongings)
local Insurance = require(ReplicatedStorage.Shared.Economy.Insurance)
local Inventory = require(ReplicatedStorage.Shared.Inventory)
local InventoryServer = require(ServerScriptService.Common.InventoryServer)
local Items = require(ReplicatedStorage.Shared.Items)
local Money = require(ReplicatedStorage.Shared.Economy.Money)
local Names = require(ReplicatedStorage.Shared.Raid.Names)
local Net = require(ReplicatedStorage.Shared.Net)
local Parcels = require(ReplicatedStorage.Shared.Economy.Parcels)
local Post = require(ServerScriptService.Common.Post)
local Progress = require(ServerScriptService.Common.Progress)
local RateLimiter = require(ReplicatedStorage.Shared.Core.RateLimiter)
local Saves = require(ServerScriptService.Common.Saves)
local Validate = require(ReplicatedStorage.Shared.Core.Validate)

local InsuranceDesk = {}

local KINDS = 100 -- of things insured at once, as many as server/Guard lets through

local sending: { [Player]: boolean } = {}
local limit = RateLimiter.new(4, 8)

-- Item ids, as a client sends them.
local function isList(ids: any): boolean
	if type(ids) ~= "table" or #ids > KINDS then
		return false
	end
	for _, id in ids do
		if not Validate.string(id, 64) then
			return false
		end
	end
	return true
end

local function insure(player: Player, data: Saves.Data, ids: any): string?
	if not (ids == nil or isList(ids)) then
		return nil
	elseif data.person == nil or data.stash == nil then
		return "Your gear is still loading"
	end
	local list, price = Insurance.open(data.person, player.UserId, ids)
	if #list == 0 then
		return "There is nothing to insure"
	elseif not Money.take(data.stash, price) then
		return "You don't have enough Marks in your stash"
	end
	for _, item in list do
		item.insured = player.UserId
	end
	return nil
end

local function collect(_: Player, data: Saves.Data, id: any): string?
	if data.stash == nil or not Validate.string(id, 64) then
		return "This parcel isn't here"
	end
	local left = Parcels.collect(data.parcels, id, data.stash, os.time(), Saves.newUid, data.unknown)
	if left == nil then
		return "This parcel isn't here"
	end
	return if left > 0 then `Make room in your stash, {left} more to collect` else nil
end

-- One after the other, each until the other one's save has it. What is still in
-- the list after a crash goes again when they come back.
local function send(player: Player, data: Saves.Data)
	if sending[player] then
		return
	end
	sending[player] = true
	while data.sending and #data.sending > 0 and Saves.data(player) == data do
		local next = data.sending[1]
		local parcel = Parcels.new("mate", next.items, os.time(), next.id)
		parcel.who = Names.of(player)
		-- The list is saved first, so nothing is in both saves.
		if not (Saves.flush(player) and Post.note(next.to, { kind = "parcel", parcel = parcel })) then
			break
		end
		table.remove(data.sending, 1)
		local other = Players:GetPlayerByUserId(next.to)
		if other then
			Progress.say(
				other,
				`{Names.of(player)} sent your gear back. It waits under Insurance and parcels`
			)
		end
	end
	sending[player] = nil
end

-- The gear of a fallen squad mate, back to them.
local function giveBack(player: Player, data: Saves.Data, owner: any): string?
	local stash, person = data.stash, data.person
	if stash == nil or person == nil or type(owner) ~= "number" then
		return nil
	end
	for i, theirs in data.theirs or {} do
		if theirs.owner == owner then
			table.remove(data.theirs :: { Belongings.Theirs }, i)
			local items, mine = Belongings.take(theirs, { person, stash })
			local over: { Items.Item } = {}
			for _, item in mine do
				local left = Inventory.add(stash, item)
				if left then
					table.insert(over, left)
				end
			end
			if #over > 0 then
				table.insert(data.parcels, Parcels.new("stash", over, os.time(), Saves.newUid()))
			end
			if #items == 0 then
				return "None of it is here any more"
			end
			local waiting = data.sending or {}
			data.sending = waiting
			table.insert(waiting, { to = owner, items = items, id = Saves.newUid() })
			task.spawn(send, player, data)
			return `{theirs.name} gets {if #items == 1 then "it" else `all {#items} things`} back`
		end
	end
	return nil
end

type Action = (player: Player, data: Saves.Data, what: any) -> string?

local actions: { [string]: Action } = { insure = insure, collect = collect, giveBack = giveBack }

function InsuranceDesk.start()
	Saves.onLoaded(function(player, data)
		if data.sending and #data.sending > 0 then
			task.spawn(send, player, data)
		end
		for _, theirs in data.theirs or {} do
			Progress.say(
				player,
				`You have gear of {theirs.name}. Give it back before the next raid, or keep it`
			)
		end
	end)
	Net.event("InsuranceAsk").OnServerEvent:Connect(function(player: Player, name: unknown, what: any)
		local action = if type(name) == "string" then actions[name] else nil
		local data = Saves.data(player)
		if action == nil or data == nil then
			return
		elseif not limit:allow(player, os.clock()) then
			return
		end
		local why = action(player, data, what)
		if why then
			Progress.say(player, why)
		end
		InventoryServer.lobby(player)
		Post.send(player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		limit:forget(player)
	end)
end

return InsuranceDesk
