--!strict
-- What enemies do together while nothing is wrong: stand round a burning drum
-- with their hands over it, or go through the cupboards of a house while one of
-- them watches the way in. The first of a squad picks, the others come along. At
-- night the fire draws them, by day there is more to look for. All of it can be
-- watched from far off, and the first noise ends it. Some of them go to bed at
-- night, as long as there is one left who stays awake in that room.
local Cover = require("./Cover")
local Squad = require("./Squad")
local Thoughts = require("./Thoughts")

type World = Thoughts.World
type Body = Thoughts.Body
type Order = Thoughts.Order
type Mind = Thoughts.Mind
type Haunt = Thoughts.Haunt

type Idle = Thoughts.Idle

local flat, plain, between, leashed = Thoughts.flat, Thoughts.plain, Thoughts.between, Thoughts.leashed

type Doing = { what: Idle?, till: number }

export type Outing = {
	kind: "fire" | "search" | "bed",
	stops: { Haunt }, -- the one they are at comes first
	from: number, -- the angle the first one came from, seen from the fire
	seats: { [any]: Vector3 }, -- by mind
	doing: { [any]: Doing }, -- at the fire
	came: { [any]: number }, -- when they sat down there last
	fed: { [any]: boolean },
	beds: { [any]: Haunt }, -- who has which
	lost: { [any]: boolean },
	sought: { [any]: number }, -- since when they look for their place in that room
	views: { Vector3 }?, -- the ways one sees furthest from where the one on watch stands
	guard: any?, -- the one who watches the dark
	after: any?, -- the one who takes over from them
	spare: Vector3?, -- where that one sat
	change: number?,
	meet: number?,
	moves: number?, -- when the one on watch goes to the next side
	since: number?, -- when the first one got there
	till: number,
	ends: number, -- if nobody ever gets there
}

local Outings = {}

Outings.DOWN = { sit = true, eat = true, sleep = true } :: { [string]: boolean }

local FIRE, SEARCH, ROOM = 110, 70, 34 -- studs they go for one, and between two cupboards
local FLOOR = 6 -- studs up or down is another floor
local MOST = 3 -- cupboards in one go
local RING = 3.8 -- studs from the middle of the fire to the middle of a body
local ANGLES = { 0, 74, -74, 148, -148 } -- degrees round it, first come first served
local WATCHES = 3 -- so many and one of them keeps an eye on the dark instead
local OUT = 18 -- studs that one stands away
local ROUND = { 70, 50, 100, 30 } -- degrees on to where they stand next
local FRONT = { 2.7, 3.3, 2.1 } -- studs before a cupboard
local LOW = 1.7 -- studs: below this they squat down to it
local GUARD = { { 6, 3 }, { 6, -3 }, { 4, 5 }, { 4, -5 }, { 3, 0 } } -- away from it and to the side
local AGAIN_FROM, AGAIN_TO = 45, 130 -- seconds until the next one
local LATE = 60 -- seconds they may take to get there
local TURNS = 9 -- seconds the one on watch looks one way
local LIGHTS, SHINES = 0.8, 7 -- how often that one takes the light, and for how many seconds
local CLOSE, FAR = 26, 58 -- studs out the light falls on the ground
local TIRED, HUNGRY = 0.6, 0.7 -- how likely somebody sleeps or eats next
local MEETS = 6.5 -- studs between two who change over
local CAMPS = 190 -- and how far those go who came for the night
local BEDROOM, BEDS = 80, 2 -- studs they go to sleep, and how many of them at most
local LEDGE = 2.5 -- studs up or down from where they wanted to be: they are somewhere else
local STEPS = 5 -- studs from there on they go straight to it
local SEEKS = 15 -- seconds
local DOZES = 6 -- seconds in a bed until they are off
local WATCH_FROM, WATCH_TO = 70, 120 -- seconds until the one in the bed has to get up
local WAKES = 3.4 -- studs from a bed to wake who is in it
local SIGHTS, OPEN = 10, 26 -- ways to look from a place in the room, and how far is far
local CLOSE_BY = { 3.2, 4, 5 } -- or sits, without a bed
local WATCHED = { 6, 8, 4.5 } -- studs from the bed to where somebody stays awake
local MEALS = { "stew_can", "ration_can", "sprats_tin" }
local NOBODY: { [string]: boolean } = { stalk = true, post = true, ghost = true, hold = true, vulture = true }

