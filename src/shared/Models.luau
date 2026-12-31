--!strict
-- Finds a model by its shelf and id. The whole library waits on the server, in
-- ServerStorage.Assets. What players need themselves the server moves to
-- ReplicatedStorage.Assets (server/Shelf), when somebody asks (client/Models).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Items = require(ReplicatedStorage.Shared.Items)
local Shapes = require(ReplicatedStorage.Shared.Wear.Shapes)

local Models = {}

-- On a model that was moved: how many things are in it. A model's own pieces
-- can arrive a little after it.
Models.COUNT = "Count"

-- On the folder everyone gets: whether there is a shelf Sleeves. It has the arms
-- of a uniform once more, drawn for the slim first-person arm.
Models.SLEEVES = "Sleeves"

local whole: { [Instance]: boolean } = setmetatable({}, { __mode = "k" }) :: any

local function complete(model: Instance): boolean
	if not whole[model] then
		local count = model:GetAttribute(Models.COUNT)
		whole[model] = type(count) ~= "number" or #model:GetDescendants() >= count
	end
	return whole[model]
end

-- Nil when it isn't here, or not all of it yet.
function Models.find(shelf: string, id: string): Instance?
	for _, place in { ReplicatedStorage, ServerStorage } :: { Instance } do
		local assets = place:FindFirstChild("Assets")
		local models = assets and assets:FindFirstChild(shelf)
		local model = models and models:FindFirstChild(id)
		if model and complete(model) then
			return model
		end
	end
	return nil
end

-- Which shelf an item's own model is on.
function Models.shelf(id: string): string
	local def = Items.get(id)
	if def and def.gun then
		return "Guns"
	elseif def and (def.part or def.magazine) then
		return "GunParts"
	end
	return if Shapes.get(id) then "Wear" else "Items"
end

return Models
