--!strict
-- What the weight of the body does to the view and the gun: getting down and
-- up, crawling, starting and stopping, a heavy bag, coming down. The real
-- client/Mover in a flat world (tests/legs) with a gun in front of it, for
-- weight_scene.js.
--
--   lune run tools/preview/weight <gun id> <out folder>
--   THREE=<folder with three> node tools/preview/moves.js <out folder> 960x540 0 weight_scene.js
local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")
local Legs = require("../../tests/legs")
local dress = require("./sleeves")
local harness = require("../../tests/harness")
local ArmPose = harness.shared("View/ArmPose")
local Ease = harness.shared("Core/Ease")
local GunParts = harness.shared("View/GunParts")
local GunPose = harness.shared("View/GunPose")
local Guns = harness.shared("Guns")
local Kickback = harness.shared("View/Kickback")
local ReachPose = harness.shared("View/ReachPose")
local Sway = harness.shared("View/Sway")
local CFrame, Vector3 = harness.CFrame, harness.Vector3

local FPS, FINE = 30, 4
local AHEAD, STILL = Vector3.new(0, 0, -1), Vector3.zero
local gun = assert(Guns.get(process.args[1]), "no such gun")
local out = process.args[2]
local heft = Sway.heft(gun.aimTime)

local frames: { any } = {}
local legs: any, sway: any, kickback: any
local aim, wantsAim, sprint = 0, false, 0

local function numbers(at: any): { number }
	return { at:GetComponents() }
end

-- The left hand on the ground, as client/FreeHand does it.
local function reach(from: any): any
	local now = legs.reached[#legs.reached]
	if now == nil then
		return from
	end
	if now.still and now.still() then
		now.since = math.max(now.since, legs.clock - now.stays)
	end
	local t = legs.clock - now.since
	return if t >= ReachPose.TIMES[now.kind]
		then from
		else ReachPose.solve(now.kind, t, from, legs.camera.CFrame:PointToObjectSpace(now.spot)).hand
end

local function draw(name: string)
	local heave = legs.mover.heave and legs.mover.heave()
	local shown = Ease.smooth(aim)
	local dt = 1 / FPS
	local own = if heave then harness.shared("View/Heave").gun(heave, shown) else CFrame.new()
	local pose = GunPose.solve(gun, {
		aim = aim,
		sprint = sprint,
		wall = 0,
		check = 0,
		checked = 0,
		looks = "check",
		away = 0,
		reload = nil,
		cycle = nil,
		sway = own * Sway.step(
			sway,
			legs.camera.CFrame.Rotation,
			legs.root.AssemblyLinearVelocity,
			legs.mover.grounded,
			shown,
			sprint,
			dt,
			1,
			legs.mover.tread(),
			heft
		),
		kick = Kickback.step(kickback, dt).gun,
	})
	local parts = {}
	local moved = GunParts.solve(gun, {
		sinceShot = 10,
		boltOpen = false,
		trigger = 0,
		mode = "semi",
		boltCatch = pose.boltCatch,
		charge = pose.charge,
		lift = pose.lift,
		open = pose.open,
		stuck = nil,
	})
	for part, at in moved do
		parts[part] = numbers(at)
	end
	local sleeves = {}
	dress.arm(
		sleeves,
		"uniform_combat_multi",
		"Left",
		ArmPose.solve(pose.left.shoulder, reach(pose.support), pose.left.pole, pose.left.back)
	)
	dress.arm(
		sleeves,
		"uniform_combat_multi",
		"Right",
		ArmPose.solve(pose.right.shoulder, pose.trigger, pose.right.pole, pose.right.back)
	)
	table.insert(frames, {
		name = name,
		camera = numbers(legs.camera.CFrame),
		gun = numbers(pose.gun),
		magazine = if pose.magazine then numbers(pose.magazine) else nil,
		parts = parts,
		sleeves = sleeves,
		fov = 70 * (1 + (gun.aimZoom - 1) * shown),
	})
end

local function film(seconds: number, name: string)
	for _ = 1, math.round(seconds * FPS) do
		for _ = 1, FINE do
			local dt = 1 / FPS / FINE
			legs.step(dt, aim)
			aim = Ease.approach(aim, if wantsAim then 1 else 0, dt / gun.aimTime)
			sprint = Ease.approach(sprint, if legs.mover.sprinting() then 1 else 0, dt / (0.22 * heft ^ 0.7))
		end
		draw(name)
	end
end

local function start(x: number, z: number, load: number)
	legs = Legs.new({ Legs.box(-500, -1, -500, 1000, 1, 1000) }, { LoadShare = load })
	legs.root.CFrame = CFrame.new(x, 3, z)
	legs.pitch = math.rad(-3)
	sway, kickback = Sway.new(), Kickback.new()
	Kickback.hold(kickback, gun.recoil)
	aim, wantsAim, sprint = 0, false, 0
	legs.go(0.5)
end

start(0, -14, 0.2)
film(0.4, "Crouch")
legs.press("crouch")
film(0.9, "Crouch")
legs.press("crouch")
film(1, "Crouch")

film(0.2, "Lie down, crawl, get up")
legs.press("prone")
film(1.6, "Lie down, crawl, get up")
legs.controls.way = AHEAD
film(3.4, "Lie down, crawl, get up")
legs.controls.way = STILL
film(0.4, "Lie down, crawl, get up")
legs.press("prone")
film(1.3, "Lie down, crawl, get up")
legs.press("crouch")
film(0.9, "Lie down, crawl, get up")

start(0, -14, 0.2)
film(0.3, "Sprint and stop")
legs.controls.way, legs.held.sprint = AHEAD, true
film(1.9, "Sprint and stop")
legs.controls.way, legs.held.sprint = STILL, false
film(1.5, "Sprint and stop")

start(0, -14, 1)
film(0.3, "The same with a full bag")
legs.controls.way = AHEAD
film(1.5, "The same with a full bag")
legs.held.sprint = true
film(1.6, "The same with a full bag")
legs.controls.way, legs.held.sprint = STILL, false
film(1.8, "The same with a full bag")

start(0, -20, 0.2)
film(0.3, "Jump, then a drop from the first floor")
legs.jump()
film(1.3, "Jump, then a drop from the first floor")
legs.root.CFrame = CFrame.new(0, 13, -20)
film(1.9, "Jump, then a drop from the first floor")

start(0, -14, 0.2)
film(0.3, "Lean")
legs.held.leanRight = true
film(0.8, "Lean")
legs.held.leanRight, legs.held.leanLeft = false, true
film(0.9, "Lean")
legs.held.leanLeft = false
film(0.8, "Lean")

local at = gun.rig.pivots.Magazine
local pivot = { at.X, at.Y, at.Z }
fs.writeFile(`{out}/frames.json`, serde.encode("json", { fps = FPS, pivot = pivot, frames = frames }))
print(#frames)
