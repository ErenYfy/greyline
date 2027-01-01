--!strict
-- How a burst of the usual rifle feels: quick knock, rattle, and home again.
local harness = require("./harness")
local near = harness.near
local Vector3 = harness.Vector3
local GunPose = harness.shared("View/GunPose")
local Guns = harness.shared("Guns")
local Kickback = harness.shared("View/Kickback")
local Recoil = harness.shared("View/Recoil")

local RIFLE = Guns.get("ar556_sentry")

type Look = { at: number, back: number, up: number, view: number, side: number, roll: number }

-- Fires `shots` and watches for so many seconds.
local function burst(
	shots: number,
	seconds: number,
	fps: number,
	aim: number,
	moved: ((number) -> any)?,
	other: any?
): { Look }
	local gun = other or RIFLE
	local kickback, seen = Kickback.new(), {}
	Kickback.hold(kickback, gun.recoil)
	local fired, view, side = 0, 0, 0
	for frame = 0, math.floor(seconds * fps) do
		local at = frame / fps
		local pull = if moved then moved(at) / fps else Vector3.zero
		local step = Kickback.step(kickback, 1 / fps, pull)
		view += step.look.X + pull.X
		side += step.look.Y + pull.Y
		local up = step.gun:ToOrientation()
		table.insert(seen, {
			at = at,
			back = step.gun.Position.Z,
			up = math.deg(up),
			view = math.deg(view),
			side = math.deg(side),
			roll = math.deg(step.roll),
		})
		while fired < shots and at >= fired * 60 / gun.rpm do
			fired += 1
			Kickback.shot(kickback, Recoil.shot(gun.recoil, fired, aim, "stand"), 1, gun.recoil.settle)
		end
	end
	return seen
end

local function most(seen: { Look }, key: string): (number, number)
	local best, at = -math.huge, 0
	for _, look in seen do
		if (look :: any)[key] > best then
			best, at = (look :: any)[key], look.at
		end
	end
	return best, at
end

return {
	["one shot hits at once and is over in a moment"] = function()
		for _, fps in { 30, 60, 144 } do
			local seen = burst(1, 1.5, fps, 0)
			local back, when = most(seen, "back")
			assert(when <= 0.04, `the gun is back only after {when} s at {fps} frames`)
			assert(back > 0.05 and back < 0.15, `{back} studs back at {fps} frames`)
			local least = 0
			for _, look in seen do
				least = math.min(least, look.back)
			end
			assert(least < -0.002 and least > -back * 0.3, "it comes forward a little too far")
			local last = seen[#seen]
			near(last.back, 0, 1e-3)
			near(last.up, 0, 0.02)
			near(last.roll, 0, 0.02)
		end
	end,
	["a burst climbs, jumps most at the start and finds most of the way back"] = function()
		local tops = {}
		for i, fps in { 30, 60, 144 } do
			local seen = burst(10, 2.5, fps, 1)
			local top = most(seen, "view")
			assert(top > 1.8 and top < 5, `{top} degrees up`)
			tops[i] = top
			local last = seen[#seen].view
			near(last / top, 1 - RIFLE.recoil.settle, 0.12)
		end
		near(tops[1], tops[3], 0.5, "the same at any frame rate")
		local early = burst(3, 3 * 60 / RIFLE.rpm, 144, 1)
		local all = burst(30, 30 * 60 / RIFLE.rpm, 144, 1)
		assert(early[#early].view / 3 > all[#all].view / 30 * 1.4)
	end,
	["who holds the gun down isn't pulled down again after"] = function()
		local seen = burst(10, 2.5, 60, 1, function(at)
			return if at < 0.7 then Vector3.new(math.rad(-4), 0, 0) else Vector3.zero
		end)
		local last = seen[#seen].view
		local stops = 0
		for _, look in seen do
			if look.at <= 0.7 then
				stops = look.view
			end
		end
		assert(math.abs(last - stops) < 0.9, `{stops} when it stops, {last} after`)
	end,
	["every kind of gun has its own feel"] = function()
		-- One aimed shot: how far back and up the gun goes, how far the view, and
		-- how long until each has mostly found back.
		local function feel(id: string)
			local gun = Guns.get(id)
			local seen = burst(1, 3, 120, 1, nil, gun)
			local back, up, view = most(seen, "back"), most(seen, "up"), most(seen, "view")
			local gunBack, viewBack = 0, 0
			local rest = seen[#seen].view
			for _, look in seen do
				if math.abs(look.back) > back * 0.12 then
					gunBack = look.at
				end
				if look.view - rest > (view - rest) * 0.1 then
					viewBack = look.at
				end
			end
			local side = 0
			for _, look in burst(20, 20 * 60 / gun.rpm, 120, 1, nil, gun) do
				side = math.max(side, math.abs(look.side))
			end
			return {
				back = back,
				up = up,
				view = view,
				gun = gunBack,
				home = viewBack,
				side = side,
			}
		end
		local rifle, pistol = feel("ar556_sentry"), feel("p9_warden")
		local smg, shotgun = feel("t9_hornet"), feel("m12_harrow")
		local marksman, sniper = feel("sr308_longrun"), feel("hn300_sable")
		local machine = feel("lmg556_anvil")
		assert(pistol.up > rifle.up * 5 and pistol.gun < 0.45, "a pistol flips and is down again")
		assert(smg.view < rifle.view * 0.6 and smg.gun < rifle.gun, "a submachine gun hardly moves")
		assert(shotgun.back > rifle.back * 2 and shotgun.gun > rifle.gun * 1.4, "a shotgun shoves")
		assert(marksman.view > rifle.view * 1.15 and marksman.home > rifle.home)
		assert(sniper.view > marksman.view * 1.5 and sniper.home > rifle.home * 1.6, "it takes its time")
		assert(machine.view < rifle.view and machine.side > rifle.side * 1.3, "it drags to the sides")
	end,
	["working the bolt or the pump moves the gun and leaves it where it was"] = function()
		for _, id in { "m12_harrow", "hn300_sable" } do
			local gun = Guns.get(id)
			local function at(cycle: number?)
				return GunPose.solve(gun, { aim = 1, sprint = 0, wall = 0, cycle = cycle }).gun
			end
			local still = at(nil)
			assert((at(0.45).Position - still.Position).Magnitude > 0.03, id)
			assert(at(0.999):FuzzyEq(still, 1e-3) and at(0):FuzzyEq(still, 1e-3), id)
			local last = still.Position
			for i = 0, 100 do
				local here = at(i / 100.001).Position
				assert((here - last).Magnitude < 0.02, `{id} jumps at {i}`)
				last = here
			end
		end
	end,
	["the sights are level at both ends of raising them"] = function()
		local middle = GunPose.solve(RIFLE, { aim = 0.5, sprint = 0, wall = 0 }).gun
		assert(math.abs(math.deg(math.asin(middle.RightVector.Y))) > 3, "it leans over on the way")
		local up = GunPose.solve(RIFLE, { aim = 1, sprint = 0, wall = 0 }).gun
		near(up.RightVector.Y, 0, 1e-4)
	end,
}
