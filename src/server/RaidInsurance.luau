--!strict
-- Insured gear in a raid. When it's over for someone, what they lost is put on
-- its way back; if another player carries it out later, it's taken off again.
-- Parcels take hours and raids minutes, so that is always in time.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Home = require("./Home")
local Insurance = require(ReplicatedStorage.Shared.Economy.Insurance)
local Inventory = require(ReplicatedStorage.Shared.Inventory)
local Items = require(ReplicatedStorage.Shared.Items)
local Parcels = require(ReplicatedStorage.Shared.Economy.Parcels)
local Post = require("./Post")
local Saves = require("./Saves")

local RaidInsurance = {}

local covered: { [Player]: { Items.Item } } = {}
local carriedOut: { [string]: boolean } = {}

function RaidInsurance.start()
	Saves.onEntered(function(player, person)
		covered[player] = Insurance.covered(person, player.UserId)
	end)
	-- Runs just before the save, so gear and parcel are saved together.
	Saves.onSettled(function(player, data, out)
		local before = covered[player] or {}
		covered[player] = nil
		for _, uid in data.taken or {} do
			carriedOut[uid] = true
		end
		data.taken = nil
		-- What they lost earlier in this raid and fetched themselves isn't sent as well.
		local fetched: { [string]: boolean } = {}
		for _, item in out do
			Inventory.walk(item, function(inner)
				fetched[inner.uid] = true
				return false
			end)
			for owner, uids in Insurance.takeOver(item, player.UserId) do
				for _, uid in uids do
					carriedOut[uid] = true
				end
				task.spawn(Post.note, owner, { kind = "taken", uids = uids })
			end
		end
		Parcels.without(data.parcels, fetched)
		Parcels.tidy(data.parcels, os.time())
		if #before == 0 then
			return
		end
		local lost = Insurance.lost(before, data.person :: Items.Item, carriedOut)
		if #lost > 0 then
			local back = os.time() + math.floor(Insurance.TAKES * Home.help(player, "insurance"))
			table.insert(data.parcels, Parcels.new("insurance", lost, back, Saves.newUid()))
		end
	end)
end

return RaidInsurance
