--!strict
-- Grenades and melee weapons: the rules, and the moves of the hands.
local harness = require("./harness")
local ArmPose = harness.shared("View/ArmPose")
local Blast = harness.shared("Grenades/Blast")
local Cloud = harness.shared("Grenades/Cloud")
local Flash = harness.shared("Grenades/Flash")
local Flight = harness.shared("Grenades/Flight")
local Grenades = harness.shared("Grenades")
local HandPose = harness.shared("View/HandPose")
local Items = harness.shared("Items")
local Melee = harness.shared("Melee")
local Vector3 = harness.Vector3
local near = harness.near

-- Flat ground at 0 and, if given, a wall at this Z.
local function room(wall: number?): any
	return function(from: any, move: any): any
		if move.Y < 0 and from.Y >= 0 and from.Y + move.Y < 0 then
			return { Position = from + move * (from.Y / -move.Y), Normal = Vector3.yAxis }
		end
		if wall and move.Z < 0 and from.Z >= wall and from.Z + move.Z < wall then
			return { Position = from + move * ((from.Z - wall) / -move.Z), Normal = Vector3.zAxis }
		end
		return nil
	end
end

local function fly(flight: any, cast: any, seconds: number, dt: number)
	for _ = 1, math.round(seconds / dt) do
		Flight.step(flight, dt, cast)
	end
end

local FORWARD = Vector3.new(0, 0, -1)
local frag = Grenades.get("grenade_frag").frag

