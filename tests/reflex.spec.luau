--!strict
-- What bodies do without being told to: jerk, duck, limp, hunch, fidget and fall.
local harness = require("./harness")
local near = harness.near
local Body = harness.shared("Health/Body")
local BodyMotion = harness.shared("View/BodyMotion")
local BodyPose = harness.shared("View/BodyPose")
local Collapse = harness.shared("Health/Collapse")
local Guns = harness.shared("Guns")
local Reflex = harness.shared("View/Reflex")
local Stance = harness.shared("View/Stance")
local Shown = harness.shared("Health/Shown")
local Zones = harness.shared("Health/Zones")
local Vector3 = harness.Vector3

local RIFLE = assert(Guns.get("vk47_bastion"))
local FRONT = Vector3.new(0, 0, 1) -- the way a bullet from ahead goes

local function someone(seed: number?, kind: string?): any
	local motion = BodyMotion.new()
	motion.seed = seed or 1
	return { motion = motion, reflex = Reflex.new(seed or 1, kind), parts = {} }
end

-- Plays `seconds`, and calls `see` with every frame.
local function play(
	who: any,
	seconds: number,
	how: any,
	see: ((parts: any, solved: any) -> ())?,
	rate: number?
)
	local dt = 1 / (rate or 60)
	for _ = 1, math.round(seconds / dt) do
		local low = how.low ~= false
		local solved = BodyMotion.step(who.motion, {
			velocity = Vector3.new(0, 0, -(how.speed or 0)),
			turned = 0,
			crouch = how.crouch or 0,
			prone = how.prone == true,
			lean = 0,
			aside = 0,
			pitch = 0,
			gun = if how.bare then nil else RIFLE,
			low = low,
			stow = false,
			limp = how.limp,
		}, dt)
		Reflex.step(who.reflex, {
			speed = who.motion.velocity.Magnitude,
			phase = who.motion.phase,
			prone = how.prone == true,
			low = low,
			busy = false,
			calm = how.calm == true,
			hurt = how.hurt or 0,
			wound = how.wound,
			glance = who.motion.glance,
			idle = how.idle,
			wall = how.wall,
			near = how.near or 1,
			rig = if how.bare then nil else RIFLE.rig,
			laid = how.laid,
			bed = how.bed,
		}, solved, dt)
		who.solved, who.parts = solved, BodyPose.parts(solved)
		if see then
			see(who.parts, solved)
		end
	end
end

local function hit(who: any, part: string, way: any)
	Reflex.hit(who.reflex, part, who.parts[part].Position - way.Unit * 0.5, way)
end

-- How far a part gets from where it was, and how far off it is after `seconds`.
local function moved(who: any, how: any, part: string, seconds: number): (number, number)
	local from = who.parts[part]
	local most, last = 0, 0
	play(who, seconds, how, function(parts)
		last = (parts[part].Position - from.Position).Magnitude
		most = math.max(most, last)
	end)
	return most, last
end

local AIM = { low = false }

