--!strict
-- Calls to the squad: how long they stay and where on the screen they are.
local harness = require("./harness")
local Calls = harness.shared("Raid/Calls")
local Vector3 = harness.Vector3

local function call(kind: string, who: number, at: number): any
	return { kind = kind, who = who, position = Vector3.new(0, 0, 0), at = at }
end

return {
	["a new call takes the place of the old one and they all run out"] = function()
		local list = {}
		Calls.add(list, call("enemy", 1, 0))
		Calls.add(list, call("enemy", 2, 0))
		Calls.add(list, call("enemy", 1, 3))
		assert(#list == 2 and list[2].at == 3)
		Calls.pass(list, 7)
		assert(#list == 1 and list[1].who == 1)
		Calls.pass(list, 60)
		assert(#list == 0)
		for who = 1, 20 do
			Calls.add(list, call("look", who, 0))
		end
		assert(#list <= 6)
	end,
	["a marker sits on its point, or waits at the edge on the right side"] = function()
		local x, y, seen = Calls.place(Vector3.new(0, 0, -50), 70, 1920, 1080)
		assert(seen and x == 960 and y == 540)
		x, y, seen = Calls.place(Vector3.new(10, 5, -50), 70, 1920, 1080)
		assert(seen and x > 960 and y < 540)
		x, y, seen = Calls.place(Vector3.new(-200, 0, -10), 70, 1920, 1080)
		assert(not seen and x < 100 and math.abs(y - 540) < 1)
		x, y, seen = Calls.place(Vector3.new(5, 0, 80), 70, 1920, 1080)
		assert(not seen and x > 1800, "behind on the right")
		for i = 0, 300 do
			local a = i * 0.7
			local at = Vector3.new(math.cos(a) * 60, math.sin(a * 3) * 60, math.sin(a) * 60)
			x, y = Calls.place(at, 70, 1280, 720)
			assert(x == x and x >= 69 and x <= 1211 and y >= 69 and y <= 651, `{at} at {x} {y}`)
		end
	end,
	["every call has words and a time, anything else isn't one"] = function()
		for kind in Calls.STAYS do
			assert(Calls.WORDS[kind] and Calls.known(kind))
		end
		for _, bad in { "wave", 5, false, {} } :: { any } do
			assert(not Calls.known(bad))
		end
		local words, far = Calls.text(call("loot", 1, 0), "Mara", Vector3.new(0, 0, 357))
		assert(words == "Mara: Loot here" and far == "100 m")
	end,
}
