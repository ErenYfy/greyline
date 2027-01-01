--!strict
-- Plays a gun's moves with the game's own code and writes every frame as JSON
-- for moves.py, which turns them into a video.
--
--   lune run tools/preview/moves.luau <gun id> <out.json> <act,act,...> [frames per second]
--
-- Acts: draw, away, idle, aim, fire (some shots), burst, hip, last (the last round),
-- loaded, fast, empty, dud, case, feed, stuck, check, chamber, look (a look at a jam). jam is all
-- the kinds this gun has. hit_<zone>, plate, helmet, wall and calm
-- (three seconds) are what being shot at does. Loading goes round by round for guns that do that.
local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")

local harness = require("../../tests/harness")
local typical = require("./typical")
local dress = require("./sleeves")
local Build = harness.shared("Gunsmith/Build")
local Blow = harness.shared("View/Blow")
local ArmPose = harness.shared("View/ArmPose")
local Check = harness.shared("Guns/Check")
local Cycles = harness.shared("View/Cycles")
local Ease = harness.shared("Core/Ease")
local Fit = harness.shared("Gunsmith/Fit")
local GunParts = harness.shared("View/GunParts")
local GunPose = harness.shared("View/GunPose")
local GunSounds = harness.shared("Guns/Sounds")
local GunState = harness.shared("Guns/GunState")
local Guns = harness.shared("Guns")
local Kickback = harness.shared("View/Kickback")
local Recoil = harness.shared("View/Recoil")
local Reloads = harness.shared("View/Reloads")
local SoundLeads = harness.shared("Guns/SoundLeads")
local Spring = harness.shared("Core/Spring")
local Strain = harness.shared("Effects/Strain")
local Struck = harness.shared("View/Struck")
local Wear = harness.shared("Guns/Wear")
local Size = harness.shared("Guns/Size")
local Sway = harness.shared("View/Sway")
local CFrame, Vector3 = harness.CFrame, harness.Vector3

local id, out, acts = process.args[1], process.args[2], process.args[3]
local FPS = tonumber(process.args[4] or "30") :: number
local uniform = process.args[5]
assert(id and out and acts, "usage: moves.luau <gun id> <out.json> <act,act,...> [fps]")
-- As it comes, with the parts that `slot=part+slot=part` puts on it or ("slot=") takes off.
local item: any = { uid = "shown", id = id }
local made = 0
Fit.factory(item, function()
	made += 1
	return `own{made}`
end)
local typicalSeed = tonumber(string.match(process.args[6] or "", "^typical(%d+)$"))
if typicalSeed then
	typical(item, typicalSeed, function()
		made += 1
		return `own{made}`
	end)
end
for _, pair in string.split(process.args[6] or "", "+") do
	local slot, part = string.match(pair, "^([%w/]+)=(.*)$")
	if slot then
		made += 1
		item.parts = item.parts or {}
		local on, last = item, slot -- `slide/dot` is the place on the part in `slide`
		for name in string.gmatch(slot, "(%w+)/") do
			on, last = assert(on.parts[name], name), string.match(slot, "%w+$") :: string
			on.parts = on.parts or {}
		end
		on.parts[last] = if part == "" then nil else { uid = `own{made}`, id = part }
	end
end
local layout = Build.layout(item)
-- As big as it is in one's own hands: pistols are bigger there.
local gun, scale = Size.own(assert(Build.gun(item), `no gun {id}`))
local STEP = 1 / 120 -- the springs run finer than the video

local function numbers(cf: any): { number }
	local list = { cf:GetComponents() }
	for i, n in list do
		list[i] = math.round(n * 1e5) / 1e5
	end
	return list
end

local function numbers3(...: number): { number }
	return { ... }
end

