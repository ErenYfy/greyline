--!strict
-- What others see of someone's arms, and the player's own hands with medicine.
local harness = require("./harness")
local Grenades = harness.shared("Grenades")
local ActPose = harness.shared("View/ActPose")
local HandSounds = harness.shared("HandSounds")
local Items = harness.shared("Items")
local Melee = harness.shared("Melee")
local ReachPose = harness.shared("View/ReachPose")
local UsePose = harness.shared("View/UsePose")
local Using = harness.shared("Health/Using")
local Vector3 = harness.Vector3

local MOVES = { "wrap", "strap", "splint", "inject", "taste", "share", "kit", "sew", "set", "photo" }
local SHOULDER = Vector3.new(1, 0, 0) -- from the middle between them, on the R15 body

-- No hand moves faster than an arm could. `pose` gives a point or nil.
local function smooth(what: string, seconds: number, pose: (now: number) -> any, limit: number)
	local before: any = nil
	for i = 0, math.round(seconds * 120) do
		local point = pose(i / 120)
		if point and before then
			local speed = (point - before).Magnitude * 120
			assert(speed < limit, `{what} jumps: {speed} studs per second at {i / 120}`)
		end
		before = point
	end
end

-- An item with all the meshes its move works, one above the other.
local function shapeOf(use: any): any
	local pieces: any = { Item_Body = { middle = Vector3.new(0, 0.2, 0), size = Vector3.new(0.3, 0.4, 0.3) } }
	for i, name in { use.pouch or "", use.piece or "" } do
		if name ~= "" then
			pieces[name] = { middle = Vector3.new(0, 0.1 + 0.2 * i, 0), size = Vector3.new(0.3, 0.1, 0.2) }
		end
	end
	return { size = Vector3.new(0.3, 0.5, 0.3), pieces = pieces }
end

return {
	["everything to treat with, eat or drink has a move and a sound"] = function()
		for _, def in Items.list do
			if def.medical or def.food then
				assert(Using.known(def.id), `{def.id} has no move`)
				local use = Using.get(def.id)
				assert(
					table.find(MOVES, use.move) and HandSounds[use.sound],
					`{def.id}: {use.move} {use.sound}`
				)
			end
		end
	end,
	["the hands come from out of view and go back there, whatever they use"] = function()
		for _, def in Items.list do
			local seconds = if def.medical then def.medical.time elseif def.food then def.food.time else 5
			local use = Using.get(def.id, not (def.medical or def.food))
			local shape = shapeOf(use)
			local function at(now: number): any
				return UsePose.solve(use, now, seconds, shape)
			end
			for _, now in { 0, seconds } do
				local pose = at(now)
				assert(pose.item.Position.Y < -1.5, `{def.id} is in view at {now}`)
			end
			for _, side in { "right", "left" } do
				smooth(`{def.id} {side}`, seconds, function(now)
					return at(now)[side]
				end, 21)
			end
			smooth(def.id, seconds, function(now)
				return at(now).item * (shape.pieces[use.piece or ""] or shape.pieces.Item_Body).middle
			end, 21)
		end
	end,
	["an item whose model isn't there yet can still be used"] = function()
		for _, def in Items.list do
			local shape = { size = Vector3.one * 0.3, pieces = {} }
			UsePose.solve(Using.get(def.id, true), 1, 3, shape)
		end
	end,
	["the free hand leaves the gun and comes back to it"] = function()
		local gun = Vector3.new(-0.1, -0.4, -1.5)
		for kind, time in ReachPose.TIMES do
			assert(ReachPose.DONE[kind] < time)
			for _, spot in { Vector3.new(0.5, -1, -4), Vector3.new(-3, -3, -1), Vector3.new(0, 0, 2) } do
				for _, from in { gun, ReachPose.AWAY } do
					local function hand(now: number): any
						return ReachPose.solve(kind, now, from, spot).hand
					end
					assert((hand(0) - from).Magnitude < 1e-3 and (hand(time) - from).Magnitude < 1e-3, kind)
					smooth(kind, time, hand, 17)
				end
			end
		end
	end,
	["hands move smoothly from outside and from inside"] = function()
		for _, move in MOVES do
			smooth(move, 5, function(now)
				return ActPose.use(move, now).right
			end, 13)
		end
		for _, weapon in Melee.list do
			for _, attack in { weapon.quick, weapon.heavy } do
				smooth(weapon.id, attack.time, function(now)
					return ActPose.swing(attack.move, now / attack.time, nil).right
				end, 60)
			end
		end
	end,
	["a throw follows the pull, and lets go in front"] = function()
		assert(ActPose.PULL == Grenades.PULL)
		for _, toss in { false, true } do
			local ready, first = ActPose.pull(5), ActPose.throw(0, toss)
			assert((ready.right - first.right).Magnitude < 0.01, "jumps into the throw")
			local release = ActPose.throw(ActPose.THROW * 0.36, toss)
			assert(release.right.Z < -1.2 and release.item == nil, "doesn't let go in front")
		end
	end,
	["targets out of reach are pulled in"] = function()
		local far = ActPose.within(SHOULDER, 2, Vector3.new(1, 0, -9))
		assert((far - SHOULDER).Magnitude < 2 and far.Z < -1.9)
		local close = Vector3.new(0.5, -0.5, -1)
		assert(ActPose.within(SHOULDER, 2, close) == close)
	end,
}
