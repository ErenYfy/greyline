--!strict
-- Calls to the squad: how long they stay and where on the screen they are.
local harness = require("./harness")
local Calls = harness.shared("Raid/Calls")
local Look = harness.shared("Menu/Look")
local MateLayout = harness.shared("Raid/MateLayout")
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
	["a friend has a mark all the time, and a name when it helps"] = function()
		local function draw(at: any, more: { [string]: any }?): { any }
			local view: any = {
				width = 1920,
				height = 1080,
				fov = 70,
				now = 1,
				calls = {},
				mates = { { name = "Mara", at = at } },
			}
			for key, value in more or {} do
				view[key] = value
			end
			return MateLayout.solve(view)
		end
		local near, ahead, aside =
			Vector3.new(-9, 1, -20), Vector3.new(4, 1, -200), Vector3.new(-120, 1, -160)
		assert(#draw(near) == 2 and #draw(ahead) == 2, "no name")
		assert(#draw(aside) == 1, "a name far off that nobody looks at")
		assert(#draw(near, { aim = 1 }) == 1 and #draw(ahead, { aim = 1 }) == 1, "a name in the sight")
		assert(#draw(Vector3.new(0, 0, -2)) == 0 and #draw(Vector3.new(0, 0, 30)) == 0)
		local day, night = draw(near)[2].colour[1], draw(near, { dark = 0.7 })[2].colour[1]
		assert(night < day * 0.75, "as bright at night as by day")
	end,
	["a hit shows on a friend's mark, and an empty one stays where they fell"] = function()
		local function draw(mate: any): { any }
			mate.name, mate.at = "Mara", mate.at or Vector3.new(4, 1, -200)
			local view = { width = 1920, height = 1080, fov = 70, now = 1, calls = {}, mates = { mate } }
			return MateLayout.solve(view :: any)
		end
		local well, hit = draw({})[1], draw({ hit = 1 })[1]
		assert(hit.w > well.w and hit.fill ~= well.fill, "the same as before the hit")
		assert(string.find(draw({})[2].text, ", 56 m", 1, true), draw({})[2].text)
		assert(draw({ at = Vector3.new(-9, 1, -20) })[2].text == "Mara", "how far somebody beside you is")
		local fell = draw({ gone = "died" })
		assert(fell[1].line == Look.text and string.find(fell[2].text, "Mara fell here", 1, true))
		assert(string.find(draw({ gone = "lost" })[2].text, "no connection", 1, true))
	end,
	["what is called never covers what it means, and never leaves the screen"] = function()
		for i = 0, 200 do
			local a = i * 0.7
			local at = Vector3.new(math.cos(a) * 60, math.sin(a * 3) * 60, math.sin(a) * 60)
			for _, size in { { 1920, 1080 }, { 1096, 663 }, { 844, 390 } } do
				local sheet = MateLayout.solve({
					width = size[1],
					height = size[2],
					fov = 70,
					now = 1,
					mates = {},
					calls = { { call = call("enemy", 1, 0), name = "Somebody", at = at } },
				} :: any)
				assert(#sheet == 3)
				local mark = sheet[1]
				for _, each in { sheet[2], sheet[3] } do
					local wide = Look.width(each.text, each.size, 1)
					local from = if each.align == "left"
						then each.x
						elseif each.align == "right" then each.x + each.w - wide
						else each.x + (each.w - wide) / 2
					assert(from >= 0 and from + wide <= size[1], `{each.text} at {from} of {size[1]}`)
					assert(each.y >= 0 and each.y + each.h <= size[2], `{each.text} at {each.y} of {size[2]}`)
					local over = each.y < mark.y + mark.h and each.y + each.h > mark.y
					assert(not over or from > mark.x + mark.w or from + wide < mark.x, "over its own mark")
				end
			end
		end
		local function shown(age: number, aim: number): number
			return #MateLayout.solve({
				width = 1920,
				height = 1080,
				fov = 70,
				now = age,
				aim = aim,
				mates = {},
				calls = { { call = call("enemy", 1, 0), at = Vector3.new(0, 0, -90) } },
			} :: any)
		end
		assert(shown(1, 1) == 3 and shown(4, 1) == 1 and shown(4, 0) == 3, "words in the sight for too long")
	end,
	["every call has words and a time, anything else isn't one"] = function()
		for kind in Calls.STAYS do
			assert(Calls.WORDS[kind] and Calls.known(kind))
		end
		for _, bad in { "wave", 5, false, {} } :: { any } do
			assert(not Calls.known(bad))
		end
		assert(Calls.words(call("loot", 1, 0), "Mara") == "Mara: Loot here" and Calls.far(357) == 100)
		assert(Calls.words(call("loot", 1, 0)) == "Loot here", "you know who you are")
	end,
}
