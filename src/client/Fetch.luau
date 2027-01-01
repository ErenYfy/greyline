--!strict
-- Gets the pictures of what the traders sell and the hideout takes while nobody has asked yet. Roblox
-- only fetches a picture once it is shown, so half of a shelf was empty for the
-- first seconds after it was opened.
local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Features = require(ReplicatedStorage.Shared.Features)
local Items = require(ReplicatedStorage.Shared.Items)
local Models = require("./Models")
local Pictures = require(ReplicatedStorage.Shared.Items.Pictures)
local Quests = require(ReplicatedStorage.Shared.Progress.Quests)
local Rooms = require(ReplicatedStorage.Shared.Hideout.Rooms)
local Shown = require(ReplicatedStorage.Shared.Inventory.Shown)
local Traders = require(ReplicatedStorage.Shared.Traders)
local Warm = require("./Warm")
local Written = require(ReplicatedStorage.Shared.Gunsmith.Written)

local Fetch = {}

local AT_ONCE = 12 -- pictures
local PAUSE = 0.1 -- seconds between two lots, so that nothing else has to wait
local OPEN = 36 -- of each trader: what stands there when their page opens stays ready
local LEVELS = 2 -- of a trader: what is above that is far down on the shelf

local started = false

-- What is needed first: all shelves from the top, then what the rooms of the hideout
-- take and make, and what the quests ask for and bring.
function Fetch.list(): { string }
	local list: { string }, taken: { [string]: boolean } = {}, {}
	local function add(id: string?)
		if id and not taken[id] and Items.get(id) then
			taken[id] = true
			table.insert(list, id)
		end
	end
	local function shelf(level: number)
		for _, trader in Traders.list do
			for _, offer in Traders.offers(trader.id) do
				if offer.level == level then
					add(offer.item)
				end
			end
		end
	end
	shelf(1)
	for _, room in Rooms.list do
		for _, step in room.steps do
			for _, need in step.goods do
				add(need.id)
			end
		end
	end
	for _, recipe in Rooms.recipes do
		add(recipe.gives.id)
		for _, need in recipe.needs do
			add(need.id)
		end
	end
	for _, quest in if Features.quests then Quests.list else {} do
		for _, task in quest.tasks do
			add((task :: any).item)
		end
		for _, item in quest.reward.items or {} do
			add(item.id)
		end
	end
	for level = 2, LEVELS do
		shelf(level)
	end
	return list
end

-- What is to be seen first on each trader's page.
function Fetch.open(): { string }
	local list: { string } = {}
	for _, trader in Traders.list do
		local count = 0
		for _, offer in Traders.offers(trader.id) do
			if offer.level == 1 and count < OPEN then
				count += 1
				table.insert(list, offer.item)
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
	Warm.keep(Fetch.open())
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
