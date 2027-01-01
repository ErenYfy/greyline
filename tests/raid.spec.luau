--!strict
-- The rules of a raid: ways out, places to start, filling a raid, squads.
local harness = require("./harness")
local Keys = harness.shared("Keys")
local Extracts = harness.shared("Raid/Extracts")
local HudLayout = harness.shared("Raid/HudLayout")
local Inventory = harness.shared("Inventory")
local LobbyLayout = harness.shared("Raid/LobbyLayout")
local LootRoll = harness.shared("Inventory/LootRoll")
local Places = harness.shared("Raid/Places")
local Queue = harness.shared("Raid/Queue")
local Rules = harness.shared("Raid/Rules")
local Sheet = harness.shared("Menu/Sheet")
local Spawns = harness.shared("Raid/Spawns")
local Body = harness.shared("Health/Body")
local Injuries = harness.shared("Health/Injuries")
local Cause = harness.shared("Health/Cause")
local Blame = harness.shared("Raid/Blame")
local Standing = harness.shared("Raid/Standing")
local Squads = harness.shared("Raid/Squads")
local StatusLayout = harness.shared("Raid/StatusLayout")
local CFrame, Vector3 = harness.CFrame, harness.Vector3

local ME, MATE = 1, 2

local function fixed(value: number): () -> number
	return function()
		return value
	end
end

-- A crate, because pockets are too small for a radio. The rules don't mind.
local function person(items: { { id: string, count: number? } }): any
	local root = Inventory.new("@crate", "me")
	for i, wanted in items do
		local item = Inventory.new(wanted.id, `i{i}`)
		item.count = wanted.count or item.count
		assert(Inventory.add(root, item) == nil, wanted.id)
	end
	return root
end

local function exit(id: string, luck: number?): any
	return Extracts.new(Extracts.get(id), fixed(luck or 0))
end

local function squad(...: number): any
	return {
		["at night the raid's words are darker, never by day, and the compass goes along"] = function()
			local Night, Sheet = harness.shared("Raid/Night"), harness.shared("Menu/Sheet")
			local Compass = harness.shared("Raid/Compass")
			assert(Night.depth(12) == 0 and Night.depth(1) == 1 and Night.depth(23) == 1)
			assert(Night.depth(18) > 0.4 and Night.depth(18) < 0.7 and Night.depth(6) > 0.4)
			local function brightest(night: number): number
				local most = 0
				for _, each in Compass.solve({ width = 1920, look = 20, squad = {}, night = night }) do
					for _, colour in { each.colour or { 0 }, each.fill or { 0 } } do
						most = math.max(most, colour[1])
					end
				end
				return most
			end
			assert(brightest(1) < brightest(0) * 0.75 and brightest(1) > 120, "still to be read")
			local sheet = { { x = 0, y = 0, w = 1, h = 1, text = "a" } } :: any
			Sheet.dim(sheet, 1)
			assert(sheet[1].colour == nil)
			Sheet.dim(sheet, 0.5)
			assert(sheet[1].colour[1] < 130)
		end,
		["whoever crouches, lies or walks slowly sees a small soldier do it"] = function()
			local Status = harness.shared("Raid/StatusLayout")
			local function drawn(stance: string, pace: number?): (number, number)
				local sheet, top = {} :: { any }, 1080
				local status = { bodyFade = 1, stance = stance, pace = pace, legs = 100, arms = 100 }
				Status.draw(sheet, 1920, 1080, 1, status)
				for _, each in sheet do
					assert(each.soft or each.x >= 47 and each.y + each.h <= 1080 - 40, "off the edge")
					top = if each.soft then top else math.min(top, each.y)
				end
				return #sheet, 1032 - top
			end
			assert(drawn("stand") == 0)
			local _, crouched = drawn("crouch")
			local _, lying = drawn("prone")
			local _, slow = drawn("stand", 0.5)
			assert(slow > 40 and crouched > 40 and lying < 25)
		end,
		ids = { ... },
		home = "lobby",
	}
end

-- Eight places in a big ring, like the map.
local function ring(): { any }
	local places = {}
	for i = 1, 8 do
		places[i] = { CFrame.Angles(0, i * math.pi / 4, 0) * CFrame.new(0, 0, -900) }
	end
	return places
end

