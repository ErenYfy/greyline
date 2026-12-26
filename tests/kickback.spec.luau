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
	moved: ((number) -> any)?
): { Look }
	local kickback, seen = Kickback.new(), {}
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
		while fired < shots and at >= fired * 60 / RIFLE.rpm do
			fired += 1
			Kickback.shot(kickback, Recoil.shot(RIFLE.recoil, fired, aim, "stand"), 1, RIFLE.recoil.settle)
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
	["the sights are level at both ends of raising them"] = function()
		local middle = GunPose.solve(RIFLE, { aim = 0.5, sprint = 0, wall = 0 }).gun
		assert(math.abs(math.deg(math.asin(middle.RightVector.Y))) > 3, "it leans over on the way")
		local up = GunPose.solve(RIFLE, { aim = 1, sprint = 0, wall = 0 }).gun
		near(up.RightVector.Y, 0, 1e-4)
	end,
}
