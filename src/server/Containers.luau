--!strict
-- Furniture that can be searched (shared/Map/Containers): fills it for a raid,
-- opens it for whoever gets to it, and tells everyone near what stands in it for
-- all to see. It stays open, so the next one knows that somebody was here.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Inventory = require(ReplicatedStorage.Shared.Inventory)
local InventoryServer = require("./InventoryServer")
local Items = require(ReplicatedStorage.Shared.Items)
local Layout = require(ReplicatedStorage.Shared.Map.Containers)
local LootRoll = require(ReplicatedStorage.Shared.Inventory.LootRoll)
local Near = require("./Near")
local Net = require(ReplicatedStorage.Shared.Net)
local Saves = require("./Saves")

local Containers = {}

local SEES = 45 -- studs from which things in an open one are shown
local FORGETS = 60
local EVERY = 0.5
local NEAR = 4 -- studs from a quest's spot to the furniture it means

-- One thing in it, as a client draws it.
export type Shown = { id: string, grid: number, x: number, y: number, w: number, h: number }

type Box = { model: Model, kind: Layout.Kind, root: Items.Item, at: Vector3, told: { [Player]: boolean } }

local boxes: { [string]: Box } = {} -- by root
local openListeners: { (position: Vector3) -> () } = {}

local function isOpen(box: Box, leaf: string): boolean
	return box.model:GetAttribute(leaf) ~= nil
end

local function anyOpen(box: Box): boolean
	for leaf in box.kind.leaves do
		if isOpen(box, leaf) then
			return true
		end
	end
	return false
end

-- What anyone who stands before it sees: nothing of what is still shut.
local function shown(box: Box): { Shown }
	local list: { Shown } = {}
	local grids: { { any } } = box.root.grids or {}
	for g, grid in grids do
		local space = box.kind.spaces[g]
		if isOpen(box, space.leaf) and not space.hidden then
			for _, placed in grid do
				local w, h = Inventory.size(placed.item, placed.turned)
				table.insert(
					list,
					{ id = placed.item.id, grid = g, x = placed.x, y = placed.y, w = w, h = h }
				)
			end
		end
	end
	return list
end

local function tell(box: Box)
	table.clear(box.told)
	local list = shown(box)
	for _, player in Near.players(box.at, SEES) do
		box.told[player] = true
		Net.event("ContainerShows"):FireClient(player, box.model, list)
	end
end

-- Pushes the drawers back that are done with and hide what's under them.
local function tidy(box: Box, keep: string?)
	for name, leaf in box.kind.leaves do
		local attribute = name .. Layout.BACK
		if leaf.back and name ~= keep and isOpen(box, name) and box.model:GetAttribute(attribute) == nil then
			box.model:SetAttribute(attribute, workspace:GetServerTimeNow())
		end
	end
end

-- Opens what a space is behind. Returns the seconds until somebody sees in.
local function visit(box: Box, grid: number?): number
	if grid == nil then
		tidy(box, nil)
		return 0
	end
	local leaf = box.kind.spaces[grid].leaf
	tidy(box, leaf)
	if isOpen(box, leaf) then
		return Layout.LOOK
	end
	local now = workspace:GetServerTimeNow()
	local wait = box.kind.leaves[leaf].time + Layout.LOOK
	local byHand = false
	for _, first in box.kind.first do
		byHand = byHand or first.leaf == leaf
	end
	if byHand then
		for _, first in box.kind.first do
			if not isOpen(box, first.leaf) then
				box.model:SetAttribute(first.leaf, now + first.after)
			end
		end
		wait = box.kind.ready + Layout.LOOK
	else
		box.model:SetAttribute(leaf, now)
	end
	tell(box)
	for _, listener in openListeners do
		task.spawn(listener, box.at)
	end
	return wait
end

local function place(model: Model, kind: Layout.Kind): Vector3
	local scale = model:GetAttribute("Scale")
	return (model:GetPivot() * CFrame.new(kind.middle * (if type(scale) == "number" then scale else 1))).Position
end

-- Shuts every one of them and puts new things in. `put` marks it for the clients.
function Containers.fill(roll: () -> number, put: (root: Items.Item, at: CFrame, model: Model) -> ())
	for uid in table.clone(boxes) do
		InventoryServer.close(uid)
	end
	for _, model in CollectionService:GetTagged(Layout.TAG) do
		local kind = Layout.get(model:GetAttribute("Kind"))
		if kind == nil or not model:IsA("Model") then
			warn(`[Containers] {model:GetFullName()} isn't a kind of furniture`)
			continue
		end
		for leaf in kind.leaves do
			model:SetAttribute(leaf, nil)
			model:SetAttribute(leaf .. Layout.BACK, nil)
		end
		local box: Box = {
			model = model,
			kind = kind,
			root = LootRoll.furniture(kind.root, kind.loot, Saves.newUid, roll),
			at = place(model, kind),
			told = {},
		}
		boxes[box.root.uid] = box
		InventoryServer.open(box.root, function()
			return box.at
		end, function(grid)
			return visit(box, grid)
		end, kind.order)
		put(box.root, CFrame.new(box.at), model)
	end
end

-- Whether the furniture that stands at this place is open. True where there is none.
function Containers.opened(at: Vector3): boolean
	local best: Box?, least = nil, NEAR
	for _, box in boxes do
		local away = (box.at - at).Magnitude
		if away < least then
			best, least = box, away
		end
	end
	return best == nil or anyOpen(best)
end

-- Somebody who isn't a player goes through it: opens what a hand opens first. What
-- lies in it stays, and so do the open doors, for whoever comes next to see.
function Containers.rummage(at: Vector3)
	for _, box in boxes do
		if (box.model:GetPivot().Position - at).Magnitude > 0.1 then
			continue
		end
		local now, new = workspace:GetServerTimeNow(), false
		for _, first in box.kind.first do
			if not isOpen(box, first.leaf) then
				box.model:SetAttribute(first.leaf, now + first.after)
				new = true
			end
		end
		if new then
			tell(box)
		end
	end
end

-- Called when a part of one gets opened: people nearby hear that.
function Containers.onOpen(listener: (position: Vector3) -> ())
	table.insert(openListeners, listener)
end

function Containers.start()
	InventoryServer.onChanged(function(uid)
		local box = boxes[uid]
		if box and anyOpen(box) then
			tell(box)
		end
	end)
	InventoryServer.onClosed(function(uid)
		boxes[uid] = nil
	end)
	local waited = 0
	RunService.Heartbeat:Connect(function(dt)
		waited += dt
		if waited < EVERY then
			return
		end
		waited = 0
		for _, box in boxes do
			if not anyOpen(box) then
				continue
			end
			for player in table.clone(box.told) do
				local at = Near.position(player)
				if at == nil or (at - box.at).Magnitude > FORGETS then
					box.told[player] = nil
				end
			end
			for _, player in Near.players(box.at, SEES) do
				if not box.told[player] then
					box.told[player] = true
					Net.event("ContainerShows"):FireClient(player, box.model, shown(box))
				end
			end
		end
	end)
end

return Containers
