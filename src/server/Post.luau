--!strict
-- Parcels and notes to players who may be offline or on another server. A note
-- waits in their save until they are there, and is read exactly once.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Mail = require(ReplicatedStorage.Shared.Progress.Mail)
local Net = require(ReplicatedStorage.Shared.Net)
local Parcels = require(ReplicatedStorage.Shared.Economy.Parcels)
local Saves = require("./Saves")

export type Note =
	{ kind: "taken", uids: { string } } -- insured things somebody else carried out
	| { kind: "parcel", parcel: Parcels.Parcel }
	| { kind: "sold", offer: string } -- an offer on the market; the lobby looks it up

local Post = {}

local REMEMBERED = 30 -- parcels from others

local sold: { (player: Player, offer: string) -> () } = {}

function Post.send(player: Player)
	local data = Saves.data(player)
	if data then
		Net.event("ParcelState"):FireClient(player, data.parcels, data.theirs)
	end
end

-- Yields until it's safely stored. False when the server is closing.
function Post.note(to: number, note: Note): boolean
	return Saves.message(to, note)
end

function Post.onSold(callback: (player: Player, offer: string) -> ())
	table.insert(sold, callback)
end

function Post.start()
	Saves.onMessage(function(player, data, message)
		if message.kind == "taken" then
			local uids: { [string]: boolean } = {}
			for _, uid in message.uids do
				uids[uid] = true
			end
			Parcels.without(data.parcels, uids)
			if #message.uids > 0 then
				Mail.add(data.mail, {
					from = "insurance",
					kind = "taken",
					at = os.time(),
					count = #message.uids,
				})
			end
			-- Still in the raid themselves: nothing is on its way yet. It has to be in
			-- the save, because they may finish this raid on another server.
			if Saves.carried(player) then
				local taken: { string } = data.taken or {}
				for uid in uids do
					table.insert(taken, uid)
				end
				data.taken = taken
			end
		elseif message.kind == "parcel" then
			-- The same note can arrive twice after a crash, also when the parcel was
			-- collected already.
			if table.find(data.notes, message.parcel.id) then
				return
			end
			table.insert(data.notes, message.parcel.id)
			if #data.notes > REMEMBERED then
				table.remove(data.notes, 1)
			end
			table.insert(data.parcels, message.parcel)
		elseif message.kind == "sold" then
			for _, callback in sold do
				callback(player, message.offer)
			end
		end
		Post.send(player)
	end)
	Saves.onLoaded(function(player, data)
		Parcels.tidy(data.parcels, os.time())
		Post.send(player)
	end)
end

return Post
