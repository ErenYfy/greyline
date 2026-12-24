--!strict
-- What others see of someone's arms, and the player's own hands with medicine.
local harness = require("./harness")
local Grenades = harness.shared("Grenades")
local ActPose = harness.shared("View/ActPose")
local HandPose = harness.shared("View/HandPose")
local HandSounds = harness.shared("HandSounds")
local Items = harness.shared("Items")
local Melee = harness.shared("Melee")
local Using = harness.shared("Health/Using")
local Vector3 = harness.Vector3

local MOVES = { "wrap", "swallow", "inject", "kit" }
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

-- Distance from a point to an item of this size standing on its foot.
local function gap(item: any, size: any, point: any): number
	local at = item:PointToObjectSpace(point) - Vector3.new(0, size.Y / 2, 0)
	return Vector3.new(
		math.max(0, math.abs(at.X) - size.X / 2),
		math.max(0, math.abs(at.Y) - size.Y / 2),
		math.max(0, math.abs(at.Z) - size.Z / 2)
	).Magnitude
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
	["the hands touch what they use"] = function()
		-- Small, flat, tall and big, like the real models.
		for _, size in
			{
				Vector3.new(0.55, 0.19, 0.58),
				Vector3.new(0.6, 0.09, 0.23),
				Vector3.new(0.24, 0.76, 0.24),
				Vector3.new(1.25, 0.83, 0.7),
			}
		do
			for _, move in MOVES do
				for i = 0, 120 do
					local pose = HandPose.use(move, i / 30, size)
					local hand = if move == "kit" then pose.left else pose.right
					local away = gap(pose.item, size, hand)
					assert(away < 0.19, `{move}: {away} studs between hand and item`)
				end
			end
		end
	end,
	["hands move smoothly from outside and from inside"] = function()
		local size = Vector3.new(0.5, 0.3, 0.5)
		for _, move in MOVES do
			smooth(move, 5, function(now)
				return HandPose.use(move, now, size).right
			end, 13)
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
	["a reload goes to the vest and back with the magazine out"] = function()
		local start, inGun = ActPose.reload(0)
		local middle, out = ActPose.reload(0.37)
		local last, back = ActPose.reload(1)
		assert(start == 0 and inGun and middle == 1 and not out and last == 0 and back)
	end,
}
