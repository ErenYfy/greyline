--!strict
-- Checks the first-person picture of every gun, so a new gun with a bad point
-- fails here and not on someone's screen.
local harness = require("./harness")
local ArmPose = harness.shared("View/ArmPose")
local GunParts = harness.shared("View/GunParts")
local GunPose = harness.shared("View/GunPose")
local Guns = harness.shared("Guns")
local Holds = harness.shared("View/Holds")
local Reloads = harness.shared("View/Reloads")
local Size = harness.shared("Guns/Size")
local Sounds = harness.shared("Guns/Sounds")
local CFrame, Vector3 = harness.CFrame, harness.Vector3

local STILL = { aim = 0, sprint = 0, wall = 0 }

local function each(run: (gun: any) -> ())
	local problems = {}
	for _, gun in Guns.list do
		local ok, problem = pcall(run, (Size.own(gun)))
		if not ok then
			table.insert(problems, `{gun.id}: {problem}`)
		end
	end
	if #problems > 0 then
		error(table.concat(problems, "\n"), 0)
	end
end

-- Where a point lands on screen, as a share of half the screen's height.
local function onScreen(p: any, fov: number): (number, number)
	local half = math.tan(math.rad(fov / 2))
	return p.X / -p.Z / half, p.Y / -p.Z / half
end

