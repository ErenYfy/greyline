--!strict
-- Things lying on the ground. Each has one part in the world, tagged "Loot",
-- with the attributes Root (what to ask InventoryServer for) and Item.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Inventory = require(ReplicatedStorage.Shared.Inventory)
local InventoryServer = require("./InventoryServer")
local Items = require(ReplicatedStorage.Shared.Items)
local Saves = require("./Saves")

local Loot = {}

local FALL = 60 -- studs to look down for the floor
local LIFETIME = 60 * 30

local folder: Folder
local parts: { [string]: BasePart } = {}

local function floor(at: CFrame): Vector3
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { folder }
	params.CollisionGroup = "Debris" -- passes through people
	local result = workspace:Raycast(at.Position, Vector3.new(0, -FALL, 0), params)
	return if result then result.Position else at.Position
end

-- Puts one item on the ground and returns its part.
function Loot.place(item: Items.Item, at: CFrame): BasePart
	local root = Inventory.new("@ground", Saves.newUid())
	assert(Inventory.add(root, item) == nil, `{item.id} doesn't fit on the ground`)
	local position = floor(at)
	local part = Instance.new("Part")
	part.Name = item.id
	part.Size = Vector3.new(1, 0.4, 1)
	part.CFrame = CFrame.new(position + Vector3.new(0, 0.2, 0)) * at.Rotation
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.Transparency = 1
	part:SetAttribute("Root", root.uid)
	part:SetAttribute("Item", item.id)
	part:AddTag("Loot")
	part.Parent = folder
	parts[root.uid] = part
	InventoryServer.open(root, function()
		return position
	end)
	task.delay(LIFETIME, function()
		InventoryServer.close(root.uid)
	end)
	return part
end

function Loot.start()
	folder = Instance.new("Folder")
	folder.Name = "Loot"
	folder.Parent = workspace
	InventoryServer.onDrop(function(item, at)
		Loot.place(item, at)
	end)
	InventoryServer.onClosed(function(uid)
		local part = parts[uid]
		if part then
			parts[uid] = nil
			part:Destroy()
		end
	end)
end

return Loot