return {
	["every grenade and melee weapon can be carried, and the other way round"] = function()
		for field, list in { grenade = Grenades.list, melee = Melee.list } do
			for _, thing in list do
				local def = Items.get(thing.id)
				assert(def and def[field] == thing.id, `{thing.id} is no item`)
				assert(#def.short <= 12, `{def.short} is too long for its square`)
			end
		end
	end,
	["a throw goes about 25 metres and comes to rest"] = function()
		local flight = Flight.new(Vector3.new(0, 4.5, 0), Grenades.velocity(FORWARD, false))
		fly(flight, room(), 4, 1 / 60)
		assert(flight.resting and flight.bounces >= 2, "still moving")
		near(-flight.position.Z / 3.57, 25, 8, "metres")
		near(flight.position.Y, 0.13, 0.02, "height")
		local short = Flight.new(Vector3.new(0, 4.5, 0), Grenades.velocity(FORWARD, true))
		fly(short, room(), 4, 1 / 60)
		assert(-short.position.Z < -flight.position.Z / 2, "the toss isn't short")
	end,
	["it bounces back off a wall and never goes through"] = function()
		local flight = Flight.new(Vector3.new(0, 4.5, 0), Grenades.velocity(FORWARD, false))
		local cast = room(-12)
		for _ = 1, 240 do
			Flight.step(flight, 1 / 60, cast)
			assert(flight.position.Z > -12 and flight.position.Y > 0, "left the room")
		end
		assert(flight.resting and flight.bounces >= 2)
	end,
	["a slow and a fast computer see the same flight"] = function()
		local slow = Flight.new(Vector3.new(0, 4.5, 0), Grenades.velocity(FORWARD, false))
		local fast = Flight.new(Vector3.new(0, 4.5, 0), Grenades.velocity(FORWARD, false))
		fly(slow, room(-30), 3, 1 / 20)
		fly(fast, room(-30), 3, 1 / 144)
		assert((slow.position - fast.position).Magnitude < 1.1, "they drift apart")
	end,
	["fragments thin out with distance"] = function()
		local function middle(): number
			return 0.5
		end
		local last = math.huge
		for _, distance in { 4, 12, 24, 40, 79 } do
			local hits = 0
			for i = 0, 99 do
				hits += Blast.hits(frag, 2, distance, function()
					return i / 100
				end)
			end
			assert(hits <= last, "more hits further away")
			last = hits
		end
		assert(Blast.hits(frag, 2, 5, middle) >= 4 and Blast.hits(frag, 2, 80, middle) == 0)
		assert(Blast.pressure(frag, 0) == 75 and Blast.pressure(frag, 14) == 0)
	end,
	["looking away from a flash saves most of the sight"] = function()
		local eye, bang = Vector3.zero, Vector3.new(0, 0, -20)
		local into = Flash.exposure(eye, FORWARD, bang)
		local away = Flash.exposure(eye, -FORWARD, bang)
		assert(into > 0.9 and away < 0.15, `{into} {away}`)
		assert(Flash.exposure(eye, FORWARD, Vector3.new(0, 0, -200)) == 0)
	end,
	["smoke hides what's behind it until it's gone"] = function()
		local smoke, spot = Grenades.get("grenade_smoke").smoke, Vector3.new(0, 0, -30)
		local from, to = Vector3.new(0, 5, 0), Vector3.new(0, 5, -60)
		local function hidden(age: number, target: any): boolean
			return Cloud.hides(spot, Cloud.radius(smoke, age), from, target)
		end
		assert(not hidden(0, to) and hidden(10, to) and not hidden(46, to))
		assert(not hidden(10, Vector3.new(0, 5, -10)), "hides what stands before it")
		assert(not hidden(10, Vector3.new(60, 5, -60)), "hides what's beside it")
	end,
	["heavy swings are slower and hurt more"] = function()
		for _, weapon in Melee.list do
			assert(weapon.heavy.time > weapon.quick.time and weapon.heavy.damage > weapon.quick.damage)
			assert(weapon.reach > 2.9 and weapon.reach < 4.8, `{weapon.id} reaches {weapon.reach}`)
		end
	end,
	["hands stay on the weapon and move without jumps"] = function()
		for _, weapon in Melee.list do
			for _, attack in { weapon.quick, weapon.heavy } do
				local before: any = nil
				for i = 0, 200 do
					local pose = HandPose.swing(attack.move, i / 200, weapon.points, weapon.twoHands)
					local grip = pose.item * weapon.points.grip
					assert((grip - pose.right).Magnitude < 0.2, `{weapon.id} is out of the hand`)
					assert((pose.left ~= nil) == weapon.twoHands)
					if pose.left then
						local arm = ArmPose.solve(HandPose.LEFT.shoulder, pose.left, HandPose.LEFT.pole)
						assert(arm.stretched < 0.9, `{weapon.id}: left arm {arm.stretched}`)
					end
					if before then
						assert((pose.right - before).Magnitude < 0.12, `{weapon.id} jumps at {i / 200}`)
					end
					before = pose.right
				end
				local first = HandPose.swing(attack.move, 0, weapon.points, weapon.twoHands)
				assert(first.right.Y < -1.5 and before.Y < -1.5, "starts or ends in view")
			end
		end
	end,
	["a blow and a throw go on through, and the head comes back"] = function()
		local function speed(pose: (number) -> any, at: number): number
			return (pose(at + 0.004).right - pose(at - 0.004).right).Magnitude / 0.008
		end
		local function check(what: string, at: number, pose: (number) -> any)
			assert(speed(pose, at) > 2, `{what} stops dead: {speed(pose, at)} studs in its whole time`)
			assert(pose(0).head.Magnitude < 1e-6 and pose(1).head.Magnitude < 1e-6, what)
			local most = 0
			for i = 0, 100 do
				most = math.max(most, math.deg(pose(i / 100).head.Magnitude))
			end
			assert(most > 0.8 and most < 6, `{what} turns the view by {most}`)
		end
		local weapon = Melee.get("melee_k4")
		for _, move in { "slash", "back", "chop" } do
			check(move, Melee.IMPACT, function(at)
				return HandPose.swing(move, at, weapon.points, false)
			end)
		end
		for _, toss in { false, true } do
			check(if toss then "toss" else "throw", HandPose.RELEASE, function(at)
				return HandPose.throw(at, 0.11, toss)
			end)
		end
	end,
	["at the moment it lands the tip points ahead, near the middle"] = function()
		for _, weapon in Melee.list do
			for _, attack in { weapon.quick, weapon.heavy } do
				local pose = HandPose.swing(attack.move, Melee.IMPACT, weapon.points, weapon.twoHands)
				local tip = pose.item * (weapon.points.grip - Vector3.new(0, 0, weapon.points.length))
				assert(tip.Z < -1.6, `{weapon.id} {attack.move}: tip at {tip}`)
				near(tip.X / -tip.Z, 0, 0.4, `{weapon.id} {attack.move} sideways`)
				near(tip.Y / -tip.Z, 0, 0.35, `{weapon.id} {attack.move} up or down`)
			end
		end
	end,
	["the pin comes out with the other hand, and the throw follows on"] = function()
		for _, kind in Grenades.list do
			if kind.light then
				continue
			end
			local function pull(progress: number): any
				return HandPose.pull(progress, kind.middle)
			end
			local start, ready = pull(0), pull(1)
			assert(next(start.loose) == nil and start.right.Y < -1.5 and start.left)
			assert(
				ready.loose.Item_Ring == false and ready.loose.Item_Clip == false,
				"pin or clip still there"
			)
			assert(ready.loose.Item_Lever == nil, "nobody holds the lever")
			assert(ready.left == nil)
			-- The clip goes first, or it looks as if the pin is still in.
			local first = pull(0.5)
			assert(first.loose.Item_Clip and first.loose.Item_Ring == nil)
			local before, after = pull(HandPose.RING_OFF - 0.001), pull(HandPose.RING_OFF)
			assert((before.left - after.left).Magnitude < 0.02, "the hand jumps with the ring")
			local out = pull(0.75)
			assert(out.loose.Item_Ring and (out.loose.Item_Ring.Position - out.left).Magnitude < 0.2)
			for _, toss in { false, true } do
				local first = HandPose.throw(0, kind.middle, toss)
				assert((first.right - ready.right).Magnitude < 0.01, "jumps into the throw")
				assert(first.loose.Item_Lever == nil, "the lever flies too early")
				assert(HandPose.throw(0.4, kind.middle, toss).loose.Item_Lever, "the lever stays on")
				assert(HandPose.throw(1, kind.middle, toss).right.Y < -1.5, "stays in view")
			end
		end
	end,
	["a flare is struck and a light stick bent, smoothly and in reach"] = function()
		for _, id in { "light_flare", "light_stick" } do
			local kind = Grenades.get(id)
			local before: any = nil
			for i = 0, 300 do
				local pose = HandPose.ready(kind, i / 300)
				for side, at in { Right = pose.right, Left = pose.left } do
					local from = if side == "Left" then HandPose.LEFT else HandPose.RIGHT
					local arm = ArmPose.solve(from.shoulder, at, from.pole)
					assert(arm.stretched < 1, `{id}: {side} arm {arm.stretched} at {i / 300}`)
				end
				if before then
					assert((pose.right - before.right).Magnitude < 0.05, `{id}: jumps at {i / 300}`)
					if pose.left and before.left then
						local far = (pose.left - before.left).Magnitude
						assert(far < 0.07, `{id}: the left hand jumps {far} at {i / 300}`)
					end
				end
				before = pose
			end
			assert(before.left == nil)
			local throw = HandPose.throw(0, kind.middle, false)
			assert((throw.right - before.right).Magnitude < 0.01 and throw.loose.Item_Cap == false)
			-- Lit only once the cap has gone over it.
			local light = kind.light
			assert(light.lit < 1 and light.range <= 60)
			assert(Grenades.glow(kind, light.seconds) == 1 and Grenades.glow(kind, 0) == 0)
		end
	end,
}
