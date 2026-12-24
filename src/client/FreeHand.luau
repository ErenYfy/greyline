--!strict
-- The left hand leaves the gun for a moment to open a door, turn a key or pick
-- something up. Only for the eyes: the server decides about the door and the item.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ArmPose = require(ReplicatedStorage.Shared.View.ArmPose)
local HandPose = require(ReplicatedStorage.Shared.View.HandPose)
local ItemView = require("./ItemView")
local Items = require(ReplicatedStorage.Shared.Items)
local ReachPose = require(ReplicatedStorage.Shared.View.ReachPose)
local Sleeves = require("./Sleeves")

local FreeHand = {}

type Reach = {
	kind: ReachPose.Kind,
	spot: Vector3, -- in the world
	since: number,
	item: ItemView.ItemView?,
	held: CFrame, -- puts the item's middle at 0 and its front ahead
	sleeves: Sleeves.Sleeves?, -- when there's no gun whose arm could do it
	done: (() -> ())?,
}

local BIGGEST = 1.1 -- studs; more doesn't fit into one hand

local reach: Reach? = nil

local function clear()
	local old = reach
	reach = nil
	if old then
		if old.item then
			old.item:destroy()
		end
		if old.sleeves then
			old.sleeves:destroy()
		end
		if old.done then
			old.done()
		end
	end
end

-- Reaches for a place in the world. `done` runs once the hand has done it, and
-- also when something else comes in between.
function FreeHand.reach(kind: ReachPose.Kind, spot: Vector3, id: string?, done: (() -> ())?)
	clear()
	local item: ItemView.ItemView?, held = nil, CFrame.identity
	local def = if id then Items.get(id) else nil
	if id and def and def.gun == nil then
		item = ItemView.world(id)
		local shape = (item :: ItemView.ItemView):shape()
		local size = shape.size
		if math.max(size.X, size.Y, size.Z) > BIGGEST then
			(item :: ItemView.ItemView):destroy()
			item = nil
		else
			held = ReachPose.held(kind, size)
		end
	end
	reach = {
		kind = kind,
		spot = spot,
		since = os.clock(),
		item = item,
		held = held,
		sleeves = nil,
		done = done,
	}
end

-- What it's doing right now.
function FreeHand.kind(): ReachPose.Kind?
	return if reach then reach.kind else nil
end

-- Where the left hand goes this frame, in camera space. `from` is where the gun
-- wants it, nil when no gun is up: then the arm is drawn here. `busy` hands
-- don't reach for anything.
function FreeHand.step(world: CFrame, from: Vector3?, busy: boolean): Vector3?
	local now = reach
	if now == nil then
		return from
	end
	local t = os.clock() - now.since
	if busy or t >= ReachPose.TIMES[now.kind] then
		clear()
		return from
	end
	local pose = ReachPose.solve(now.kind, t, from or ReachPose.AWAY, world:PointToObjectSpace(now.spot))
	if now.item then
		now.item:place(if pose.item then world * pose.item * now.held else CFrame.new(0, -5000, 0))
	end
	if from == nil then
		local sleeves = now.sleeves or Sleeves.new(workspace.CurrentCamera)
		now.sleeves = sleeves
		local left = HandPose.LEFT
		sleeves:show("Left", ArmPose.solve(left.shoulder, pose.hand, left.pole), world)
	elseif now.sleeves then
		now.sleeves:destroy()
		now.sleeves = nil
	end
	if now.done and t >= ReachPose.DONE[now.kind] then
		local done = now.done
		now.done = nil
		done()
	end
	return pose.hand
end

return FreeHand
