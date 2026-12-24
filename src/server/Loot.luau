--!strict
-- Things to find: loot points, and what people drop. Each has one part in the world, tagged "Loot",
-- with the attributes Root (what to ask InventoryServer for) and Item.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Inventory = require(ReplicatedStorage.Shared.Inventory)
local InventoryServer = require("./InventoryServer")
local Items = require(ReplicatedStorage.Shared.Items)
local LootRoll = require(ReplicatedStorage.Shared.Inventory.LootRoll)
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

-- The part that marks something to search, for the client to find.
local function mark(uid: string, name: string, at: CFrame)
	local part = Instance.new("Part")
	part.Name = name
	part.Size = Vector3.new(1, 0.4, 1)
	part.CFrame = at
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.Transparency = 1
	part:SetAttribute("Root", uid)
	part:SetAttribute("Item", name)
	part:AddTag("Loot")
	part.Parent = folder
	parts[uid] = part
end

local function open(root: Items.Item, name: string, at: CFrame)
	mark(root.uid, name, at)
	InventoryServer.open(root, function()
		return at.Position
	end)
end

-- A body is searched at its own middle part. If the body goes away before its
-- things do, a marker takes over.
function Loot.body(item: Items.Item, character: Model?, at: () -> Vector3?)
	local middle = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if middle == nil then
		mark(item.uid, item.id, CFrame.new(at() or Vector3.zero))
		return
	end
	middle:SetAttribute("Root", item.uid)
	middle:SetAttribute("Item", item.id)
	middle:AddTag("Loot")
	parts[item.uid] = middle
	middle.Destroying:Once(function()
		if parts[item.uid] == middle then
			mark(item.uid, item.id, CFrame.new(floor(middle.CFrame)))
		end
	end)
end

local function ground(item: Items.Item): Items.Item
	local root = Inventory.new("@ground", Saves.newUid())
	assert(Inventory.add(root, item) == nil, `{item.id} doesn't fit on the ground`)
	return root
end

-- Something a person dropped. It's cleared away after a while.
function Loot.drop(item: Items.Item, at: CFrame)
	local root = ground(item)
	open(root, item.id, CFrame.new(floor(at) + Vector3.new(0, 0.2, 0)) * at.Rotation)
	task.delay(LIFETIME, function()
		InventoryServer.close(root.uid)
	end)
end

-- Fills every LootPoint on the map for this raid.
function Loot.fill()
	local random = Random.new()
	local function roll(): number
		return random:NextNumber()
	end
	for _, point in CollectionService:GetTagged("LootPoint") do
		if point:IsA("BasePart") then
			local kind = point:GetAttribute("Kind")
			local found = LootRoll.at(if type(kind) == "string" then kind else "shelf", Saves.newUid, roll)
			if found and found.id == "@crate" then
				open(found, "@crate", point.CFrame)
			elseif found then
				open(ground(found), found.id, point.CFrame)
			end
		end
	end
end

function Loot.start()
	folder = Instance.new("Folder")
	folder.Name = "Loot"
	folder.Parent = workspace
	InventoryServer.onDrop(Loot.drop)
	InventoryServer.onBody(Loot.body)
	InventoryServer.onClosed(function(uid)
		local part = parts[uid]
		if part then
			parts[uid] = nil
			if part.Parent == folder then
				part:Destroy()
			else
				part:RemoveTag("Loot")
			end
		end
	end)
	Loot.fill()
end

return Loot