-- How often it is this and not simply the next leg of their round.
local function wants(kind: string, m: Mind, dark: boolean): number
	if kind == "fire" then
		return if dark then 0.8 else 0.3
	elseif kind == "bed" then
		return if dark and #m.squad.members > 1 then 0.6 else 0
	end
	return if not m.kind.loots then 0 elseif dark then 0.2 else 0.6
end

local function comes(m: Mind): boolean
	-- A boss and his men have other things to do.
	return m.kind.folk ~= "crew" and m.kind.ward == nil and not (m.kind.nature and NOBODY[m.kind.nature])
end

local function free(h: Haunt, squad: any, now: number): boolean
	return h.by == nil or h.by == squad or now >= (h.till or 0)
end

local function nearest(list: { Haunt }, at: Vector3, fits: (Haunt) -> boolean): Haunt?
	local best, least = nil, math.huge
	for _, haunt in list do
		local away = flat(haunt.at, at)
		if away < least and fits(haunt) then
			best, least = haunt, away
		end
	end
	return best
end

-- Whoever leads thinks of something, now and then. True when they are off.
function Outings.start(m: Mind, w: World, b: Body, reach: number?): boolean
	local squad = m.squad
	if w.haunts == nil or not comes(m) or w.now < squad.nextOuting or w.now < m.wary then
		return false
	end
	squad.nextOuting = w.now + between(w, 8, 25)
	local camps = squad.camps and w.dark == true
	for _, kind in if camps and w.random() < 0.5 then { "bed", "fire" } else { "fire", "bed", "search" } do
		local much = if camps and kind ~= "search" then 1 else wants(kind, m, w.dark == true)
		if much == 0 or w.random() >= much then
			continue
		end
		local far = math.min(
			if camps and kind ~= "search"
				then CAMPS
				elseif kind == "fire" then FIRE
				elseif kind == "bed" then BEDROOM
				else SEARCH,
			reach or math.huge
		)
		local most = if kind == "fire"
			then 1
			elseif kind == "bed" then math.min(BEDS, #squad.members - 1)
			else MOST
		local list = w.haunts(b.position, far)
		local stops: { Haunt } = {}
		local at = b.position
		while #stops < most do
			local next = nearest(list, at, function(haunt)
				return haunt.kind == kind
					and table.find(stops, haunt) == nil
					and free(haunt, squad, w.now)
					and w.now >= (haunt.done or 0)
					and not leashed(m, haunt.at)
					and (#stops == 0 or (flat(haunt.at, at) < ROOM and math.abs(haunt.at.Y - at.Y) < FLOOR))
			end)
			if next == nil then
				break
			end
			table.insert(stops, next)
			at = next.at
		end
		local first = stops[1]
		if first then
			local way = b.position - first.at
			squad.outing = {
				kind = kind :: any,
				stops = stops,
				from = math.atan2(way.Z, way.X),
				seats = {},
				doing = {},
				came = {},
				fed = {},
				beds = {},
				lost = {},
				sought = {},
				since = nil,
				till = math.huge,
				ends = w.now + LATE * (if camps then 2 else 1),
			}
			first.by, first.till = squad, w.now + LATE * 2
			if kind == "bed" and stops[2] then
				stops[2].by, stops[2].till = squad, w.now + LATE * 2
			end
			return true
		end
	end
	return false
end

function Outings.stop(m: Mind, now: number, w: World)
	local squad = m.squad
	local outing = squad.outing :: Outing?
	if outing then
		for _, stop in outing.stops do
			if stop.by == squad then
				stop.by = nil
			end
		end
		squad.outing = nil
		squad.nextOuting = now + between(w, AGAIN_FROM, AGAIN_TO)
	end
end

-- The first free place of several that can be stood on and be seen from `of`.
local function stand(w: World, of: Vector3, places: { Vector3 }): Vector3?
	for _, place in places do
		local at = w.ground(place)
		if at and math.abs(at.Y - of.Y) < FLOOR and w.clear(of + Cover.EYE, at + Cover.EYE) then
			return at
		end
	end
	return nil
end

local function towards(angle: number): Vector3
	return Vector3.new(math.cos(angle), 0, math.sin(angle))
end

-- True once it stands where it belongs.
local function there(b: Body, order: Order, at: Vector3): boolean
	if flat(at, b.position) > 1.1 and not b.stuck then
		order.move = at
		return false
	end
	return true
end

-- What somebody at the fire does next. By day nobody sleeps, and never so many
-- that it is only the one on watch who is awake.
local function next(m: Mind, w: World, o: Outing, before: string?): (Idle?, number)
	local sleepers, eaters = 0, 0
	for mind, doing in o.doing do
		sleepers += if mind ~= m and doing.what == "sleep" then 1 else 0
		eaters += if mind ~= m and doing.what == "eat" then 1 else 0
	end
	local count = #m.squad.members
	if before == nil then
		return "warm", between(w, 5, 12) -- cold hands first
	elseif before == "sleep" then
		return "warm", between(w, 6, 10)
	elseif w.dark and count >= WATCHES and sleepers < count - 2 and w.random() < TIRED then
		return "sleep", between(w, 40, 90)
	elseif not o.fed[m] and eaters == 0 and w.random() < HUNGRY then
		o.fed[m] = true
		return "eat", between(w, 14, 20)
	elseif w.random() < 0.2 then
		return "warm", between(w, 6, 12)
	end
	return "sit", between(w, 10, 22)
end

-- Out of the light, with their back to it.
local function watching(w: World, b: Body, order: Order, out: Vector3, index: number)
	local turn = math.floor((w.now + index * 3.7) / TURNS)
	local what = math.sin(turn * 12.9898 + index * 78.233) * 43758.5453
	what -= math.floor(what)
	-- One way for a while and then another, never into the flames.
	local side = CFrame.Angles(0, (what - 0.5) * 2.4, 0):VectorToWorldSpace(out)
	order.look = b.position + Cover.EYE + side * 40
	order.idle = if what > 0.8 then "gun" else nil
	local since = w.now + index * 3.7 - turn * TURNS
	if w.dark and what < LIGHTS and since < SHINES then
		-- And now and then the light goes over the ground out there, from side to side.
		local swing = CFrame.Angles(0, 0.6 * math.cos(since / SHINES * math.pi), 0):VectorToWorldSpace(side)
		local far = CLOSE + (FAR - CLOSE) * (what / LIGHTS)
		order.look, order.lights = b.position + swing * far, true
		order.state, order.idle = "check", nil -- the light sits on the gun, so that has to come up
	end
end

-- Whoever is on watch long enough gets somebody from the fire to take over: that one
-- comes over, the two stand together for a moment, and the first one goes to sit down.
local function relieve(m: Mind, w: World, b: Body, o: Outing, order: Order)
	if o.since == nil then
		return
	end
	local after = o.after
	if after and Squad.where(m.squad, after) == nil then
		o.after, after = nil, nil
	end
	if after == nil then
		if o.change == nil then
			o.change = w.now + between(w, 30, 60)
		elseif w.now >= o.change then
			local longest = math.huge
			for _, member in m.squad.members do
				local mind = member.mind
				local came = o.came[mind]
				if mind ~= m and came and came < longest then
					after, longest = mind, came
				end
			end
			o.after = after
			if after then
				o.doing[after] = nil
				o.spare = o.seats[after]
			end
		end
		return
	end
	local at = Squad.where(m.squad, after)
	if at and flat(at, b.position) < MEETS then
		order.look, order.idle, order.lights = at + Cover.EYE, "talk", nil
		order.state = "patrol"
		o.meet = o.meet or w.now
		if w.now - (o.meet :: number) > 3 then
			o.seats[m], o.seats[after] = o.spare, o.seats[m]
			o.guard, o.after, o.change, o.meet, o.spare = after, nil, nil, nil, nil
			o.came[m], o.came[after] = w.now, nil
		end
	end
end

-- No way to the place they picked: it is on the other side of a wall or a ledge.
-- They don't try again.
local function lost(m: Mind, b: Body, o: Outing, seat: Vector3): boolean
	if b.stuck and (flat(seat, b.position) > STEPS or math.abs(seat.Y - b.position.Y) > LEDGE) then
		o.lost[m] = true
	end
	return o.lost[m] == true
end

local function atFire(m: Mind, w: World, b: Body, o: Outing, index: number): Order?
	local fire = o.stops[1]
	local count = #m.squad.members
	if o.guard == nil or Squad.where(m.squad, o.guard) == nil then
		o.guard = if count >= WATCHES then m.squad.members[count].mind else nil
		if o.guard then
			o.seats[o.guard], o.doing[o.guard] = nil, nil
		end
	end
	local watches = o.guard == m
	local seat = o.seats[m]
	if seat == nil then
		local places = {}
		for k = 0, #ANGLES - 1 do
			local turn = math.rad(ANGLES[(index - 1 + k) % #ANGLES + 1])
			table.insert(places, fire.at + towards(o.from + turn) * (if watches then OUT else RING))
		end
		local taken = o.seats
		for i = #places, 1, -1 do
			for _, other in taken do
				if flat(other, places[i]) < 2.5 then
					table.remove(places, i)
					break
				end
			end
		end
		local found = stand(w, fire.at, places)
		if found == nil then
			return nil
		end
		seat = found
		o.seats[m] = found
	end
	if lost(m, b, o, seat) then
		return nil
	end
	local order = plain("patrol")
	local guard = o.guard
	if o.after == m and guard then
		local post = Squad.where(m.squad, guard)
		if post then
			local way = post - fire.at
			local aside = way * Vector3.new(1, 0, 1)
			aside = if aside.Magnitude > 0.1 then aside.Unit:Cross(Vector3.yAxis) * 4 else Vector3.xAxis * 4
			local beside = w.ground(post + aside) or w.ground(post - aside) or post
			if there(b, order, beside) then
				order.state, order.look, order.idle = "post", post + Cover.EYE, "talk"
			end
			return order
		end
	end
	if not there(b, order, seat) then
		return order
	end
	order.state = "post"
	if index == 1 and o.since == nil then
		o.since = w.now
		o.till = w.now + (if w.dark then between(w, 110, 220) else between(w, 30, 70))
		fire.till = o.till + 10
	end
	local out = (seat - fire.at) * Vector3.new(1, 0, 1)
	out = if out.Magnitude > 0.1 then out.Unit else Vector3.xAxis
	if watches then
		if o.moves == nil then
			o.moves = w.now + between(w, 10, 18)
		elseif w.now >= o.moves and o.after == nil and w.dark then
			-- On round the fire, a bit further each time.
			o.moves = nil
			local angle = math.atan2(out.Z, out.X)
			local places = {}
			for _, further in ROUND do
				table.insert(places, fire.at + towards(angle + math.rad(further)) * OUT)
			end
			o.seats[m] = stand(w, fire.at, places) or seat
		end
		watching(w, b, order, out, index)
		relieve(m, w, b, o, order)
		return order
	end
	o.came[m] = o.came[m] or w.now
	local doing = o.doing[m]
	if doing == nil or w.now >= doing.till then
		local what, seconds = next(m, w, o, doing and doing.what)
		doing = { what = what, till = w.now + seconds }
		o.doing[m] = doing
	end
	local what = (doing :: Doing).what
	order.look, order.idle = fire.at + Vector3.new(0, 3.4, 0), what
	if what and Outings.DOWN[what] then
		order.crouch, order.look = true, fire.at + Vector3.new(0, 2.6, 0)
		order.eats = if what == "eat" then MEALS[index % #MEALS + 1] else nil
		m.seat, m.seatAt = what, w.now
	end
	if w.dark and what ~= "sleep" then
		m.gazed = w.now
	end
	return order
end

local function atCupboard(m: Mind, w: World, b: Body, o: Outing, index: number): Order?
	local stop = o.stops[1]
	local way = stop.way or Vector3.zAxis
	local side = way:Cross(Vector3.yAxis)
	local seat = o.seats[m]
	if seat == nil then
		local places = {}
		if index == 1 then
			for _, far in FRONT do
				table.insert(places, stop.at + way * far)
			end
		else
			for _, spot in GUARD do
				table.insert(places, stop.at + way * spot[1] + side * spot[2])
			end
		end
		local found = stand(w, stop.at + way * 2, places)
		if found == nil then
			return nil
		end
		seat = found
		o.seats[m] = found
	end
	if lost(m, b, o, seat) then
		return nil
	end
	local order = plain("patrol")
	if not there(b, order, seat) then
		return order
	end
	order.state = "post"
	if index > 1 then
		-- Its back to the one who searches, from one side to the other.
		local to = way + side * math.sin(w.now * 0.45 + index)
		order.look = b.position + Cover.EYE + to * 30
		return order
	end
	if o.since == nil then
		o.since, o.till = w.now, w.now + between(w, 7, 13)
	end
	order.look = stop.at + Vector3.new(0, stop.high, 0)
	order.idle, order.crouch, order.opens = "search", stop.high < LOW, stop.at
	return order
end

-- Somewhere in the room to stay awake in, and what can be watched from there.
local function lookout(
	w: World,
	bed: Haunt,
	seats: { [any]: Vector3 },
	far: { number }
): (Vector3?, { Vector3 })
	local way = bed.way or Vector3.zAxis
	local first = math.atan2(way.Z, way.X)
	local best, most, views = nil, -1, {}
	for _, out in far do
		for turn = -90, 90, 45 do
			local at = w.ground(bed.at + towards(first + math.rad(turn)) * out)
			if
				at == nil
				or math.abs(at.Y - bed.at.Y) > 1.5
				or not w.clear(bed.at + Cover.EYE, at + Cover.EYE)
			then
				continue
			end
			local taken = false
			for _, other in seats do
				taken = taken or flat(other, at) < 2.5
			end
			if taken then
				continue
			end
			-- The ways on: a door, a window, the length of the room.
			local open = {}
			for k = 0, SIGHTS - 1 do
				local to = towards(k / SIGHTS * 2 * math.pi)
				if w.clear(at + Cover.EYE, at + Cover.EYE + to * OPEN) then
					table.insert(open, to)
				end
			end
			-- Who only sits there likes a corner.
			local worth = if far == WATCHED then #open else SIGHTS - #open
			if worth > most then
				best, most, views = at, worth, open
			end
		end
		if best and most > 0 then
			break
		end
	end
	return best, if #views > 0 then views else { way }
end

local function asleep(m: Mind, w: World, b: Body, o: Outing, bed: Haunt): Order?
	local order = plain("patrol")
	if flat(bed.at, b.position) > 1.1 then
		if b.stuck or math.abs(bed.at.Y - b.position.Y) > 2 and flat(bed.at, b.position) < 2 then
			o.beds[m] = nil -- no way to get in
			bed.by, bed.done = nil, w.now + 600
			return nil
		end
		-- Paths end a step or two away from furniture.
		order.move, order.near = bed.at, flat(bed.at, b.position) < STEPS
		return order
	end
	local out = bed.way or Vector3.zAxis
	o.came[m] = o.came[m] or w.now
	order.state, order.dark, order.idle = "post", true, "bed"
	order.look, order.lies = bed.at + Cover.EYE + out * 30, bed.lies
	m.seat, m.seatAt = if w.now - o.came[m] > DOZES then "sleep" else "sit", w.now
	return order
end

-- One or two lie down, another one stays awake in the same room, and after a while
-- they change over: that one goes to the bed, waits until the other is up, and has it.
local function atBed(m: Mind, w: World, b: Body, o: Outing, index: number): Order?
	local members = m.squad.members
	if o.guard == nil or Squad.where(m.squad, o.guard) == nil then
		o.guard, o.change, o.after = members[#members].mind, nil, nil
		local bed = o.beds[o.guard]
		if bed then
			o.beds[o.guard], o.came[o.guard] = nil, nil
		end
	end
	local first = o.stops[1]
	if index == 1 and o.since == nil and flat(first.at, b.position) < 12 then
		o.since, o.till = w.now, w.now + between(w, 150, 300) * (if m.squad.camps then 2 else 1)
		for _, bed in o.stops do
			bed.till = o.till + 10
		end
	end
	if o.guard ~= m and o.after ~= m and o.beds[m] == nil then
		for _, bed in o.stops do
			local taken = false
			for _, other in o.beds do
				taken = taken or other == bed
			end
			if not taken and w.now >= (bed.done or 0) then
				o.beds[m] = bed
				break
			end
		end
	end
	local own = o.beds[m]
	if own and o.after ~= m then
		local order = asleep(m, w, b, o, own)
		if order then
			return order
		end
	end
	local order = plain("patrol")
	local after = o.after
	local bed = if after then o.beds[after] else nil
	if o.guard == m and after and bed then
		-- Time to change over.
		local way = bed.way or Vector3.zAxis
		local beside = w.ground(bed.at + way * 2.6) or bed.at
		if flat(bed.at, b.position) > WAKES and not b.stuck then
			order.move = beside
			return order
		end
		o.meet = o.meet or w.now
		order.state, order.look, order.idle = "post", bed.at + Cover.EYE - way, "talk"
		if w.now - (o.meet :: number) > 4 then
			o.beds[after], o.beds[m] = nil, bed
			o.seats[after], o.seats[m] = o.seats[m], nil
			o.came[after], o.came[m] = nil, nil
			o.guard, o.after, o.change, o.meet = after, nil, nil, nil
		end
		return order
	elseif after == m and o.meet then
		-- Being woken: up, and a few words with the other one.
		local at = Squad.where(m.squad, o.guard)
		order.state, order.idle = "post", "talk"
		order.look = if at then at + Cover.EYE else nil
		return order
	elseif after == m and own then
		return asleep(m, w, b, o, own)
	end
	local seat = o.seats[m]
	if o.lost[m] then
		return nil
	elseif seat == nil then
		local found, views = lookout(w, first, o.seats, if o.guard == m then WATCHED else CLOSE_BY)
		if found == nil then
			return nil
		end
		seat = found
		o.seats[m] = found
		o.views = if o.guard == m then views else o.views
	end
	if b.stuck and flat(seat, b.position) > STEPS then
		o.lost[m] = true -- no way there
		return nil
	elseif not there(b, order, seat) then
		local since = o.sought[m] or w.now
		o.sought[m] = since
		if w.now - since > SEEKS then
			o.seats[m], o.sought[m] = b.position, nil -- here will do
		end
		order.near = flat(seat, b.position) < STEPS and w.clear(seat + Cover.EYE, b.position + Cover.EYE)
		return order
	end
	order.state = "post"
	if o.guard ~= m then
		-- No bed left for this one.
		order.look, order.idle, order.crouch = first.at + Vector3.new(0, 2, 0), "sit", true
		m.seat, m.seatAt = "sit", w.now
		return order
	end
	if o.change == nil then
		o.change = w.now + between(w, WATCH_FROM, WATCH_TO)
	elseif w.now >= o.change and after == nil then
		for mind in o.beds do
			if o.came[mind] and w.now - o.came[mind] > 20 then
				o.after = mind
			end
		end
	end
	local views = o.views or { first.way or Vector3.zAxis }
	local turn = math.floor((w.now + index * 3.7) / TURNS)
	local since = w.now + index * 3.7 - turn * TURNS
	local out = views[turn % #views + 1]
	order.look = b.position + Cover.EYE + out * 40
	order.idle = if turn % 5 == 0 then "gun" else nil
	if turn % 3 == 0 and since < SHINES then
		-- A light that wanders behind a window can be seen from the street.
		local swing = CFrame.Angles(0, 0.45 * math.cos(since / SHINES * math.pi), 0):VectorToWorldSpace(out)
		order.look, order.lights = b.position + swing * CLOSE, true
		order.state, order.idle = "check", nil
	end
	return order
end

-- What this one does of it, or nil when there is nothing for it to do.
function Outings.step(m: Mind, w: World, b: Body): Order?
	local squad = m.squad
	local o = squad.outing :: Outing?
	if o == nil then
		return nil
	end
	local index = Squad.index(squad, m)
	local over = if o.since then w.now >= o.till else w.now >= o.ends
	if Squad.alarmed(squad, w.now) or (index == 1 and w.now < m.wary) then
		Outings.stop(m, w.now, w)
		return nil
	elseif over and o.kind == "bed" then
		for _, bed in o.stops do
			bed.done = w.now + 90
		end
		Outings.stop(m, w.now, w)
		return nil
	elseif over then
		local done = table.remove(o.stops, 1)
		if done then
			done.by = nil
			done.done = w.now + (if o.kind == "fire" then 60 else 600)
		end
		if #o.stops == 0 then
			Outings.stop(m, w.now, w)
			return nil
		end
		o.guard, o.after, o.change = nil, nil, nil
		o.seats, o.doing, o.came, o.lost = {}, {}, {}, {}
		o.since, o.till, o.ends = nil, math.huge, w.now + LATE
	end
	if not comes(m) or (o.kind == "search" and index > 2) then
		return nil
	end
	local order = if o.kind == "fire"
		then atFire(m, w, b, o, index)
		elseif o.kind == "bed" then atBed(m, w, b, o, index)
		else atCupboard(m, w, b, o, index)
	if order == nil and index == 1 then
		o.ends = 0 -- no room to stand there: on to the next one
		if o.since then
			o.till = 0
		end
		return nil
	end
	if order then
		m.pause, m.post, m.idleAt = nil, nil, w.now
		order.reload = b.rounds < b.magSize * 0.9 and b.spares
	end
	return order
end

return Outings
