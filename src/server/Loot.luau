--!strict
-- Things to find: loot points, and what people drop. Each has one part, tagged "Loot", with the
-- attributes Root (what to ask InventoryServer for) and Item. Clients don't see these parts; they
-- are told what is near them and make their own (client/LootNear). Bodies are in the world anyway.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local Inventory = require(ReplicatedStorage.Shared.Inventory)
local Cells = require(ReplicatedStorage.Shared.Core.Cells)
local Containers = require("./Containers")
local Extracts = require(ReplicatedStorage.Shared.Raid.Extracts)
local InventoryServer = require("./InventoryServer")
local Items = require(ReplicatedStorage.Shared.Items)
local LootRoll = require(ReplicatedStorage.Shared.Inventory.LootRoll)
local Marks = require(ReplicatedStorage.Shared.Map.Marks)
local Near = require("./Near")
local Net = require(ReplicatedStorage.Shared.Net)
local Saves = require("./Saves")
local Written = require(ReplicatedStorage.Shared.Gunsmith.Written)

local Loot = {}

local FALL = 60 -- studs to look down for the floor
local LIFETIME = 60 * 30
local LIES = 1.2 -- seconds until a body lies still enough to be searched

local NEAR = 100 -- studs at which clients hear about it
local AWAY = 130 -- and at which they forget it
local EVERY = 0.5
local CELL = 64

local folder: Folder
local known: { [Player]: { [string]: BasePart } } = {}
local parts: { [string]: BasePart } = {}
local marks = Cells.new(CELL) -- by root: those in `folder`, which never move
local filled: { Items.Item } = {} -- what was there from the start
local furniture: { [string]: Model } = {} -- by root: what it is the inside of

local function floor(at: CFrame): Vector3
	local params = RaycastParams.new()
	params.CollisionGroup = "Debris" -- passes through people
	local result = workspace:Raycast(at.Position, Vector3.new(0, -FALL, 0), params)
	return if result then result.Position else at.Position
end

-- The part that marks something to search, for the client to find.
-- `look` is for guns: the parts they have on (Gunsmith/Written).
-- `laid`: exactly there and turned like that, on a table for example.
local function mark(uid: string, name: string, at: CFrame, look: string?, laid: boolean?)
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
	part:SetAttribute("Look", look)
	part:SetAttribute("Laid", laid)
	part:AddTag("Loot")
	part.Parent = folder
	parts[uid] = part
	marks:put(uid, at.Position)
end

local function open(root: Items.Item, name: string, at: CFrame, laid: boolean?)
	local inside = root.id == "@ground" and root.grids and root.grids[1][1]
	local def = if inside then Items.get(inside.item.id) else nil
	mark(root.uid, name, at, if inside and def and def.gun then Written.write(inside.item) else nil, laid)
	InventoryServer.open(root, function()
		return at.Position
	end)
end

-- A box with things in it, for everyone.
function Loot.put(root: Items.Item, at: CFrame)
	open(root, root.id, at)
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
	parts[item.uid] = middle
	middle:SetAttribute("Falls", true) -- nobody searches a man who is still falling
	middle:AddTag("Loot")
	task.delay(LIES, function()
		middle:SetAttribute("Falls", nil)
	end)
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

-- Those of the doors here, and of the ways out.
local function keys(): { [string]: boolean }
	local fit = {}
	for _, point in CollectionService:GetTagged("DoorPoint") do
		local key = point:GetAttribute("Key")
		if type(key) == "string" then
			fit[key] = true
		end
	end
	for _, one in Marks.now() do
		local def = if one.tag == "Extract" then Extracts.get(one.attributes.Id) else nil
		if def and def.key then
			fit[def.key] = true
		end
	end
	return fit
end

-- Fills every LootPoint on the map and all furniture for this raid. A point with a `Space` is a
-- spot on a table, a bed or a shelf: only what fits there turns up, and it lies just as the point does.
function Loot.fill()
	LootRoll.keys(if Marks.small() then keys() else nil)
	local random = Random.new()
	local function roll(): number
		return random:NextNumber()
	end
	Containers.fill(roll, function(root, at, model)
		furniture[root.uid] = model
		table.insert(filled, root)
		mark(root.uid, root.id, at)
	end)
	for _, point in CollectionService:GetTagged("LootPoint") do
		if point:IsA("BasePart") then
			local kind = point:GetAttribute("Kind")
			local space = point:GetAttribute("Space") :: Vector3?
			local found =
				LootRoll.at(if type(kind) == "string" then kind else "shelf", Saves.newUid, roll, space)
			if found and found.id == "@crate" then
				open(found, "@crate", point.CFrame)
				table.insert(filled, found)
			elseif found then
				local root = ground(found)
				local at = if space then point.CFrame * CFrame.new(0, 0.2, 0) else point.CFrame
				open(root, found.id, at, space ~= nil)
				table.insert(filled, root)
			end
		end
	end
end

-- Everything was searched already. Before anybody is there.
function Loot.empty()
	for _, root in filled do
		if root.id == "@ground" then
			InventoryServer.close(root.uid)
		else
			for _, grid in root.grids or {} do
				table.clear(grid)
			end
		end
	end
	table.clear(filled)
end

local function tell(player: Player)
	local at = Near.position(player)
	if at == nil then
		return
	end
	local knows: { [string]: BasePart } = known[player] or {}
	known[player] = knows
	local near: { [string]: { item: string, at: CFrame, look: string?, laid: boolean?, box: Model? } }, gone: { string } =
		{}, {}
	for uid, part in knows do
		if parts[uid] ~= part or (part.Position - at).Magnitude > AWAY then
			knows[uid] = nil
			table.insert(gone, uid)
		end
	end
	-- There are hundreds in the town, and this runs for everybody.
	for _, uid: string in marks:near(at, NEAR) do
		local part = parts[uid]
		if knows[uid] == nil and part.Parent == folder and (part.Position - at).Magnitude <= NEAR then
			knows[uid] = part
			near[uid] = {
				item = part.Name,
				at = part.CFrame,
				look = part:GetAttribute("Look") :: string?,
				laid = part:GetAttribute("Laid") :: boolean?,
				box = furniture[uid],
			}
		end
	end
	if next(near) or #gone > 0 then
		Net.event("LootNear"):FireClient(player, near, gone)
	end
end

function Loot.start()
	folder = Instance.new("Folder")
	folder.Name = "Loot"
	folder.Parent = ServerStorage
	Containers.start()
	InventoryServer.onDrop(Loot.drop)
	InventoryServer.onBody(Loot.body)
	InventoryServer.onClosed(function(uid)
		local part = parts[uid]
		furniture[uid] = nil
		marks:remove(uid)
		if part then
			parts[uid] = nil
			if part.Parent == folder then
				part:Destroy()
			else
				part:RemoveTag("Loot")
			end
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		known[player] = nil
	end)
	local waited = 0
	RunService.Heartbeat:Connect(function(dt)
		waited += dt
		if waited >= EVERY then
			waited = 0
			for _, player in Players:GetPlayers() do
				tell(player)
			end
		end
	end)
	Loot.fill()
end

return Loot