local frames: { any }, cases: { any }, heard: { any } = {}, {}, {}
local state = GunState.new(gun, 1)
state.loose = 0
local now, lastShot, burst = 100, 0, 0
local aim, wantsAim, away, wantsAway = 0, false, 0, false
local checkedAt = -10
local running, run = false, 0
local chamber = false
local kickback = Kickback.new()
Kickback.hold(kickback, gun.recoil)
local sway = Sway.new()
local climb, turnedBy, roll, zoom = 0, 0, 0, 1
local bumped, played, cycled, stops, thrown = 0, 0, 0, 0, false
local gunFrame, nextFrame = CFrame.new(), now
local label = ""
local struck, strain = Struck.new(), Strain.new()
local edge, sides = Spring.new(0, 9, 1), Blow.sides(CFrame.new(), nil) -- as client/Health/Screen has it

local function brass(count: number)
	for i = 1, count do
		local spread = count > 1 and i / count or 0.5
		table.insert(cases, {
			at = gunFrame * gun.rig.points.Port,
			v = if gun.reload == "cylinder" or gun.reload == "breakOpen"
				then gunFrame:VectorToWorldSpace(Vector3.new(0.6 * spread - 0.5, 0, 2.5 + spread))
				else gunFrame:VectorToWorldSpace(Vector3.new(9 + spread * 2, 5, -2)),
			born = now,
		})
	end
end

-- `at` is where the recording starts, so that its click falls on this moment.
local function sound(name: string)
	local handling = GunSounds.get(gun.sounds).handling
	local shot = name == "shot"
	local lead = if shot then 0 else (SoundLeads[handling] or {})[name] or 0
	local sounds, volume = GunSounds.fired(gun.sounds, gun.loud or 1)
	table.insert(heard, {
		at = math.max(0, now - 100 - lead),
		file = if shot then `{gun.sounds}/shot` else `handling/{handling}/{name}`,
		volume = if shot then volume else 0.45, -- as client/GunSounds
		pitch = if shot then GunSounds.pitch(gun.id, sounds) else GunSounds.weight(gun.id),
	})
end

local function reloading(): any
	local reload = state.reload
	if reload == nil then
		return nil
	end
	local progress = (now - reload.startedAt) / (reload.endsAt - reload.startedAt)
	local timeline = Reloads[gun.reload][reload.kind]
	while timeline.sounds[played + 1] and progress >= timeline.sounds[played + 1].at do
		played += 1
		sound(timeline.sounds[played].name)
	end
	while timeline.bumps[bumped + 1] and progress >= timeline.bumps[bumped + 1].at do
		bumped += 1
		Kickback.knock(kickback, timeline.bumps[bumped].turn * math.rad(1))
	end
	if timeline.eject and progress >= timeline.eject and not thrown then
		thrown = true
		brass(if Wear.lost(reload.kind) then (if reload.kind == "feed" then 2 else 1) else gun.magSize)
	end
	if GunState.finishReload(gun, state, now) then
		played, bumped, thrown = 0, 0, false
		local after = state.reload
		return if after then { kind = after.kind, progress = 0 } else nil
	end
	return { kind = reload.kind, progress = progress }
end