return {
	["every gun has all it needs"] = function()
		each(function(gun)
			for _, name in
				{ "Muzzle", "PistolGrip", "Handguard", "RearAperture", "FrontPost", "Port", "MagWell" }
			do
				assert(gun.rig.points[name], `no point {name}`)
			end
			assert(gun.rig.pivots.Magazine, "no magazine pivot")
			assert(Holds.kinds[gun.hold], `no hold {gun.hold}`)
			assert(Reloads[gun.reload], `no reload {gun.reload}`)
			assert(Sounds.list[gun.sounds], `no sounds {gun.sounds}`)
			assert(gun.rig.points.Muzzle.Z < gun.rig.points.PistolGrip.Z, "the muzzle points backwards")
			assert(gun.rig.points.FrontPost.Z < gun.rig.points.RearAperture.Z, "the sights are swapped")
		end)
	end,
	["aiming puts both sights on the exact middle of the screen"] = function()
		each(function(gun)
			local pose = GunPose.solve(gun, { aim = 1, sprint = 0, wall = 0 })
			for _, name in { "RearAperture", "FrontPost" } do
				local x, y = onScreen(pose.gun * gun.rig.points[name], 70)
				harness.near(x, 0, 1e-4, name)
				harness.near(y, 0, 1e-4, name)
			end
		end)
	end,
	["the eye comes close to a sight with a ring, and stays back from a red dot"] = function()
		local gun = Guns.get("hn16_meridian") :: any
		local function away(of: any): number
			local pose = GunPose.solve(of, { aim = 1, sprint = 0, wall = 0 })
			return -(pose.gun * of.rig.points.RearAperture).Z
		end
		harness.near(away(gun), 0.26, 1e-3)
		local dotted = table.clone(gun)
		dotted.optic = true
		assert(away(dotted) > 0.4, `{away(dotted)}`)
		assert(away(Guns.get("vk47_bastion")) < 0.51, "its notch is a few pixels from the stock")
		-- Its aim is approved as it is.
		assert(away(Guns.get("ar556_sentry")) > 0.4, "the AR-556 came closer")
	end,
	["the view comes closer for irons, not for a red dot, a pistol or the AR-556"] = function()
		local gun = Guns.get("vk47_bastion") :: any
		assert(GunPose.irons(gun) < 0.95)
		local dotted = table.clone(gun)
		dotted.optic = true
		for _, same in { dotted, Guns.get("ar556_sentry"), Guns.get("hn9_regent") } :: { any } do
			assert(GunPose.irons(same) == 1, same.id)
		end
	end,
	["the hands on a pistol go up with its kick, more than the gun does"] = function()
		local gun = Guns.get("p9_warden") :: any
		local kick = CFrame.Angles(math.rad(9), 0, 0)
		local still = GunPose.solve(gun, { aim = 1, sprint = 0, wall = 0 })
		local up = GunPose.solve(gun, { aim = 1, sprint = 0, wall = 0, kick = kick })
		for _, hand in { "support", "trigger" } do
			local held = up.gun * (still.gun:Inverse() * (still :: any)[hand])
			local more = (up :: any)[hand].Y - held.Y
			assert(more > 0.05 and more < 0.15, `{hand}: {more}`)
		end
	end,
	["shots land on the middle of the screen, aimed and from the hip"] = function()
		each(function(gun)
			for _, case in { { aim = 1, at = GunPose.ZERO }, { aim = 0, at = 60 } } do
				local pose = GunPose.solve(gun, { aim = case.aim, sprint = 0, wall = 0 })
				local origin, direction = GunPose.shot(gun, pose.gun, case.aim == 1)
				local reach = origin + direction * ((-case.at - origin.Z) / direction.Z)
				harness.near(reach.X, 0, 0.05, "left or right")
				harness.near(reach.Y, 0, 0.05, "up or down")
			end
		end)
	end,
	["the gun is upright and on the right at the hip"] = function()
		each(function(gun)
			local pose = GunPose.solve(gun, STILL)
			assert(pose.gun.UpVector.Y > 0.97, "tilted") -- short ones lean 11 degrees
			local x, y = onScreen(pose.gun * gun.rig.points.Muzzle, 70)
			assert(x > 0.05 and x < 0.4 and y < -0.05 and y > -0.5, `muzzle at {x}, {y}`)
		end)
	end,
	["both arms reach the gun in every pose"] = function()
		each(function(gun)
			local inputs: { any } = {
				STILL,
				{ aim = 1, sprint = 0, wall = 0 },
				{ aim = 0, sprint = 1, wall = 0 },
				{ aim = 0, sprint = 0, wall = 1 },
			}
			for kind in gun.reloadTime do
				for p = 0, 1, 0.02 do
					table.insert(
						inputs,
						{ aim = 0, sprint = 0, wall = 0, reload = { kind = kind, progress = p } } :: any
					)
				end
			end
			for p = 0, 1, 0.02 do
				for looks in
					{ check = true, look = gun.reloadTime.dud, chamber = Reloads[gun.reload].chamber } :: any
				do
					table.insert(
						inputs,
						{ aim = 0, sprint = 0, wall = 0, check = 1, checked = p, looks = looks } :: any
					)
				end
			end
			for _, input in inputs do
				local pose = GunPose.solve(gun, input)
				local left = ArmPose.solve(
					pose.left.shoulder,
					pose.support,
					pose.left.pole,
					pose.left.back,
					pose.left.wide
				)
				local right = ArmPose.solve(
					pose.right.shoulder,
					pose.trigger,
					pose.right.pole,
					pose.right.back,
					pose.right.wide
				)
				assert(
					left.stretched < 0.25 and right.stretched < 0.25,
					`out of reach: {left.stretched}, {right.stretched}, aim {input.aim}, sprint {input.sprint}, wall {input.wall}, reload {input.reload and input.reload.kind} {input.reload and input.reload.progress}, looks {input.looks} {input.checked}`
				)
				for _, arm in { { left, pose.support }, { right, pose.trigger } } do
					local fore = arm[1].fore
					local tip = fore.cframe * Vector3.new(0, 0, -fore.size.Z / 2)
					harness.near((tip - arm[2]).Magnitude, 0, 1e-3, "arm end")
				end
			end
		end)
	end,
	["a gun is loaded round by round without a jump, and the hand works the action"] = function()
		each(function(gun)
			if gun.inside then
				local last: any = nil
				local order = if gun.reloadTime.first
					then { "openEmpty", "first", "round", "clip", "close" }
					else { "open", "round", "round", "clip", "close" }
				for _, kind in order do
					local steps = math.ceil(gun.reloadTime[kind] * 60)
					for i = 0, steps do
						local pose = GunPose.solve(
							gun,
							{ aim = 0, sprint = 0, wall = 0, reload = { kind = kind, progress = i / steps } }
						)
						if last then
							assert((pose.support - last.support).Magnitude < 0.42, `{kind} hand jumps`)
							assert(math.abs(pose.open - last.open) < 0.25, `{kind} snaps open`)
						end
						last = pose
					end
				end
			end
			if gun.action ~= "self" then
				local rest, most = GunPose.solve(gun, STILL), 0
				for p = 0, 0.999, 0.01 do
					local pose = GunPose.solve(gun, { aim = 1, sprint = 0, wall = 0, cycle = p })
					most = math.max(most, pose.charge)
					local right = ArmPose.solve(
						pose.right.shoulder,
						pose.trigger,
						pose.right.pole,
						pose.right.back,
						pose.right.wide
					)
					assert(right.stretched < 0.25, "the bolt is out of reach")
				end
				assert(most > 0.95 and rest.charge == 0 and rest.lift == 0)
			end
		end)
	end,
	["the support hand touches the handguard"] = function()
		each(function(gun)
			local pose = GunPose.solve(gun, STILL)
			-- From the surface of the hand, which may lie beside a small grip.
			local left = ArmPose.solve(pose.left.shoulder, pose.support, pose.left.pole, pose.left.back).fore
			local at =
				left.cframe:PointToObjectSpace(pose.gun * GunPose.supportAt(gun.rig, Holds.kinds[gun.hold]))
			local half = left.size / 2
			local gap = Vector3.new(
				math.max(math.abs(at.X) - half.X, 0),
				math.max(math.abs(at.Y) - half.Y, 0),
				math.max(math.abs(at.Z) - half.Z, 0)
			).Magnitude
			assert(gap < 0.08, `{gap} studs away`)
		end)
	end,
	["a reload has no jumps"] = function()
		each(function(gun)
			for kind in gun.reloadTime do
				local last: any = nil
				local steps = math.ceil(gun.reloadTime[kind] * 60)
				for i = 0, steps do
					local pose = GunPose.solve(gun, {
						aim = 0,
						sprint = 0,
						wall = 0,
						reload = { kind = kind, progress = i / steps },
					})
					if last then
						local hand = (pose.support - last.support).Magnitude
						assert(hand < 0.42, `{kind} hand jumps {hand} at {i / steps}`)
						local grip = gun.rig.points.PistolGrip
						assert(((pose.gun * grip) - (last.gun * grip)).Magnitude < 0.12, `{kind} gun jumps`)
						-- The magazine may only swap or appear while it's off screen.
						if pose.magazine and last.magazine then
							local jump = (pose.magazine.Position - last.magazine.Position).Magnitude
							local _, y = onScreen(pose.magazine.Position, 70)
							assert(
								jump < 0.42 or y < -1.2,
								`{kind} magazine jumps {jump} at {i / steps}, y {y}`
							)
						end
					end
					last = pose
				end
			end
		end)
	end,
	["a second press turns one reload into the other without a jump"] = function()
		local GunState = harness.shared("Guns/GunState")
		each(function(gun)
			local fast = gun.reloadTime.fast
			if fast then
				for seconds = 0, GunState.HURRY, 0.04 do
					local function pose(kind: string): any
						local progress = seconds / gun.reloadTime[kind]
						return GunPose.solve(
							gun,
							{ aim = 0, sprint = 0, wall = 0, reload = { kind = kind, progress = progress } }
						)
					end
					local a, b = pose("loaded"), pose("fast")
					harness.near((a.gun.Position - b.gun.Position).Magnitude, 0, 0.01, "gun")
					harness.near((a.support - b.support).Magnitude, 0, 0.01, "hand")
				end
			end
		end)
	end,
	["a reload starts and ends exactly in the normal hold"] = function()
		each(function(gun)
			local rest = GunPose.solve(gun, STILL)
			for kind in gun.reloadTime do
				-- Round by round, only opening starts there and only closing ends there.
				local ends = if kind == "open" or kind == "openEmpty"
					then { 0 }
					elseif kind == "close" then { 1 }
					elseif kind == "round" or kind == "clip" or kind == "first" then {}
					else { 0, 1 }
				for _, progress in ends do
					local pose = GunPose.solve(
						gun,
						{ aim = 0, sprint = 0, wall = 0, reload = { kind = kind, progress = progress } }
					)
					harness.near((pose.gun.Position - rest.gun.Position).Magnitude, 0, 1e-3)
					harness.near((pose.support - rest.support).Magnitude, 0, 1e-3)
					harness.near((pose.magazine.Position - rest.magazine.Position).Magnitude, 0, 1e-3)
				end
			end
		end)
	end,
	["a magazine that the fists would hide is taken out to look at"] = function()
		each(function(gun)
			local lines = Reloads[gun.reload]
			local timeline = GunPose.timelineOf(gun, "check")
			assert(timeline == lines.check or timeline == lines.held, gun.id)
			assert(gun.kind ~= "pistol" or lines.held == nil or timeline == lines.held, gun.id)
			for kind in gun.reloadTime do
				assert(GunPose.timelineOf(gun, kind) == lines[kind], `{gun.id}: {kind} changed`)
			end
		end)
	end,
	["every gun has its own drill, and every drill a gun"] = function()
		local Drills = harness.shared("Guns/Drills")
		for id, drill in Drills do
			assert(Guns.get(id), `{id} is no gun`)
			assert(Reloads[drill.reload], `{id}: no reload {drill.reload}`)
			assert(Reloads[drill.reload].check, `{drill.reload} has no check`)
		end
		each(function(gun)
			assert(gun.drill, gun.id)
			for kind in gun.reloadTime do
				assert(Reloads[gun.reload][kind], `{gun.id}: no moves for {kind}`)
			end
			assert(gun.reloadTime.dud == nil or Reloads[gun.reload].look, "no look at the port")
			assert(
				(gun.reloadTime.stuck == nil) == (Reloads[gun.reload].chamber == nil),
				"no look into the chamber"
			)
		end)
	end,
	["the magazine is on the screen while it is changed"] = function()
		each(function(gun)
			local foot = gun.rig.grips.magazine
			if foot and gun.reloadTime.loaded then
				local pose = GunPose.solve(
					gun,
					{ aim = 0, sprint = 0, wall = 0, reload = { kind = "loaded", progress = 0.45 } }
				)
				local _, y = onScreen(pose.gun * (foot + Vector3.new(0, 0.1, 0)), 70)
				assert(y > -1, `the magazine well is at {y}`)
			end
		end)
	end,
	["neither arm hides the magazine while it is out of the gun"] = function()
		local function hides(block: any, point: any): boolean
			local eye, to =
				block.cframe:PointToObjectSpace(Vector3.zero), block.cframe:PointToObjectSpace(point)
			for i = 1, 40 do
				local at = eye:Lerp(to, i / 40)
				local half = block.size / 2
				if math.abs(at.X) < half.X and math.abs(at.Y) < half.Y and math.abs(at.Z) < half.Z then
					return true
				end
			end
			return false
		end
		local function arm(a: any, hand: any): any
			return ArmPose.solve(a.shoulder, hand, a.pole, a.back, a.wide).fore
		end
		each(function(small)
			local gun = Size.own(small)
			if gun.reloadTime.loaded == nil then
				return
			end
			local pivot = gun.rig.pivots.Magazine
			local foot = (gun.rig.grips.magazine or pivot) - pivot
			-- Its middle; in a pistol both points are at its foot.
			local middle = if foot.Magnitude > 0.15 then foot / 2 else foot + Vector3.new(0, 0.25, 0)
			local seen = 0
			for p = 0, 1, 0.01 do
				local pose = GunPose.solve(
					gun,
					{ aim = 0, sprint = 0, wall = 0, reload = { kind = "loaded", progress = p } }
				)
				if pose.magazine then
					local at = pose.magazine * middle
					local _, y = onScreen(at, 70)
					local out = (pose.magazine.Position - pose.gun * pivot).Magnitude
					local hidden = hides(arm(pose.left, pose.support), at)
						or hides(arm(pose.right, pose.trigger), at)
					if out > 0.3 and y > -1 and not hidden then
						seen += 1
					end
				end
			end
			-- A long or heavy one only comes by.
			assert(seen >= 1, `{gun.id}: its magazine is seen for {seen} hundredths of the reload`)
		end)
	end,
	["reload timelines run in order"] = function()
		for name, kinds in Reloads do
			for kind, line in kinds do
				for _, list in { line.hand, line.sounds, line.bumps } do
					for i = 2, #list do
						assert(list[i].at >= list[i - 1].at, `{name} {kind} step {i}`)
					end
				end
				assert(line.poseIn < line.poseOut[1] and line.poseOut[2] <= 1)
				assert(line.carry[1] < line.carry[2])
			end
		end
	end,
	["the bolt goes back and comes home, and stays open when empty"] = function()
		local input =
			{ sinceShot = 10, boltOpen = false, trigger = 0, mode = "auto", boltCatch = 0, charge = 0 }
		assert(GunParts.boltBack(input) == 0)
		local most = 0
		for t = 0, 0.074, 0.001 do
			input.sinceShot = t
			most = math.max(most, GunParts.boltBack(input))
		end
		assert(most > 0.9 and GunParts.boltBack(input) == 0, "home before the next shot")
		input.boltOpen = true
		assert(GunParts.boltBack(input) == 1)
	end,
	["moving parts turn around their own pins"] = function()
		each(function(gun)
			local moved = GunParts.solve(
				gun,
				{ sinceShot = 10, boltOpen = false, trigger = 1, mode = "auto", boltCatch = 1, charge = 0 }
			)
			for _, name in { "Trigger", "Selector", "BoltCatch" } do
				local pin = gun.rig.pivots[name]
				if pin and moved[name] then
					harness.near((moved[name] * pin - pin).Magnitude, 0, 1e-4, name)
				end
			end
		end)
	end,
	["recoil and sway move the gun, never break it"] = function()
		each(function(gun)
			local pose = GunPose.solve(gun, {
				aim = 1,
				sprint = 0,
				wall = 0,
				sway = CFrame.new(0.01, 0, 0),
				kick = CFrame.new(0, 0, 0.1) * CFrame.Angles(0.03, 0, 0),
			})
			local up = pose.gun * gun.rig.points.Muzzle
			local rest = GunPose.solve(gun, { aim = 1, sprint = 0, wall = 0 }).gun * gun.rig.points.Muzzle
			assert(up.Y > rest.Y and up.Z > rest.Z, "kick goes up and back")
		end)
	end,
}
