--!strict
-- Headsets, looking at the magazine, crouching part of the way and a step aside.
local harness = require("./harness")
local Vector3 = harness.Vector3
local Rest = harness.shared("Guns/Rest")
local Check = harness.shared("Guns/Check")
local Size = harness.shared("Guns/Size")
local GunPose = harness.shared("View/GunPose")
local Guns = harness.shared("Guns")
local Hearing = harness.shared("Hearing")
local Items = harness.shared("Items")
local Movement = harness.shared("Movement")
local WorldSounds = harness.shared("WorldSounds")

return {
	["the gun rests on a sill by itself, on the ground only with a bipod"] = function()
		local eye, ahead = Vector3.new(0, 4, 0), Vector3.new(0, 0, -1)
		-- A flat top at this height, from 1 to 1.5 studs ahead.
		local function top(height: number): any
			return function(from: any, move: any)
				if
					move.Y < 0
					and from.Z < -1
					and from.Z > -1.5
					and from.Y >= height
					and from.Y + move.Y <= height
				then
					return Vector3.new(from.X, height, from.Z)
				end
				local at = from + move
				return if at.Z < -1 and at.Y < height then at else nil
			end
		end
		assert(Rest.find(top(3.3), eye, ahead, 0, false) > 0.4)
		assert(Rest.find(top(3.3), eye, ahead, 6, false) == 0, "while walking")
		assert(Rest.find(top(5), eye, ahead, 0, false) == 0, "a wall as high as the face")
		assert(Rest.find(top(2.5), eye, ahead, 0, false) == 0, "too low")
		assert(Rest.find(top(2.5), eye, ahead, 0, true) > Rest.find(top(3.3), eye, ahead, 0, false))
		assert(Rest.find(top(3.3), eye, Vector3.new(0, -0.9, -0.43), 0, false) == 0)
		assert(Rest.kick(0) == 1 and Rest.shake(1, 0) == 1 and Rest.shake(1.8, 0) == 1.8)
		assert(Rest.kick(0.75) < 0.3 and Rest.shake(1.8, 0.75) < 1.15 and Rest.shake(1, 0.75) > 0.85)
	end,
	["a headset brings steps closer and leaves shots alone"] = function()
		local person = { uid = "me", id = "@person", parts = {} } :: any
		assert(Hearing.of(person) == 1 and Hearing.of(nil) == 1)
		person.parts.headset = { uid = "h", id = "headset_quillmere_c5" }
		local hearing = Hearing.of(person)
		assert(hearing > 1.3)
		local volume, reach = WorldSounds.step(11, false)
		local louder, further = Hearing.through(hearing, volume, reach, 50)
		assert(louder > volume and further > reach * 1.3)
		local shot, range = Hearing.through(hearing, 1, 1200, 50)
		assert(shot == 1 and range == 1200)
		-- One's own steps stay as they are.
		assert(Hearing.through(hearing, volume, reach, 4) == volume)
	end,
	["a headset never makes anything louder than a loud sound"] = function()
		for volume = 0.05, 2, 0.05 do
			local new = Hearing.through(Hearing.MOST, volume, 100, 50)
			assert(new >= volume and new <= math.max(0.9, volume))
		end
		for _, def in Items.list do
			assert((def.hearing or 1) <= Hearing.MOST, def.id)
		end
	end,
	["a look at the magazine tells about how full it is"] = function()
		local last = ""
		local seen = {}
		for rounds = 30, 0, -1 do
			local words = Check.magazine(rounds, 30)
			assert(words ~= "")
			if words ~= last then
				assert(not seen[words], words)
				seen[words], last = true, words
			end
		end
		assert(Check.magazine(30, 30) == "Full" and Check.magazine(29, 30) == "Nearly full")
		assert(Check.magazine(15, 30) == "About half" and Check.magazine(3, 30) == "3 rounds")
		assert(Check.magazine(0, 30) == "Empty")
	end,
	["for the look the gun comes up and the hand goes to the magazine"] = function()
		local ArmPose, Holds = harness.shared("View/ArmPose"), harness.shared("View/Holds")
		for _, def in Items.list do
			local gun = def.gun and (Size.own(Guns.get(def.gun)))
			if gun then
				local function pose(check: number): any
					return GunPose.solve(gun, { aim = 0, sprint = 0, wall = 0, check = check })
				end
				local before, during = pose(0), pose(1)
				assert(before.gun ~= during.gun, gun.id)
				local magazine = gun.rig.pivots.Magazine
				local foot = (gun.rig.grips.magazine or magazine) - magazine
				local near = (during.support - during.magazine * foot).Magnitude
				-- Some show their rounds by themselves, and the hand stays off them.
				local free = gun.reload == "topMagazine" or not gun.reloadTime.loaded
				assert(free or near < 0.45, `{gun.id}: the hand is {near} from the magazine`)
				local hold = Holds[gun.hold]
				local arm = ArmPose.solve(hold.left.shoulder, during.support, hold.left.pole)
				assert(arm.stretched < 0.1, `{gun.id}: arm {arm.stretched} too short`)
			end
		end
	end,
	["a crouch goes down in steps, slower and lower each time"] = function()
		local depth, speed, eye = 0, Movement.WALK, 0
		for _ = 1, 4 do
			depth = Movement.deeper(depth, 1)
			assert(Movement.speed("crouch", false, 0, depth) < speed and Movement.eye("crouch", depth) < eye)
			speed, eye = Movement.speed("crouch", false, 0, depth), Movement.eye("crouch", depth)
		end
		assert(depth == 1 and Movement.deeper(depth, 1) == 1)
		assert(speed == Movement.CROUCH and eye == Movement.CROUCH_EYE)
		assert(
			Movement.deeper(Movement.CROUCH_STEP, -1) == Movement.CROUCH_STEP,
			"the wheel doesn't stand up"
		)
	end,
}