return {
	["what is hit jerks, and has caught itself within a second"] = function()
		for _, part in { "Head", "UpperTorso", "LowerTorso", "LeftUpperArm", "RightLowerArm" } do
			local who = someone()
			play(who, 1, AIM)
			hit(who, part, FRONT)
			local most, last = moved(who, AIM, "Head", 0.9)
			assert(most > 0.06 and most < 0.9 and last < 0.06, `{part}: {most} then {last}`)
		end
		local who = someone()
		play(who, 1, AIM)
		hit(who, "RightUpperLeg", FRONT)
		local before = who.parts.LowerTorso.Position.Y
		local lowest = before
		play(who, 0.5, AIM, function(parts)
			lowest = math.min(lowest, parts.LowerTorso.Position.Y)
		end)
		assert(before - lowest > 0.2, "the leg doesn't give way")
	end,
	["the head goes the way the bullet went, further for a heavier one"] = function()
		local far = {}
		for i, way in { FRONT * 0.5, FRONT, -FRONT, Vector3.new(1, 0, 0) } do
			local who = someone()
			play(who, 1, AIM)
			local from = who.parts.Head * Vector3.new(0, 0.6, 0)
			hit(who, "Head", way)
			play(who, 0.06, AIM)
			far[i] = (who.parts.Head * Vector3.new(0, 0.6, 0) - from):Dot(way.Unit)
		end
		assert(far[2] > far[1] * 1.5 and far[1] > 0.05, `{far[1]} and {far[2]}`)
		assert(far[3] > 0.1 and far[4] > 0.1, `{far[3]} and {far[4]}`)
	end,
	["a whole magazine at once doesn't break anybody"] = function()
		local who = someone()
		play(who, 1, AIM)
		for i = 1, 40 do
			for _, part in { "Head", "UpperTorso", "RightUpperLeg", "LeftUpperArm" } do
				hit(who, part, Vector3.new(math.sin(i), 0, math.cos(i)) * 1.6 + FRONT)
			end
			play(who, 0.03, AIM, function(parts)
				assert(
					(parts.Head.Position - Vector3.new(0, 1.5, 0)).Magnitude < 2.9,
					`folded in half: {(parts.Head.Position - Vector3.new(0, 1.5, 0)).Magnitude}`
				)
				for name, joint in who.solved.joints do
					assert(joint.X == joint.X and joint.Position.Magnitude < 2, name)
				end
			end)
		end
		local _, last = moved(who, AIM, "Head", 1.2)
		assert(last < 3)
		assert(who.reflex.pushes.head.at.Magnitude < 0.01, "never comes to rest")
	end,
	["it looks the same at any frame rate"] = function()
		local ends = {}
		for i, rate in { 20, 60, 240 } do
			local who = someone()
			play(who, 1, AIM, nil, rate)
			hit(who, "UpperTorso", FRONT)
			play(who, 0.1, AIM, nil, rate)
			ends[i] = who.parts.Head.Position
		end
		assert((ends[1] - ends[3]).Magnitude < 0.03 and (ends[2] - ends[3]).Magnitude < 0.03)
	end,
	["the feet stay on the ground and the hands on the gun"] = function()
		for _, how in { AIM, { calm = true }, { hurt = 1 }, { crouch = 1, low = false } } :: { any } do
			for _, kind in { "loose", "drilled", "guard", "nobody" } do
				local who = someone(3, kind)
				play(who, 1.5, how)
				local left, right = who.parts.LeftFoot.Position, who.parts.RightFoot.Position
				hit(who, "UpperTorso", FRONT)
				hit(who, "LeftUpperLeg", FRONT)
				Reflex.crack(who.reflex, 1)
				local caught = if who.reflex.catch == 1 then "RightFoot" else "LeftFoot"
				local furthest = 0
				play(who, 1.6, how, function(parts, solved)
					for name, was in { LeftFoot = left, RightFoot = right } do
						local off = (parts[name].Position - was).Magnitude
						-- One of them catches the body and comes back.
						assert(off < (if name == caught then 1.3 else 0.03), `{name} slides {off}`)
						furthest = math.max(furthest, off)
					end
					local grip = solved.gun:PointToObjectSpace(solved.right)
					local off = (grip - RIFLE.rig.points.PistolGrip).Magnitude
					assert(off < 0.75, `the gun is {off} from the hand`)
				end)
				assert(furthest > 0.3, "nobody catches themselves")
				assert((who.parts.LeftFoot.Position - left).Magnitude < 0.03)
				assert((who.parts.RightFoot.Position - right).Magnitude < 0.03)
			end
		end
	end,
	["no part goes through the ground or comes off its joint"] = function()
		for _, how in
			{ { speed = 11, limp = 1, hurt = 1 }, { speed = 6, limp = -1, hurt = 0.5 }, { calm = true } } :: { any }
		do
			local who = someone(5, "loose")
			play(who, 4, how, function(parts, solved)
				for _, side in { "Left", "Right" } do
					local foot = parts[`{side}Foot`]
					local low = (foot * Vector3.new(0, -0.15, -0.5)).Y
					assert(
						low > -3.12 and (foot * Vector3.new(0, -0.15, 0.5)).Y > -3.12,
						`{side} in the ground`
					)
					local knee = parts[`{side}UpperLeg`] * Vector3.new(0, -0.401, 0)
					assert((knee - parts[`{side}LowerLeg`] * Vector3.new(0, 0.379, 0)).Magnitude < 0.01)
				end
				assert(solved.joints.Waist.Position.Magnitude < 0.5)
			end)
		end
	end,
	["a bad leg is let off sooner and the body dips over it"] = function()
		for _, side in { -1, 1 } do
			local down = { Left = 0, Right = 0 }
			local who, was = someone(), nil :: any
			play(who, 1, { speed = 8, limp = side })
			play(who, 6, { speed = 8, limp = side }, function(parts)
				for name in down do
					-- A foot on the ground goes back under the body.
					local z = `{name}Foot`
					if was and math.abs(parts[z].Position.Z - was[z].Position.Z - 8 / 60) < 0.012 then
						down[name] += 1
					end
				end
				was = parts
			end)
			local bad, good = if side == 1 then "Right" else "Left", if side == 1 then "Left" else "Right"
			assert(down[bad] < down[good] * 0.85, `{down[bad]} against {down[good]}`)
		end
	end,
	["a foot on a bad leg doesn't slide"] = function()
		local dt, speed = 1 / 120, 8
		local who, ground, was = someone(), 0, nil :: any
		play(who, 1, { speed = speed, limp = 1 })
		play(who, 4, { speed = speed, limp = 1 }, function(parts)
			ground -= speed * dt
			local foot = parts.RightFoot
			-- Flat on the ground, and in the last frame too.
			local flat = foot.Position.Y < -2.849 and foot.UpVector.Y > 0.999
			local at = foot.Position.Z + ground
			if flat and was then
				assert(math.abs(at - was) < 0.04, `slides {at - was}`)
			end
			was = if flat then at else nil
		end, 120)
	end,
	["they duck when a bullet cracks past, and not twice as deep for two"] = function()
		local deep = {}
		for i, times in { 1, 6 } do
			local who = someone()
			play(who, 1, AIM)
			local from, lowest = who.parts.Head.Position.Y, 0
			for _ = 1, times do
				Reflex.crack(who.reflex, -1)
				play(who, 0.05, AIM, function(parts)
					lowest = math.max(lowest, from - parts.Head.Position.Y)
				end)
			end
			play(who, 0.8, AIM, function(parts)
				lowest = math.max(lowest, from - parts.Head.Position.Y)
			end)
			deep[i] = lowest
			assert(math.abs(who.parts.Head.Position.Y - from) < 0.06, "stays down")
		end
		assert(deep[1] > 0.2 and deep[2] < deep[1] * 1.8, `{deep[1]} and {deep[2]}`)
	end,
	["hurt people hunch, and a free hand goes to the wound"] = function()
		local well, hurt = someone(), someone()
		play(well, 2, { calm = true })
		play(hurt, 2, { calm = true, hurt = 1, wound = "stomach" })
		assert(well.parts.Head.Position.Y - hurt.parts.Head.Position.Y > 0.08)
		assert((hurt.solved.left - well.solved.left).Magnitude > 0.2)
		-- Not while there is somebody to shoot at.
		play(hurt, 2, { low = false, hurt = 1, wound = "stomach" })
		play(well, 2, AIM)
		assert((hurt.solved.left - well.solved.left).Magnitude < 0.2, "lets go of the gun in a fight")
	end,
	["two people waiting never move in step, and far away nobody fidgets"] = function()
		local function hands(seed: number, close: number): { any }
			local list, who = {}, someone(seed)
			play(who, 40, { calm = true, near = close }, function(_, solved)
				table.insert(list, solved.left)
			end)
			return list
		end
		local a, b, still = hands(1, 1), hands(2.6, 1), hands(1, 0)
		local apart, moves, far = 0, 0, 0
		for i in a do
			apart = math.max(apart, (a[i] - b[i]).Magnitude)
			if i > 120 then
				moves = math.max(moves, (a[i] - a[120]).Magnitude)
				far = math.max(far, (still[i] - still[120]).Magnitude)
			end
		end
		assert(apart > 0.5 and moves > 0.5, `{apart} apart, {moves} in all`)
		assert(far < 0.12, `{far} from far away`)
	end,
	["leaning, talking and watching the road look like it, and end in a fight"] = function()
		local plain = someone(4)
		play(plain, 3, { calm = true, idle = "look" })
		for _, what in { "lean", "talk", "road", "gun" } do
			local who = someone(4)
			local hand, was = 0, nil :: any
			play(who, 9, { calm = true, idle = what }, function(parts, solved)
				hand = math.max(hand, (solved.left - plain.solved.left).Magnitude)
				if was then
					assert((parts.LeftHand.Position - was).Magnitude < 0.2, `{what}: the hand jumps`)
				end
				was = parts.LeftHand.Position
			end)
			if what == "lean" then
				local back = who.parts.UpperTorso.Position.Z - plain.parts.UpperTorso.Position.Z
				assert(back > 0.4 and back < 1.1, `{back} studs back to the wall`)
				assert(
					who.parts.RightFoot.Position.Y > plain.parts.RightFoot.Position.Y + 0.4,
					"both feet down"
				)
			else
				assert(hand > (if what == "gun" then 0.1 else 0.4), `{what}: the hand moved {hand}`)
			end
			play(who, 1.5, AIM)
			play(plain, 1.5, AIM)
			near((who.solved.left - plain.solved.left).Magnitude, 0, 0.1)
			play(plain, 3, { calm = true, idle = "look" })
		end
	end,
	["a hand on the wall lies on it, near or further away"] = function()
		for _, wall in { 2, 2.3, 2.6 } do
			local who = someone(4)
			play(who, 4, { calm = true, idle = "wall", wall = wall })
			local hand = who.parts.LeftHand.Position
			local out = -hand.X
			assert(out < wall and out > wall - 0.6, `a wall at {wall}, the hand at {out}`)
			assert(hand.Y > who.parts.UpperTorso.Position.Y - 0.3, "the hand hangs down")
			assert(who.solved.gun, "dropped the gun")
			play(who, 1.5, AIM)
		end
	end,
	["nothing jumps from one frame to the next"] = function()
		for seed = 1, 6 do
			local who, was = someone(seed * 3.7, "loose"), nil :: any
			play(who, 1, { calm = true })
			play(who, 40, { calm = true, hurt = 0.3 }, function(parts)
				for _, name in { "Head", "LeftHand", "RightHand" } do
					local step = if was then (parts[name].Position - was[name].Position).Magnitude * 60 else 0
					assert(step < 9, `{name} at {step} studs a second`)
				end
				was = parts
			end)
		end
	end,
	["everybody carries the gun his own way, and has it ready at once"] = function()
		local function muzzle(who: any): any
			local at = who.parts.UpperTorso * who.solved.gun
			return at * RIFLE.rig.points.Muzzle
		end
		local seen = {}
		for name, stance in Stance.all do
			local who = someone(6, name)
			play(who, 3, { calm = true })
			local points, carry = RIFLE.rig.points, stance.carry
			if carry then
				local off = (who.solved.gun * (points.PistolGrip + carry.hand) - who.solved.right).Magnitude
				assert(off < 0.05, `{name}: the gun is {off} from where the hand holds it`)
			end
			assert(muzzle(who).Y > -3, `{name}: the muzzle is in the ground`)
			seen[name] = muzzle(who)
			for other, at in seen do
				assert(other == name or (at - seen[name]).Magnitude > 0.5, `{name} looks like {other}`)
			end
			local plain = someone(6)
			play(plain, 3, { calm = true })
			play(who, 1, AIM)
			play(plain, 1, AIM)
			assert((muzzle(who) - muzzle(plain)).Magnitude < 0.35, `{name} still carries the gun`)
		end
	end,
	["miners slouch with their feet apart, the Cordon stands straight"] = function()
		local miner, cordon = someone(4, "worker"), someone(4, "drilled")
		for _, who in { miner, cordon } do
			play(who, 1, { calm = true })
		end
		local function apart(who: any): number
			return who.parts.RightFoot.Position.X - who.parts.LeftFoot.Position.X
		end
		assert(apart(miner) > apart(cordon) + 0.2)
		assert(miner.parts.Head.Position.Y < cordon.parts.Head.Position.Y - 0.05)
	end,
	["it finds the part that was hit"] = function()
		local who = someone()
		play(who, 1, AIM)
		for name, at in who.parts do
			if name ~= "HumanoidRootPart" then
				assert(Reflex.part(who.solved, at.Position) == name, name)
			end
		end
	end,
	["a free arm swings against the legs, and the gun never goes into the ground"] = function()
		for name, style in Stance.all do
			local who = someone(3, name)
			play(who, 1, { calm = true, speed = 7.5 })
			local ahead, back, together, n = -math.huge, math.huge, 0, 0
			local reach = RIFLE.rig.points.PistolGrip.Z - RIFLE.rig.min.Z
			play(who, 2, { calm = true, speed = 7.5 }, function(parts, solved)
				local hand, foot = -parts.LeftHand.Position.Z, -parts.LeftFoot.Position.Z
				ahead, back = math.max(ahead, hand), math.min(back, hand)
				together += hand * foot
				n += 1
				local gun = parts.UpperTorso * solved.gun
				local muzzle = gun * Vector3.new(0, 0, RIFLE.rig.points.PistolGrip.Z - reach)
				assert(muzzle.Y > -3.02, `{name}: the muzzle is at {muzzle.Y}`)
			end)
			if style.swing > 0.4 then
				assert(ahead - back > 0.6, `{name}: only {ahead - back}`)
				assert(together / n < 0, `{name}: the arm goes with its own leg`)
			end
		end
	end,
	["who notices somebody starts, once, and not for having been put there"] = function()
		local function sinks(who: any, how: any): number
			play(who, 1 / 60, how)
			local from, least = who.parts.LowerTorso.Position.Y, 0
			play(who, 0.6, how, function(parts)
				least = math.min(least, parts.LowerTorso.Position.Y - from)
			end)
			return -least
		end
		local who = someone(2)
		play(who, 2, { calm = true })
		local first = sinks(who, { low = false })
		play(who, 1, { low = false })
		local later = sinks(who, { low = false })
		local other = someone(2)
		play(other, 0.5, { low = false })
		assert(first > later + 0.08, `{first} and {later}`)
		assert(sinks(other, { low = false }) < later + 0.04, "starts at nothing")
	end,
	["it costs next to nothing"] = function()
		local who = someone()
		play(who, 0.5, { calm = true })
		local wants = {
			speed = 0,
			prone = false,
			low = true,
			busy = false,
			calm = true,
			hurt = 0.5,
			wound = "stomach",
			glance = 0,
			near = 1,
			phase = 0,
		}
		local copies = {}
		for i = 1, 2000 do
			local copy = table.clone(who.solved)
			copy.joints = table.clone(copy.joints)
			copies[i] = copy
		end
		local began = os.clock()
		for _, copy in copies do
			Reflex.step(who.reflex, wants, copy, 1 / 60)
		end
		local each = (os.clock() - began) / #copies
		-- The spec's own CFrames are plain Luau, so the game is far quicker.
		assert(each < 0.0015, `{each * 1e6} microseconds`)
	end,
	["others see how badly someone is hurt, and which leg"] = function()
		local body = Body.new()
		local shown = Shown.of(body)
		assert(shown.hurt == 0 and shown.wound == nil and shown.limp == 0)
		body.parts.leftLeg.hp = 0
		body.parts.stomach.hp = 40
		shown = Shown.of(body)
		assert(shown.limp == -1 and shown.wound == "leftLeg" and shown.hurt > 0)
		body.relief = 60
		assert(Shown.of(body).limp > -0.6, "painkillers don't help")
		local scratch = Body.new()
		scratch.parts.rightLeg.hp -= 10
		assert(Shown.of(scratch).limp == 0 and Shown.of(scratch).wound == nil)
	end,
	["there are many ways to go down"] = function()
		local function plan(more: any): any
			local given = {
				zone = "thorax",
				push = FRONT,
				velocity = Vector3.zero,
				crouched = false,
				prone = false,
				lean = 0,
				roll = 0.3,
			}
			for key, value in more do
				(given :: any)[key] = value
			end
			return Collapse.plan(given)
		end
		assert(plan({ zone = "head" }).name == "drop")
		assert(plan({ zone = "stomach" }).name == "fold")
		assert(plan({ zone = "leftArm" }).name == "spin")
		assert(plan({ crouched = true }).name == "side")
		assert(plan({ prone = true }).name == "lie")
		assert(plan({ push = FRONT * 0.5 }).name == "knees")
		-- From the front it throws them back, from behind onto the face.
		assert(plan({}).spin.X > 0.5 and plan({ push = -FRONT }).spin.X < -0.5)
		-- Who runs keeps going, whatever hit them.
		local run = plan({ velocity = Vector3.new(0, 0, -16) })
		assert(run.name == "tumble" and run.speed.Z < -8 and run.spin.X < -1)
		-- The leg that was hit goes first, and they fall to its side.
		local left, right = plan({ zone = "leftLeg" }), plan({ zone = "rightLeg" })
		assert(left.fold.Left > left.fold.Right and left.spin.Z > 0 and left.stiff.RightKnee)
		assert(right.fold.Right > right.fold.Left and right.spin.Z < 0 and right.stiff.LeftKnee)
		near(left.spin.Z, -right.spin.Z, 1e-6)
	end,
	["everybody ends up stretched out, however they went down"] = function()
		local given = {
			zone = "thorax",
			push = FRONT,
			velocity = Vector3.zero,
			crouched = false,
			prone = false,
			lean = 0,
			roll = 0.3,
		}
		local function most(joint: string, age: number): number
			local limits = Collapse.limits(Collapse.plan(given :: any), joint, age)
			return math.abs(limits.middle) + limits.cone
		end
		assert(most("Hip", 0) < 45)
		given.crouched = true
		assert(most("Hip", 0) > 85 and most("Knee", 0) > 110)
		-- A second later they have stretched out, bit by bit.
		assert(most("Hip", Collapse.OPEN) < 30 and most("Knee", 9) < 60)
		for age = 0, Collapse.OPEN, 0.05 do
			assert(most("Hip", age) - most("Hip", age + 0.05) < 12, "the hips snap open")
		end
		assert(Collapse.OPEN < Collapse.RESTS)
		assert(Collapse.limits(Collapse.plan(given :: any), "Neck", 1) == Collapse.LIMITS.Neck)
		assert(Collapse.limits(Collapse.plan(given :: any), "Root", 0) == nil)
	end,
	["somebody beside a wall falls to where there is floor to lie on"] = function()
		local function falls(blocked: (Vector3) -> number): (any, Vector3)
			local fall = Collapse.plan({
				zone = "thorax",
				push = FRONT,
				velocity = Vector3.zero,
				crouched = false,
				prone = false,
				lean = 0,
				roll = 0.3,
			})
			Collapse.aim(fall, blocked)
			return fall, Vector3.new(-fall.spin.Z, 0, fall.spin.X).Unit
		end
		-- The bullet throws them back. With room there they go there.
		local _, open = falls(function()
			return 6
		end)
		assert(open.Z > 0.9)
		assert(falls(function()
			return 6
		end).guide == nil, "led by the hand in the open")
		-- A wall behind and one to the right: ahead or to the left, never into them.
		local fall, way = falls(function(way: Vector3): number
			return if way.Z > 0.3 or way.X > 0.3 then 1.5 else 6
		end)
		assert(way.Z < 0.3 and way.X < 0.3, `falls to {way}`)
		assert(fall.guide and fall.guide.Unit:Dot(way) > 0.9, "led another way than it falls")
		assert(fall.speed.Unit:Dot(way) > 0.3 and fall.speed.Y < 0, "slides another way than it falls")
		-- In a narrow corner the best of what there is.
		_, way = falls(function(to: Vector3): number
			return if to.X < -0.9 then 3 else 1
		end)
		assert(way.X < -0.9)
	end,
	["nobody is thrown further than a bullet can, and all is loose within half a second"] = function()
		for _, zone in Zones.list do
			for _, speed in { 0, 8, 22 } do
				for roll = 0, 1, 0.1 do
					local fall = Collapse.plan({
						zone = zone,
						push = Vector3.new(roll - 0.5, 0, 1) * 30,
						velocity = Vector3.new(0, 0, -speed),
						crouched = roll > 0.8,
						prone = false,
						lean = 1,
						roll = roll,
					})
					assert(fall.speed.Magnitude < speed + 10 and fall.spin.Magnitude < 9, fall.name)
					for _, after in fall.stiff do
						assert(after <= 0.5)
					end
					for part, at in { Head = Vector3.new(0, 3, 0), LeftFoot = Vector3.new(-0.5, -2, 0) } do
						local fast = Collapse.starts(fall, part, at)
						assert(fast.X == fast.X and fast.Magnitude < speed + 25, `{part} at {fast}`)
					end
				end
			end
		end
	end,
	["into a bed: onto its edge, over onto the back, flat on the mattress, and up again"] = function()
		for _, high in { 2.15, 0.5 } do
			for _, side in { 1, -1 } do
				-- The bed is behind them, its pillow to one side.
				local head, top = Vector3.new(side, 0, 0), high - BodyPose.HEIGHT
				local down = -Vector3.yAxis
				local at = Vector3.new(0.45 * side, top, 2.95) + head * 0.35 + Vector3.new(0, 0.5, 0)
				local bed = harness.CFrame.fromMatrix(at, head:Cross(down), head, down)
				local who = someone(side + 2)
				local how = { calm = true, idle = nil :: string?, laid = 0, bed = bed }
				play(who, 1, how)
				local last
				local function smooth(parts: any)
					for name, part in parts do
						local before = last and last[name]
						if before then
							local step = (before.Position - part.Position).Magnitude
							assert(step < 0.25, `{name} jumps {step} at {who.reflex.laid}`)
						end
						assert(part.Position.Y > -3.05, `{name} goes through the floor`)
					end
					last = parts
				end
				for k = 1, 8 do
					how.laid, how.idle = k / 8, "bed"
					play(who, 3.4 / 8, how, smooth)
				end
				play(who, 1.5, how, smooth)
				local parts = who.parts
				for name, part in parts do
					if name ~= "HumanoidRootPart" then
						assert(
							part.Position.Y > top + 0.15,
							`{name} in the mattress: {part.Position.Y - top}`
						)
						assert(part.Position.Y < top + 1.9, `{name} in the air: {part.Position.Y - top}`)
					end
				end
				assert(
					parts.UpperTorso.UpVector:Dot(head) > 0.95 and parts.UpperTorso.LookVector.Y > 0.9,
					"not on the back"
				)
				assert(
					parts.Head.Position.X * side > 1.5 and parts.LeftFoot.Position.X * side < -1.5,
					"wrong way round"
				)
				-- What bullets hit lies in the same place.
				local hips, left = BodyPose.bed(bed, 1, harness.CFrame.new(0, -0.8, 0))
				assert((hips.Position - parts.LowerTorso.Position).Magnitude < 0.2)
				assert((left - parts.LeftFoot.Position).Magnitude < 1)
				how.idle = nil
				for k = 7, 0, -1 do
					how.laid = k / 8
					play(who, 1.3 / 8, how, smooth)
				end
				how.bed = nil
				play(who, 1, how, smooth)
				assert(
					math.abs(who.parts.LowerTorso.Position.Z) < 0.4 and who.reflex.bed == nil,
					"never stands"
				)
			end
		end
	end,
}
