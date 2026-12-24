--!strict
-- Gets the models of what the player carries before it comes into the hands, so
-- nothing is missing when they change guns or need a bandage.
local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local InventoryClient = require("./InventoryClient")
local Items = require(ReplicatedStorage.Shared.Items)
local Models = require("./Models")
local Pieces = require(ReplicatedStorage.Shared.Gunsmith.Pieces)

local Ahead = {}

local loaded: { [string]: boolean } = {}

-- Everything the hands may need of this item and what is in it, as "shelf/id".
local function collect(item: Items.Item, into: { [string]: boolean })
	local def = Items.get(item.id)
	if def and def.gun then
		for _, name in Pieces.needs(item.id, item) do
			into[name] = true
		end
	elseif def and def.magazine then
		into[`GunParts/{item.id}`] = true
	elseif def and (def.grenade or def.melee or def.medical or def.food) then
		into[`Items/{item.id}`] = true
	end
	-- Guns loaded round by round show the round in the fingers.
	if def and def.ammo then
		into[`Items/{item.id}`] = true
	end
	for _, part in if def and def.gun then {} else item.parts or {} do
		collect(part, into)
	end
	for _, grid in item.grids or {} do
		for _, placed in grid do
			collect(placed.item, into)
		end
	end
end

function Ahead.names(): { string }
	local person, set = InventoryClient.person(), {}
	if person then
		collect(person, set)
	end
	local names: { string } = {}
	for name in set do
		table.insert(names, name)
	end
	return names
end

local function get()
	local new: { string } = {}
	for _, name in Ahead.names() do
		if not loaded[name] then
			loaded[name] = true
			table.insert(new, name)
		end
	end
	if #new == 0 then
		return
	end
	Models.with(new, function()
		local models: { Instance } = {}
		for _, name in new do
			local way = string.split(name, "/")
			local model = Models.find(way[1], way[2])
			if model then
				table.insert(models, model)
			end
		end
		ContentProvider:PreloadAsync(models) -- their shapes; surfaces come when they are drawn
	end)
end

function Ahead.start()
	InventoryClient.onChanged(get)
	get()
end

return Ahead