local function step()
	now += STEP
	local reload = reloading()
	local progress = Cycles.at(gun.rpm, now - lastShot)
	local cycle = if progress and Cycles.get(gun.action) and state.reload == nil then progress else nil
	if cycle then
		local action = Cycles.get(gun.action)
		while action.sounds[cycled + 1] and cycle >= action.sounds[cycled + 1].at do
			cycled += 1
			sound(action.sounds[cycled].name)
		end
		while action.bumps[stops + 1] and cycle >= action.bumps[stops + 1].at do
			stops += 1
			local bump = action.bumps[stops]
			Kickback.knock(kickback, bump.turn * math.rad(1), bump.back)
		end
		if cycle >= action.out and not thrown then
			thrown = true
			brass(1)
		end
	elseif state.reload == nil then
		cycled, stops, thrown = 0, 0, false
	end
	aim = Ease.approach(aim, if wantsAim and state.reload == nil then 1 else 0, STEP / gun.aimTime)
	away = Ease.approach(
		away,
		if wantsAway then 1 else 0,
		STEP / (if wantsAway then 0.28 else gun.aimTime * 1.7)
	)
	run = Ease.approach(run, if running then 1 else 0, STEP / 0.3)
	local kick = Kickback.step(kickback, STEP)
	climb += kick.look.X
	turnedBy += kick.look.Y
	local hit, look = Struck.step(struck, STEP), Strain.step(strain, STEP, 100)
	local dark = edge:step(STEP)
	local shakes = Strain.tremble(now, strain.shock) * math.rad(0.55 - 0.45 * Ease.smooth(aim))
	roll, zoom = kick.roll, kick.zoom
	local checking = now - checkedAt
	local checked = checking >= 0 and checking < Check.TIME
	local pose = GunPose.solve(gun, {
		aim = aim,
		sprint = run,
		wall = 0,
		check = if checked then 1 else 0,
		checked = checking / Check.TIME,
		looks = if state.wear.jammed then "look" elseif chamber then "chamber" else "check",
		away = away,
		reload = reload,
		cycle = cycle,
		sway = Struck.arms(struck, Ease.smooth(aim))
			* CFrame.Angles(shakes.X, shakes.Y, shakes.Z)
			* Sway.step(sway, CFrame.new(), Vector3.zero, true, aim, 0, STEP, 1, nil, Sway.heft(gun.aimTime)),
		kick = kick.gun,
	})
	gunFrame = pose.gun
	if now < nextFrame then
		return
	end
	nextFrame += 1 / FPS
	local kind = if reload then reload.kind else nil
	local closes = if kind then Reloads[gun.reload][kind].bolt else nil
	local out = if kind then Reloads[gun.reload][kind].eject else nil
	local stuck = if out and reload.progress >= out then nil else state.wear.jammed
	local moved = GunParts.solve(gun, {
		sinceShot = now - lastShot,
		boltOpen = gun.locksOpen and state.boltOpen and not (closes and reload.progress >= closes),
		trigger = if now - lastShot < 0.12 then 1 else 0,
		mode = GunState.fireMode(gun, state),
		boltCatch = pose.boltCatch,
		charge = pose.charge,
		lift = pose.lift,
		open = pose.open,
		stuck = stuck,
	})
	local shown = Ease.smooth(aim)
	local left = ArmPose.solve(pose.left.shoulder, pose.support, pose.left.pole, pose.left.back)
	local right = ArmPose.solve(pose.right.shoulder, pose.trigger, pose.right.pole, pose.right.back)
	local parts, blocks, brassAt = {}, {}, {}
	for name, cf in moved do
		parts[name] = numbers(cf)
	end
	for _, piece in { left.upper, left.fore, right.upper, right.fore } do
		table.insert(
			blocks,
			{ cframe = numbers(piece.cframe), size = { piece.size.X, piece.size.Y, piece.size.Z } }
		)
	end
	local sleeves = {}
	dress.arm(sleeves, uniform, "Left", left)
	dress.arm(sleeves, uniform, "Right", right)
	for _, case in cases do
		local t = now - case.born
		if t < 0.7 then
			local at = case.at + case.v * t + Vector3.new(0, -17.5 * t * t, 0)
			table.insert(brassAt, numbers(CFrame.new(at) * CFrame.Angles(t * 22, t * 9, 0)))
		end
	end
	for _, at in GunParts.caught(gun, stuck) do
		table.insert(brassAt, numbers(pose.gun * at * CFrame.Angles(-math.pi / 2, 0, 0)))
	end
	table.insert(frames, {
		name = label,
		size = scale,
		shift = if pose.magazine
			then ((pose.gun * CFrame.new(gun.rig.pivots.Magazine)).Position - pose.magazine.Position).Magnitude
			else 0,
		done = if reload then reload.progress else 1,
		fov = 70 * (1 + (gun.aimZoom * GunPose.irons(gun) - 1) * shown) * zoom,
		gun = numbers(pose.gun),
		magazine = if pose.magazine then numbers(pose.magazine) else nil,
		round = if pose.round then numbers(pose.round) else nil,
		clip = kind == "clip" or (reload ~= nil and #state.spares > 0),
		parts = parts,
		blocks = blocks,
		sleeves = sleeves,
		brass = brassAt,
		climb = climb,
		head = numbers3(climb + hit.look.X + math.rad(look.lift), turnedBy + hit.look.Y, roll + hit.look.Z),
		sunk = hit.drop,
		edges = { sides.left * dark, sides.right * dark, sides.top * dark, sides.bottom * dark },
		dark = look.dark,
		grey = look.grey,
		blur = look.blur,
		turned = turnedBy,
		roll = roll,
		flash = now - lastShot < 0.03 and (gun.loud or 1) > 0.5,
	})
end

local function wait(seconds: number)
	local till = now + seconds
	while now < till do
		step()
	end
end

local function shoot(count: number, pace: number)
	for i = 1, count do
		state.mode = table.find(gun.modes, "auto") or table.find(gun.modes, "semi") or 1
		assert(GunState.fire(gun, state, now), `can't fire: {GunState.blocked(gun, state, now)}`)
		burst = if now - lastShot < 0.35 then burst + 1 else 1
		lastShot = now
		sound("shot")
		if gun.action == "self" and gun.reload ~= "cylinder" and gun.reload ~= "breakOpen" then
			brass(1)
		end
		local kick = Recoil.shot(gun.recoil, burst, aim, "stand", nil)
		Kickback.shot(kickback, kick, 1, gun.recoil.settle)
		wait(math.max(pace, 60 / gun.rpm + 0.01))
	end
end

local function load()
	wantsAim = false
	assert(GunState.startReload(gun, state, now), "nothing to load")
	played, bumped, thrown = 0, 0, false
	while state.reload do
		step()
	end
	wait(0.35)
end

-- A bullet from `way` in front of them, as client/Health takes it.
local function struckBy(zone: string, damage: number, stopped: boolean, way: any)
	local up, left = Blow.knock(CFrame.new(), way, function()
		return 0.5
	end)
	sides = Blow.sides(CFrame.new(), way)
	local strong = Struck.strength(damage, stopped)
	edge:push(if stopped then 5.4 else math.max(strong, 0.8) * 12)
	Struck.hit(struck, { damage = damage, zone = zone, stopped = stopped, up = up, left = left }, 1)
	Strain.hurt(strain, strong)
	wait(1.5)
end

local ACTS: { [string]: () -> () } = {
	draw = function()
		away = 1
		wait(0.9)
	end,
	away = function()
		wantsAway = true
		wait(0.4)
		wantsAway = false
	end,
	idle = function()
		wait(0.5)
	end,
	aim = function()
		wantsAim = true
		wait(0.45)
	end,
	fire = function()
		shoot(if gun.action == "self" then 3 else 2, 0.3)
		wait(0.25)
	end,
	burst = function()
		shoot(6, 0)
		wait(0.35)
	end,
	last = function()
		state.mag = 0
		shoot(1, 0.4)
	end,
	loaded = function()
		state.mag = math.floor(gun.magSize / 3)
		state.spares, state.loose = if gun.inside then {} else { gun.magSize }, 2
		load()
	end,
	empty = function()
		state.mag, state.chambered, state.boltOpen = 0, false, true
		state.spares, state.loose = if gun.inside then {} else { gun.magSize }, 3
		load()
	end,
	clip = function()
		state.mag, state.chambered, state.boltOpen = 0, false, true
		state.spares, state.loose = { gun.magSize }, 0
		load()
		state.spares = {}
	end,
	fast = function()
		state.mag = math.floor(gun.magSize / 3)
		state.spares = { gun.magSize }
		wantsAim = false
		assert(GunState.startReload(gun, state, now), "nothing to load")
		played, bumped, thrown = 0, 0, false
		wait(0.2)
		assert(GunState.hurry(gun, state, now), "can't be hurried")
		while state.reload do
			step()
		end
		wait(0.35)
	end,
	wall = function()
		Strain.beside(strain, 2.5, 1)
		wait(0.25)
		Strain.beside(strain, 1.8, 1)
		wait(1)
	end,
	plate = function()
		struckBy("thorax", 4, true, Vector3.new(0.25, 0, 1))
	end,
	helmet = function()
		struckBy("head", 6, true, Vector3.new(0.7, 0, 0.7))
	end,
	calm = function()
		wait(3)
	end,
	hip = function()
		wantsAim = false
		wait(0.4)
	end,
	run = function()
		running = true
		wait(0.6)
		running = false
	end,
	check = function()
		checkedAt = now
		wait(Check.TIME + 0.2)
	end,
}
for _, zone in { "head", "thorax", "stomach", "leftArm", "rightArm", "leftLeg", "rightLeg" } do
	ACTS[`hit_{zone}`] = function()
		struckBy(zone, 34, false, Vector3.new(0.3, 0, 1))
	end
end
-- One picture each, for sheets of many guns: at the hip, running, and with the magazine
-- in the hand and as far from the gun as it is still seen (or half way through loading).
function ACTS.sheet()
	local kept = {}
	ACTS.idle()
	table.insert(kept, frames[#frames])
	ACTS.run()
	table.insert(kept, frames[#frames])
	wait(0.5)
	local from = #frames
	ACTS.loaded()
	local best, most = frames[from + 1], -math.huge
	for i = from + 1, #frames do
		local frame = frames[i]
		-- Round by round: where one goes in.
		local worth = if frame.round then 0.1 - math.abs(frame.done - 0.4) else -math.abs(frame.done - 0.5)
		if frame.magazine and frame.shift > 0.1 then
			local x, y, z = frame.magazine[1], frame.magazine[2], -frame.magazine[3]
			local high = math.tan(math.rad(35)) * z
			local seen = z > 0.3 and math.abs(y) < 0.72 * high and math.abs(x) < 1.5 * high
			worth = if seen then math.min(frame.shift, 1.2) else worth
		end
		if worth > most then
			best, most = frame, worth
		end
	end
	table.insert(kept, best)
	table.clear(frames)
	table.move(kept, 1, #kept, 1, frames)
end

function ACTS.chamber()
	chamber = true
	ACTS.check()
	chamber = false
end

for _, kind in { "dud", "case", "feed", "stuck" } do
	ACTS[kind] = function()
		state.wear.jammed = kind
		state.chambered, state.boltOpen, state.mag = true, false, 5
		wait(0.3)
		load()
	end
end
function ACTS.jam()
	for _, kind in { "dud", "case", "feed", "stuck" } do
		if gun.reloadTime[kind] then
			ACTS[kind]()
		end
	end
end
function ACTS.look()
	for _, kind in if gun.reloadTime.feed then { "case", "feed" } else { "stuck" } do
		state.wear.jammed = kind
		ACTS.check()
	end
	state.wear.jammed = nil
end

step()
for _, act in string.split(acts, ",") do
	label = act
	assert(ACTS[act], `no act {act}`)()
end
local off, fitted, moved = {}, {}, {}
for mesh, at in layout.own do
	if at == false then
		table.insert(off, mesh)
	else
		moved[mesh] = numbers(at) -- a cut stock brings the front sight back
	end
end
for _, part in layout.parts do
	table.insert(
		fitted,
		{ id = part.id, at = numbers(part.frame), without = part.without, stretch = part.stretch }
	)
end
fs.writeFile(
	out,
	serde.encode("json", {
		gun = id,
		caliber = gun.caliber,
		fps = FPS,
		pivot = { gun.rig.pivots.Magazine.X, gun.rig.pivots.Magazine.Y, gun.rig.pivots.Magazine.Z },
		muzzle = { gun.rig.points.Muzzle.X, gun.rig.points.Muzzle.Y, gun.rig.points.Muzzle.Z },
		sounds = heard,
		frames = frames,
		off = off,
		moved = moved,
		fitted = fitted,
	})
)
print(`{id}: {#frames} frames`)
