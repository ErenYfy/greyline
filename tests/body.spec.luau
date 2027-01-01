--!strict
-- Soldiers as others see them: feet that stay put, legs and arms that reach,
-- nothing that jumps. The hands on the guns are in holds.spec.
local harness = require("./harness")
local ActPose = harness.shared("View/ActPose")
local BodyMotion = harness.shared("View/BodyMotion")
local BodyPose = harness.shared("View/BodyPose")
local CarryPose = harness.shared("View/CarryPose")
local ClimbPose = harness.shared("View/ClimbPose")
local Gunsmith = harness.shared("Gunsmith")
local Guns = harness.shared("Guns")
local Size = harness.shared("Guns/Size")
local Movement = harness.shared("Movement")
local Soldier = harness.shared("Wear/Soldier")
local WorldSounds = harness.shared("WorldSounds")
local Written = harness.shared("Gunsmith/Written")
local CFrame, Vector3 = harness.CFrame, harness.Vector3

local SOLE = Vector3.new(0, -0.15, 0)
local TOE = Vector3.new(0, -0.15, -0.42)
local GROUND = -BodyPose.HEIGHT

local RIFLE = Size.gun(Guns.get("ar556_sentry"))

local function wants(more: any): any
	local all = {
		velocity = Vector3.zero,
		turned = 0,
		crouch = 0,
		prone = false,
		lean = 0,
		aside = 0,
		pitch = 0,
		low = true,
		stow = false,
	}
	for key, value in more do
		all[key] = value
	end
	return all
end

-- Runs a motion and hands every frame to `see`.
local function play(m: any, seconds: number, how: any, see: ((parts: any, pose: any) -> ())?)
	for _ = 1, math.round(seconds * 120) do
		local pose = BodyMotion.step(m, wants(how), 1 / 120)
		if see then
			see(BodyPose.parts(pose), pose)
		end
	end
end

