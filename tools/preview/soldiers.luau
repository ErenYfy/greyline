--!strict
-- Plays what others see of soldiers with the game's own code and writes every
-- frame as JSON for soldiers.py, which turns them into a video.
--
--   lune run tools/preview/soldiers.luau <out.json> <fps> <gun id>:<outfit>:<act,act,...> ...
--
-- An outfit is worn item ids with + between them. Acts: stand, walk, back, left,
-- right, sprint, crouch, sneak, up, lie, crawl, rise, leanleft, leanright, aim,
-- fire, reload (any kind, such as empty), jump, draw, wave, radio, surrender, and
-- <verb>=<item id> for pull, throw, toss, swing, heavy and treat.
local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")

local harness = require("../../tests/harness")
local ActPose = harness.shared("View/ActPose")
local BodyMotion = harness.shared("View/BodyMotion")
local BodyPose = harness.shared("View/BodyPose")
local Fit = harness.shared("Wear/Fit")
local Grenades = harness.shared("Grenades")
local GunParts = harness.shared("View/GunParts")
local Guns = harness.shared("Guns")
local Size = harness.shared("Guns/Size")
local Melee = harness.shared("Melee")
local Movement = harness.shared("Movement")
local Soldier = harness.shared("Wear/Soldier")
local Using = harness.shared("Health/Using")
local CFrame, Vector3 = harness.CFrame, harness.Vector3

local out, FPS = process.args[1], tonumber(process.args[2]) :: number
local STEP = 1 / 120

local function numbers(cf: any): { number }
	local list = { cf:GetComponents() }
	for i, n in list do
		list[i] = math.round(n * 1e5) / 1e5
	end
	return list
end

-- Everything that isn't said stays as it was.
local STANCES: { [string]: any } = {
	turn = { ahead = 0, side = 0 },
	stand = { ahead = 0, side = 0 },
	walk = { ahead = Movement.WALK, side = 0 },
	back = { ahead = -Movement.WALK, side = 0 },
	left = { ahead = 0, side = -Movement.WALK },
	right = { ahead = 0, side = Movement.WALK },
	sprint = { ahead = Movement.SPRINT, side = 0, low = true },
	crouch = { ahead = 0, side = 0, crouch = 1 },
	sneak = { ahead = Movement.CROUCH, side = 0, crouch = 1 },
	up = { ahead = 0, side = 0, crouch = 0, prone = false },
	lie = { ahead = 0, side = 0, prone = true },
	crawl = { ahead = Movement.PRONE, side = 0, prone = true },
	leanleft = { lean = -1 },
	leanright = { lean = 1 },
	straight = { lean = 0 },
	aim = { low = false },
	low = { low = true },
	lookup = { pitch = 35 },
	lookdown = { pitch = -35 },
	ahead = { pitch = 0 },
}
local TIME: { [string]: number } =
	{ walk = 1.6, sprint = 1.6, back = 1.4, left = 1.4, right = 1.4, sneak = 1.8, crawl = 2.6 }

