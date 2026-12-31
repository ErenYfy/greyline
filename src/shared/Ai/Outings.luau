--!strict
-- What enemies do together while nothing is wrong: stand round a burning drum
-- with their hands over it, or go through the cupboards of a house while one of
-- them watches the way in. The first of a squad picks, the others come along. At
-- night the fire draws them, by day there is more to look for. All of it can be
-- watched from far off, and the first noise ends it.
local Cover = require("./Cover")
local Squad = require("./Squad")
local Thoughts = require("./Thoughts")

type World = Thoughts.World
type Body = Thoughts.Body
type Order = Thoughts.Order
type Mind = Thoughts.Mind
type Haunt = Thoughts.Haunt

local flat, plain, between, leashed = Thoughts.flat, Thoughts.plain, Thoughts.between, Thoughts.leashed

export type Outing = {
	kind: "fire" | "search",
	stops: { Haunt }, -- the one they are at comes first
	from: number, -- the angle the first one came from, seen from the fire
	seats: { [any]: Vector3 }, -- by mind
	since: number?, -- when the first one got there
	till: number,
	ends: number, -- if nobody ever gets there
}

local Outings = {}

local FIRE, SEARCH, ROOM = 110, 70, 34 -- studs they go for one, and between two cupboards
local FLOOR = 6 -- studs up or down is another floor
local MOST = 3 -- cupboards in one go
local RING = 3.8 -- studs from the middle of the fire to the middle of a body
local ANGLES = { 0, 74, -74, 148, -148 } -- degrees round it, first come first served
local WATCHES = 3 -- so many and one of them keeps an eye on the dark instead
local OUT = 12 -- studs that one stands away
local FRONT = { 2.7, 3.3, 2.1 } -- studs before a cupboard
local LOW = 1.7 -- studs: below this they squat down to it
local GUARD = { { 6, 3 }, { 6, -3 }, { 4, 5 }, { 4, -5 }, { 3, 0 } } -- away from it and to the side
local AGAIN_FROM, AGAIN_TO = 45, 130 -- seconds until the next one
local LATE = 60 -- seconds they may take to get there
local TURNS = 9 -- seconds they do one thing at the fire
local NOBODY: { [string]: boolean } = { stalk = true, post = true, ghost = true, hold = true, vulture = true }

-- How often it is this and not simply the next leg of their round.
local function wants(kind: string, m: Mind, dark: boolean): number
	if kind == "fire" then
		return if dark then 0.8 else 0.3
	end
	return if not m.kind.loots then 0 elseif dark then 0.2 else 0.6
end

local function comes(m: Mind): boolean
	return m.kind.ward == nil and not (m.kind.nature and NOBODY[m.kind.nature])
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
	for _, kind in { "fire", "search" } do
		if w.random() >= wants(kind, m, w.dark == true) then
			continue
		end
		local far = math.min(if kind == "fire" then FIRE else SEARCH, reach or math.huge)
		local list = w.haunts(b.position, far)
		local stops: { Haunt } = {}
		local at = b.position
		while #stops < (if kind == "fire" then 1 else MOST) do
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
				since = nil,
				till = math.huge,
				ends = w.now + LATE,
			}
			first.by, first.till = squad, w.now + LATE * 2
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

local function atFire(m: Mind, w: World, b: Body, o: Outing, index: number): Order?
	local fire = o.stops[1]
	local count = #m.squad.members
	local watches = count >= WATCHES and index == count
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
	local order = plain("patrol")
	if not there(b, order, seat) then
		return order
	end
	order.state = "post"
	if index == 1 and o.since == nil then
		o.since = w.now
		o.till = w.now + (if w.dark then between(w, 60, 140) else between(w, 25, 55))
		fire.till = o.till + 10
	end
	local out = (seat - fire.at) * Vector3.new(1, 0, 1)
	out = if out.Magnitude > 0.1 then out.Unit else Vector3.xAxis
	-- Everybody has their own order of things, and changes at their own time.
	local turn = (w.now + index * 3.7) / (TURNS + index)
	local what = math.sin(math.floor(turn) * 12.9898 + index * 78.233) * 43758.5453
	what -= math.floor(what)
	if watches then
		-- Looks one way for a while and then another, never into the flames.
		local side = CFrame.Angles(0, (what - 0.5) * 2.4, 0):VectorToWorldSpace(out)
		order.look = b.position + Cover.EYE + side * 40
		order.idle = if what > 0.8 then "gun" else nil
	elseif what < 0.62 or count == 1 and what < 0.8 then
		order.look, order.idle = fire.at + Vector3.new(0, 3.4, 0), "warm"
	elseif what < 0.8 then
		-- To the one next to them.
		local friend = m.squad.members[if index > 1 then index - 1 else 2]
		order.look, order.idle = friend.position + Cover.EYE, "talk"
	else
		-- The back wants some of it too.
		order.look = b.position + Cover.EYE + out * 30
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
		o.seats, o.since, o.till, o.ends = {}, nil, math.huge, w.now + LATE
	end
	if not comes(m) or (o.kind == "search" and index > 2) then
		return nil
	end
	local order = if o.kind == "fire" then atFire(m, w, b, o, index) else atCupboard(m, w, b, o, index)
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
