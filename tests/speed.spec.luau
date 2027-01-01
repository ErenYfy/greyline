--!strict
-- What a slow screen gives up, and when.
local harness = require("./harness")
local Speed = harness.shared("Speed")

local function run(meter: any, rate: number, seconds: number): number
	local changes = 0
	for _ = 1, math.ceil(rate * seconds) do
		if Speed.step(meter, 1 / rate) then
			changes += 1
		end
	end
	return changes
end

return {
	["a slow screen goes down, a fast one up, and neither flickers"] = function()
		local meter = Speed.meter(3)
		run(meter, 25, 5)
		assert(meter.level == 2, "still drawing too much")
		run(meter, 25, 20)
		assert(meter.level == 1)
		-- It runs well now, but going up straight away would only make it slow again.
		run(meter, 60, 60)
		assert(meter.level == 1, "up too soon")
		run(meter, 60, 100)
		assert(meter.level >= 2, "never up again")
		assert(run(Speed.meter(3), 48, 300) == 0, "changes for no reason")
	end,
	["a player's wish counts for that part alone, and every part is in one"] = function()
		local low, high = Speed.LEVELS[1], Speed.LEVELS[3]
		local mixed = Speed.mix(1, { grass = 3, shadows = 0 })
		assert(mixed.grass == high.grass and mixed.shadows == low.shadows and mixed.rain == low.rain)
		mixed = Speed.mix(1, { grass = 3, shadows = 3, effects = 3, distance = 3 })
		for name, value in high do
			assert(mixed[name] == value, `nobody can set {name}`)
		end
		assert(low.grass ~= high.grass, "the levels themselves were changed")
	end,
	["loading is not a slow screen"] = function()
		local meter = Speed.meter(3)
		for _ = 1, 20 do
			Speed.step(meter, 1.5)
		end
		assert(meter.level == 3)
	end,
	["each level draws no less than the one below"] = function()
		for i = 2, #Speed.LEVELS do
			for name, value in Speed.LEVELS[i] do
				local below = Speed.LEVELS[i - 1][name]
				assert(
					if table.find({ "pixels", "pictures", "full", "small", "casts" }, name)
						then value <= below
						else value >= below,
					name
				)
			end
		end
	end,
	["particles get fewer, but never none, and smoke to hide in stays"] = function()
		assert(Speed.count(10, 0.3) == 3 and Speed.count(1, 0.3) == 1 and Speed.count(10, 0.3, true) == 10)
	end,
	["bodies move in every frame close by and through a scope, less far away and behind"] = function()
		assert(Speed.pace(50, 70, true) == 0 and Speed.pace(400, 12, true) == 0)
		assert(Speed.pace(200, 70, true) > 0 and Speed.pace(400, 70, true) > Speed.pace(200, 70, true))
		assert(Speed.pace(5, 70, false) == 0 and Speed.pace(50, 70, false) > Speed.pace(400, 70, true))
		-- However seldom they are moved, the legs keep up and nothing runs away.
		local BodyMotion = harness.shared("View/BodyMotion")
		local ends = {}
		for i, every in { 1 / 120, 1 / 12 } do
			local motion = BodyMotion.new()
			for _ = 1, math.round(6 / every) do
				local pose = BodyMotion.step(motion, {
					velocity = harness.Vector3.new(0, 0, -11),
					turned = 0,
					crouch = 0,
					prone = false,
					lean = 0,
					aside = 0,
					pitch = 0,
					low = false,
				}, every)
				for name, joint in pose.joints do
					assert(joint.Position.Magnitude < 3, `{name} at {joint.Position}`)
				end
			end
			ends[i] = motion.steps
		end
		assert(ends[1] > 10 and math.abs(ends[1] - ends[2]) <= 1, `{ends[1]} steps and {ends[2]}`)
	end,
	["every piece of worn gear has a colour for far away"] = function()
		local Far = harness.shared("Wear/Far")
		local Looks: { [string]: boolean } = { head = true, hair = true, beard = true }
		for id, shape in harness.shared("Wear/Shapes").all do
			if Looks[shape.kind] then
				continue -- heads and hair take the colour the player picked
			end
			for _, piece in shape.pieces do
				local hex = Far[id] and Far[id][piece.name]
				assert(hex and #hex == 6, `{id} {piece.name}: run tools/wear/far.py`)
			end
		end
	end,
	["a scope brings small pieces back"] = function()
		assert(Speed.seen(0.2, 10, 70, 2.5))
		assert(not Speed.seen(0.2, 200, 70, 2.5))
		assert(Speed.seen(0.2, 200, 10, 2.5))
		assert(Speed.seen(2, 300, 70, Speed.LEVELS[1].pixels), "a chest disappears on phones")
	end,
	["a low level leaves out nothing of the town that somebody could be behind"] = function()
		local V = require("@lune/roblox").Vector3
		assert(Speed.slight(V.new(2.2, 1.1, 0.4)), "an oil lamp")
		assert(not Speed.slight(V.new(2.2, 0.4, 1.3)), "a head fits behind it")
		assert(not Speed.slight(V.new(6, 0.2, 0.2)), "a pole")
		-- And the things it does leave out are dots by then.
		for _, level in Speed.LEVELS do
			assert(Speed.seen(1.2, 40, 70, level.small), "a toolbox across the street")
		end
	end,
}