local function film(job: string): any
	local words = string.split(job, ":")
	local gun = if words[1] ~= "" then Size.gun(assert(Guns.get(words[1]))) else nil
	local worn = if words[2] ~= "" then string.split(words[2], "+") else {}
	local motion = BodyMotion.new()
	local how = { ahead = 0, side = 0, crouch = 0, prone = false, lean = 0, pitch = 0, low = true }
	local rise = 0
	local reload: string?, act: ((now: number) -> any)?, stow = nil, nil, false
	local actAt, item: string?, held = 0, nil, Vector3.zero
	local ground, height, frames, nextFrame = Vector3.zero, 0, {}, 0
	local label, holding = "", gun

	local function step()
		local velocity = Vector3.new(how.side, rise, -how.ahead)
		ground += Vector3.new(motion.velocity.X, 0, motion.velocity.Z) * STEP
		height = math.max(0, height + rise * STEP)
		rise = if height > 0 then rise - 90 * STEP else 0
		local pose = if act then act(motion.now - actAt) else nil
		local solved = BodyMotion.step(motion, {
			velocity = velocity,
			turned = if label == "turn" then STEP * 2 else 0,
			crouch = how.crouch,
			prone = how.prone,
			lean = how.lean,
			aside = 0,
			pitch = math.rad(how.pitch),
			gun = holding,
			low = how.low or stow,
			reload = reload,
			act = pose,
			stow = stow,
		}, STEP)
		if motion.now < nextFrame then
			return
		end
		nextFrame += 1 / FPS
		local parts = {}
		local placed = BodyPose.parts(solved)
		for name, at in placed do
			parts[name] = numbers(at)
		end
		local frame: any = {
			name = label,
			body = parts,
			ground = { ground.X, ground.Z },
			height = height,
			flash = motion.now - motion.shotAt < 0.03,
		}
		if holding and solved.gun then
			frame.gun = numbers(placed.UpperTorso * solved.gun)
			local moves = solved.held
			local moved = GunParts.solve(holding, {
				sinceShot = motion.now - motion.shotAt,
				boltOpen = false,
				trigger = 0,
				mode = holding.modes[1],
				boltCatch = 0,
				charge = if moves then moves.charge else 0,
				lift = if moves then moves.lift else 0,
				open = if moves then moves.open else 0,
			})
			frame.parts = {}
			for name, cf in moved do
				frame.parts[name] = numbers(cf)
			end
			if moves == nil then
				frame.magazine =
					numbers(placed.UpperTorso * solved.gun * CFrame.new(holding.rig.pivots.Magazine))
			elseif moves.magazine then
				frame.magazine = numbers(placed.UpperTorso * moves.magazine)
			end
		end
		if item and pose and pose.item then
			local hand = if pose.bag then placed.LeftHand else placed.RightHand
			local palm = hand * Vector3.new(0, -0.15, 0)
			local turned = (placed.UpperTorso * solved.look).Rotation
			frame.item =
				{ id = item, at = numbers(CFrame.new(palm) * turned * pose.item * CFrame.new(-held)) }
		end
		table.insert(frames, frame)
	end
	local function wait(seconds: number)
		local till = motion.now + seconds
		while motion.now < till do
			step()
		end
	end

	local function doing(seconds: number, id: string?, pose: (now: number) -> any, both: boolean?)
		act, actAt, item, stow = pose, motion.now, id, both ~= false
		wait(seconds)
	end
	local function done()
		act, item, stow = nil, nil, false
		wait(0.45)
	end

	wait(0.1)
	for _, word in string.split(words[3], ",") do
		label = word
		local pair = string.split(word, "=")
		local verb, id = pair[1], pair[2]
		local weapon = if id then Melee.get(id) else nil
		local grenade = if id then Grenades.get(id) else nil
		held = if weapon
			then weapon.points.grip
			elseif grenade then Vector3.new(0, grenade.middle, 0)
			else Vector3.zero
		if STANCES[word] then
			for key, value in STANCES[word] do
				how[key] = value
			end
			wait(TIME[word] or 0.8)
		elseif word == "fire" then
			for _ = 1, 3 do
				BodyMotion.shot(motion)
				wait(if gun and gun.action ~= "self" then 60 / gun.rpm else 0.12)
			end
			wait(0.3)
		elseif word == "jump" then
			rise = 24
			height = 0.01
			wait(0.9)
		elseif word == "draw" then
			holding = nil
			wait(0.05)
			holding = gun
			wait(0.7)
		elseif verb == "pull" then
			doing(1.3, id, ActPose.pull)
		elseif verb == "throw" or verb == "toss" then
			doing(ActPose.THROW, id, function(now)
				return ActPose.throw(now, verb == "toss")
			end)
			done()
		elseif verb == "swing" or verb == "heavy" then
			local attack = if verb == "heavy" then weapon.heavy else weapon.quick
			doing(attack.time, id, function(now)
				return ActPose.swing(attack.move, now / attack.time, if weapon.twoHands then 0.5 else nil)
			end)
			done()
		elseif verb == "treat" then
			local move = Using.get(id).move
			doing(3, id, function(now)
				return ActPose.use(move, now)
			end)
			done()
		elseif verb == "surrender" then
			doing(2, nil, ActPose.yield)
		elseif verb == "wave" or verb == "radio" then
			doing(1.8, nil, function(now)
				return ActPose.signal(verb, now)
			end, false)
			done()
		else
			assert(gun and gun.reloadTime[word], `no act {word}`)
			reload = word
			wait(gun.reloadTime[word])
			reload = nil
			wait(0.3)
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
	return {
		gun = if gun then gun.id else nil,
		scale = Size.SCALE,
		pivot = if gun
			then { gun.rig.pivots.Magazine.X, gun.rig.pivots.Magazine.Y, gun.rig.pivots.Magazine.Z }
			else nil,
		muzzle = if gun
			then { gun.rig.points.Muzzle.X, gun.rig.points.Muzzle.Y, gun.rig.points.Muzzle.Z }
			else nil,
		worn = meshes,
		frames = frames,
	}
end

local films = {}
for i = 3, #process.args do
	table.insert(films, film(process.args[i]))
end
local body = {}
for name, size in Soldier.SIZES do
	body[name] = { size.X, size.Y, size.Z }
end
fs.writeFile(out, serde.encode("json", { fps = FPS, body = body, films = films }))
