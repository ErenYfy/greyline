--!strict
-- What this player has examined, their keys 4 to 9 and what they look for.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Chooser = require("./Chooser")
local Collection = require(ReplicatedStorage.Shared.Progress.Collection)
local Deals = require(ReplicatedStorage.Shared.Traders.Deals)
local Examine = require(ReplicatedStorage.Shared.Inventory.Examine)
local Features = require(ReplicatedStorage.Shared.Features)
local Health = require("./Health")
local HomeClient = require("./HomeClient")
local Input = require("./Input")
local InventoryClient = require("./InventoryClient")
local Items = require(ReplicatedStorage.Shared.Items)
local Net = require(ReplicatedStorage.Shared.Net)
local ProgressClient = require("./ProgressClient")
local Quick = require(ReplicatedStorage.Shared.Inventory.Quick)
local Wanted = require(ReplicatedStorage.Shared.Progress.Wanted)

local Habits = {}

local known: Examine.Known = {}
local brought: Collection.State = {}
local keys: Quick.Keys = {}
local wanted: Wanted.List = {}
local missing: Wanted.Missing = {} -- when this server let us in
local listeners: { () -> () } = {}

-- True while it shows as "?".
function Habits.hidden(item: Items.Item): boolean
	return Examine.hidden(known, item, InventoryClient.stash() ~= nil)
end

-- What they have brought out of raids, nil while that isn't in the game.
function Habits.brought(): Collection.State?
	return if Features.collection then brought else nil
end

function Habits.keyOf(id: string): string?
	return Quick.keyOf(keys, id)
end

-- Puts this kind of item on a key, or takes it off again.
function Habits.setKey(key: string, id: string)
	Net.event("QuickKeys"):FireServer(key, id)
end

function Habits.wants(id: string): boolean
	return table.find(wanted, id) ~= nil
end

-- Puts this kind on the wanted list, or takes it off again.
function Habits.want(id: string)
	Net.event("Wanted"):FireServer(id)
end

-- What the hideout still takes, without what you have by now.
local function stillMissing(): Wanted.Missing
	local home, stash, person = HomeClient.state(), InventoryClient.stash(), InventoryClient.person()
	if home and stash then
		return Wanted.missing(home, stash)
	end
	local left: Wanted.Missing = {}
	for id, count in missing do
		local more = count - (if person then Deals.has(person, id) else 0)
		left[id] = if more > 0 then more else nil
	end
	return left
end

-- Which kinds get a mark, for one look at the page.
function Habits.marker(): (item: Items.Item) -> boolean
	local left = stillMissing()
	return function(item)
		return left[item.id] ~= nil or table.find(wanted, item.id) ~= nil
	end
end

function Habits.wantedLines(id: string): { string }
	return Wanted.lines(wanted, stillMissing(), id)
end

function Habits.onChanged(listener: () -> ())
	table.insert(listeners, listener)
end

local MOST = 10 -- in the list of a controller

local function use(id: string?)
	local person = InventoryClient.person()
	local def = id and Items.get(id)
	if def == nil or person == nil then
		return
	end
	local item = Quick.find(person, def.id)
	if item == nil then
		ProgressClient.say(`No {def.name} in your rig or pockets`)
	elseif def.grenade then
		Net.event("GrenadePick"):FireServer(def.id)
	else
		Health.use(item.uid)
	end
end

function Habits.start()
	local function changed()
		for _, listener in listeners do
			listener()
		end
	end
	Net.event("KnownItems").OnClientEvent:Connect(function(new: Examine.Known)
		known = new
		changed()
	end)
	Net.event("Brought").OnClientEvent:Connect(function(new: Collection.State)
		brought = new
		changed()
	end)
	Net.event("RaidResult").OnClientEvent:Connect(function(result: any)
		for _, id in result.new or {} do
			brought[id] = true
		end
	end)
	Net.event("QuickKeys").OnClientEvent:Connect(function(new: Quick.Keys)
		keys = new
		changed()
	end)
	Net.event("Wanted").OnClientEvent:Connect(function(list: Wanted.List, left: Wanted.Missing)
		wanted, missing = list, left
		changed()
	end)
	for _, key in Quick.KEYS do
		Input.onPressed(`quick{key}` :: any, function()
			use(keys[key])
		end)
	end
	Input.onPressed("quickList", function()
		local person = InventoryClient.person()
		local ids = if person then Quick.list(person, keys) else {}
		if #ids == 0 then
			ProgressClient.say("Nothing to use in your rig or pockets")
			return
		end
		local names = {}
		for i = 1, math.min(#ids, MOST) do
			names[i] = (Items.get(ids[i]) :: any).name
		end
		Chooser.open(names, function(i)
			use(ids[i])
		end)
	end)
end

return Habits
