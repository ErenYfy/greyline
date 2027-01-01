--!strict
-- Gets the pictures of what the traders sell and the hideout takes while nobody has asked yet. Roblox
-- only fetches a picture once it is shown, so half of a shelf was empty for the
-- first seconds after it was opened.
local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Awards = require(ReplicatedStorage.Shared.Progress.Awards)
local Features = require(ReplicatedStorage.Shared.Features)
local Guns = require(ReplicatedStorage.Shared.Guns)
local Gunsmith = require(ReplicatedStorage.Shared.Gunsmith)
local GunsmithLayout = require(ReplicatedStorage.Shared.Menu.GunsmithLayout)
local HideoutLayout = require(ReplicatedStorage.Shared.Hideout.HideoutLayout)
local Inventory = require(ReplicatedStorage.Shared.Inventory)
local InventoryLayout = require(ReplicatedStorage.Shared.Menu.InventoryLayout)
local Items = require(ReplicatedStorage.Shared.Items)
local Kinds = require(ReplicatedStorage.Shared.Traders.Kinds)
local Models = require("./Models")
local PartShop = require(ReplicatedStorage.Shared.Traders.PartShop)
local PeopleLayout = require(ReplicatedStorage.Shared.Traders.PeopleLayout)
local Pictures = require(ReplicatedStorage.Shared.Items.Pictures)
local Quests = require(ReplicatedStorage.Shared.Progress.Quests)
local Rooms = require(ReplicatedStorage.Shared.Hideout.Rooms)
local Shown = require(ReplicatedStorage.Shared.Inventory.Shown)
local Traders = require(ReplicatedStorage.Shared.Traders)
local Uniforms = require(ReplicatedStorage.Shared.Wear.Uniforms)
local Warm = require("./Warm")
local Written = require(ReplicatedStorage.Shared.Gunsmith.Written)

local Fetch = {}

local AT_ONCE = 12 -- pictures
local PAUSE = 0.1 -- seconds between two lots, so that nothing else has to wait
local OPEN = 36 -- of each trader: what stands there when their page opens stays ready
local GUNS = 6 -- of their own that stay ready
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

-- The faces and signs of all other pages, in the order they are likely opened.
function Fetch.signs(): { string }
	local list: { string } = {}
	for _, trader in Traders.list do
		table.insert(list, `trader_{trader.id}`)
	end
	for _, trader in Traders.list do -- what stands under them at first
		local later = PeopleLayout.from(trader.id, 2)
		table.move(later, 1, math.min(3, #later), #list + 1, list)
	end
	for _, signs in { Kinds.icons, HideoutLayout.likes(), Awards.pictures } :: { { [string]: string } } do
		for _, id in signs do
			table.insert(list, id)
		end
	end
	for _, uniform in Uniforms.list do
		if not uniform.enemy then
			table.insert(list, uniform.id)
		end
	end
	for _, gun in Guns.list do
		table.insert(list, gun.id) -- the handbook
	end
	return list
end

-- The guns on the first shelf of each trader, as they are drawn there.
function Fetch.guns(): { string }
	local list: { string } = {}
	for _, id in Fetch.open() do
		local def = Items.get(id)
		local text = if def and def.gun then Shown.new(id) else nil
		if text then
			table.insert(list, text)
		end
	end
	return list
end

local PARTS = 12 -- to buy for a gun, seen at once on the gunsmith's page
local fitted: { [string]: boolean } = {} -- guns whose parts are ready

-- What the gunsmith's page offers first for this gun.
function Fetch.parts(gun: Items.Item, stash: Items.Item): { string }
	local list: { string } = {}
	local shop = PartShop.list(stash, {}, nil, workspace:GetServerTimeNow())
	for i, one in GunsmithLayout.offers(gun, {}, shop) do
		if i <= PARTS then
			table.insert(list, one.part)
		end
	end
	return list
end

local seen: { [any]: boolean } = {} -- roots that were looked through: a change makes them anew
local MINE = 120 -- things of a stash, from the top

-- What they have themselves: their gear is the page opened most, and their gun stands
-- on the bench.
function Fetch.own(roots: { Items.Item })
	local new = false
	for _, root in roots do
		new = new or not seen[root]
	end
	if not new then
		return
	end
	table.clear(seen)
	local list: { string }, guns: { string } = {}, {}
	for _, id in InventoryLayout.LIKE do
		table.insert(list, id)
	end
	for _, root in roots do
		seen[root] = true
		local count = 0
		Inventory.walk(root, function(item)
			count += 1
			table.insert(list, item.id)
			local def = Items.get(item.id)
			if def and def.gun and Gunsmith.moddable(item.id) and #guns < GUNS then
				table.insert(guns, Written.write(item))
				if #guns == 1 and not fitted[item.id] then
					fitted[item.id] = true
					table.move(Fetch.parts(item, roots[#roots]), 1, PARTS, #list + 1, list)
				end
			end
			return count >= MINE
		end)
	end
	Warm.keep(list)
	Warm.mine(guns)
end

-- Once is enough, it goes on by itself.
function Fetch.start()
	if started then
		return
	end
	started = true
	Warm.keep(Fetch.signs())
	Warm.keep(Fetch.open())
	Warm.guns(Fetch.guns())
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
