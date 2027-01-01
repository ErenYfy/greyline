--!strict
-- What squad mates do for each other in a raid besides shooting: handing things
-- over, and knowing whose gear it was when one of them fell.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Belongings = require(ReplicatedStorage.Shared.Economy.Belongings)
local Calls = require(ReplicatedStorage.Shared.Raid.Calls)
local Drifters = require("./Drifters")
local Health = require("./Health")
local Inventory = require(ReplicatedStorage.Shared.Inventory)
local InventoryServer = require("./InventoryServer")
local Items = require(ReplicatedStorage.Shared.Items)
local Names = require(ReplicatedStorage.Shared.Raid.Names)
local Progress = require("./Progress")
local RaidFlow = require("./RaidFlow")
local Saves = require("./Saves")

local Mates = {}

local SLACK = 2 -- studs more than a client sees, both may be walking

type Owner = { id: number, name: string }

local brought: { [string]: Owner } = {} -- by uid: who went in with it
local fallen: { [string]: Owner } = {} -- and what lay on their body

local function middle(player: Player): Vector3?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if character and root and root:IsA("BasePart") and Health.alive(character) then
		return root.Position
	end
	return nil
end

-- The nearest of the squad who is close enough to take something.
function Mates.near(player: Player): Player?
	local at = middle(player)
	local best: Player?, least = nil, Calls.HAND + SLACK
	for _, other in if at then Players:GetPlayers() else {} do
		local there = if other ~= player and RaidFlow.sameSquad(player, other) then middle(other) else nil
		if there and at and (there - at).Magnitude <= least then
			best, least = other, (there - at).Magnitude
		end
	end
	return best
end

local function what(item: Items.Item): string
	local def, count = Items.get(item.id), Inventory.count(item)
	local name = if def then def.short else "something"
	return if count > 1 then `{count} {name}` else name
end

local function isMate(player: Player, id: number): boolean
	local other = Players:GetPlayerByUserId(id)
	return RaidFlow.mateOf(player, id) or (other ~= nil and RaidFlow.sameSquad(player, other))
end

function Mates.start()
	InventoryServer.onGive(Mates.near, function(from, to, item)
		Progress.say(to, `{Names.of(from)} gave you {what(item)}`)
		Progress.say(from, `You gave {Names.of(to)} {what(item)}`)
	end)
	Saves.onEntered(function(player, person)
		if Drifters.is(player) then
			return -- none of it is theirs
		end
		local owner = { id = player.UserId, name = Names.of(player) }
		Inventory.walk(person, function(item)
			if not item.issued then -- everybody gets that for free again
				brought[item.uid] = owner
			end
			return false
		end)
	end)
	InventoryServer.onBody(function(body)
		Inventory.walk(body, function(item)
			fallen[item.uid] = brought[item.uid]
			return false
		end)
	end)
	Saves.onSettled(function(player, data, out)
		if Drifters.is(player) then
			return
		end
		local new: { [number]: Belongings.Theirs } = {}
		for _, root in out do
			Inventory.walk(root, function(item)
				local owner = fallen[item.uid]
				if owner and owner.id ~= player.UserId and isMate(player, owner.id) then
					local theirs: Belongings.Theirs = new[owner.id]
						or { owner = owner.id, name = owner.name, uids = {} }
					new[owner.id] = theirs
					table.insert(theirs.uids, item.uid)
				end
				return false
			end)
		end
		local list: { Belongings.Theirs } = {}
		for _, theirs in new do
			table.insert(list, theirs)
		end
		if #list == 0 and data.theirs == nil then
			return
		end
		local roots = table.clone(out)
		if data.stash then
			table.insert(roots, data.stash)
		end
		local all = Belongings.note(data.theirs or {}, list, roots)
		data.theirs = if #all > 0 then all else nil
	end)
end

return Mates
