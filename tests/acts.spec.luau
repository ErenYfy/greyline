--!strict
-- What others see of someone's arms, and the player's own hands with medicine.
local harness = require("./harness")
local ArmPose = harness.shared("View/ArmPose")
local HandPose = harness.shared("View/HandPose")
local Grenades = harness.shared("Grenades")
local ActPose = harness.shared("View/ActPose")
local HandSounds = harness.shared("HandSounds")
local Items = harness.shared("Items")
local Melee = harness.shared("Melee")
local ReachPose = harness.shared("View/ReachPose")
local Kneel = harness.shared("View/Kneel")
local UsePose = harness.shared("View/UsePose")
local Using = harness.shared("Health/Using")
local CFrame, Vector3 = harness.CFrame, harness.Vector3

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

-- Whether a point is in a wide picture.
local function seen(point: any): boolean
	local deep = -point.Z
	return deep > 0.05 and math.abs(point.X) < 1.3 * deep and math.abs(point.Y) < 0.7 * deep
end

return {
	["the open end of a sleeve stays out of the picture"] = function()
		local bad = {}
		for _, def in Items.list do
			if def.medical or def.food then
				local seconds = if def.medical then def.medical.time else def.food.time
				local use = Using.get(def.id)
				local worst, when = 0, 0
				for i = 0, math.floor(seconds * 30) do
					local pose = UsePose.solve(use, i / 30, seconds, shapeOf(use))
					for name, hand in { LEFT = pose.left or false, RIGHT = pose.right or false } do
						if hand then
							local from = (if name == "LEFT" then pose.from else pose.fromRight)
								or HandPose[name]
							local fore = ArmPose.solve(from.shoulder, hand, from.pole).fore
							local ends = fore.cframe * Vector3.new(0, 0, fore.size.Z / 2)
							if seen(ends) and fore.cframe.ZVector:Dot(ends) < 0 then
								worst += 1
								when = i / 30
								bad[`{def.id} {name}`] = `{worst} at {when}: {ends}`
							end
						end
					end
				end
			end
		end
		local lines = {}
		for name, text in bad do
			table.insert(lines, `{name}: {text}`)
		end
		assert(#lines == 0, table.concat(lines, "\n"))
	end,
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
	["a leg is one's own: seen from above, its knee under the view"] = function()
		local use, seconds = Using.get("bandage"), 3
		for zone, side in { leftLeg = -1, rightLeg = 1 } do
			local pose = UsePose.solve(use, seconds * 0.6, seconds, shapeOf(use), zone)
			local leg = pose.leg
			local half = leg.cframe.LookVector * leg.size.Z / 2
			local boot, knee = leg.cframe.Position + half, leg.cframe.Position - half
			assert(boot.Z < knee.Z - 1, "it goes away from the eyes")
			-- Also with the widest view there is, 90 degrees.
			assert(knee.Y / -knee.Z < -1 and boot.Y / -boot.Z > -0.6, `{knee} {boot}`)
			assert(knee.X * side > 0 and pose.kneel > 0.95)
		end
		assert(UsePose.solve(use, 2, seconds, shapeOf(use), "leftArm").kneel == nil)
	end,

	["one goes down on a knee softly and comes back, and never looks at one's own chin"] = function()
		local kneel, last = Kneel.new(), 0
		for i = 1, 120 do
			local turn, sinks = Kneel.step(kneel, if i <= 60 then 1 else 0, 0, 0, 1 / 60)
			assert(math.abs(turn - last) < math.rad(2.6), `{math.deg(turn - last)} degrees in one frame`)
			last = turn
			if i == 60 then
				assert(math.deg(turn) < -25 and math.deg(turn) > -35 and sinks > 1)
			end
		end
		assert(math.abs(last) < math.rad(0.5))
		kneel.at = 1
		assert(Kneel.step(kneel, 1, math.rad(-75), 0, 0) == 0)
		assert(math.rad(-45) + Kneel.step(kneel, 1, math.rad(-45), 0, 0) >= math.rad(-60))
		local _, sinks = Kneel.step(kneel, 1, 0, 1, 0)
		assert(sinks == 0, "whoever lies can't go lower")
	end,

	["a hurt leg or right arm is treated where it is, as smoothly"] = function()
		for _, id in { "bandage", "tourniquet", "splint", "splint_alu", "medkit_field", "surgery_suture" } do
			local seconds, use = Items.get(id).medical.time, Using.get(id)
			local shape = shapeOf(use)
			for _, zone in { "leftLeg", "rightLeg", "rightArm" } do
				local function at(now: number): any
					return UsePose.solve(use, now, seconds, shape, zone)
				end
				local late = at(seconds * 0.8)
				assert((late.leg ~= nil) == (zone ~= "rightArm"), `{id} {zone}`)
				if zone == "rightArm" then
					local usual = UsePose.solve(use, seconds * 0.8, seconds, shape)
					assert((late.right - usual.left * Vector3.new(-1, 1, 1)).Magnitude < 1e-4)
				end
				for _, side in { "right", "left" } do
					smooth(`{id} {zone} {side}`, seconds, function(now)
						return at(now)[side]
					end, 21)
				end
				smooth(`{id} {zone} leg`, seconds, function(now)
					local leg = at(now).leg
					return leg and leg.cframe.Position
				end, 21)
			end
		end
	end,
	["the stitches show how far it is"] = function()
		local use = Using.get("surgery_suture")
		local function stitches(share: number): number
			local count = 0
			for _, bit in UsePose.solve(use, 18 * share, 18, shapeOf(use)).bits do
				if bit.kind == "thread" and bit.size.Z < 0.02 then
					count += 1
				end
			end
			return count
		end
		local before = -1
		for _, share in { 0.1, 0.3, 0.5, 0.65, 0.8 } do
			local now = stitches(share)
			assert(now > before, `{now} at {share}`)
			before = now
		end
		assert(stitches(0.95) == 0, "a bandage goes over them")
	end,
	["every sound comes at the moment the hand gets there"] = function()
		local function moved(id: string, name: string, length: number, what: (pose: any) -> any)
			local use = Using.get(id)
			local shape = shapeOf(use)
			local found = 0
			for _, beat in UsePose.beats(use, length, shape) do
				if beat.sound == name then
					found += 1
					local before = what(UsePose.solve(use, beat.at - 0.12, length, shape))
					local after = what(UsePose.solve(use, beat.at + 0.12, length, shape))
					assert((after - before).Magnitude > 0.02, `{id}: nothing happens at {name}`)
				end
			end
			assert(found > 0, `{id} never makes {name}`)
		end
		-- The roll leaves its pouch, the cap turns and comes off, the needle goes in.
		moved("bandage", "pouch_tear", 3, function(pose)
			return pose.item.Position - pose.pieces.Item_Pouch.Position
		end)
		for _, name in { "cap_twist", "cap_off" } do
			moved("water_bottle", name, 4, function(pose)
				local cap = pose.item:Inverse() * pose.pieces.Item_Cap
				return cap.Position + cap.LookVector
			end)
		end
		moved("painkiller_numbra", "injector_hit", 2, function(pose)
			return pose.item.Position - pose.left
		end)
		moved("tourniquet", "rod_twist", 4, function(pose)
			return (pose.item:Inverse() * pose.pieces.Item_Rod).LookVector
		end)
	end,
	["sounds are in order and inside the time it takes"] = function()
		for _, def in Items.list do
			local seconds = if def.medical then def.medical.time elseif def.food then def.food.time else 5
			local use = Using.get(def.id, not (def.medical or def.food))
			local last = 0
			for _, beat in UsePose.beats(use, seconds, shapeOf(use)) do
				assert(beat.at >= last and beat.at <= seconds, def.id)
				last = beat.at
			end
			for _, other in use.gives or {} do
				assert(Items.get(other), `{def.id} gives {other}`)
			end
		end
	end,
	["a bandage grows round the arm, a tourniquet gets tight"] = function()
		local function widest(id: string, now: number, length: number): number
			local use = Using.get(id)
			local most = 0
			for _, bit in UsePose.solve(use, now, length, shapeOf(use)).bits or {} do
				most = math.max(most, bit.size.X)
			end
			return most
		end
		assert(widest("bandage", 0.8, 3) == 0 and widest("bandage", 2.4, 3) > 0.38)
		assert(widest("tourniquet", 0.8, 4) > widest("tourniquet", 1.6, 4))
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
					smooth(kind, time, hand, if kind == "brace" then 22 else 17) -- a runner slaps it on the wall
				end
			end
		end
	end,
	["they bend over what is low, and the arm stays short and out of its way"] = function()
		local eyes = Vector3.new(0, 4.6, 0)
		for _, thing in { Vector3.new(0, 1, -4.5), Vector3.new(0.4, 0.4, -5), Vector3.new(-0.5, 1, -3.9) } do
			local to = thing - eyes
			local pitch = CFrame.Angles(0, math.atan2(-to.X, -to.Z), 0)
				* CFrame.Angles(math.asin(to.Unit.Y), 0, 0)
			local head = ReachPose.bend(to)
			assert(head.Y < 0 and head.Magnitude < 1.6, tostring(head))
			assert((to - head).Magnitude < (to).Magnitude - 0.5)
			local spot = pitch:PointToObjectSpace(to - head)
			for now = 0.25, 0.65, 0.05 do
				-- The lid takes the handle up with it.
				local up = Vector3.new(0, (now - 0.2) * 3, 0)
				local pose = ReachPose.solve("pull", now, ReachPose.AWAY, spot + up, 0.65)
				local arm = ArmPose.solve(
					ReachPose.shoulder(HandPose.LEFT.shoulder, pose),
					pose.hand,
					HandPose.LEFT.pole
				)
				assert(pose.hand.Y / -pose.hand.Z <= -0.09, "in front of what they look for")
				local elbow = (arm.fore.cframe * CFrame.new(0, 0, arm.fore.size.Z / 2)).Position
				assert(elbow.Y / -elbow.Z < -0.7, `the elbow is in the picture: {elbow}`)
			end
		end
		assert(ReachPose.bend(Vector3.new(0, -2, -3)) == Vector3.zero, "a shelf needs no bending")
		-- Into a till on a counter one looks from above: higher and nearer.
		local till = ReachPose.bend(Vector3.new(0, -1.4, -3.5), "above")
		assert(till.Y > 0.3 and till.Z < -0.5 and till.Magnitude < 1.1, tostring(till))
		local oven = ReachPose.bend(Vector3.new(0, -3.2, -3), "front")
		assert(oven.Y < -1.3 and oven.Z == 0, tostring(oven))
		assert(ReachPose.bend(Vector3.new(0, -2, -3), "front") == Vector3.zero)
		-- What they kneel before stays where it was in the picture.
		local safe = Vector3.new(0, -3.2, -3)
		local down = ReachPose.tilt(safe, ReachPose.bend(safe, "front"))
		assert(down > math.rad(20) and down < math.rad(50), tostring(math.deg(down)))
		assert(ReachPose.tilt(safe, Vector3.zero) == 0)
	end,
	["a hand on the helmet leaves the picture, one on a switch stays by the gun"] = function()
		local gun = Vector3.new(-0.1, -0.4, -1.5)
		local function above(at: any): number
			return at.Y / -at.Z -- 0.7 is the top edge of the picture
		end
		local down = ReachPose.solve("down", ReachPose.DONE.down, gun, Vector3.zero).hand
		local up = ReachPose.solve("up", ReachPose.DONE.up, gun, Vector3.zero).hand
		assert(above(down) > 0.7 and math.abs(above(up)) < 0.2)
		for i = 0, 42 do
			local hand = ReachPose.solve("switch", i / 100, gun, Vector3.new(0.4, -0.2, -3)).hand
			assert((hand - gun).Magnitude < 0.4, "lets go of the gun")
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
