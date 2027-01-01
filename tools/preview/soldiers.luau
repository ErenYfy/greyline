--!strict
-- Plays what others see of soldiers with the game's own code and writes every
-- frame as JSON for soldiers.py, which turns them into a video.
--
--   lune run tools/preview/soldiers.luau <out.json> <fps> <gun id>:<outfit>:<act,act,...> ...
--
-- An outfit is worn item ids with + between them; guns among them hang on the body. Acts: stand, walk, back, left,
-- right, sprint, crouch, sneak, up, lie, crawl, rise, leanleft, leanright, aim,
-- fire, reload (any kind, such as empty), jump, draw, wave, radio, surrender, and
-- <verb>=<item id> for pull, throw, toss, swing, heavy and treat. `sheet` keeps seven
-- single pictures: standing, running, aiming, crouched, and three moments of a reload.
-- `<gun id>/<magazine id>` puts that magazine in.
local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")

local harness = require("../../tests/harness")
local Climb = harness.shared("Climb")
local ClimbPose = harness.shared("View/ClimbPose")
local ActPose = harness.shared("View/ActPose")
local BodyMotion = harness.shared("View/BodyMotion")
local Build = harness.shared("Gunsmith/Build")
local BodyPose = harness.shared("View/BodyPose")
local Fit = harness.shared("Wear/Fit")
local Grenades = harness.shared("Grenades")
local GunParts = harness.shared("View/GunParts")
local Guns = harness.shared("Guns")
local GunFit = harness.shared("Gunsmith/Fit")
local Size = harness.shared("Guns/Size")
local Slung = harness.shared("Wear/Slung")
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
	local id, magazine = string.match(words[1], "^([%w_]*)/?(.*)$")
	local whole: any = { uid = "shown", id = id }
	if magazine ~= "" then
		local made = 0
		GunFit.factory(whole, function()
			made += 1
			return `own{made}`
		end)
		whole.parts = whole.parts or {}
		whole.parts.magazine = { uid = "loaded", id = magazine }
	end
	local gun = if id ~= ""
		then Size.gun(assert(if whole.parts then Build.gun(whole) else Guns.get(id)))
		else nil
	local worn, spare = {}, {}
	for _, id in if words[2] ~= "" then string.split(words[2], "+") else {} do
		local other = Guns.get(id) -- a gun in the outfit is one they don't hold
		if other then
			table.insert(spare, Size.gun(other))
		else
			table.insert(worn, id)
		end
	end
	local motion = BodyMotion.new()
	local how = { ahead = 0, side = 0, crouch = 0, prone = false, lean = 0, pitch = 0, low = true }
	local rise = 0
	local reload: string?, act: ((now: number) -> any)?, stow = nil, nil, false
	local actAt, item: string?, held = 0, nil, Vector3.zero
	local ground, height, frames, nextFrame = Vector3.zero, 0, {}, 0
	local label, holding = "", gun
	local over: { way: any, since: number, thick: number }? = nil
	local wall: { number }? = nil -- how far ahead its face is, how thick and how high it is
	local base = 0 -- what they stand on

	local function step()
		local velocity = Vector3.new(how.side, rise, -how.ahead)
		local climb: any = nil
		if over then
			local way = over.way
			local since = motion.now - over.since
			local at = Climb.at(way, since / way.time) - way.from
			local before = Climb.at(way, math.max(0, since - STEP) / way.time) - way.from
			velocity = (at - before) / STEP
			height = at.Y
			local up, across = ClimbPose.shares(since, way.up, way.time)
			climb = {
				kind = way.kind,
				edge = way.edge - way.from - at - Vector3.new(0, 3, 0),
				up = up,
				over = across,
			}
		end
		ground += Vector3.new(motion.velocity.X, 0, motion.velocity.Z) * STEP
		if wall then
			wall[1] += velocity.Z * STEP
		end
		if over == nil then
			height = math.max(base, height + rise * STEP)
			rise = if height > base then rise - 90 * STEP else 0
		end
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
			low = how.low or stow or climb ~= nil,
			reload = reload,
			act = pose,
			stow = stow or (climb ~= nil and climb.kind ~= "vault"),
			climb = climb,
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
			wall = if wall then { wall[1], wall[2], wall[3] } else nil,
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
	local sheet = words[3] == "sheet"
	local through = words[3] == "through" -- seven moments of one reload
	local acts = if through
		then (if gun and gun.inside then "aim,open,round" else "aim,loaded")
		elseif sheet then "stand,walk,sprint,turn,aim,low,crouch,up," .. (if gun and gun.inside
			then "open,round"
			else "loaded")
		else words[3]
	local kept = {}
	for _, word in string.split(acts, ",") do
		local from = #frames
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
		elseif verb == "over" then
			-- over=3 at the speed they have; walls thinner than a stud
			local high, thick = tonumber(id) :: number, if tonumber(id) > 4 then 6 else 0.7
			local ahead = 1.6
			local function cast(from: any, move: any): any
				-- One box across the way.
				local lo, hi = Vector3.new(-20, 0, -ahead - thick), Vector3.new(20, high, -ahead)
				if move.Y == 0 then
					if from.Y < high and from.Z > hi.Z and from.Z + move.Z < hi.Z then
						return { at = Vector3.new(from.X, from.Y, hi.Z), normal = Vector3.new(0, 0, 1) }
					end
					return nil
				end
				local top = if from.Z < hi.Z and from.Z > lo.Z and from.Y > high then high else 0
				if move.Y < 0 and from.Y > top and from.Y + move.Y < top then
					return { at = Vector3.new(from.X, top, from.Z), normal = Vector3.new(0, 1, 0) }
				end
				return nil
			end
			local way =
				assert(Climb.find(cast, Vector3.zero, Vector3.new(0, 0, -1), how.ahead, 0), "no way over")
			over = { way = way, since = motion.now, thick = thick }
			wall = { ahead, thick, high }
			wait(way.time)
			over = nil
			how.ahead, base = way.leave, if thick > 1 then high else 0
			wait(0.6)
			how.ahead = 0
			wait(0.5)
			base, wall = 0, nil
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
		elseif verb == "wave" or verb == "radio" or verb == "point" then
			doing(1.8, nil, function(now)
				return ActPose.signal(verb, now)
			end, false)
			done()
		else
			assert(gun and gun.reloadTime[word], `no act {word}`)
			reload = word
			local began = #frames
			wait(gun.reloadTime[word])
			if sheet then
				for _, share in
					if word == "open"
						then { 0.5 }
						elseif word == "round" then { 0.15, 0.55 }
						else { 0.25, 0.42, 0.62 }
				do
					table.insert(kept, frames[began + math.round((#frames - began) * share)])
				end
			end
			if through then
				local shares = if word == "open"
					then { 0.3, 0.5, 0.8 }
					elseif word == "round" then { 0.15, 0.4, 0.6, 0.8 }
					else { 0.1, 0.2, 0.3, 0.4, 0.5, 0.6, 0.75 }
				for _, share in shares do
					table.insert(kept, frames[began + math.round((#frames - began) * share)])
				end
			end
			reload = nil
			wait(0.3)
		end
		if sheet and (word == "stand" or word == "sprint" or word == "aim" or word == "crouch") then
			table.insert(
				kept,
				if word == "sprint" then frames[from + math.round(1.35 * FPS)] else frames[#frames]
			)
		end
	end
	if sheet or through then
		frames = kept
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
	local hung = {}
	for i, place in Slung.places(worn, spare) do
		table.insert(hung, { gun = spare[i].id, body = place.body, at = numbers(place.at) })
	end
	local fitted, off = {}, {}
	if whole.parts then
		for _, part in Build.layout(whole).parts do
			table.insert(fitted, { id = part.id, at = numbers(part.frame), without = part.without })
		end
		for mesh, at in Build.layout(whole).own do
			if at == false then
				table.insert(off, mesh)
			end
		end
	end
	return {
		hung = hung,
		fitted = fitted,
		off = off,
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
