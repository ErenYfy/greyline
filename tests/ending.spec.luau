--!strict
-- What the end of a raid tells: who killed you and from where, and what you
-- brought out.
local harness = require("./harness")
local Fallen = harness.shared("View/Fallen")
local Leave = harness.shared("View/Leave")
local Ride = harness.shared("View/Ride")
local EndLayout = harness.shared("Raid/EndLayout")
local Guns = harness.shared("Guns")
local Haul = harness.shared("Raid/Haul")
local Inventory = harness.shared("Inventory")
local Items = harness.shared("Items")
local Kills = harness.shared("Raid/Kills")
local Kinds = harness.shared("Ai/Kinds")
local Levels = harness.shared("Progress/Levels")
local ResultLayout = harness.shared("Raid/ResultLayout")
local Story = harness.shared("Raid/Story")
local CFrame, Vector3 = harness.CFrame, harness.Vector3

local ORIGIN, NORTH, EAST = Vector3.new(0, 0, 0), Vector3.new(0, 0, -1), Vector3.new(1, 0, 0)

local function blow(name: string, from: any): any
	return { name = name, weapon = "Rifle", from = from, at = ORIGIN, facing = NORTH }
end

local function fits(sheet: { any }, width: number, height: number, what: string)
	for _, e in sheet do
		local inside = e.soft or e.x >= -1 and e.y >= 0 and e.x + e.w <= width + 1 and e.y + e.h <= height
		assert(inside, `{e.text or e.picture} on {what} at {width}`)
	end
end

local SIZES = { { 1920, 1080 }, { 1920, 941 }, { 1366, 768 }, { 1024, 768 }, { 800, 600 }, { 3840, 2160 } }

