--!strict
-- What a hit does to the view and the gun of whoever takes it.
local harness = require("./harness")
local Struck = harness.shared("View/Struck")
local Zones = harness.shared("Health/Zones")

type Most = { look: any, drop: number, gun: any, tilt: any, over: number }

-- One hit from start to end, and how far everything went.
local function play(zone: string?, damage: number, stopped: boolean?, view: number?): (Most, number)
	local s = Struck.new()
	local rings =
		Struck.hit(s, { damage = damage, zone = zone, stopped = stopped, up = 0.6, left = 0.8 }, view or 1)
	local most = {
		look = harness.Vector3.zero,
		drop = 0,
		gun = harness.Vector3.zero,
		tilt = harness.Vector3.zero,
		over = 0,
	}
	for i = 1, 300 do
		local frame = Struck.step(s, 1 / 60)
		if frame.look.Magnitude > most.look.Magnitude then
			most.look = frame.look
		end
		most.drop = math.max(most.drop, frame.drop)
		if s.gun.position.Magnitude > most.gun.Magnitude then
			most.gun = s.gun.position
		end
		if s.tilt.position.Magnitude > most.tilt.Magnitude then
			most.tilt = s.tilt.position
		end
		if frame.look.Magnitude > math.rad(0.3) or frame.drop > 0.03 then
			most.over = i / 60
		end
	end
	return most, rings
end

return {
	["every place feels different, and none for long"] = function()
		local hits = {}
		for _, zone in Zones.list do
			local most = play(zone, 30)
			hits[zone] = most
			assert(math.deg(most.look.Magnitude) < 7, `{zone}: {math.deg(most.look.Magnitude)} degrees`)
			assert(most.drop <= 0.75 and most.over < 1.1, `{zone}: over after {most.over} s`)
		end
		assert(hits.leftLeg.drop > 2 * hits.thorax.drop, "a leg doesn't give way")
		assert(hits.stomach.look.X < 0 and hits.stomach.look.X < hits.thorax.look.X, "doesn't fold forward")
		assert(hits.head.look.Magnitude > 1.5 * hits.thorax.look.Magnitude, "the head hardly moves")
		assert(hits.rightArm.gun.Magnitude > 1.2 * hits.thorax.gun.Magnitude)
		-- To the side that was hit.
		assert(hits.rightArm.gun.X > 0 and hits.leftArm.gun.X < 0)
		assert(hits.rightLeg.look.Z < 0 and hits.leftLeg.look.Z > 0)
	end,
	["hit after hit, the gun hangs no lower than after one, and comes up again at once"] = function()
		local hit = { damage = 30, zone = "thorax", up = 0, left = 0 }
		local function lowest(hits: number): (number, number)
			local s = Struck.new()
			local low, back = 0, 0
			for i = 0, 240 do
				if i % 5 == 0 and i / 5 < hits then
					Struck.hit(s, hit, 1)
				end
				Struck.step(s, 1 / 60)
				low = math.min(low, s.tilt.position.X)
				back = if s.tilt.position.X < math.rad(-1) then i - (hits - 1) * 5 else back
			end
			return low, back / 60
		end
		local one = lowest(1)
		local many, back = lowest(8)
		assert(many < one * 0.9 and many > one * 1.35, `{math.deg(one)} and {math.deg(many)} degrees`)
		assert(back < 0.6, `{back} s until they can shoot`)
	end,
	["even a cannon doesn't turn the picture over"] = function()
		for _, zone in Zones.list do
			local most = play(zone, 500)
			assert(math.abs(most.look.Z) <= math.rad(6) + 1e-6 and most.drop <= 0.75)
			assert(math.deg(most.look.Magnitude) < 10, `{zone}: {math.deg(most.look.Magnitude)}`)
		end
	end,
	["a plate that held is felt, a scratch hardly"] = function()
		local held, scratch = play("thorax", 2, true), play("thorax", 2)
		assert(held.look.Magnitude > 2 * scratch.look.Magnitude)
		local _, helmet = play("head", 5, true)
		local _, chest = play("thorax", 30)
		assert(helmet > 0.5 and chest == 0, "only the helmet rings")
	end,
	["turning it down moves the knock into the gun"] = function()
		local all, less = play("thorax", 30, nil, 1), play("thorax", 30, nil, 0.2)
		assert(less.look.Magnitude < 0.25 * all.look.Magnitude and less.drop < 0.25 * all.drop)
		assert(less.gun.Magnitude >= all.gun.Magnitude - 1e-6)
		assert(less.tilt.Magnitude > all.tilt.Magnitude, "a steadier aim for a setting")
	end,
}
