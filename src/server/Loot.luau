--!strict
-- Things to find: loot points, and what people drop. Each has one part, tagged "Loot", with the
-- attributes Root (what to ask InventoryServer for) and Item. Clients don't see these parts; they
-- are told what is near them and make their own (client/LootNear). Bodies are in the world anyway.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Inventory = require(ReplicatedStorage.Shared.Inventory)
local Carry = require("./Carry")
local Cells = require(ReplicatedStorage.Shared.Core.Cells)
local Containers = require("./Containers")
local Dropped = require(ReplicatedStorage.Shared.View.Dropped)
local Extracts = require(ReplicatedStorage.Shared.Raid.Extracts)
local InventoryServer = require("./InventoryServer")
local Items = require(ReplicatedStorage.Shared.Items)
local LootRoll = require(ReplicatedStorage.Shared.Inventory.LootRoll)
local Marks = require(ReplicatedStorage.Shared.Map.Marks)
local Near = require("./Near")
local Net = require(ReplicatedStorage.Shared.Net)
local Saves = require("./Saves")
local Sizes = require(ReplicatedStorage.Shared.View.Sizes)
local Turns = require("./Turns")
local Written = require(ReplicatedStorage.Shared.Gunsmith.Written)

local Loot = {}

local FALL = 60 -- studs to look down for the floor
local LIFETIME = 60 * 30
local LIES = 1.2 -- seconds until a body lies still enough to be searched

local NEAR = 100 -- studs at which clients hear about it
local AWAY = 130 -- and at which they forget it
local EVERY = 0.5
local HERE = 30 -- studs from something dropped in which it is told at once
local FALLS = 1 -- seconds a drop is new: who hears of it then sees it fall
local BESIDE = 7 -- studs around a drop in which it keeps clear of other things
local CELL = 64

local folder: Folder
local known: { [Player]: { [string]: BasePart } } = {}
local parts: { [string]: BasePart } = {}
local marks = Cells.new(CELL) -- by root: those in `folder`, which never move
local filled: { Items.Item } = {} -- what was there from the start
local fresh: { [string]: { from: CFrame, till: number } } = {} -- just dropped, out of which hands
local looks: { [string]: Items.Item } = {} -- guns and helmets on the ground
local tell: (player: Player) -> ()
local furniture: { [string]: Model } = {} -- by root: what it is the inside of

local function floor(at: CFrame): Vector3
	local params = RaycastParams.new()
	params.CollisionGroup = "Debris" -- passes through people
	local result = workspace:Raycast(at.Position, Vector3.new(0, -FALL, 0), params)
	return if result then result.Position else at.Position
end

-- The part that marks something to search, for the client to find.
-- `look` is for guns and helmets: the parts they have on (Gunsmith/Written).
-- `laid`: exactly there and turned like that, on a table for example.
-- `turned`: on the floor, but turned like that.
local function mark(uid: string, name: string, at: CFrame, look: string?, laid: boolean?, turned: boolean?)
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
	part:SetAttribute("Turned", turned)
	part:AddTag("Loot")
	part.Parent = folder
	parts[uid] = part
	marks:put(uid, at.Position)
end

-- What everybody can see of the only thing in it.
local function lookOf(root: Items.Item): string?
	local inside = root.id == "@ground" and root.grids and root.grids[1][1]
	local def = if inside then Items.get(inside.item.id) else nil
	local shown = inside and def and (def.gun or def.slots[1] == "helmet")
	return if inside and shown then Written.write(inside.item) else nil
end

local function open(root: Items.Item, name: string, at: CFrame, laid: boolean?, turned: boolean?)
	local look = lookOf(root)
	mark(root.uid, name, at, look, laid, turned)
	looks[root.uid] = if look then root else nil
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
	Carry.lay(character :: Model, item)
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

-- How long and wide it is, lying.
local function room(id: string): (number, number)
	local size = Sizes[id]
	return if size then size[1] else 1, if size then size[3] else 1
end

-- Where the floor in front of `body` has room for it.
local function beside(id: string, body: CFrame): CFrame
	local params = RaycastParams.new()
	params.CollisionGroup = "Debris"
	local others: { Dropped.Lies } = {}
	for _, part in parts do
		if part.Parent == folder and (part.Position - body.Position).Magnitude < BESIDE then
			local long, wide = room(part.Name)
			table.insert(others, { at = part.CFrame, long = long, wide = wide })
		end
	end
	local long, wide = room(id)
	return Dropped.find(body, long, wide, (math.random() - 0.5) * 0.4, {
		free = function(from, way)
			local hit = workspace:Raycast(from, way, params)
			return if hit then (hit.Position - from).Magnitude / way.Magnitude else 1
		end,
		floor = function(at)
			local hit = workspace:Raycast(at, Vector3.new(0, -FALL, 0), params)
			return hit and hit.Position
		end,
		others = others,
	})
end

-- Something a person dropped, `body` is the middle of them. It's cleared away after a while.
function Loot.drop(item: Items.Item, body: CFrame)
	local root = ground(item)
	fresh[root.uid] = { from = body * CFrame.new(0, 0.4, -1), till = os.clock() + FALLS }
	open(root, item.id, beside(item.id, body) + Vector3.new(0, 0.2, 0), nil, true)
	for _, player in Near.players(body.Position, HERE) do
		tell(player) -- they look at it now
	end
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
	table.clear(filled) -- of a raid before this one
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

function tell(player: Player)
	local at = Near.position(player)
	if at == nil then
		return
	end
	local knows: { [string]: BasePart } = known[player] or {}
	known[player] = knows
	local near: {
		[string]: {
			item: string,
			at: CFrame,
			look: string?,
			laid: boolean?,
			turned: boolean?,
			box: Model?,
			from: CFrame?,
		},
	}, gone: { string } =
		{}, {}
	for uid, part in knows do
		if parts[uid] ~= part or (part.Position - at).Magnitude > AWAY then
			knows[uid] = nil
			table.insert(gone, uid)
		end
	end
	for uid, new in fresh do
		if parts[uid] == nil or os.clock() > new.till then
			fresh[uid] = nil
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
				turned = part:GetAttribute("Turned") :: boolean?,
				box = furniture[uid],
				from = if fresh[uid] then fresh[uid].from else nil,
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
	-- Somebody took the scope off a gun that lies there: everybody sees it without.
	InventoryServer.onChanged(function(uid)
		local root, part = looks[uid], parts[uid]
		local look = if root then lookOf(root) else nil
		if look and part and part:GetAttribute("Look") ~= look then
			part:SetAttribute("Look", look)
			for _, knows in known do
				knows[uid] = nil
			end
		end
	end)
	InventoryServer.onClosed(function(uid)
		local part = parts[uid]
		furniture[uid], looks[uid] = nil, nil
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
	Turns.every(EVERY, function()
		return Players:GetPlayers()
	end, tell)
	Loot.fill()
end

return Loot
