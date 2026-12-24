--!strict
-- The shooting range in the hideout: takes one of your own guns after the other
-- in the hands, with rounds that never run out. All of it stays on this screen.
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Effects = require("./Effects")
local GunController = require("./GunController")
local InventoryClient = require("./InventoryClient")
local Items = require(ReplicatedStorage.Shared.Items)
local Practice = require(ReplicatedStorage.Shared.Hideout.Practice)

local HideoutRange = {}

local HOLES = 80 -- the oldest goes first

local index = 0 -- which gun is in the hands, 0 for none
local holes: { Part } = {}

local owned: { Items.Item }? = nil -- until something changes

local function guns(): { Items.Item }
	local list = owned or Practice.guns(InventoryClient.person(), InventoryClient.stash())
	owned = list
	return list
end

local function name(item: Items.Item): string
	local def = Items.get(item.id)
	return if def then def.name else item.id
end

-- What the key does here, in words.
function HideoutRange.offer(): string
	local list = guns()
	if #list == 0 then
		return "You have no gun that can fire"
	elseif index == 0 then
		return `Try the {name(list[1])}`
	elseif #list == 1 then
		return "Put it down"
	end
	return `Next: {name(list[index % #list + 1])}`
end

function HideoutRange.next()
	local list = guns()
	if #list == 0 or (#list == 1 and index == 1) then
		HideoutRange.putDown()
		return
	end
	index = index % #list + 1
	GunController.practise(Practice.copy(list[index], function()
		return HttpService:GenerateGUID(false)
	end))
end

function HideoutRange.putDown()
	if index > 0 then
		index = 0
		GunController.practise(nil)
	end
end

function HideoutRange.holding(): boolean
	return index > 0
end

-- After the camera is where the eyes are. The kick turns it.
function HideoutRange.frame(dt: number)
	local gun, state = GunController.current()
	if gun and state then
		Practice.refill(gun, state)
		GunController.step(dt)
	end
end

local function hole(at: Vector3, normal: Vector3)
	if index == 0 then
		return
	end
	local part = Instance.new("Part")
	part.Name = "Hole"
	part.Shape = Enum.PartType.Cylinder
	part.Anchored = true
	part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow = false, false, false, false
	part.Material = Enum.Material.SmoothPlastic
	part.Color = Color3.fromRGB(18, 17, 16)
	part.Size = Vector3.new(0.02, 0.09, 0.09)
	part.CFrame = CFrame.lookAt(at, at + normal) * CFrame.Angles(0, math.rad(90), 0)
	part.Parent = workspace
	table.insert(holes, part)
	if #holes > HOLES then
		holes[1]:Destroy()
		table.remove(holes, 1)
	end
end

-- Clean paper for the next time.
function HideoutRange.clear()
	for _, part in holes do
		part:Destroy()
	end
	table.clear(holes)
end

function HideoutRange.start()
	Effects.start()
	Effects.onImpact(hole)
	GunController.keys()
	InventoryClient.onChanged(function()
		owned = nil
	end)
end

return HideoutRange
