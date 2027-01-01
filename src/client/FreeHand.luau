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
	spot: Vector3 | (() -> Vector3), -- in the world; what moves says where it is now
	since: number,
	item: ItemView.ItemView?,
	held: CFrame?, -- puts the item's middle at 0 and its front ahead, once its model is here
	sleeves: Sleeves.Sleeves?, -- when there's no gun whose arm could do it
	done: (() -> ())?,
	still: (() -> boolean)?, -- it stays where it is for as long as this says so
	stays: number, -- seconds into the move, where it does that
	lets: number?, -- seconds until it lets go of what it pulls
}

local BIGGEST = 1.1 -- studs; more doesn't fit into one hand

local OWN: { [string]: boolean } = { down = true, up = true, cap = true, switch = true }

local reach: Reach? = nil
local over: Vector3? = nil -- what they bend over, in the world
local inside: ReachPose.Into? = nil -- and how they look into it

-- `done` runs in here too, so what it asks for has to find the hand empty.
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
function FreeHand.reach(
	kind: ReachPose.Kind,
	spot: Vector3 | (() -> Vector3),
	id: string?,
	done: (() -> ())?,
	lets: number?
)
	clear()
	local def = if id then Items.get(id) else nil
	reach = {
		kind = kind,
		spot = spot,
		since = os.clock(),
		item = if id and def and def.gun == nil then ItemView.world(id) else nil,
		held = nil,
		sleeves = nil,
		done = done,
		still = nil,
		stays = 0,
		lets = lets,
	}
end

-- To something they wear or hold: `at` says where it is, seen from the eyes.
-- While a hand is on its way there already, nothing happens.
function FreeHand.own(kind: ReachPose.Kind, at: () -> Vector3, done: () -> ())
	local now = reach
	if now and OWN[now.kind] then
		return
	end
	FreeHand.reach(kind, function()
		return workspace.CurrentCamera.CFrame * at()
	end, nil, done)
end

-- The hand stays where it is right now, or where it is `at` seconds into its
-- move, on something that may move, until `still` says no or something else
-- needs it.
function FreeHand.linger(still: () -> boolean, at: number?)
	if reach then
		reach.still, reach.stays = still, at or 0
	end
end

-- How the hand holds it. The model may come after the hand has set off.
local function fit(now: Reach, item: ItemView.ItemView): CFrame?
	local shape = item:shape()
	local size = shape.size
	if next(shape.pieces) == nil then
		return nil
	elseif math.max(size.X, size.Y, size.Z) > BIGGEST then
		item:destroy()
		now.item = nil
		return nil
	end
	return ReachPose.held(now.kind, size)
end

-- They bend over this place, or stand up again. client/Mover moves the head.
function FreeHand.bend(spot: Vector3?, into: ReachPose.Into?)
	over, inside = spot, into
end

function FreeHand.bent(): (Vector3?, ReachPose.Into?)
	return over, inside
end

-- What it's doing right now.
function FreeHand.kind(): ReachPose.Kind?
	return if reach then reach.kind else nil
end

-- Where the left hand goes this frame, in camera space. `from` is where the gun
-- wants it, nil when no gun is up: then the arm is drawn here. `busy` hands
-- don't reach for anything. The second is how far the shoulder comes along.
function FreeHand.step(world: CFrame, from: Vector3?, busy: boolean, dt: number): (Vector3?, ReachPose.Pose?)
	local now = reach
	if now == nil then
		return from, nil
	end
	if now.still then
		if now.still() then
			if os.clock() - now.since > now.stays then
				now.since += dt
			end
		else
			now.still = nil
		end
	end
	local t = os.clock() - now.since
	if busy or t >= ReachPose.TIMES[now.kind] then
		clear()
		return from, nil
	end
	local place = now.spot
	local spot = if type(place) == "function" then place() else place
	local pose =
		ReachPose.solve(now.kind, t, from or ReachPose.AWAY, world:PointToObjectSpace(spot), now.lets)
	if now.item then
		now.held = now.held or fit(now, now.item)
	end
	if now.item then
		local held = now.held
		now.item:place(if pose.item and held then world * pose.item * held else CFrame.new(0, -5000, 0))
	end
	if from == nil then
		local sleeves = now.sleeves or Sleeves.new(workspace.CurrentCamera)
		now.sleeves = sleeves
		local left = HandPose.LEFT
		sleeves:show(
			"Left",
			ArmPose.solve(ReachPose.shoulder(left.shoulder, pose), pose.hand, left.pole),
			world
		)
	elseif now.sleeves then
		now.sleeves:destroy()
		now.sleeves = nil
	end
	if now.done and t >= ReachPose.DONE[now.kind] then
		local done = now.done
		now.done = nil
		done()
	end
	return pose.hand, pose
end

return FreeHand
