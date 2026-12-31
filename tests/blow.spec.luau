--!strict
local harness = require("./harness")
local Blow = harness.shared("View/Blow")
local BodyMotion = harness.shared("View/BodyMotion")
local Mood = harness.shared("Ai/Mood")
local CFrame, Vector3 = harness.CFrame, harness.Vector3

local function half(): number
	return 0.5
end

local WAYS = {
	left = Vector3.new(1, 0, 0),
	right = Vector3.new(-1, 0, 0),
	top = Vector3.new(0, 0, 1),
	bottom = Vector3.new(0, 0, -1),
}

return {
	["the edge on the side a hit came from is the darkest, whichever way you look"] = function()
		for _, turn in { 0, 1.2, -2.5 } do
			local camera = CFrame.Angles(0, turn, 0)
			for name, way in WAYS do
				local sides = Blow.sides(camera, camera:VectorToWorldSpace(way))
				for other, share in sides do
					assert(share > 0.3, "every edge gets some")
					assert(other == name or share < sides[name] - 0.5, `{name}: {other}`)
				end
			end
		end
	end,
	["the view is knocked away from the shot"] = function()
		local camera = CFrame.new()
		local _, left = Blow.knock(camera, WAYS.right, half)
		local _, right = Blow.knock(camera, WAYS.left, half)
		assert(left > 0.5 and right < -0.5)
		local up = Blow.knock(camera, WAYS.top, half)
		local down = Blow.knock(camera, WAYS.bottom, half)
		assert(up > 0.5 and down < -0.5)
		-- A fall has no side.
		local sides = Blow.sides(camera, nil)
		assert(sides.left == sides.right and sides.top == sides.bottom)
	end,
	["the head is down when calm, sweeps when wary and holds still on someone"] = function()
		local function look(mood: string): (number, number, number)
			local m = BodyMotion.new()
			local most, least = -9, 9
			for i = 1, 60 * 8 do
				BodyMotion.step(m, {
					velocity = Vector3.zero,
					turned = 0,
					crouch = 0,
					prone = false,
					lean = 0,
					aside = 0,
					pitch = 0,
					gun = nil,
					low = mood == "calm",
					reload = nil,
					act = nil,
					stow = false,
					mood = mood,
				}, 1 / 60)
				if i > 60 then
					most, least = math.max(most, m.glance), math.min(least, m.glance)
				end
			end
			return most, least, m.nod
		end
		local _, _, down = look("calm")
		assert(down > 0.1 and down < 0.17, `{down}`)
		local most, least = look("wary")
		assert(most > 0.45 and least < -0.45, `{least} to {most}`)
		most, least, down = look("on")
		assert(most - least < 0.01 and math.abs(down) < 0.01)
	end,
	["whoever sees someone has their eyes on them, whatever else they do"] = function()
		local seen = { visible = true }
		assert(Mood.of({ state = "cover", target = seen }) == "on")
		assert(Mood.of({ state = "stare" }) == "on")
		assert(Mood.of({ state = "cover" }) == "wary" and Mood.of({ state = "check" }) == "wary")
		assert(Mood.of({ state = "patrol" }) == "calm" and Mood.of({ state = "flee" }) == nil)
	end,
}