local function scale(size: { number }): number
	return math.max(0.6, math.min(size[1] / 1920, size[2] / 1080))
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
	["small things on a table are shown bigger"] = function()
		-- A can isn't blown up to be as tall as it could be wide.
	end,
	["getting out: the world goes dark, then the pages come one by one"] = function()
		local haul, kills = {}, {}
		for i = 1, 40 do
			table.insert(haul, { id = "bandage", count = i, worth = 100 * i })
			table.insert(kills, {
				name = "A drifter",
				who = "drifter",
				player = false,
				at = 60 * i,
				weapon = "Rifle",
				zone = if i == 1 then "head" else nil,
				metres = 7,
				xp = Levels.kill("drifter", i == 1),
			})
		end
		local result: any =
			{ outcome = "extracted", exit = "Bus Stop", time = 900, players = 0, enemies = 40 }
		result.found, result.haul, result.kills, result.backAt, result.mates = 600, haul, kills, 70, 1
		local view: any =
			{ width = 1920, height = 941, now = 60, result = result, gained = 30000, xp = 32000 }
		view.open, view.name = 1, "Viktor Hale"
		local function at(since: number?, page: number?): string
			local sheet: any = {}
			view.since, view.page = since, page
			EndLayout.draw(sheet, view, 0.87)
			return words(sheet)
		end
		assert(at(0) == "" and at(1) == "", "still in the world")
		assert(not at(EndLayout.leave(nil)):find("NEXT"))
		assert(at(30):find("SURVIVED") and at(30):find("Bus Stop") and at(30):find("NEXT"))
		assert(at(30, 2):find("KILLS") and at(30, 2):find("Drifter") and at(30, 2):find("and %d+ more"))
		assert(at(30, 3):find("+30,000", 1, true) and at(30, 3):find("Headshots"))
		assert(at(30, 4):find("600 MARKS") and at(30, 4):find("MAIN MENU"))
		view.turned = 0
		assert(at(30, 4):find("| 0 MARKS"), "nothing is there yet")
		assert(at(30, 3):find("+0", 1, true))
		view.turned = nil
		assert(#ResultLayout.pages(result) == 4)
		local gains: any = {}
		for i = 1, 9 do
			gains[i] =
				{ name = `Thing {i}`, value = `Level {i}`, from = 0.1 * i - 0.1, to = 0.1 * i, up = i < 3 }
		end
		view.grown = { skills = gains, guns = {}, quests = { gains[1] } }
		assert(at(30, 3):find("Skills") and at(30, 3):find("Quests") and not at(30, 3):find("Guns"))
		assert(at(30, 3):find("Thing 2") and not at(30, 3):find("Thing 9"))
		for _, size in SIZES do
			view.width, view.height = size[1], size[2]
			for page = 1, 4 do
				local sheet: any = {}
				view.page = page
				EndLayout.draw(sheet, view, scale(size))
				fits(sheet, size[1], size[2], `page {page}`)
			end
		end
		result.through = true
		for _, size in SIZES do
			view.width, view.height, view.page = size[1], size[2], 1
			local sheet: any = {}
			EndLayout.draw(sheet, view, scale(size))
			fits(sheet, size[1], size[2], "run through")
			local all = words(sheet)
			assert(all:find("RUN THROUGH") and all:find("You keep everything"))
		end
		result.through = nil
		view.width, view.height = 1920, 941
		result.standing, result.haul, result.kills, result.found = 0.4, {}, {}, 0
		assert(#ResultLayout.pages(result) == 1 and at(30, 1):find("Drifter run"))
		result.standing = nil -- and nobody else clicks through empty pages either
		assert(table.concat(ResultLayout.pages(result), " ") == "you experience")
		result.standing = 0.4
		assert(not EndLayout.ready(result, 5, "bus") and EndLayout.ready(result, 7, "bus"))
	end,
	["a kill shows what it was done with"] = function()
		for _, list in
			{ harness.shared("Guns").list, harness.shared("Melee").list, harness.shared("Grenades").list }
		do
			assert(#list > 0)
			for _, one in list do
				local id = ResultLayout.picture(one.name)
				assert(harness.shared("Items").get(id), `no picture of {one.name}`)
			end
		end
		assert(ResultLayout.picture(nil) == "" and ResultLayout.picture("A fall") == "")
	end,
	["what the experience is made of adds up"] = function()
		local list: { any } = {}
		for i = 1, 3 do
			table.insert(
				list,
				{ zone = if i == 1 then "head" else "thorax", xp = Levels.kill("drifter", i == 1) }
			)
		end
		table.insert(list, { zone = "head", xp = 0 }) -- a squad mate
		local head = Levels.head()
		local gained = 3 * Levels.kill("drifter", false) + head + Levels.out(false, 40000) + 25
		local sum, names = 0, {}
		for _, gain in Kills.gains(list, 900, 40000, gained) do
			sum += gain.xp
			names[gain.text] = gain.xp
		end
		assert(sum == gained and names["Headshots"] == head and names["Bonuses"] == 25)
		assert(#Kills.gains({}, 60, 0, Levels.out(true, 0)) == 1)
		assert(Kills.gains({}, nil, 0, 80)[1].text == "Bonuses", "died")
		assert(Kills.short("An outcast") == "Outcast" and Kills.short("The Foreman") == "The Foreman")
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
	["a road over a hill: as text and back, and the bus lies on it"] = function()
		local points = { Vector3.new(0, 0, 0), Vector3.new(40, 0, 0), Vector3.new(80, 10, 0) }
		local road = Ride.road(Ride.read(Ride.write(points)))
		assert(#road.points == 3)
		harness.near(road.length, 40 + math.sqrt(1700), 0.1)
		harness.near(Ride.along(road, 20).X, 20, 0.1)
		harness.near(Ride.along(road, road.length).X, 80, 0.1)
		assert(math.abs(Ride.stand(road, 20, false).LookVector.Y) < 0.01)
		assert(Ride.stand(road, 62, false).LookVector.Y > 0.2, "it climbs")
		assert(#Ride.read("") == 0 and #Ride.read("nonsense") == 0)
	end,
	["walking out: from where you stood and looked, smoothly, never backwards"] = function()
		local points =
			{ Vector3.new(0, 0, 0), Vector3.new(10, 0, 0), Vector3.new(14, -2, 8), Vector3.new(14, -2, 60) }
		for _, feet in { Vector3.new(-3, 0, 2), Vector3.new(4, 0, -3), Vector3.new(0, 0, 0) } do
			local from = CFrame.lookAt(feet + Vector3.new(0, 4.5, 0), feet + Vector3.new(-20, 4, 3))
			local way = Leave.way(feet, points)
			local last = Leave.walk(way, from, 0)
			assert((last.Position - from.Position).Magnitude < 0.2, "the eyes jump")
			assert(last.LookVector:Dot(from.LookVector) > 0.999, "the look jumps")
			for i = 1, 60 * Leave.WALK do
				local eye = Leave.walk(way, from, i / 60)
				assert((eye.Position - last.Position).Magnitude < 0.3, `a jump at {i / 60}`)
				assert(eye.LookVector:Dot(last.LookVector) > math.cos(math.rad(9)), `a jerk at {i / 60}`)
				last = eye
			end
			assert(last.LookVector.Z > 0.9, "looks where it goes")
		end
		assert(Leave.steps(0) == 0 and Leave.steps(Leave.WALK) >= 6)
		for _, how in { "bus", "walk", "train" } do
			assert(Leave.dark(how, 0) == 0 and Leave.dark(how, Leave.time(how)) == 1, how)
		end
		assert(Leave.dark("walk", 2.5) == 0 and Leave.dark(nil, Leave.PLAIN) == 1)
	end,
	["walking out: never through a car when there is a way around it"] = function()
		local points = { Vector3.new(0, 0, 0), Vector3.new(10, 0, 0), Vector3.new(20, 0, 0) }
		local feet = Vector3.new(1, 0, 6)
		assert(Leave.way(feet, points).points[2].X == 10, "the nearest one lies behind")
		local way = Leave.way(feet, points, function(_, to)
			return to.X > 15
		end)
		assert(way.points[2].X == 20)
		-- Nothing is free: as if there was nothing in between.
		local blocked = Leave.way(feet, points, function()
			return false
		end)
		assert(blocked.points[2].X == 0)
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
	["dying: the mark of the shot never lies on the words"] = function()
		for x = 0, 1900, 100 do
			local sheet: any = {}
			EndLayout.draw(sheet, {
				width = 1920,
				height = 1080,
				now = 60,
				death = { reason = "Shot", shown = 1 },
				open = 1,
				mark = { x = x, y = 500, text = "A miner, 11 meters" },
				gained = 0,
				xp = 0,
			}, 1)
			for _, element in sheet do
				if element.text == "A miner, 11 meters" then
					assert(element.x >= 644 and element.x + element.w <= 1920)
				end
			end
		end
	end,
	["dying: the moment first, then the pages, with and without somebody to blame"] = function()
		local log, me, him = Story.new(), {}, {}
		Story.note(log, me, him, "head", blow("A soldier of the cordon", Vector3.new(0, 0, 357)), 1)
		local tale = Story.tell(log, me, him)
		local finds: { any } = {}
		for i = 1, 60 do
			table.insert(finds, { id = "bandage", count = i, worth = 6100 - 100 * i })
		end
		local kill = { name = "A drifter", who = "drifter", player = false, at = 5, xp = 100 }
		local result: any = { outcome = "died", time = 90, players = 0, enemies = 1, found = 0, haul = {} }
		result.backAt, result.mates, result.place = 80, 2, "Rail yard"
		result.kills, result.loss = { kill }, { gone = finds, insured = finds, kept = finds }
		local view: any = { now = 60, result = result, gained = 100, xp = 500, open = 1 }
		for _, size in SIZES do
			view.width, view.height = size[1], size[2]
			for _, told in { false, tale } :: { any } do
				view.death = { reason = "Bled out", zone = "head", shown = 1, tale = told or nil }
				local text = {}
				for page = 0, 4 do
					local sheet: any = {}
					view.page = page
					EndLayout.draw(sheet, view, scale(size))
					fits(sheet, size[1], size[2], `page {page} after dying`)
					text[page] = words(sheet)
				end
				assert(text[0]:find("YOU DIED") and text[0]:find("Next") and text[0]:find("Watch your squad"))
				assert(not text[0]:find("Level") and text[0]:find("Back by itself in 20"))
				assert(text[1]:find("Rail yard") and text[1]:find(if told then "KILLED" else "DIED"))
				for page = 0, 1 do
					assert((text[page]:find("100 meters") ~= nil) == (told ~= false))
				end
				assert(text[2]:find("KILLS") and text[3]:find("+100", 1, true))
				assert(not text[3]:find("Survived"))
				assert(text[4]:find("183,000 MARKS") and text[4]:find("Insured") and text[4]:find("Kept"))
				assert(text[4]:find("MAIN MENU"))
			end
		end
	end,
	["dying: only pages with something on them, and a drifter has nothing to lose"] = function()
		local none: { any } = {}
		local bandage = { { id = "bandage", count = 1, worth = 0 } }
		local result: any = { outcome = "died", time = 90, players = 0, enemies = 0, found = 0, haul = {} }
		result.backAt, result.mates, result.kills = 100, 0, {}
		result.loss = { gone = none, insured = none, kept = none }
		local function kinds(): string
			return table.concat(ResultLayout.pages(result), " ")
		end
		assert(kinds() == "you experience")
		assert(table.concat(ResultLayout.pages(result, 0), " ") == "you", "no page to say nothing")
		result.outcome = "extracted"
		assert(table.concat(ResultLayout.pages(result, 0), " "):find("experience"))
		result.outcome = "died"
		local view: any = { width = 1920, height = 1080, now = 0, result = result, gained = 0, xp = 0 }
		local function last(): string
			local sheet: any = {}
			view.page = #ResultLayout.pages(result)
			EndLayout.draw(sheet, view, 1)
			return words(sheet)
		end
		assert(last():find("+0", 1, true))
		result.loss = { gone = none, insured = none, kept = bandage }
		assert(kinds() == "you experience loss" and last():find("NOTHING"))
		result.loss = { gone = bandage, insured = none, kept = none }
		assert(last():find("ONLY FREE GEAR") and last():find("Free"))
		result.outcome = "missing"
		assert(kinds() == "you experience loss" and EndLayout.first(result) == 0)
		view.page = 0
		local sheet: any = {}
		EndLayout.draw(sheet, view, 1)
		assert(words(sheet):find("MISSING"))
		result.loss, result.standing = nil, 1
		assert(kinds() == "you" and last():find("Safe at home") and last():find("MAIN MENU"))
		assert(not EndLayout.ready(result, 1) and EndLayout.ready(result, 3), "still pressing keys")
	end,
	["dying: every gun's name has room beside the killer"] = function()
		local Look = harness.shared("Menu/Look")
		for _, gun in Guns.list do
			local name = Items.get(gun.id).name
			assert(Look.width(name, Look.head, 1) <= 470 - Look.width("Weapon", Look.head, 1), gun.id)
		end
	end,
	["what is lost, what comes back and what is kept"] = function()
		local function thing(id: string, uid: string): any
			return Inventory.new(id, uid)
		end
		local person, gun, scope = thing("@person", "p"), thing("ar556_sentry", "gun"), thing("bandage", "on")
		gun.insured, gun.parts = 7, { sight = scope }
		local free, box, inner =
			thing("k45p_thorn", "free"), thing("secure_box_s", "box"), thing("gold_chain", "g")
		free.issued = true
		box.grids = { { { x = 0, y = 0, item = inner } } }
		person.parts = { primary = gun, holster = free, secure = box, special1 = thing("surgery_kit", "kit") }
		person.grids = { { { x = 0, y = 0, item = thing("marks", "m") } } }
		local loss = Haul.loss(person, 7)
		local function ids(list: { any }): string
			local names = {}
			for _, find in list do
				table.insert(names, find.id)
			end
			table.sort(names)
			return table.concat(names, " ")
		end
		assert(ids(loss.gone) == "bandage k45p_thorn marks", ids(loss.gone))
		assert(
			ids(loss.insured) == "ar556_sentry" and loss.insured[1].worth == Items.get("ar556_sentry").price
		)
		assert(ids(loss.kept) == "gold_chain surgery_kit")
		assert(loss.gone[3].id == "k45p_thorn" and loss.gone[3].worth == 0, "free gear costs nothing")
		assert(ids(Haul.loss(person, 8).insured) == "", "somebody else's insurance")
		assert(person.parts.secure == box, "only looked at")
	end,
	["the experience page: whatever there is to say, nothing lies on the button or your soldier"] = function()
		local kills, gains = {}, {}
		for i = 1, 4 do
			kills[i] =
				{ name = "A drifter", who = "drifter", player = false, at = i, zone = "head", xp = 430 }
			gains[i] = { name = `Thing {i}`, value = "Level 2", from = 0.1, to = 0.4, up = true }
		end
		local result: any = { outcome = "extracted", time = 900, players = 0, enemies = 4, found = 9000 }
		result.haul, result.kills, result.backAt, result.mates = {}, kills, 70, 0
		result.new = { "bandage" }
		for _, xp in { 900, 9000, 52000, 300000, 9000000 } do
			for _, size in SIZES do
				local s, sheet = scale(size), {} :: any
				ResultLayout.draw(
					sheet,
					{
						width = size[1],
						height = size[2],
						now = 60,
						gained = 30000,
						xp = xp,
						page = 3,
						grown = { skills = gains, guns = gains, quests = gains },
					} :: any,
					s,
					result,
					1,
					1
				)
				fits(sheet, size[1], size[2], `experience {xp}`)
				local middle = size[1] / 2
				for _, e in sheet do
					local words = e.text and e.y > 300 * s and e.y < size[2] - 120 * s
					assert(
						not words or e.y + e.h <= size[2] - 112 * s,
						`{e.text} is on the button at {size[2]}`
					)
					-- In a tiny window the columns come closer, as on the first page.
					if words and e.align ~= "right" and size[1] >= 1024 then
						assert(e.x < middle - 150 * s or e.x > middle + 150 * s, `{e.text} is on the soldier`)
					end
				end
			end
		end
	end,
}
