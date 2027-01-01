--!strict
-- Hits, limps, ducking and calm moves (View/Reflex) with the game's own code, as
-- the same JSON soldiers.luau writes, for soldiers.py.
--
--   lune run tools/preview/reflex.luau <out.json> <fps> <gun id>:<outfit>:<act,act,...>:<kind> ...
--
-- Acts: <n> waits n seconds; walk, slow, run, stop, crouch, up, aim, low, calm,
-- tense; speed=<studs a second>; idle=<word>; limp=<-1..1>; lean=<-1..1>; hurt=<0..1>; wound=<zone>; crack=<-1|1>; and
-- hit=<part>/<from: front, back, left, right>/<force>. The body turns and gets
-- going as in server/Ai/Enemy: turn=<degrees to the left of the start> is where it
-- looks, way=<degrees> where it goes, left out: where it looks, to=<studs> how far to the right
-- of the start it goes instead.
local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")

local harness = require("../../tests/harness")
local BodyMotion = harness.shared("View/BodyMotion")
local BodyPose = harness.shared("View/BodyPose")
local Fit = harness.shared("Wear/Fit")
local GunParts = harness.shared("View/GunParts")
local Guns = harness.shared("Guns")
local Size = harness.shared("Guns/Size")
local Movement = harness.shared("Movement")
local Reflex = harness.shared("View/Reflex")
local Soldier = harness.shared("Wear/Soldier")
local CFrame, Vector3 = harness.CFrame, harness.Vector3

local out, FPS = process.args[1], tonumber(process.args[2]) :: number
local STEP = 1 / 120
local SPEEDS: { [string]: number } = { walk = Movement.WALK, slow = 6, run = Movement.SPRINT, stop = 0 }
local FROM: { [string]: any } = {
	front = Vector3.new(0, 0, 1),
	back = Vector3.new(0, 0, -1),
	left = Vector3.new(1, 0, 0),
	right = Vector3.new(-1, 0, 0),
}

-- As in server/Ai/Enemy, with a gun arm of the middle sort.
local GAIN, LOSE = 15, 32
local EASE, FIGHT, FOLLOWS = math.rad(170), math.rad(420), 20
local GUN, GUN_FIGHT = math.rad(154), math.rad(220)

local function numbers(cf: any): { number }
	local list = { cf:GetComponents() }
	for i, n in list do
		list[i] = math.round(n * 1e5) / 1e5
	end
	return list
end

