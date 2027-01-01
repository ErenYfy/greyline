--!strict
-- Gets the models of what the player carries before it comes into the hands, so
-- nothing is missing when they change guns or need a bandage.
local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local InventoryClient = require("./InventoryClient")
local Items = require(ReplicatedStorage.Shared.Items)
local Models = require("./Models")
local Pieces = require(ReplicatedStorage.Shared.Gunsmith.Pieces)
local RunService = game:GetService("RunService")
local Using = require(ReplicatedStorage.Shared.Health.Using)

local Ahead = {}

local loaded: { [string]: boolean } = {}
local shaped: { [string]: boolean } = {} -- whose meshes are here as well, not just the model

-- Roblox only fetches a surface once it's drawn, so a bag was white for its
-- first two seconds. Each thing is drawn ahead, a pixel or two big, at the
-- lower edge of the picture.
local SPECK = 0.004 -- studs
local WARM = 12 -- seconds
local EDGE = CFrame.new(0, -0.67, -1)

local function warm(models: { Instance })
	local specks: { Model } = {}
	for _, model in models do
		if model:IsA("Model") then
			local speck = model:Clone()
			for _, part in speck:GetDescendants() do
				if part:IsA("BasePart") then
					part.Anchored = true
					part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow =
						false, false, false, false
				end
			end
			speck:ScaleTo(SPECK / math.max(0.1, speck:GetExtentsSize().Magnitude))
			speck.Parent = workspace.CurrentCamera
			table.insert(specks, speck)
		end
	end
	if #specks == 0 then
		return
	end
	local till = os.clock() + WARM
	local each: RBXScriptConnection
	each = RunService.RenderStepped:Connect(function()
		local camera = workspace.CurrentCamera
		local over = os.clock() > till
		for i, speck in specks do
			if over then
				speck:Destroy()
			elseif camera then
				speck:PivotTo(camera.CFrame * EDGE * CFrame.new((i - #specks / 2) * SPECK, 0, 0))
			end
		end
		if over then
			each:Disconnect()
		end
	end)
end

-- Everything the hands may need of this item and what is in it, as "shelf/id".
local function collect(item: Items.Item, into: { [string]: boolean })
	local def = Items.get(item.id)
	if def and def.gun then
		for _, name in Pieces.needs(item.id, item) do
			into[name] = true
		end
	elseif def and def.magazine then
		into[`GunParts/{item.id}`] = true
	elseif def and Models.shelf(item.id) == "Items" then
		-- To use, to set down, a key, or the round in the fingers.
		into[`Items/{item.id}`] = true
		-- What a medical bag gives.
		for _, id in if def.medical then Using.get(item.id).gives or {} else {} do
			into[`Items/{id}`] = true
		end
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

-- Waits until the meshes of these models can be drawn.
local function shape(names: { string }): { Instance }
	local models: { Instance } = {}
	for _, name in names do
		local way = string.split(name, "/")
		local model = Models.find(way[1], way[2])
		if model then
			table.insert(models, model)
		end
	end
	ContentProvider:PreloadAsync(models)
	for _, name in names do
		shaped[name] = true
	end
	return models
end

-- Whether these can be drawn whole. If not yet, `done` is called when they can, or
-- after `most` seconds: a gun just picked up came into the hands as a barrel and a
-- magazine, and its other meshes popped in one by one.
function Ahead.whole(names: { string }, most: number, done: () -> ()): boolean
	local new: { string } = {}
	for _, name in names do
		if not shaped[name] then
			table.insert(new, name)
		end
	end
	if #new == 0 then
		return true
	end
	local over = false
	local function finish()
		if not over then
			over = true
			done()
		end
	end
	task.delay(most, finish)
	task.spawn(function()
		shape(new)
		finish()
	end)
	return false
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
		-- On its own, or whoever picked something up waits for this too.
		task.spawn(function()
			warm(shape(new)) -- guns too: they were plain grey for their first ten seconds in the hands
		end)
	end)
end

function Ahead.start()
	InventoryClient.onChanged(get)
	get()
end

return Ahead
