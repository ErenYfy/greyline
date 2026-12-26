--!strict
-- What the end of a raid tells: who killed you and from where, and what you
-- brought out.
local harness = require("./harness")
local Fallen = harness.shared("View/Fallen")
local Ride = harness.shared("View/Ride")
local Spread = harness.shared("View/Spread")
local EndLayout = harness.shared("Raid/EndLayout")
local Haul = harness.shared("Raid/Haul")
local Inventory = harness.shared("Inventory")
local Items = harness.shared("Items")
local Kinds = harness.shared("Ai/Kinds")
local Story = harness.shared("Raid/Story")
local CFrame, Vector3 = harness.CFrame, harness.Vector3

local ORIGIN, NORTH, EAST = Vector3.new(0, 0, 0), Vector3.new(0, 0, -1), Vector3.new(1, 0, 0)

local function blow(name: string, from: any): any
	return { name = name, weapon = "Rifle", from = from, at = ORIGIN, facing = NORTH }
end

local function words(sheet: { any }): string
	local list = {}
	for _, e in sheet do
		table.insert(list, e.text or "")
	end
	return table.concat(list, " | ")
end

return {
	["where a shot came from, as you stood and on the compass"] = function()
		local far = Vector3.new(0, 0, 100)
		assert(Story.from(far, ORIGIN, NORTH) == "Behind you, south")
		assert(Story.from(far, ORIGIN, EAST) == "On your right, south")
		assert(Story.from(-far, ORIGIN, NORTH) == "In front of you, north")
		assert(Story.from(-far, ORIGIN, EAST) == "On your left, north")
		assert(Story.from(Vector3.new(60, 30, 60), ORIGIN, NORTH):find("south%-east, from above"))
		assert(Story.from(Vector3.new(0, -20, 5), ORIGIN, NORTH):find("from below"))
		assert(not Story.from(Vector3.new(0, 10, 300), ORIGIN, NORTH):find("above"), "hardly higher")
		assert(Story.from(ORIGIN, ORIGIN, NORTH) == "Right next to you")
	end,
	["every enemy has a name to put on the page"] = function()
		assert(Story.enemy("drifter") == "A drifter" and Story.enemy(nil) == "A drifter")
		for id in Kinds.all do
			assert(string.match(Story.enemy(id), "^%u"), id)
		end
	end,
	["both sides of a fight are counted, and the others apart"] = function()
		local log = Story.new()
		local me, him, other = {}, {}, {}
		Story.note(log, me, him, "leftArm", blow("A drifter", Vector3.new(0, 0, 357)), 1)
		Story.note(log, me, him, "leftArm", blow("A drifter", Vector3.new(0, 0, 357)), 1.01) -- a pellet
		Story.note(log, me, him, "thorax", blow("A drifter", Vector3.new(0, 0, 35.7)), 2)
		Story.note(log, me, other, "head", blow("Somebody", EAST), 2)
		Story.note(log, him, me, "stomach", blow("Me", ORIGIN), 2)
		local tale = Story.tell(log, me, him)
		assert(tale.name == "A drifter" and tale.metres == 10, "the last blow counts")
		assert(tale.you.leftArm == 1 and tale.you.thorax == 1 and tale.you.head == nil)
		assert(tale.them.stomach == 1 and tale.others == 1)
		assert(Story.tell(log, him, other) == nil)
		Story.note(log, me, me, "thorax", blow("Me", ORIGIN), 3)
		assert(Story.tell(log, me, me) == nil, "your own grenade")
	end,
	["finds are counted with what is on them, most valuable first"] = function()
		local person = Inventory.new("bandage", "p")
		person.id = "@person"
		local function thing(id: string, uid: string, found: boolean): any
			local item = Inventory.new(id, uid)
			item.found = found
			return item
		end
		local gun, own = thing("bandage", "gun", true), thing("bandage", "own", false)
		gun.parts = { sight = thing("marks", "part", true) }
		own.parts = { sight = thing("marks", "new", true) }
		person.parts, person.grids = { a = gun, b = own }, { { { item = thing("bandage", "two", true) } } }
		local list = Haul.of(person)
		local price = Items.get("bandage").price
		local marks = Items.get("marks").price * Inventory.count(gun.parts.sight)
		assert(#list == 2, `{#list}`)
		assert(Haul.worth(list) == math.floor(2 * price + marks) + math.floor(marks))
		assert(list[1].worth >= list[2].worth)
	end,
	["with nothing found your own things lie there, each kind once"] = function()
		local rig = Inventory.new("rig_grimwald_t56", "rig")
		for i, id in { "bandage", "bandage", "mag_ar556_30" } do
			assert(Inventory.add(rig, Inventory.new(id, `i{i}`)) == nil)
		end
		local person = Inventory.new("@person", "me")
		person.parts = { rig = rig }
		local list = Haul.carried(person)
		assert(#list == 2 and list[1].worth >= list[2].worth and #Haul.of(person) == 0)
		-- A can isn't blown up to be as tall as it could be wide.
		assert(Spread.grow(Vector3.new(0.2, 0.5, 0.2), 0.7, 2.2, 4) == 1.4)
		assert(Spread.grow(Vector3.new(4, 0.5, 1), 0.7, 2.2, 2) == 0.5)
	end,
	["getting out: the world goes dark, then the finds land one by one"] = function()
		local haul = {}
		for i = 1, 3 do
			table.insert(haul, { id = "bandage", count = 1, worth = 100 * i })
		end
		local result: any = { outcome = "extracted", exit = "Bus Stop", time = 90, players = 0, enemies = 1 }
		result.found, result.haul, result.backAt, result.mates = 600, haul, 100, 0
		local view: any = { width = 1920, height = 941, now = 60, result = result, gained = 5, xp = 5 }
		local function at(since: number?): string
			local sheet: any = {}
			view.since = since
			EndLayout.draw(sheet, view, 0.87)
			return words(sheet)
		end
		assert(at(0) == "", "still in the world")
		assert(not at(1):find("YOU GOT OUT"))
		assert(not at(EndLayout.LEAVE):find("Back to"))
		assert(at(EndLayout.LEAVE + 0.9):find("0 Marks") and at(EndLayout.LEAVE + 0.9):find("Back to"))
		assert(at(30):find("600 Marks") and at(nil):find("600 Marks") and at(nil):find("Bus Stop"))
		local before = 0
		for i = 0, 100 do
			local laid = EndLayout.laid(i / 10, 3)
			assert(laid >= before and laid <= 3)
			before = laid
		end
		assert(before == 3)
		assert(
			EndLayout.laid(EndLayout.LEAVE + 2, 3) > 0 and EndLayout.laid(EndLayout.LEAVE + 2, 3, true) == 0
		)
		assert(not EndLayout.ready(result, 5, true) and EndLayout.ready(result, 7, true))
	end,
	["the bus: comes on time, never backwards, and brakes softly"] = function()
		for _, whole in { 1.5, 4, 6 } do
			local before, fastest = 0, 1 / 0
			for i = 0, 120 do
				local gone, speed = Ride.come(i / 120 * whole, whole)
				assert(gone >= before - 1e-9 and speed <= fastest + 1e-9)
				before, fastest = gone, speed
			end
			harness.near(before, 1, 1e-6)
			assert(Ride.come(whole + 3, whole) == 1 and Ride.come(-1, whole) == 0)
		end
	end,
	["the bus leaving: dark, seen, dark, and it gets away from the camera"] = function()
		assert(
			Ride.dark(0) == 0
				and Ride.dark(Ride.DOWN) == 1
				and Ride.dark(3) == 0
				and Ride.dark(Ride.LEAVE) == 1
		)
		local stood, way = Vector3.new(146, 4, 16), Vector3.new(1, 0, 0)
		for _, across in { -15, 15, 9 } do
			for i = 0, 40 do
				local since = Ride.UP + 0.6 + i / 40 * (Ride.GONE - Ride.UP - 0.6)
				local bus = stood + way * Ride.away(since)
				local camera = Ride.camera(stood, way, across, bus)
				assert((camera.Position - bus).Magnitude > 7, "ran over")
				-- Some of it is in the picture.
				local seen = false
				for _, along in { -15, 0, 15 } do
					local at = camera:PointToObjectSpace(bus + way * along + Vector3.new(0, 5, 0))
					seen = seen
						or (at.Z < -2 and math.abs(at.X / at.Z) < 0.75 and math.abs(at.Y / at.Z) < 0.45)
				end
				assert(seen, `{across} {since}`)
			end
		end
	end,
	["dying: the camera stays behind the body and keeps the shot in sight"] = function()
		local body, way = Vector3.new(10, 1, 5), Vector3.new(0, 0, -1)
		local turned, free = Fallen.choose(body, way, function(from, to)
			return to.Magnitude
		end)
		assert(turned == way)
		for _, share in { 0, 0.5, 1 } do
			local camera = Fallen.camera(body, turned, free, share, 16 / 9)
			local at = camera:PointToObjectSpace(body)
			assert(at.Z < 0 and at.X > 0, "right of the words")
			assert(camera:PointToObjectSpace(body + way * 80).Z < 0)
		end
		-- A wall behind the body: it goes round to where there's room.
		local other = Fallen.choose(body, way, function(from, to)
			return if to.Z > 1 then 1 else to.Magnitude
		end)
		assert(other ~= way)
	end,
	["dying: the eyes fall to the ground once and never through it"] = function()
		local eye = CFrame.new(3, 5, 2) * CFrame.Angles(0, 1, 0) * CFrame.Angles(-0.5, 0, 0)
		assert((Fallen.drop(eye, 0, 4, 1, NORTH, 1).Position - eye.Position).Magnitude < 1e-6)
		for _, side in { 1, -1 } do
			for i = 0, 40 do
				local now = Fallen.drop(eye, i / 20, 4, side, NORTH, i % 2)
				assert(now.Position.Y > 1.3 and now.Position.Y < 5.01)
			end
			local last = Fallen.drop(eye, 2, 4, side, NORTH, 1)
			assert(math.abs(last.RightVector.Y) > 0.9, "on its side")
		end
		local last = 0
		for i = 0, 40 do
			local y = Fallen.rise(eye, 20, i).Position.Y
			assert(y > last and y >= 26)
			last = y
		end
	end,
	["the table: nothing lies on anything else or over the edge"] = function()
		local sizes = {}
		for i = 1, 14 do
			table.insert(sizes, { w = 0.5 + i % 5 * 0.4, d = 0.4 + i % 3 * 0.3 })
		end
		local function lying(size)
			return { w = math.max(size.w, size.d), d = math.min(size.w, size.d) }
		end
		local spots, count = Spread.lay(sizes, 6.1, 3), 0
		for i, a in spots do
			if a then
				count += 1
				local s = lying(sizes[i])
				assert(math.abs(a.x) + s.w / 2 <= 3.06 and math.abs(a.z) + s.d / 2 <= 1.51)
				for j = i + 1, #sizes do
					local b, o = spots[j], lying(sizes[j])
					assert(
						not b
							or math.abs(a.x - b.x) >= (s.w + o.w) / 2 - 1e-6
							or math.abs(a.z - b.z) >= (s.d + o.d) / 2 - 1e-6
					)
				end
			end
		end
		assert(count >= 8)
		-- A long gun lies across the table, not over its edge.
		local gun = Spread.lay({ { w = 0.3, d = 3.17 } }, 4.6, 2.7)[1]
		assert(gun and gun.turned)
		assert(Spread.grow(Vector3.new(0.3, 0.8, 4), 0.7, 2.2, 2) == 0.5)
	end,
	["dying: the mark of the shot never lies on the words"] = function()
		for x = 0, 1900, 100 do
			local sheet: any = {}
			EndLayout.draw(sheet, {
				width = 1920,
				height = 1080,
				now = 60,
				death = { reason = "Shot", shown = 1 },
				open = 1,
				mark = { x = x, y = 500, text = "A miner, 11 metres" },
				gained = 0,
				xp = 0,
			}, 1)
			for _, element in sheet do
				if element.text == "A miner, 11 metres" then
					assert(element.x >= 744 and element.x + element.w <= 1920)
				end
			end
		end
	end,
	["dying: the page fits, with and without somebody to blame"] = function()
		local result: any = { outcome = "died", time = 90, players = 0, enemies = 1, found = 0, haul = {} }
		result.backAt, result.mates = 100, 2
		local tale = Story.new()
		local me, him = {}, {}
		Story.note(tale, me, him, "head", blow("A soldier of the cordon", Vector3.new(0, 0, 357)), 1)
		for _, size in { { 1920, 1080 }, { 1366, 768 }, { 800, 600 }, { 3840, 2160 } } do
			for _, told in { false, Story.tell(tale, me, him) } :: { any } do
				local sheet: any = {}
				EndLayout.draw(sheet, {
					width = size[1],
					height = size[2],
					now = 60,
					result = result,
					death = { reason = "Shot in the head", shown = 1, tale = told or nil },
					gained = 5,
					xp = 5,
				}, math.max(0.6, math.min(size[1] / 1920, size[2] / 1080)))
				for _, e in sheet :: { any } do
					local fits = e.soft
						or e.x >= 0 and e.y >= 0 and e.x + e.w <= size[1] and e.y + e.h <= size[2]
					assert(fits, `{e.text} at {size[1]}`)
				end
				assert((words(sheet):find("100 metres") ~= nil) == (told ~= false))
			end
		end
	end,
}