local function film(job: string, index: number): any
	local words = string.split(job, ":")
	local gun = Size.gun(assert(Guns.get(words[1])))
	local worn = if words[2] ~= "" then string.split(words[2], "+") else {}
	local motion, reflex = BodyMotion.new(), Reflex.new(index * 7.31, words[4])
	motion.seed = index * 7.31
	local how: any =
		{ speed = 0, crouch = 0, low = true, calm = true, limp = 0, hurt = 0, turn = 0, lean = 0 }
	local pace, aim, facing = 0, 0, 0
	local ground, frames, nextFrame, label = Vector3.zero, {}, 0, ""
	local solved: any

	local function step()
		local most = if how.calm then GUN else GUN_FIGHT
		aim += math.clamp(how.turn - aim, -most * STEP, most * STEP)
		local quick = if how.calm then EASE else FIGHT
		local turned = math.clamp((aim - facing) * FOLLOWS, -quick, quick) * STEP
		facing += turned
		local speed = how.speed
		if how.goal then
			local left = how.goal - ground.X
			how.way = if left > 0 then -math.pi / 2 else math.pi / 2
			speed = math.min(speed, math.sqrt(2 * LOSE * math.max(0, math.abs(left) - 0.1)))
		end
		pace += math.clamp(speed - pace, -LOSE * STEP, GAIN * STEP)
		local going = CFrame.Angles(0, how.way or aim, 0) * Vector3.new(0, 0, -pace)
		ground += going * STEP
		local own = CFrame.Angles(0, facing, 0)
		solved = BodyMotion.step(motion, {
			velocity = own:VectorToObjectSpace(going),
			turned = turned,
			crouch = how.crouch,
			prone = false,
			lean = how.lean,
			aside = 0,
			pitch = 0,
			gun = gun,
			low = how.low,
			stow = how.idle ~= nil and Reflex.FREE[how.idle] == true,
			limp = how.limp,
		}, STEP)
		Reflex.step(reflex, {
			speed = motion.velocity.Magnitude,
			phase = motion.phase,
			prone = false,
			low = how.low,
			busy = false,
			calm = how.calm,
			hurt = how.hurt,
			wound = how.wound,
			glance = motion.glance,
			idle = how.idle,
			wall = how.wall,
			near = 1,
			rig = gun.rig,
		}, solved, STEP)
		if motion.now < nextFrame then
			return
		end
		nextFrame += 1 / FPS
		local parts, placed = {}, BodyPose.parts(solved)
		for name, at in placed do
			placed[name] = CFrame.Angles(0, facing, 0) * at
		end
		for name, at in placed do
			parts[name] = numbers(at)
		end
		local frame: any =
			{ name = label, body = parts, ground = { ground.X, ground.Z }, height = 0, flash = false }
		frame.gun = numbers(placed.UpperTorso * solved.gun)
		frame.parts = {}
		for name, cf in
			GunParts.solve(gun, {
				sinceShot = 10,
				boltOpen = false,
				trigger = 0,
				mode = gun.modes[1],
				boltCatch = 0,
				charge = 0,
				lift = 0,
				open = 0,
			})
		do
			frame.parts[name] = numbers(cf)
		end
		frame.magazine = numbers(placed.UpperTorso * solved.gun * CFrame.new(gun.rig.pivots.Magazine))
		table.insert(frames, frame)
	end

	step()
	for _, word in string.split(words[3], ",") do
		local pair = string.split(word, "=")
		local verb, value = pair[1], pair[2]
		local seconds = tonumber(verb)
		if seconds then
			local till = motion.now + seconds
			while motion.now < till do
				step()
			end
			continue
		end
		label = word
		if SPEEDS[verb] then
			how.speed = SPEEDS[verb]
		elseif verb == "speed" then
			how.speed = tonumber(value)
		elseif verb == "crouch" or verb == "up" then
			how.crouch = if verb == "crouch" then 1 else 0
		elseif verb == "aim" or verb == "low" then
			how.low = verb == "low"
		elseif verb == "calm" or verb == "tense" then
			how.calm = verb == "calm"
		elseif verb == "to" then
			how.goal = tonumber(value)
		elseif verb == "turn" or verb == "way" then
			how[verb] = if value ~= "" then math.rad(tonumber(value) :: number) else nil
		elseif verb == "limp" or verb == "hurt" or verb == "lean" then
			how[verb] = tonumber(value)
		elseif verb == "wound" then
			how.wound = value
		elseif verb == "wall" then
			how.wall = tonumber(value)
		elseif verb == "idle" then
			how.idle = value -- lean, wall, talk, gun, road, warm or search (Ai/Idle)
		elseif verb == "crack" then
			Reflex.crack(reflex, tonumber(value))
		elseif verb == "hit" then
			local what = string.split(value, "/")
			local way = FROM[what[2]]
			local at = BodyPose.parts(solved)[what[1]].Position - way * 0.5
			Reflex.hit(reflex, what[1], at, way * tonumber(what[3]))
		else
			error(`no act {word}`)
		end
	end
	local meshes = {}
	for _, placed in Fit.solve(worn, {}) do
		table.insert(meshes, {
			item = placed.item,
			name = placed.name,
			body = placed.body,
			cframe = numbers(placed.offset),
			size = { placed.size.X, placed.size.Y, placed.size.Z },
		})
	end
	local pivot, muzzle = gun.rig.pivots.Magazine, gun.rig.points.Muzzle
	return {
		gun = gun.id,
		pivot = { pivot.X, pivot.Y, pivot.Z },
		muzzle = { muzzle.X, muzzle.Y, muzzle.Z },
		worn = meshes,
		frames = frames,
		scale = Size.SCALE,
	}
end

local films = {}
for i = 3, #process.args do
	table.insert(films, film(process.args[i], i))
end
local body = {}
for name, size in Soldier.SIZES do
	body[name] = { size.X, size.Y, size.Z }
end
fs.writeFile(out, serde.encode("json", { fps = FPS, body = body, films = films }))
