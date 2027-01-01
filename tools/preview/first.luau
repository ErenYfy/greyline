--!strict
-- Films what somebody with a gun sees while they move: the real client/Mover in
-- a world of boxes (tests/legs) with the gun in front of it, for weight_scene.js.
-- Used by weight.luau and doors.luau.
local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")
local Legs = require("../../tests/legs")
local dress = require("./sleeves")
local harness = require("../../tests/harness")
local Ailing = harness.shared("View/Ailing")
local ArmPose = harness.shared("View/ArmPose")
local Ease = harness.shared("Core/Ease")
local GunParts = harness.shared("View/GunParts")
local GunPose = harness.shared("View/GunPose")
local Guns = harness.shared("Guns")
local KickPose = harness.shared("View/KickPose")
local Kickback = harness.shared("View/Kickback")
local Laden = harness.shared("View/Laden")
local ReachPose = harness.shared("View/ReachPose")
local Sway = harness.shared("View/Sway")
local CFrame, Vector3 = harness.CFrame, harness.Vector3

local FPS, FINE = 30, 4

local First = {}

First.FPS = FPS
-- Where the world of boxes lies in the map of the scene.
First.base = CFrame.new()
-- Adds to a frame before it is kept.
First.more = nil :: ((frame: any) -> ())?
First.far = 2.5 -- studs to what a boot goes for

local gun = assert(Guns.get(process.args[1]), "no such gun")
local out = process.args[2]
local heft = Sway.heft(gun.aimTime)

local frames: { any } = {}
local uniform = "uniform_combat_multi"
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
		sway = own * Ailing.gun(legs.attributes.BadArm or 0, shown, legs.clock) * Sway.step(
			sway,
			legs.camera.CFrame.Rotation,
			legs.root.AssemblyLinearVelocity,
			legs.mover.grounded,
			shown,
			sprint,
			dt,
			1,
			legs.mover.tread(),
			heft * Laden.trails(legs.attributes.LoadShare or 0)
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
		uniform,
		"Left",
		ArmPose.solve(pose.left.shoulder, reach(pose.support), pose.left.pole, pose.left.back)
	)
	dress.arm(
		sleeves,
		uniform,
		"Right",
		ArmPose.solve(pose.right.shoulder, pose.trigger, pose.right.pole, pose.right.back)
	)
	local kicked = heave and heave.kicked
	local leg = if kicked then KickPose.leg(kicked, First.far) else nil
	if leg then
		-- It hangs on the body, so it doesn't tip with the view.
		local _, yaw = legs.camera.CFrame:ToOrientation()
		local level = legs.camera.CFrame.Rotation:Inverse() * CFrame.Angles(0, yaw, 0)
		dress.leg(sleeves, uniform, { cframe = level * leg.cframe, size = leg.size })
	end
	local frame = {
		name = name,
		camera = numbers(First.base * legs.camera.CFrame),
		gun = numbers(pose.gun),
		magazine = if pose.magazine then numbers(pose.magazine) else nil,
		parts = parts,
		sleeves = sleeves,
		fov = 70 * (1 + (gun.aimZoom - 1) * shown),
	}
	if First.more then
		First.more(frame)
	end
	table.insert(frames, frame)
end

function First.film(seconds: number, name: string)
	for _ = 1, math.round(seconds * FPS) do
		for _ = 1, FINE do
			local dt = 1 / FPS / FINE
			legs.step(dt, aim)
			local load = legs.attributes.LoadShare or 0
			local slower = Ailing.slower(legs.attributes.BadArm or 0) * Laden.raises(load)
			aim = Ease.approach(aim, if wantsAim then 1 else 0, dt / gun.aimTime / slower)
			sprint = Ease.approach(
				sprint,
				if legs.mover.sprinting() then 1 else 0,
				dt / (0.22 * (heft * Laden.trails(load)) ^ 0.7)
			)
		end
		draw(name)
	end
end

function First.start(x: number, z: number, load: number): any
	legs = Legs.new({ Legs.box(-500, -1, -500, 1000, 1, 1000) }, { LoadShare = load })
	legs.root.CFrame = CFrame.new(x, 3, z)
	legs.pitch = math.rad(-3)
	sway, kickback = Sway.new(), Kickback.new()
	Kickback.hold(kickback, gun.recoil)
	aim, wantsAim, sprint = 0, false, 0
	legs.go(0.5)
	return legs
end

function First.aim(up: boolean)
	wantsAim = up
end

function First.save()
	local at = gun.rig.pivots.Magazine
	local pivot = { at.X, at.Y, at.Z }
	fs.writeFile(`{out}/frames.json`, serde.encode("json", { fps = FPS, pivot = pivot, frames = frames }))
	print(#frames)
end

return First