return {
	["the raid place is found by its name"] = function()
		local lobby, raid = { Name = "Halvard", PlaceId = 1 }, { Name = "Halvard RAID", PlaceId = 2 }
		local found = Places.pick({ raid, lobby })
		assert(found.lobby == 1 and found.raid == 2)
		assert(Places.pick({ lobby }) == nil and Places.pick({ raid }) == nil)
		assert(Places.pick({ lobby, raid, { Name = "Test", PlaceId = 3 } }) == nil)
	end,
	["always-open ways out are always open, the barge half of the time"] = function()
		assert(Extracts.status(exit("rail_tunnel", 0.99), ME, 0) == "open")
		assert(Extracts.status(exit("logging_road", 0.99), ME, 0) == "open")
		assert(Extracts.status(exit("canal_barge", 0.49), ME, 0) == "open")
		local shut = exit("canal_barge", 0.51)
		assert(Extracts.status(shut, ME, 0) == "closed")
		assert(not Extracts.use(shut, ME, person({ { id = "field_radio" } }), 0))
	end,
	["the gate key opens it for everybody and works twice"] = function()
		local gate, me = exit("freight_gate"), person({ { id = "key_freight_gate" } })
		assert(Extracts.status(gate, ME, 0) == "key")
		assert(not Extracts.use(gate, ME, person({}), 0) and Extracts.status(gate, ME, 0) == "key")
		assert(Extracts.use(gate, ME, me, 0))
		assert(Extracts.status(gate, ME, 0) == "open" and Extracts.status(gate, MATE, 0) == "open")
		assert(not Extracts.use(gate, ME, me, 0), "an open gate used the key up")
		assert(Extracts.has(gate.def, me))
		assert(Extracts.use(exit("freight_gate"), ME, me, 0))
		assert(not Extracts.has(gate.def, me), "the key never wears out")
	end,
	["the guard takes exactly what he asks, from several stacks"] = function()
		local post = exit("south_checkpoint")
		local poor = person({ { id = "marks", count = 2999 } })
		assert(not Extracts.use(post, ME, poor, 0) and Extracts.money(poor) == 2999)
		local me = Inventory.new("@person", "me")
		for i, count in { 1000, 1500, 900 } do
			local stack = Inventory.new("marks", `m{i}`)
			stack.count = count
			table.insert(me.grids[i], { x = 0, y = 0, turned = false, item = stack })
		end
		assert(Extracts.use(post, ME, me, 0) and Extracts.money(me) == 400)
		assert(Extracts.status(post, ME, 0) == "open" and Extracts.status(post, MATE, 0) == "pay")
		assert(not Extracts.use(post, ME, me, 0) and Extracts.money(me) == 400, "paid twice")
	end,
	["the radio brings a pickup that waits and then leaves"] = function()
		local mast, me = exit("radio_mast"), person({ { id = "field_radio" } })
		assert(Extracts.status(mast, ME, 5) == "call")
		assert(Extracts.use(mast, ME, me, 5) and not Extracts.has(mast.def, me))
		local status, at = Extracts.status(mast, MATE, 64)
		assert(status == "coming" and at == 65)
		status, at = Extracts.status(mast, MATE, 65)
		assert(status == "open" and at == 110)
		assert(Extracts.status(mast, ME, 110) == "call")
		assert(Extracts.use(mast, ME, person({ { id = "field_radio" } }), 200))
	end,
	["the weir opens for a whole squad, not for one alone"] = function()
		local weir = exit("canal_weir")
		assert(Extracts.status(weir, ME, 0) == "squad" and Extracts.status(weir, ME, 0, 1, 1) == "squad")
		assert(Extracts.status(weir, ME, 0, 2, 3) == "squad")
		assert(Extracts.status(weir, ME, 0, 2, 2) == "open" and Extracts.status(weir, ME, 0, 4, 4) == "open")
		-- The others don't care who is there.
		assert(Extracts.status(exit("rail_tunnel"), ME, 0, 1, 4) == "open")
	end,
	["a turned zone holds what's inside it"] = function()
		local at = CFrame.new(100, 5, 0) * CFrame.Angles(0, math.rad(45), 0)
		local size = Vector3.new(20, 10, 4)
		assert(Extracts.inside(at, size, Vector3.new(106, 5, -6)))
		assert(not Extracts.inside(at, size, Vector3.new(106, 5, 6)))
		assert(not Extracts.inside(at, size, Vector3.new(100, 11, 0)))
	end,
	["money can be found, so the guard can be paid"] = function()
		local uid, state, total = 0, 7, 0
		local function random(): number
			state = (state * 16807) % 2147483647
			return state / 2147483647
		end
		for _ = 1, 400 do
			local item = LootRoll.one(LootRoll.places.safe, function()
				uid += 1
				return `u{uid}`
			end, random)
			if item and item.id == "marks" then
				assert(item.count >= 200 and item.count <= 8000 and item.count % 100 == 0, item.count)
				total += 1
			end
		end
		assert(total > 80, `{total}`)
	end,

	["squads start far apart and never on the same place while there's room"] = function()
		for _, luck in { 0, 0.3, 0.6, 0.99 } do
			local places = ring()
			for squads = 1, 8 do
				local chosen = Spawns.assign(places, squads, fixed(luck))
				local seen: { [number]: boolean } = {}
				for _, place in chosen do
					assert(not seen[place], "two squads on one place")
					seen[place] = true
				end
				assert(#chosen == squads)
			end
			local pair = Spawns.assign(places, 2, fixed(luck))
			assert((places[pair[1]][1].Position - places[pair[2]][1].Position).Magnitude > 480)
		end
		assert(#Spawns.assign({ { CFrame.new() } }, 5, fixed(0.5)) == 5, "a map with one place")
	end,
	["nobody stands inside somebody else"] = function()
		local place = { CFrame.new(0, 0, 0), CFrame.new(10, 0, 0) }
		for _, points in { { place[1] }, { CFrame.new(3, 0, 9) * CFrame.Angles(0, 1, 0) } } do
			local spots = {}
			for n = 1, 16 do
				local spot = Spawns.spot(points, n).Position
				for _, other in spots do
					assert((spot - other).Magnitude > 4.9, `{n}`)
				end
				table.insert(spots, spot)
			end
		end
		assert(Spawns.spot(place, 2).Position.X == 10)
		local grouped = Spawns.places({
			{ at = place[1], group = "a" },
			{ at = CFrame.new(500, 0, 0) },
			{ at = place[2], group = "a" },
		})
		assert(#grouped == 2 and #grouped[1] == 2)
	end,

	["nobody starts in front of a wall or a trunk"] = function()
		local at = CFrame.new(5, 0, 5)
		local function look(free: (way: any) -> number): any
			return Spawns.facing(at, free).LookVector
		end
		local function off(way: any, from: any): number
			return math.deg(math.acos(math.clamp(way:Dot(from), -1, 1)))
		end
		local ahead = at.LookVector
		assert(off(
			look(function()
				return 60
			end),
			ahead
		) < 1, "turned although all is open")
		local trunk = look(function(way)
			return if off(way, ahead) < 6 then 3 else 60
		end)
		assert(off(trunk, ahead) > 15 and off(trunk, ahead) < 50, `{off(trunk, ahead)} off a trunk`)
		local wall = look(function(way)
			return if way:Dot(ahead) > 0 then 4 / way:Dot(ahead) else 60
		end)
		assert(off(wall, ahead) > 90, `{off(wall, ahead)} off a wall`)
	end,
	["a raid fills up, locks and leaves"] = function()
		local raid = Queue.new("r", 1000)
		raid = Queue.add(raid, squad(1, 2, 3, 4), 1001)
		assert(Queue.add(raid, squad(4), 1001) == nil, "someone is in twice")
		assert(Queue.add(raid, squad(9), raid.leavesAt - 1) == nil, "in at the last moment")
		assert(Queue.remove(raid, 1, raid.leavesAt - 1) == nil, "out at the last moment")
		assert(#Queue.remove(raid, 3, 1002).squads == 0 and #raid.squads == 1)
		local new = Queue.add(Queue.new("n", 1000, false, true), squad(1), 1001)
		assert(Queue.remove(new, 1, 1002).new, "a raid for newcomers that forgot it")
		assert(not Queue.leaving(raid, raid.leavesAt - 1) and Queue.leaving(raid, raid.leavesAt))
		raid = Queue.add(raid, squad(10, 11, 12, 13), 1003)
		assert(Queue.add(raid, squad(30, 31, 32), 1003) == nil, "three where two fit")
		raid = Queue.add(raid, squad(20, 21), 1003)
		assert(Queue.players(raid) == 10 and Queue.leaving(raid, 1003))
		assert(Queue.add(raid, squad(99), 1003) == nil)
		assert(Queue.squadOf(raid, 21) == 3 and Queue.squadOf(raid, 99) == nil)
	end,

	["a young raid with one squad in it takes one more, and back in whom the trip failed"] = function()
		local raid = Queue.add(Queue.new("r", 1000), squad(1, 2), 1001)
		local left = raid.leavesAt
		local two = Queue.follow(raid, squad(5), left + 60)
		assert(two and two.standing == 2 and Queue.squadOf(two, 5) == 2)
		assert(Queue.follow(two, squad(6), left + 61) == nil, "somebody behind two who fight")
		assert(Queue.follow(raid, squad(5), left + Rules.JOIN) == nil, "too late to be fair")
		assert(Queue.follow(raid, { ids = { 5 }, home = "", drifter = true }, left + 60) == nil)
		two.standing = 1
		assert(#Queue.follow(two, squad(6), left + 90).squads == 3, "one of the two is gone")
		two.standing = 0
		assert(Queue.follow(two, squad(6), left + 90) == nil, "into a raid without anybody")
		raid.over = true
		assert(Queue.follow(raid, squad(5), left + 60) == nil)
		raid.over = nil
		-- One of them never got there.
		assert(Queue.follow(raid, squad(2), left + 60) == nil, "back into a raid that never began")
		raid.endsAt = left + Rules.LENGTH
		assert(Queue.follow(raid, squad(2), left + 60) == raid)
		raid.out = { 2 }
		assert(Queue.follow(raid, squad(2), left + 60) == nil, "a second life in the same raid")
		local ten = Queue.add(Queue.new("t", 1000), squad(1, 2, 3, 4), 1001)
		ten.squads[1].ids = { 1, 2, 3, 4, 7, 8, 9 }
		assert(Queue.follow(ten, squad(11, 12, 13, 14), ten.leavesAt + 5) == nil, "more than fit")
		-- The mark of a raid for newcomers stays whoever comes and goes.
		local young = Queue.add(Queue.new("n", 1000, false, true), squad(1), 1001)
		assert(young.new and Queue.follow(young, squad(5), left + 60).new)
		assert(Queue.remove(young, 1, 1002).new)
	end,
	["drifters take no squad's place, and only four fit"] = function()
		local function drifter(id: number): any
			return { ids = { id }, home = "h", drifter = true }
		end
		local raid = Queue.new("r", 1000)
		for i = 1, 4 do
			raid = Queue.add(raid, drifter(i), 1001)
			if i < 4 then
				raid = Queue.add(raid, squad(i * 10, i * 10 + 1, i * 10 + 2), 1001)
			end
		end
		assert(Queue.add(raid, drifter(9), 1001) == nil and Queue.players(raid) == 13)
		assert(Queue.soldiers(raid) == 9 and not Queue.full(raid))
		local running = Queue.add(Queue.new("r", 1000), squad(1), 1001)
		assert(Queue.drift(running, drifter(5), 1100) == nil, "it hasn't begun")
		running.endsAt = 3000
		assert(#Queue.drift(running, drifter(5), 1100).squads == 2 and #running.squads == 1)
		assert(Queue.drift(running, drifter(1), 1100) == nil, "someone is in twice")
		assert(Queue.drift(running, drifter(5), 2500) == nil, "it's nearly over")
	end,
	["killing a squad mate again means playing alone, and is forgotten in time"] = function()
		local state = Blame.new()
		assert(Blame.add(state, 1000) == 0 and Blame.why(state, 1000) == nil, "one accident")
		assert(Blame.add(state, 2000) == 1800 and Blame.why(state, 2000) and Blame.why(state, 3800) == nil)
		assert(Blame.add(state, 5000) == 7200 and Blame.add(state, 6000) == 86400)
		assert(Blame.add(state, 7000) == 86400, "it stops there")
		assert(string.find(Blame.why(state, 7000), "24 more hours"))
		assert(Blame.add(state, 7000 + 5 * 7 * 86400) == 0)
		assert(Blame.xp(1000) == 800 and Blame.xp(790) == 490 and Blame.xp(100) == 0)
	end,
	["friends of the drifters wait less and get better things"] = function()
		local state = Standing.new()
		assert(Standing.friend(0, "drifter") and not Standing.friend(0, "foreman"))
		assert(Standing.friend(3, "foreman") and not Standing.friend(-2, "drifter"))
		assert(Standing.wait(7) == 720 and Standing.wait(0) == 1200 and Standing.wait(-7) == 1680)
		assert(Standing.gear(-7) > 0 and Standing.gear(7) == 1)
		for _ = 1, 50 do
			Standing.change(state, -1)
		end
		assert(state.standing == -7 and Standing.show(state.standing) == "-7.0")
	end,
	["asking, joining, leaving and being removed"] = function()
		local book = Squads.new()
		for id = 1, 6 do
			Squads.arrive(book, id)
		end
		assert(Squads.answer(book, 2, 1, true) ~= nil, "joined without being asked")
		for id = 2, 5 do
			assert(Squads.invite(book, 1, id, 0) == nil)
		end
		assert(Squads.invite(book, 1, 2, 0) ~= nil and Squads.invite(book, 1, 1, 0) ~= nil)
		for id = 2, 4 do
			assert(Squads.answer(book, id, 1, true) == nil)
		end
		assert(Squads.answer(book, 5, 1, true) == "That squad is full")
		assert(#Squads.of(book, 3).members == 4 and #book.squads == 3)
		assert(Squads.kick(book, 2, 3) ~= nil and Squads.kick(book, 1, 3) == nil)
		assert(#Squads.of(book, 3).members == 1)
		assert(Squads.leave(book, 1) == nil and Squads.leader(Squads.of(book, 2)) == 2)
		assert(Squads.leave(book, 1) ~= nil)
	end,
	["a raid starts when the leader says so and all are ready"] = function()
		local book = Squads.new()
		Squads.arrive(book, ME)
		Squads.arrive(book, MATE)
		assert(Squads.start(book, ME)[1] == ME, "alone needs no one")
		Squads.invite(book, ME, MATE, 0)
		Squads.answer(book, MATE, ME, true)
		assert(Squads.start(book, ME) == nil and Squads.start(book, MATE) == nil)
		Squads.ready(book, MATE, true)
		assert(Squads.start(book, MATE) == nil and #Squads.start(book, ME) == 2)
		Squads.of(book, ME).raid = "r"
		for _, why in
			{
				Squads.leave(book, MATE),
				Squads.kick(book, ME, MATE),
				Squads.ready(book, MATE, false),
				select(2, Squads.start(book, ME)),
			}
		do
			assert(type(why) == "string")
		end
	end,
	["a squad is still there after the raid, but not for ever"] = function()
		local book = Squads.new()
		Squads.arrive(book, ME)
		Squads.arrive(book, MATE)
		Squads.invite(book, ME, MATE, 0)
		Squads.answer(book, MATE, ME, true)
		Squads.depart(book, ME, true, 100)
		Squads.depart(book, MATE, true, 100)
		Squads.arrive(book, MATE)
		local mine = Squads.of(book, MATE)
		assert(#mine.members == 2 and Squads.leader(mine) == MATE)
		assert(Squads.start(book, MATE) == nil, "left without the one in the raid")
		Squads.sweep(book, 100 + Rules.LENGTH)
		assert(#mine.members == 2)
		Squads.sweep(book, 100 + Rules.LENGTH + 3600)
		assert(#mine.members == 1 and Squads.of(book, ME) == nil)
		Squads.depart(book, MATE, false, 0)
		assert(#book.squads == 0)
	end,

	["clocks and numbers read right"] = function()
		assert(Sheet.clock(125) == "2:05" and Sheet.clock(-3) == "0:00" and Sheet.clock(2100) == "35:00")
		assert(Sheet.number(3000) == "3,000" and Sheet.number(150) == "150")
		assert(Sheet.number(1234567) == "1,234,567" and Sheet.number(123456) == "123,456")
	end,
	["what a raid shows fits on every window, and stays away while nothing is wrong"] = function()
		local body = Body.new()
		assert(not StatusLayout.hurt(body))
		local view: any = {
			now = 0,
			phase = "running",
			here = 1,
			expected = 1,
			endsAt = 900,
			showing = false,
			has = false,
			quests = {},
			news = {},
			place = "Station Street",
			when = "Evening, 17:40",
			waited = 24,
			mates = { { name = "Me", here = true }, { name = "Mate", here = false } },
			exits = {},
			gained = 0,
			xp = 0,
			status = { body = body, bodyFade = 1, stance = "stand", legs = 100, arms = 100 },
		}
		view.width, view.height = 1920, 1080
		assert(#HudLayout.solve(view) == 0, "a healthy soldier sees only the game")
		for _, part in body.parts do
			part.hp, part.heavy, part.broken = 1, true, true
		end
		body.water, body.energy = 0, 0
		assert(StatusLayout.hurt(body))
		view.showing = true
		view.news = { "Level 2", "Level 3", "Level 4" }
		view.exit = { id = "south_checkpoint", status = "pay" }
		view.spot = { item = "field_camera", photo = true, has = false, takes = 2 }
		for _, def in Extracts.list do
			table.insert(view.exits, { id = def.id, position = Vector3.new(900, 0, 900), open = true })
		end
		for i = 1, 12 do
			table.insert(view.quests, { text = `Quest {i}`, count = "0/1" })
		end
		local wounds = 0
		for _, e in HudLayout.solve(view) do
			wounds += if string.find(e.text or "", "bleeding", 1, true) then 1 else 0
		end
		assert(wounds == 0, "a body that has faded says nothing")
		view.status = {
			body = body,
			bodyFade = 0,
			stance = "prone",
			legs = 10,
			arms = 10,
			gun = { main = "Full", note = "Semi" },
			grenade = { text = "Frag, 2", fade = 0.5 },
			prompt = "[F]  Search body",
			using = { name = "Bandage", share = 0.5 },
		}
		local result = { outcome = "extracted", exit = "Rail Tunnel", time = 900, players = 1, enemies = 2 }
		result.found, result.backAt, result.mates = 100, 12, 3
		result.squad = {
			{ id = 2, name = "Mara Voss-Hollmann", how = "in" },
			{ id = 3, name = "Jonas", how = "lost" },
			{ id = 4, name = "Lena", how = "died" },
		}
		result.haul = {}
		for _ = 1, 20 do
			table.insert(result.haul, { id = "bandage", count = 3, worth = 5 })
		end
		for _, size in { { 1920, 1080 }, { 1366, 768 }, { 1024, 768 }, { 800, 600 }, { 3840, 2160 } } do
			view.width, view.height = size[1], size[2]
			for _, ended in { false, true } do
				view.result = if ended then result else nil
				for _, e in HudLayout.solve(view) do
					local fits = e.soft
						or e.x >= 0 and e.y >= 0 and e.x + e.w <= size[1] and e.y + e.h <= size[2]
					assert(fits, `{e.text} at {size[1]}`)
					-- The hands with the bandage are where prompts stand.
					assert(e.text ~= "Bandage" or ended or e.y > size[2] * 0.85, e.y)
				end
			end
		end
		view.phase, view.result = "waiting", nil
		local Look = harness.shared("Menu/Look")
		local usual = Look.named
		Look.named = function(text: string): string
			return Keys.show({ interact = "CapsLock" }, text)
		end
		local own = false
		for _, e in HudLayout.solve(view) do
			own = own or e.text == "Caps Lock"
			assert(e.soft or e.x >= 0 and e.x + e.w <= 3840 and e.y + e.h <= 2160)
		end
		assert(own, "the keys are the player's own")
		for _, line in HudLayout.KEYS do
			assert(Keys.known(string.match(line, "^%[(.-)%]") or ""), line)
		end
		-- What they stand in front of, and the gear's own line.
		view.phase, view.result, view.status.prompt = "running", nil, "[F]  Open"
		view.status.using = nil
		own = false
		for _, e in HudLayout.solve(view) do
			own = own or e.text == "Caps Lock"
		end
		assert(own, "another key than theirs stands at a door")
		Look.named = usual
		view.phase, view.result = "running", result
		view.status.prompt, view.name = nil, "Somebody else"
		local function told(): string
			local all = {}
			for _, e in HudLayout.solve(view) do
				table.insert(all, e.text or "")
			end
			return table.concat(all, " ")
		end
		view.result, view.arrived = nil, 3
		assert(string.find(told(), "STATION STREET Evening, 17:40 1 January Somebody else", 1, true))
		view.arrived = 30
		assert(not string.find(told(), "STATION STREET", 1, true), "it goes away again")
		view.result, view.arrived = result, nil
		view.watching = "Somebody"
		local said = {}
		for _, e in HudLayout.solve(view) do
			assert(e.soft or e.x >= 0 and e.y >= 0 and e.y + e.h <= 2160)
			if e.text then
				table.insert(said, e.text)
			end
		end
		assert(string.find(table.concat(said, " "), "Somebody", 1, true) and #said < 14)
		view.result, view.watching = nil, nil
		view.death = { reason = Cause.words("shot", "head", "VK-47"), shown = 0.5 }
		local words = {}
		for _, e in HudLayout.solve(view) do
			table.insert(words, e.text or "")
		end
		assert(string.match(table.concat(words, " "), "^ *YOU DIED Shot in the head, VK%-47$"))
	end,
	["the lobby screen fits on every window and its buttons do what they say"] = function()
		local view: any = {
			me = ME,
			leader = ME,
			squad = {
				{ id = ME, name = "Me", ready = false, away = false },
				{ id = MATE, name = "Mate", soldier = "Old Tom", ready = true, away = false },
			},
			invites = { { id = 7, name = "Seven" } },
			others = {},
			queue = nil,
		}
		for i = 1, 20 do
			table.insert(view.others, { id = 100 + i, name = `Other {i}`, asked = i == 2 })
		end
		for _, size in { { 1920, 1080 }, { 1366, 768 }, { 1024, 768 }, { 3840, 2160 } } do
			local screen: any = {
				width = size[1],
				height = size[2],
				now = 0,
				loaded = true,
				name = "Me",
				xp = 500,
				late = false,
				notes = { quests = "1 done" },
				money = 9000,
				injuries = { state = Injuries.after(nil, 20, 0), speed = 1 },
			}
			local names: { [string]: boolean } = {}
			local function both(more: { [string]: any })
				for key, value in more do
					screen[key] = value
				end
				local sheet = LobbyLayout.solve(view, screen)
				for _, e in sheet do
					local fits = e.soft
						or e.x >= 0 and e.y >= 0 and e.x + e.w <= size[1] + 1 and e.y + e.h <= size[2] + 1
					assert(fits, e.text)
					if e.action then
						names[e.action.name] = true
						local action = Sheet.at(sheet, e.x + e.w / 2, e.y + e.h / 2)
						assert(action == e.action, `{e.text} is covered`)
					end
				end
			end
			both({}) -- the menu itself
			for _, step in { "who", "where", "ready" } do
				both({ step = step })
			end
			both({ step = "where", place = "clinic" })
			both({ step = "ready" })
			-- Next to each other: the soldier, whose it is, and whether they're ready.
			local at: { [string]: any } = {}
			for _, e in LobbyLayout.solve(view, screen) do
				if e.text then
					at[e.text] = at[e.text] or e -- it stands at their feet too
				end
			end
			local soldier, owner = at["Old Tom"], at["Mate"]
			assert(soldier.x + soldier.w <= owner.x and soldier.size > owner.size)
			assert(owner.x + owner.w <= at["Remove"].x)
			-- The names under the squad are on nothing that can be clicked.
			for _, step in { "ready", false } do
				local all =
					LobbyLayout.solve(view, setmetatable({ step = step or nil }, { __index = screen }))
				for _, name in all do
					if name.text ~= "Old Tom" or name.align ~= "middle" then
						continue
					end
					for _, e in all do
						local apart = e.x + e.w <= name.x
							or name.x + name.w <= e.x
							or e.y + e.h <= name.y
							or name.y + name.h <= e.y
						assert(not e.action or apart, `{size[1]}: {e.text} is under a name`)
					end
				end
			end
			-- Alone you can also go as a drifter.
			local squad = view.squad
			view.squad, view.drifter = { squad[1] }, { standing = 1, readyAt = -5 }
			for _, step in { "who", "where", "ready" } do
				both({ step = step, drifts = true })
			end
			-- The first time: one button that sets all of that, and only the first time.
			screen.step = nil
			names.first = nil
			both({ xp = 500 })
			assert(not names.first)
			both({ xp = 0 })
			assert(names.first)
			screen.xp = 500
			-- The same invites over another page, inside the window.
			for _, steps in { false, true } do
				local answers = 0
				for _, e in LobbyLayout.invite(view, size[1], size[2], steps) do
					assert(e.x >= 0 and e.y >= 0 and e.x + e.w <= size[1] and e.y + e.h <= size[2])
					answers += if e.action then 1 else 0
				end
				assert(answers == 2, answers)
			end
			view.squad, view.drifter = squad, nil
			screen.drifts = nil
			for _, name in
				{
					"start",
					"leave",
					"kick",
					"accept",
					"decline",
					"invite",
					"friend",
					"go",
					"way",
					"drift",
					"late",
					"step",
					"place",
				}
			do
				assert(names[name], `no {name} at {size[1]}`)
			end
		end
	end,
}
