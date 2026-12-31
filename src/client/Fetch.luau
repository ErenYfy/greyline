--!strict
-- Gets the pictures of what the traders sell while nobody has asked yet. Roblox
-- only fetches a picture once it is shown, so half of a shelf was empty for the
-- first seconds after it was opened.
local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Items = require(ReplicatedStorage.Shared.Items)
local Models = require("./Models")
local Pictures = require(ReplicatedStorage.Shared.Items.Pictures)
local Shown = require(ReplicatedStorage.Shared.Inventory.Shown)
local Traders = require(ReplicatedStorage.Shared.Traders)
local Written = require(ReplicatedStorage.Shared.Gunsmith.Written)

local Fetch = {}

local AT_ONCE = 6 -- pictures
local PAUSE = 0.1 -- seconds between two lots, so that nothing else has to wait
local LEVELS = 2 -- of a trader: what is above that is far down on the shelf

local started = false

-- What is needed first: all shelves from the top.
function Fetch.list(): { string }
	local list: { string }, taken: { [string]: boolean } = {}, {}
	for level = 1, LEVELS do
		for _, trader in Traders.list do
			for _, offer in Traders.offers(trader.id) do
				if offer.level == level and not taken[offer.item] then
					taken[offer.item] = true
					table.insert(list, offer.item)
				end
			end
		end
	end
	return list
end

-- Once is enough, it goes on by itself.
function Fetch.start()
	if started then
		return
	end
	started = true
	task.spawn(function()
		local lot: { any } = {}
		local function get()
			if #lot > 0 then
				ContentProvider:PreloadAsync(lot)
				lot = {}
				task.wait(PAUSE)
			end
		end
		for _, id in Fetch.list() do
			local def = Items.get(id)
			local text = if def and def.gun then Shown.new(id) else nil
			if text then
				local gun = Written.read(text)
				Models.light(gun.id, gun, function() end) -- their picture is made from these
			end
			local picture = Pictures[id]
			if picture then
				table.insert(lot, picture)
			end
			if #lot >= AT_ONCE then
				get()
			end
		end
		get()
	end)
end

return Fetch