return {
	["a lowered gun is held in front of the chest, not in it"] = function()
		for _, real in Guns.list do
			local solved
			local m = BodyMotion.new()
			play(m, 1, { gun = Size.gun(real) }, function(_, pose)
				solved = pose
			end)
			local parts = BodyPose.parts(solved)
			for _, name in { "LeftHand", "RightHand" } do
				local at = parts.UpperTorso:PointToObjectSpace(parts[name].Position)
				-- Half of a hand may be: these arms are blocks as wide as they are deep.
				assert(at.Z < -0.38 or math.abs(at.X) > 1, `{real.id}: {name} at {at}`)
			end
		end
	end,
	["a soldier at rest has the plain body"] = function()
		local rest = {}
		for _, name in BodyPose.ORDER do
			rest[name] = CFrame.new()
		end
		local parts = BodyPose.parts({ joints = rest })
		for name, centre in Soldier.STANDING do
			local away = parts[name].Position - parts.UpperTorso.Position - centre
			assert(away.Magnitude < 0.01, `{name} is {away} off`)
		end
		assert(math.abs(parts.LeftFoot.Position.Y - 0.15 - GROUND) < 0.01)
	end,
	["feet on the ground don't slide, in any direction"] = function()
		for _, crouch in { 0, 0.5, 1 } do
			for _, gun in { RIFLE, false } do
				for degrees = 0, 345, 15 do
					for _, speed in { 4, Movement.CROUCH, Movement.WALK, Movement.SPRINT } do
						local way = CFrame.Angles(0, math.rad(degrees), 0).LookVector
						local stride = WorldSounds.stride(speed)
						local before: { [string]: any } = {}
						for i = 0, 100 do
							local phase = i / 100
							local parts = BodyPose.parts(BodyPose.solve({
								velocity = way * speed,
								phase = phase,
								crouch = crouch,
								gun = gun or nil,
								low = 1,
							}))
							for _, side in { "Left", "Right" } do
								local foot = parts[`{side}Foot`]
								-- The toes hold the ground, or the whole sole does.
								local toe = foot * TOE
								local on = toe.Y - GROUND < 0.001
								local at = toe + way * phase * 2 * stride
								assert(
									toe.Y > GROUND - 0.02,
									`{side} foot in the ground at {speed}, {degrees}`
								)
								if on and before[side] then
									local slid = (at - before[side]).Magnitude
									assert(slid < 0.035, `{side} foot slides {slid} at {speed}, {degrees}`)
								end
								before[side] = if on then at else nil
							end
						end
					end
				end
			end
		end
	end,
	["the chest faces the target, and both hands stay in front of it"] = function()
		local m = BodyMotion.new()
		play(m, 1, { gun = RIFLE, low = false }, function(parts)
			if m.now > 0.9 then
				local ahead = parts.UpperTorso.LookVector
				assert(-ahead.Z > math.cos(math.rad(45)), `chest turned to {ahead}`)
				assert(parts.LeftHand.Position.Z < -0.6 and parts.RightHand.Position.Z < -0.2)
			end
		end)
	end,
	["the head looks around while the gun is down, and holds still behind it"] = function()
		local function furthest(low: boolean): number
			local m, most = BodyMotion.new(), 0
			m.seed = 7
			play(m, 20, { gun = RIFLE, low = low }, function(parts)
				if m.now > 1 then
					most = math.max(most, math.abs(parts.Head.LookVector.X))
				end
			end)
			return most
		end
		assert(furthest(true) > 0.4, "never looks around")
		assert(furthest(false) < 0.08, "looks away from the sights")
	end,
	["nobody folds over backwards for a target straight above"] = function()
		for _, pitch in { -90, 90 } do
			for _, low in { true, false } do
				local m = BodyMotion.new()
				play(m, 1.5, { gun = RIFLE, low = low, pitch = math.rad(pitch) }, function(parts)
					assert(parts.UpperTorso.UpVector.Y > math.cos(math.rad(30)), "the back bends too far")
					assert(parts.Head.UpVector.Y > math.cos(math.rad(66)), "the neck bends too far")
				end)
			end
		end
	end,
	["a hit throws the chest back for a moment"] = function()
		local m = BodyMotion.new()
		local rest: any
		play(m, 1, { gun = RIFLE, low = false }, function(parts)
			rest = parts.Head.Position
		end)
		BodyMotion.hit(m, Vector3.new(0, 0, 1))
		local most, last = 0, 0
		play(m, 1, { gun = RIFLE, low = false }, function(parts)
			last = (parts.Head.Position - rest).Magnitude
			most = math.max(most, last)
		end)
		assert(most > 0.15 and last < 0.05, `{most} then {last}`)
	end,
	["a foot lands with every step sound"] = function()
		local m = BodyMotion.new()
		play(m, 1, { velocity = Vector3.new(0, 0, -11) })
		local before = m.steps
		play(m, 3, { velocity = Vector3.new(0, 0, -11) })
		assert(math.abs(m.steps - before - 33 / WorldSounds.stride(11)) <= 1)
	end,
	["feet stay while the body turns, then step after it"] = function()
		local m = BodyMotion.new()
		play(m, 0.5, { gun = RIFLE })
		local yaw, steps, before = 0, 0, {}
		play(m, 4, { gun = RIFLE, turned = math.rad(90) / 120 }, function(parts)
			yaw += math.rad(90) / 120
			for _, side in { "Left", "Right" } do
				local at = CFrame.Angles(0, yaw, 0) * (parts[`{side}Foot`] * SOLE)
				if at.Y < GROUND + 0.004 and before[side] then
					assert((at - before[side]).Magnitude < 0.03, "slides")
				elseif at.Y > GROUND + 0.1 then
					steps += 1
				end
				before[side] = if at.Y < GROUND + 0.004 then at else nil
			end
		end)
		assert(steps > 20, "never stepped")
	end,
	["no part of the body jumps, whatever they do"] = function()
		local m = BodyMotion.new()
		local before: any = nil
		local worst, where, label = 0, "", ""
		local function see(parts: any)
			for name, at in parts do
				if before then
					local speed = (at.Position - before[name].Position).Magnitude * 120
					if speed > worst then
						worst, where = speed, `{name} while {label}`
					end
				end
			end
			before = parts
		end
		local ahead = Vector3.new(0, 0, -1)
		for _, gun in { RIFLE, Size.gun(Guns.get("k45p_thorn")) } do
			for _, part in
				{
					{ "standing", 0.6, {} },
					{ "walking", 1, { velocity = ahead * 11 } },
					{ "running", 1, { velocity = ahead * 18 } },
					{ "stopping", 0.6, {} },
					{ "stepping left", 0.8, { velocity = Vector3.new(-11, 0, 0), low = false } },
					{ "stepping right", 0.8, { velocity = Vector3.new(11, 0, 0), low = false } },
					{ "walking back", 0.8, { velocity = ahead * -11, low = false } },
					{ "crouching", 0.8, { velocity = ahead * 6, crouch = 1 } },
					{ "lying down", 1, { prone = true } },
					{ "crawling", 1.5, { prone = true, velocity = ahead * 2.6 } },
					{ "loading lying down", 3, { prone = true, reload = "empty" } },
					{ "getting up", 1, {} },
					{ "loading", 3, { reload = "empty" } },
					{ "leaning", 0.5, { lean = 1, aside = 1, low = false } },
					{ "surrendering", 1, { act = ActPose.yield(1), stow = true } },
					{ "taking the gun up", 1, {} },
					{ "falling", 0.5, { velocity = Vector3.new(0, -20, 0) } },
				} :: { any }
			do
				label = part[1]
				local how = table.clone(part[3])
				how.gun = gun
				play(m, part[2], how, see)
			end
		end
		assert(worst < 65 * Size.SCALE, `{where}: {worst} studs a second`)
	end,
	["arms end where the hand should be"] = function()
		for _, right in { true, false } do
			local side = if right then 1 else -1
			for _, at in
				{
					{ 1.5, -1, 0 },
					{ 0.5, 0.2, -1.2 },
					{ 1.25, 1.1, -0.45 },
					{ 0, 0, -0.9 },
					{ 0.8, -0.7, -0.6 },
				}
			do
				local hand = Vector3.new(at[1] * side, at[2], at[3])
				local fore = BodyPose.fore(right, hand)
				local ends = fore * Vector3.new(0, -0.885, 0)
				assert((ends - hand).Magnitude < 0.02, `{hand} but {ends}`)
				assert(fore.RightVector:Cross(fore.UpVector):Dot(fore.LookVector) < -0.99, "mirrored")
			end
		end
	end,
	["the hand in front doesn't hide the gun when someone aims"] = function()
		local body = BodyPose.BODY
		for _, id in { "vk47_bastion", "ar556_sentry" } do
			local rig = Size.gun(Guns.get(id)).rig
			local aimed = CarryPose.gun(rig, body, 0, "aimed")
			local hand = CarryPose.support(rig, body, aimed, "aimed")
			-- The block is one stud thick, half of it in front of the hand's middle.
			assert(rig.min.Z < hand.Z - 1, `{id}: only {hand.Z - rig.min.Z} studs in front of the hand`)
		end
	end,
	["a gun with parts is the same after being written down"] = function()
		local uid = 0
		for _, gun in Guns.list do
			local item: any = { uid = "g", id = gun.id }
			Gunsmith.factory(item, function()
				uid += 1
				return `u{uid}`
			end)
			local text = Written.write(item)
			assert(
				Written.write(Written.read(text)) == text and string.find(text, gun.id, 1, true) == 1,
				text
			)
		end
	end,
	["someone climbing has their hands on the edge, and nothing jumps"] = function()
		for _, case in
			{
				{ kind = "vault", height = 3, up = 0.31, time = 0.52, ahead = 5.5 },
				{ kind = "climb", height = 3, up = 0.5, time = 0.84, ahead = 3.4 },
				{ kind = "pull", height = 5.3, up = 1.6, time = 2.1, ahead = 3.4 },
			}
		do
			local m, before = BodyMotion.new(), nil
			play(m, 1, { gun = RIFLE })
			local held, last = 0, Vector3.zero
			for i = 1, math.round((case.time + 0.5) * 120) do
				local since = i / 120
				local up, over = ClimbPose.shares(since, case.up, case.time)
				local rise = case.height * math.clamp(up * up * (3 - 2 * up), 0, 1)
				local at = Vector3.new(0, rise, -(1.2 * up + (case.ahead - 1.2) * over))
				local edge = Vector3.new(-0.38, case.height - 3, -1.7) - at
				local on = since < case.time
				local pose = BodyMotion.step(
					m,
					wants({
						gun = RIFLE,
						velocity = if on
							then (at - last) * 120
							else Vector3.new(0, 0, if case.kind == "vault" then -11.7 else 0),
						stow = on and case.kind ~= "vault",
						climb = if on then { kind = case.kind, edge = edge, up = up, over = over } else nil,
					}),
					1 / 120
				)
				last = at
				local parts = BodyPose.parts(pose)
				if up > 0.5 and up < 0.7 then -- before that an arm is too short
					held = math.max(held, (parts.LeftHand.Position - edge).Magnitude)
				end
				for _, name in { "Head", "LeftFoot", "RightFoot", "LeftHand", "RightHand" } do
					local now = parts[name].Position
					if before then
						local speed = (now - before[name].Position).Magnitude * 120
						-- The wall itself goes by at up to 30 in a run.
						assert(speed < 60, `{case.kind}: {name} at {speed} studs per second after {since} s`)
					end
				end
				before = parts
			end
			assert(held < 0.75, `{case.kind}: the hand is {held} from the edge`)
		end
	end,
	["running and loading leave the face free, with every gun"] = function()
		local body = BodyPose.BODY
		local chin = 0.9 -- the head begins at 0.8, the vest stands a bit higher
		for _, def in Guns.list do
			local gun = Size.gun(def)
			local rig = gun.rig
			local turn = CarryPose.turned(rig, 0)
			local at = CarryPose.gun(rig, body, 0, "run", false, turn)
			for i = 0, 10 do
				local point = at
					* Vector3.new(0, rig.points.Muzzle.Y, rig.max.Z + (rig.min.Z - rig.max.Z) * i / 10)
				assert(math.abs(point.X) > 0.6 or point.Y < chin, `{def.id} is in front of the face in a run`)
			end
			turn = CarryPose.turned(rig, 1)
			at = CarryPose.gun(rig, body, 0, "reload", false, turn)
			for name, hand in
				{
					right = CarryPose.trigger(rig, "reload"),
					left = CarryPose.support(rig, body, at, "reload"),
				}
			do
				-- A magazine that lies on top takes the hand up there.
				local top = name == "left" and hand.Y > rig.points.Muzzle.Y - 0.1
				assert(
					(at * hand).Y < chin - (if top then 0 else 0.25),
					`{def.id}: the {name} hand hides the face while loading`
				)
			end
		end
	end,
}
