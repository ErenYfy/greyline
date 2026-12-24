--!strict
-- Shows everybody what a character is wearing. The server only writes the ids
-- on the character; each player's client puts the models on (Client/Wear).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Items = require(ReplicatedStorage.Shared.Items)
local Worn = require(ReplicatedStorage.Shared.Wear.Worn)

local Wear = {}

local CHECK_EVERY = 0.25

Wear.UNIFORM = "uniform_combat_multi"

local followed: { [Model]: Items.Item } = {}
local uniforms: { [Model]: string } = {}

local function show(character: Model, item: Items.Item)
	local ids = Worn.list(item)
	table.insert(ids, uniforms[character])
	-- An attribute that is set to what it already was isn't sent again.
	character:SetAttribute("Worn", Worn.write(ids))
end

-- Keeps a character dressed in what `item` has on: a person, or a dead one that
-- is being searched. Call it again with another item to change over.
function Wear.follow(character: Model, item: Items.Item, uniform: string?)
	if followed[character] == nil then
		character.Destroying:Once(function()
			followed[character], uniforms[character] = nil, nil
		end)
	end
	followed[character] = item
	uniforms[character] = uniform or uniforms[character] or Wear.UNIFORM
	show(character, item)
	character:AddTag("Soldier")
end

-- Swings night vision or a visor down or up.
function Wear.swing(character: Model, what: "NightVisionDown" | "VisorDown", down: boolean)
	character:SetAttribute(what, down)
end

function Wear.start()
	local waited = 0
	RunService.Heartbeat:Connect(function(dt)
		waited += dt
		if waited < CHECK_EVERY then
			return
		end
		waited = 0
		for character, item in followed do
			show(character, item)
		end
	end)
end

return Wear
